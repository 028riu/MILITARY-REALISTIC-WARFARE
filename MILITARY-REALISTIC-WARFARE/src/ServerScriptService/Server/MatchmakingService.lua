--!nonstrict
-- ============================================================================
--  MATCHMAKING SERVICE — cross-server matchmaking with MemoryStoreService.
--
--  Queue design (MemoryStoreSortedMap "MRW_Matchmaking_v1")
--    key    "q:party:<id>" or "q:user:<userId>"   (one entry per party/solo)
--    value  { Status, Mode, Users, EnqueuedAt, Attempts, MatchId, AccessCode, ... }
--    TTL    QueueTimeoutSec + 60  (expired entries vanish by themselves)
--
--  Every lobby server runs the same tick loop (staggered by jitter):
--    1. ONE GetRangeAsync reads all queue entries (keeps within quota).
--    2. Entries that were assigned to a match and belong to local players
--       trigger the MATCH FOUND → teleport flow on THIS server.
--    3. Waiting entries are grouped into matches. Each entry is atomically
--       claimed with UpdateAsync, so two servers can never claim the same
--       party. A private server is reserved, a match record is written to
--       the "MRW_Matches_v1" sorted map, then the entries are marked
--       "assigned". The servers hosting the other players pick that up on
--       their own next tick and teleport their local players.
--
--  Nothing from the client is trusted: mode, party and authorization are all
--  validated here. DataStoreService is never used for matchmaking.
-- ============================================================================

