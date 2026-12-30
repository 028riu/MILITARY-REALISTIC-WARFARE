--!nonstrict
-- ============================================================================
--  PARTY SERVICE — create, invite, accept, decline, leave, kick, ready state.
--  Parties are server-local (members share a lobby server) so a party can
--  always be teleported to the same match server as one group.
-- ============================================================================

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Util = require(Shared:WaitForChild("Util"))
local Signal = require(Shared:WaitForChild("Signal"))
local Net = require(Shared:WaitForChild("Net"))

local PartyService = {}

PartyService.Changed = Signal.new() -- (partyId or nil, reason)
PartyService.InviteRateLimited = Signal.new()

local parties: { [string]: any } = {} -- [partyId] = { Id, LeaderUserId, Members, Ready }
local playerParty: { [number]: string } = {} -- [userId] = partyId
local invites: { [number]: { [string]: any } } = {} -- [userId][partyId] = invite
local inviteTimes: { [number]: { number } } = {} -- leader -> timestamps (rate limit)

local function getParty(player: Player)
	local id = playerParty[player.UserId]
	return id and parties[id] or nil
end
PartyService.GetPartyOf = getParty

local function memberInfo(userId: number, party)
	local member = Players:GetPlayerByUserId(userId)
	return {
		UserId = userId,
		Name = member and member.Name or "Offline",
		Online = member ~= nil,
		IsLeader = userId == party.LeaderUserId,
		Ready = userId == party.LeaderUserId or party.Ready[userId] == true,
	}
end

function PartyService.Snapshot(player: Player)
	local party = getParty(player)
	local result: any = { Party = nil, Invites = {} }
	if party then
		local members = {}
		for _, userId in ipairs(party.Members) do
			table.insert(members, memberInfo(userId, party))
		end
		result.Party = {
			Id = party.Id,
			LeaderUserId = party.LeaderUserId,
			Members = members,
			MaxSize = Config.Party.MaxSize,
		}
	end
	local now = os.clock()
	for partyId, invite in pairs(invites[player.UserId] or {}) do
		if invite.ExpiresAt <= now then
			invites[player.UserId][partyId] = nil
		else
			table.insert(result.Invites, {
				PartyId = partyId,
				FromUserId = invite.FromUserId,
				FromName = invite.FromName,
				ExpiresIn = invite.ExpiresAt - now,
			})
		end
	end
	table.sort(result.Invites, function(a, b)
		return a.FromName < b.FromName
	end)
	return result
end

local function send(player: Player)
	local remote = Net.RE("RE_PartyUpdate")
	if remote and player.Parent then
		remote:FireClient(player, PartyService.Snapshot(player))
	end
end

local function broadcast(party)
	for _, userId in ipairs(party.Members) do
		local member = Players:GetPlayerByUserId(userId)
		if member then
			send(member)
		end
	end
	for userId in pairs(invites) do
		if invites[userId][party.Id] then
			local invited = Players:GetPlayerByUserId(userId)
			if invited then
				send(invited)
			end
		end
	end
end

local function notice(player: Player, title: string, text: string, category: string?)
	local remote = Net.RE("RE_Notice")
	if remote then
		remote:FireClient(player, { Category = category or "PARTY", Title = title, Text = text })
	end
end

function PartyService.Create(player: Player): (boolean, string?)
	if getParty(player) then
		return false, "You are already in a party"
	end
	local id = Util.Id("p")
	local party = { Id = id, LeaderUserId = player.UserId, Members = { player.UserId }, Ready = {}, CreatedAt = os.time() }
	parties[id] = party
	playerParty[player.UserId] = id
	PartyService.Changed:Fire(id, "created")
	broadcast(party)
	return true
end

function PartyService.Invite(leader: Player, target: Player): (boolean, string?)
	local party = getParty(leader)
	if not party then
		local ok = PartyService.Create(leader)
		if not ok then
			return false, "Could not create party"
		end
		party = getParty(leader)
	end
	if not party or party.LeaderUserId ~= leader.UserId then
		return false, "Only the party leader can invite"
	end
	if target.UserId == leader.UserId then
		return false, "You cannot invite yourself"
	end
	if getParty(target) then
		return false, target.Name .. " is already in a party"
	end
	if #party.Members >= Config.Party.MaxSize then
		return false, "Party is full"
	end
	-- Invite rate limit per leader
	local now = os.clock()
	local times = inviteTimes[leader.UserId] or {}
	while #times > 0 and now - times[1] > 60 do
		table.remove(times, 1)
	end
	if #times >= 8 then
		return false, "Too many invites, wait a moment"
	end
	table.insert(times, now)
	inviteTimes[leader.UserId] = times

	local inbox = invites[target.UserId]
	if not inbox then
		inbox = {}
		invites[target.UserId] = inbox
	end
	local count = 0
	for _ in pairs(inbox) do
		count += 1
	end
	if count >= Config.Party.MaxPendingInvites and not inbox[party.Id] then
		return false, target.Name .. " has too many pending invites"
	end
	inbox[party.Id] = { FromUserId = leader.UserId, FromName = leader.Name, ExpiresAt = now + Config.Party.InviteExpireSec }
	notice(target, "PARTY INVITE", leader.Name .. " invited you to their party")
	send(target)
	send(leader)
	return true