local Players = game:GetService("Players")
local MemoryStoreService = game:GetService("MemoryStoreService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GameModes = require(Shared:WaitForChild("GameModes"))
local Util = require(Shared:WaitForChild("Util"))
local Signal = require(Shared:WaitForChild("Signal"))
local Net = require(Shared:WaitForChild("Net"))
local PartyService = require(script.Parent:WaitForChild("PartyService"))
local MatchTransport = require(script.Parent:WaitForChild("MatchTransport"))
local PlayerData = require(script.Parent:WaitForChild("PlayerData"))

local MatchmakingService = {}
MatchmakingService.Changed = Signal.new() -- (player, info)
MatchmakingService.Formed = Signal.new() -- (matchRecord) diagnostics

local MM = Config.Matchmaking
local PREFIX = "q:"
local QUEUE_TTL = MM.QueueTimeoutSec + 60

local queueMap: MemoryStoreSortedMap? = nil
local matchMap: MemoryStoreSortedMap? = nil
local available, unavailableReason = false, "Not initialized"

local states: { [Player]: any } = {}
local depth: { [string]: number } = {}
local depthUpdatedAt = 0
local lastPage: { [string]: any } = {}

local function setState(player: Player, state: string, extra: any?)
	local info = states[player]
	if not info and state == "idle" then
		return
	end
	info = info or {}
	info.State = state
	if extra then
		for k, v in pairs(extra) do
			info[k] = v
		end
	end
	if state == "idle" or state == "error" then
		info.JoinedAt = nil
		info.Key = nil
		info.MatchId = nil
	end
	states[player] = info
	MatchmakingService.Changed:Fire(player, MatchmakingService.GetState(player))
	local remote = Net.RE("RE_MatchmakingState")
	if remote and player.Parent then
		remote:FireClient(player, MatchmakingService.GetState(player))
	end
end

local function clearState(player: Player)
	states[player] = nil
end

function MatchmakingService.GetState(player: Player)
	local info = states[player]
	if not info then
		return { State = "idle" }
	end
	local snapshot = Util.ShallowCopy(info)
	snapshot.QueueSeconds = info.JoinedAt and (os.clock() - info.JoinedAt) or 0
	snapshot.Depth = (os.clock() - depthUpdatedAt < 30) and depth[info.Mode or ""] or nil
	return snapshot
end

function MatchmakingService.IsQueued(player: Player): boolean
	local info = states[player]
	return info ~= nil and (info.State == "searching" or info.State == "assigned" or info.State == "teleporting")
end

function MatchmakingService.Available(): (boolean, string?)
	return available, unavailableReason
end

local function withRetries(fn: () -> any): (boolean, any)
	local lastErr
	for attempt = 1, Config.Services.MemoryStoreRetries do
		local ok, result = pcall(fn)
		if ok then
			return true, result
		end
		lastErr = result
		task.wait(0.4 * attempt)
	end
	return false, lastErr
end

local function queueKeyFor(player: Player): (string, any?)
	local party = PartyService.GetPartyOf(player)
	if party then
		return PREFIX .. "party:" .. party.Id, party
	end
	return PREFIX .. "user:" .. player.UserId, nil
end

local function usersForEntry(player: Player, party): { number }
	local users = {}
	if party then
		for _, userId in ipairs(party.Members) do
			table.insert(users, userId)
		end
	else
		table.insert(users, player.UserId)
	end
	return users
end

-- Sends a notice to a player
local function notice(player: Player, category: string, title: string, text: string)
	local remote = Net.RE("RE_Notice")
	if remote and player.Parent then
		remote:FireClient(player, { Category = category, Title = title, Text = text })
	end
end

-- ---------------------------------------------------------------- queue ----
function MatchmakingService.Queue(player: Player, modeId: any, options: any): (boolean, string?)
	if not available then
		return false, unavailableReason
	end
	if MatchmakingService.IsQueued(player) then
		return false, "Already searching"
	end
	local mode = GameModes.Get(modeId)
	if type(modeId) ~= "string" or not mode or not mode.Implemented then
		return false, "Unknown game mode"
	end
	local party = PartyService.GetPartyOf(player)
	if party then
		if party.LeaderUserId ~= player.UserId then
			return false, "Only the party leader can start matchmaking"
		end
		if not PartyService.AllReady(party) then
			return false, "All party members must be ready"
		end
		if not PartyService.AllMembersOnline(party) then
			return false, "A party member is offline"
		end
		for _, member in ipairs(PartyService.OnlineMembers(player)) do
			if MatchmakingService.IsQueued(member) then
				return false, "A party member is already searching"
			end
		end
	end

	if mode.Id == "private" then
		return MatchmakingService.CreatePrivateMatch(player, options)
	end

	local key = queueKeyFor(player)
	local entry = {
		Status = "searching",
		Mode = modeId,
		Users = usersForEntry(player, party),
		PartyId = party and party.Id or nil,
		EnqueuedAt = os.time(),
		Attempts = 0,
	}
	-- Avoid duplicates: refuse if an entry for this key already exists.
	local map = queueMap :: MemoryStoreSortedMap
	local ok, existing = withRetries(function()
		return map:GetAsync(key)
	end)
	if not ok then
		return false, "Matchmaking service is busy, try again"
	end
	if existing ~= nil then
		return false, "Already in the matchmaking queue"
	end
	local setOk = withRetries(function()
		return map:SetAsync(key, entry, QUEUE_TTL, entry.EnqueuedAt)
	end)
	if not setOk then
		return false, "Could not join the matchmaking queue, try again"
	end
	for _, member in ipairs(PartyService.OnlineMembers(player)) do
		setState(member, "searching", { Mode = modeId, Key = key, JoinedAt = os.clock(), PartySize = #entry.Users })
	end
	return true
end

function MatchmakingService.Cancel(player: Player): (boolean, string?)
	local info = states[player]
	if not info or (info.State ~= "searching" and info.State ~= "error") then
		return false, "Not searching"
	end
	local key = info.Key
	if key and info.State == "searching" and queueMap then
		withRetries(function()
			local current = queueMap:GetAsync(key)
			if type(current) == "table" and current.Status == "searching" then
				queueMap:RemoveAsync(key)
			end
			return true
		end)
		for _, member in ipairs(PartyService.OnlineMembers(player)) do
			if states[member] and states[member].Key == key then
				setState(member, "idle")
				clearState(member)
			end
		end
	end
	setState(player, "idle")
	clearState(player)
	return true
end

-- ------------------------------------------------------------- private -----
function MatchmakingService.CreatePrivateMatch(player: Player, options: any): (boolean, string?)
	local allowed = Config.PrivateMatch.AllowAllPlayers
		or table.find(Config.PrivateMatch.AuthorizedUserIds, player.UserId) ~= nil
	if not allowed then
		return false, "You are not authorized to create private matches"
	end
	if type(options) ~= "table" then
		return false, "Private match options missing"
	end
	local baseMode = GameModes.Get(options.BaseMode)
	if not baseMode or baseMode.Id == "private" or not baseMode.Implemented then
		return false, "Choose a ruleset for the private match"
	end
	local party = PartyService.GetPartyOf(player)
	local users = usersForEntry(player, party)
	local maxPlayers = math.clamp(math.floor(tonumber(options.MaxPlayers) or baseMode.MaxPlayers or 4), 1, Config.PrivateMatch.MaxPlayers)
	if #users > maxPlayers then
		return false, "Party is larger than the private match size"
	end
	local record, err = MatchmakingService.CreateMatch("private", users, { BaseMode = baseMode.Id, MaxPlayers = maxPlayers })
	if not record then
		return false, err
	end
	local members = PartyService.OnlineMembers(player)
	for _, member in ipairs(members) do
		setState(member, "assigned", { Mode = "private", Key = "private:" .. record.Id, JoinedAt = os.clock(), MatchId = record.Id, PartySize = #users })
	end
	task.delay(MM.MatchFoundDisplaySec, function()
		local targets = {}
		for _, member in ipairs(members) do
			if member.Parent and states[member] and states[member].State == "assigned" then
				table.insert(targets, member)
			end
		end
		MatchmakingService.TeleportGroup(targets, record)
	end)
	return true
end

local function pickMatchPlace(): number
	local extras = Config.Places.AdditionalMatchPlaceIds or {}
	if #extras == 0 then
		return Config.Places.MatchPlaceId
	end
	local all = { Config.Places.MatchPlaceId }
	for _, id in ipairs(extras) do
		table.insert(all, id)
	end
	return all[math.random(1, #all)]
end

-- ------------------------------------------------------- match creation ----
-- Reserves a server and writes the match record. Returns record or nil, err.
function MatchmakingService.CreateMatch(modeId: string, users: { number }, extra: any?): (any, string?)
	local transportOk, transportReason = MatchTransport.CheckConfigured()
	if not transportOk then
		return nil, transportReason
	end
	local matchId = HttpService:GenerateGUID(false):lower()
	local placeId = pickMatchPlace()
	local accessCode, reserveErr
	for attempt = 1, MM.MaxReservationAttempts do
		accessCode, reserveErr = MatchTransport.ReserveServer(placeId)
		if accessCode then
			break
		end
		task.wait(attempt)
	end
	if not accessCode then
		return nil, "Could not reserve a match server: " .. tostring(reserveErr)
	end
	local record = {
		Id = matchId,
		Mode = modeId,
		BaseMode = extra and extra.BaseMode or nil,
		MaxPlayers = extra and extra.MaxPlayers or nil,
		MapId = GameModes.GetMap(GameModes.Get(modeId) and GameModes.Get(modeId).MapId or GameModes.DefaultMapId).Id,
		Roster = users,
		CreatedAt = os.time(),
		AccessCode = accessCode,
		PlaceId = placeId,
		Private = modeId == "private",
	}
	local matches = matchMap :: MemoryStoreSortedMap
	local ok, err = withRetries(function()
		return matches:SetAsync("match:" .. matchId, record, MM.MatchRecordTTL)
	end)
	if not ok then
		return nil, "Could not register the match: " .. tostring(err)
	end
	MatchmakingService.Formed:Fire(record)
	return record
end

-- Assigns teams for team modes, keeping parties together. `items` are queue
-- page items ({ key, value }); the assignment is written into value.Teams and
-- persisted by the caller together with the "assigned" status.
local function assignTeams(mode, items)
	if not mode.TeamBased then
		return
	end
	local teamNames = mode.Teams or { "ALPHA", "BRAVO" }
	local counts = {}
	for _, name in ipairs(teamNames) do
		counts[name] = 0
	end
	for _, item in ipairs(items) do
		local entry = item.value
		if type(entry) ~= "table" then
			continue
		end
		local chosen = teamNames[1]
		for _, name in ipairs(teamNames) do
			if counts[name] < counts[chosen] then
				chosen = name
			end
		end
		entry.Teams = entry.Teams or {}
		for _, userId in ipairs(entry.Users or {}) do
			entry.Teams[userId] = chosen
			counts[chosen] += 1
		end
	end
end

local function setEntryStatus(key: string, expected: string, mutate: (entry: any) -> ()): boolean
	local map = queueMap :: MemoryStoreSortedMap
	local ok = withRetries(function()
		return map:UpdateAsync(key, function(current)
			if type(current) == "table" and current.Status == expected then
				mutate(current)
				return current
			end
			return current
		end, QUEUE_TTL)
	end)
	return ok
end

local function formMatches(mode, entries)
	local i = 1
	while i <= #entries do
		local group = {}
		local count = 0
		local oldest = math.huge
		while i <= #entries and count < mode.MaxPlayers do
			local entry = entries[i]
			local size = #entry.value.Users
			if count > 0 and count + size > mode.MaxPlayers then
				break
			end
			if size > mode.MaxPlayers then
				i += 1
				continue
			end
			table.insert(group, entry)
			count += size
			oldest = math.min(oldest, entry.value.EnqueuedAt or os.time())
			i += 1
		end
		if #group == 0 then
			break
		end
		local waited = os.time() - oldest
		local enough = count >= (mode.MinPlayers or 1)
		local fillExpired = waited >= MM.FillWaitSec
		if not enough and not (fillExpired and count >= 1) then
			break -- keep waiting for more players
		end

		-- 1. Claim every entry atomically.
		local claimed = {}
		for _, item in ipairs(group) do
			local key = item.key
			local claimedOk = setEntryStatus(key, "searching", function(entry)
				entry.Status = "claimed"
			end)
			if claimedOk then
				table.insert(claimed, item)
			end
		end
		local claimedCount = 0
		for _, item in ipairs(claimed) do
			claimedCount += #item.value.Users
		end
		local function release(reason)
			for _, item in ipairs(claimed) do
				setEntryStatus(item.key, "claimed", function(entry)
					entry.Status = "searching"
					entry.Attempts = (entry.Attempts or 0) + 1
					if entry.Attempts > MM.MaxReservationAttempts then
						entry.Status = "failed"
						entry.Error = reason
					end
				end)
			end
		end
		if claimedCount < math.min(count, mode.MinPlayers or 1) then
			release("Not enough players could be grouped")
			continue
		end

		-- 2. Reserve a server and register the match.
		local users = {}
		for _, item in ipairs(claimed) do
			for _, userId in ipairs(item.value.Users) do
				table.insert(users, userId)
			end
		end
		local record, err = MatchmakingService.CreateMatch(mode.Id, users)
		if not record then
			release(tostring(err))
			continue
		end

		-- 3. Finalize the entries with the reservation details.
		assignTeams(mode, claimed)
		for _, item in ipairs(claimed) do
			local teams = item.value.Teams
			local finalEntry = nil
			setEntryStatus(item.key, "claimed", function(entry)
				entry.Status = "assigned"
				entry.MatchId = record.Id
				entry.AccessCode = record.AccessCode
				entry.PlaceId = record.PlaceId
				entry.Teams = teams
				entry.AssignedAt = os.time()
				finalEntry = entry
			end)
			if finalEntry then
				-- Let the local-entry pass (run again below) act on it now.
				lastPage[item.key] = finalEntry
			end
		end
	end
end

-- ------------------------------------------------------------- teleport ----
-- Teleports local players to a reserved match server.
function MatchmakingService.TeleportGroup(players: { Player }, record)
	if #players == 0 then
		return
	end
	for _, player in ipairs(players) do
		setState(player, "teleporting", { MatchId = record.Id })
	end
	-- Persist progress first so the match server loads fresh data.
	for _, player in ipairs(players) do
		PlayerData.Save(player)
	end
	local ok, err = MatchTransport.TeleportToReserved(record.PlaceId, players, record.AccessCode, {
		MRW = true,
		Kind = "match",
		MatchId = record.Id,
		Mode = record.Mode,
	})
	if not ok then
		for _, player in ipairs(players) do
			if player.Parent then
				setState(player, "error", { Error = "Teleport failed: " .. tostring(err) })
				notice(player, "ERROR", "TELEPORT FAILED", tostring(err))
				PlayerData.Reload(player)
			end
		end
		task.delay(2, function()
			for _, player in ipairs(players) do
				if player.Parent then
					setState(player, "idle")
					clearState(player)
				end
			end
		end)
	end
end

-- Local players whose queue entry changed state (assigned / failed / timed
-- out): react on this server. Runs twice per tick so that an assignment made
-- by this very tick is acted on immediately instead of at the next tick.
-- Players assigned to the same match on this server are teleported together
-- in one call, so they arrive on the reserved server as a group.
local function processLocalEntries()
	local pending = {} -- matchId -> { Players = { Player }, Record = table }
	for player, info in pairs(states) do
		if player.Parent and (info.State == "searching" or info.State == "assigned") and info.Key then
			local entry = lastPage[info.Key]
			if entry == nil then
				if info.State == "searching" and os.clock() - (info.JoinedAt or 0) > 5 then
					setState(player, "error", { Error = "Queue entry expired" })
				end
			elseif info.State == "searching" and os.clock() - (info.JoinedAt or 0) > MM.QueueTimeoutSec then
				-- Local timeout: stop searching and free the entry.
				local map = queueMap :: MemoryStoreSortedMap
				withRetries(function()
					if type(entry) == "table" and entry.Status == "searching" then
						map:RemoveAsync(info.Key)
					end
					return true
				end)
				setState(player, "error", { Error = "No match found in time. Try again." })
			elseif entry.Status == "failed" then
				setState(player, "error", { Error = entry.Error or "Matchmaking failed" })
			elseif entry.Status == "assigned" and info.State == "searching" then
				info.MatchId = entry.MatchId
				info.Teams = entry.Teams
				-- Everyone on this entry (a party) moves to MATCH FOUND together.
				for _, userId in ipairs(entry.Users or {}) do
					local member = Players:GetPlayerByUserId(userId)
					local memberInfo = member and states[member]
					if memberInfo and memberInfo.State == "searching" then
						setState(member, "assigned", { MatchId = entry.MatchId, Teams = entry.Teams, PartySize = #entry.Users })
						local bucket = pending[entry.MatchId]
						if not bucket then
							bucket = {
								Players = {},
								Record = { Id = entry.MatchId, PlaceId = entry.PlaceId, AccessCode = entry.AccessCode, Mode = entry.Mode },
							}
							pending[entry.MatchId] = bucket
						end
						table.insert(bucket.Players, member)
					end
				end
			end
		end
	end
	for _, bucket in pairs(pending) do
		local players, record = bucket.Players, bucket.Record
		task.delay(MM.MatchFoundDisplaySec, function()
			local targets = {}
			for _, member in ipairs(players) do
				if member.Parent and states[member] and states[member].State == "assigned" then
					table.insert(targets, member)
				end
			end
			MatchmakingService.TeleportGroup(targets, record)
		end)
	end
end

local function tick()
	if not queueMap then
		return
	end
	local ok, page = withRetries(function()
		return queueMap:GetRangeAsync(Enum.SortDirection.Ascending, MM.MaxQueueEntriesPerRead)
	end)
	if not ok then
		return
	end
	lastPage = {}
	local byMode = {}
	local newDepth = {}
	for _, item in ipairs(page or {}) do
		if type(item) == "table" and type(item.key) == "string" and type(item.value) == "table" then
			lastPage[item.key] = item.value
			local entry = item.value
			if entry.Status == "searching" then
				if not byMode[entry.Mode] then
					byMode[entry.Mode] = {}
				end
				table.insert(byMode[entry.Mode], { key = item.key, value = entry })
				newDepth[entry.Mode] = (newDepth[entry.Mode] or 0) + #entry.Users
			end
		end
	end
	depth = newDepth
	depthUpdatedAt = os.clock()

	processLocalEntries()

	-- Form matches from waiting entries.
	for modeId, entries in pairs(byMode) do
		local mode = GameModes.Get(modeId)
		if mode and mode.Implemented and mode.Id ~= "private" then
			table.sort(entries, function(a, b)
				return (a.value.EnqueuedAt or 0) < (b.value.EnqueuedAt or 0)
			end)
			formMatches(mode, entries)
		end
	end

	-- Matches formed above may include local players; act on them now.
	processLocalEntries()
end

local function tickInterval(): number
	-- MemoryStore GetRangeAsync quota grows with the player count; pace the
	-- tick so a quiet server stays within budget.
	local rate = math.clamp(4 + #Players:GetPlayers(), 5, 10) -- calls per minute
	return 60 / rate + math.random() * MM.MatchmakerTickJitterSec
end

local function probe()
	local ok = pcall(function()
		local qMap = MemoryStoreService:GetSortedMap(Config.Services.MatchmakingSortedMap)
		local mMap = MemoryStoreService:GetSortedMap(Config.Services.MatchesSortedMap)
		local probeKey = PREFIX .. "probe:" .. HttpService:GenerateGUID(false)
		qMap:SetAsync(probeKey, { Status = "probe", Users = {} }, 10)
		qMap:RemoveAsync(probeKey)
		queueMap = qMap
		matchMap = mMap
	end)
	if ok then
		available = true
		unavailableReason = nil
	else
		available = false
		unavailableReason = "Matchmaking service unavailable (MemoryStore). In Studio, enable 'Studio Access to API Services'; in production publish the experience."
		queueMap = nil
		matchMap = nil
	end
end

local function onPartyChanged(_, reason)
	-- Any party change invalidates a queued party entry.
	for player, info in pairs(states) do
		if info.State == "searching" and info.Key and info.Key:find("party:", 1, true) then
			MatchmakingService.Cancel(player)
			notice(player, "MATCHMAKING", "SEARCH CANCELLED", "Your party changed (" .. tostring(reason) .. ")")
		end
	end
end

local function onPlayerRemoving(player)
	local info = states[player]
	if info and info.State == "searching" and info.Key then
		local party = PartyService.GetPartyOf(player)
		if not party or #party.Members <= 1 then
			local map = queueMap
			if map then
				withRetries(function()
					local current = map:GetAsync(info.Key)
					if type(current) == "table" and current.Status == "searching" then
						map:RemoveAsync(info.Key)
					end
					return true
				end)
			end
		end
	end
	clearState(player)
end

-- Exposed for tooling/tests: runs one matchmaker pass immediately.
MatchmakingService.Tick = tick

function MatchmakingService.Start()
	probe()
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	PartyService.Changed:Connect(onPartyChanged)
	MatchTransport.InitFailed:Connect(function(player, _, errorMessage)
		if player.Parent then
			setState(player, "error", { Error = "Teleport failed: " .. tostring(errorMessage) })
			task.delay(3, function()
				if player.Parent then
					setState(player, "idle")
					clearState(player)
				end
			end)
		end
	end)
	task.spawn(function()
		while true do
			task.wait(tickInterval())
			if available then
				local ok, err = pcall(tick)
				if not ok then
					warn("[MRW] Matchmaker tick error: " .. tostring(err))
				end
			end
		end
	end)
end

return MatchmakingService