end

function PartyService.Accept(player: Player, partyId: string): (boolean, string?)
	local inbox = invites[player.UserId]
	local invite = inbox and inbox[partyId]
	if not invite then
		return false, "Invite not found or expired"
	end
	local party = parties[partyId]
	if not party then
		inbox[partyId] = nil
		return false, "The party no longer exists"
	end
	if getParty(player) then
		return false, "Leave your current party first"
	end
	if #party.Members >= Config.Party.MaxSize then
		inbox[partyId] = nil
		return false, "Party is full"
	end
	inbox[partyId] = nil
	table.insert(party.Members, player.UserId)
	playerParty[player.UserId] = partyId
	PartyService.Changed:Fire(partyId, "joined")
	broadcast(party)
	return true
end

function PartyService.Decline(player: Player, partyId: string): (boolean, string?)
	local inbox = invites[player.UserId]
	if inbox then
		inbox[partyId] = nil
	end
	send(player)
	return true
end

function PartyService.Leave(player: Player): (boolean, string?)
	local party = getParty(player)
	if not party then
		return false, "You are not in a party"
	end
	local wasLeader = party.LeaderUserId == player.UserId
	playerParty[player.UserId] = nil
	party.Ready[player.UserId] = nil
	local index = table.find(party.Members, player.UserId)
	if index then
		table.remove(party.Members, index)
	end
	if #party.Members == 0 then
		parties[party.Id] = nil
		PartyService.Changed:Fire(nil, "dissolved")
	else
		if wasLeader then
			party.LeaderUserId = party.Members[1]
			party.Ready[party.Members[1]] = true
		end
		PartyService.Changed:Fire(party.Id, "left")
		broadcast(party)
	end
	send(player)
	return true
end

function PartyService.Kick(leader: Player, targetUserId: number): (boolean, string?)
	local party = getParty(leader)
	if not party or party.LeaderUserId ~= leader.UserId then
		return false, "Only the party leader can kick"
	end
	if not table.find(party.Members, targetUserId) then
		return false, "Player is not in your party"
	end
	if targetUserId == leader.UserId then
		return false, "Use leave instead"
	end
	local index = table.find(party.Members, targetUserId)
	table.remove(party.Members, index)
	playerParty[targetUserId] = nil
	party.Ready[targetUserId] = nil
	local target = Players:GetPlayerByUserId(targetUserId)
	if target then
		notice(target, "PARTY", "You were removed from the party")
		send(target)
	end
	PartyService.Changed:Fire(party.Id, "kicked")
	broadcast(party)
	return true
end

function PartyService.SetReady(player: Player, ready: boolean): (boolean, string?)
	local party = getParty(player)
	if not party then
		return false, "You are not in a party"
	end
	if party.LeaderUserId == player.UserId then
		return false, "The leader is always ready"
	end
	party.Ready[player.UserId] = ready == true
	PartyService.Changed:Fire(party.Id, "ready")
	broadcast(party)
	return true
end

-- All players of a party that are online on this server (for teleport groups).
function PartyService.OnlineMembers(player: Player): { Player }
	local party = getParty(player)
	local result = { player }
	if not party then
		return result
	end
	table.clear(result)
	for _, userId in ipairs(party.Members) do
		local member = Players:GetPlayerByUserId(userId)
		if member then
			table.insert(result, member)
		end
	end
	return result
end

-- True when every member (other than the leader) has readied up.
function PartyService.AllReady(party): boolean
	if not party then
		return true
	end
	for _, userId in ipairs(party.Members) do
		if userId ~= party.LeaderUserId and party.Ready[userId] ~= true then
			return false
		end
	end
	return true
end

function PartyService.AllMembersOnline(party): boolean
	if not party then
		return true
	end
	for _, userId in ipairs(party.Members) do
		if not Players:GetPlayerByUserId(userId) then
			return false
		end
	end
	return true
end

function PartyService.Start()
	Players.PlayerRemoving:Connect(function(player)
		if getParty(player) then
			PartyService.Leave(player)
		end
		invites[player.UserId] = nil
		inviteTimes[player.UserId] = nil
	end)
end

return PartyService
