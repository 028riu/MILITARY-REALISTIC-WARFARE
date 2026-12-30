--!nonstrict
-- ============================================================================
--  test_suite.lua — logic tests for the server rules of MILITARY: REALISTIC
--  WARFARE, executed inside the mock runtime (see mock_roblox.lua).
--  run_tests.py concatenates: mock → this file (which defines TESTS) → and
--  then runs them. Each test runs on its own thread with virtual time.
-- ============================================================================

local function expect(condition, message)
	if not condition then
		error(message or "expectation failed", 2)
	end
end
local function eq(actual, expected, message)
	if actual ~= expected then
		error(string.format("%s: expected %s, got %s", message or "value", tostring(expected), tostring(actual)), 2)
	end
end

local function module(name)
	return require(Mock.Shared:FindFirstChild(name))
end
local function serverModule(name)
	return require(Mock.ServerFolder:FindFirstChild(name))
end
local function matchModule(name)
	return require(Mock.MatchFolder:FindFirstChild(name))
end

local results = { passed = 0, failed = 0, failures = {} }

local function runTest(name, fn)
	local thread = coroutine.create(fn)
	local ok, a, b = coroutine.resume(thread)
	local err = if ok then nil else a
	-- A test thread that calls task.wait() hands its wake-up time back to its
	-- resumer; put it on the virtual scheduler so time can advance. (Later
	-- wake-ups are handled by the scheduler itself.)
	if ok and coroutine.status(thread) == "suspended" and (a == Mock.WAIT_TOKEN or a == Mock.WAIT_TIMEOUT_TOKEN) then
		Mock.Schedule(b, thread)
	end
	local guard = 0
	while ok and coroutine.status(thread) == "suspended" and guard < 100000 do
		Mock.Advance(0.05)
		guard += 1
		local threadErr = Mock.ThreadError(thread)
		if threadErr then
			Mock.ClearThreadError(thread)
			ok, err = false, threadErr
		end
	end
	if ok and coroutine.status(thread) ~= "dead" then
		ok, err = false, "test did not finish (still suspended)"
	end
	if ok then
		results.passed += 1
		print(string.format("  PASS  %s", name))
	else
		results.failed += 1
		table.insert(results.failures, name .. ": " .. tostring(err))
		print(string.format("  FAIL  %s\n        %s", name, tostring(err)))
	end
end

local TESTS = {}

-- Re-initialise the world for each test (fresh players / maps / stores).
local function freshWorld()
	Mock.ResetModules()
	Mock.DisconnectAll()
	game:GetService("RunService").Studio = false
	for _, player in ipairs(game:GetService("Players"):GetPlayers()) do
		game:GetService("Players").PlayerRemoving:Fire(player)
		player:Destroy()
	end
	-- Clear the stores in place: the server modules cache the store objects,
	-- so replacing them would leave the modules talking to orphaned tables.
	for _, map in pairs(Mock.sortedMaps) do
		table.clear(map.items)
	end
	for _, store in pairs(Mock.dataStores) do
		table.clear(store.data)
		store.writes = 0
		store.reads = 0
	end
	Mock.dataStoreFail = false
	local TeleportService = game:GetService("TeleportService")
	TeleportService.calls = { reserves = {}, teleports = {}, fail = false }
	local Map = Mock.workspace:FindFirstChild("Map")
	if Map then
		Map:Destroy()
	end
	for _, remote in ipairs(Mock.Remotes.children) do
		remote.firedClients = nil
		remote.firedAll = nil
	end
	table.clear(Mock.tags)
	return Map
end

-- Builds the match map markers the server modules look up.
local function buildMap()
	local Map = Mock.setParent(Mock.newInstance("Folder", "Map"), Mock.workspace)
	local function part(name, size, pos, parent)
		local p = Mock.newInstance("Part", name)
		p.Size = Vector3.new(table.unpack(size))
		p.Position = Vector3.new(table.unpack(pos))
		p.CFrame = CFrame.new(table.unpack(pos))
		p.Transparency = 0
		p.CanCollide = true
		Mock.setParent(p, parent or Map)
		return p
	end
	for i = 1, 3 do
		part("SpawnAlpha_" .. i, { 10, 1, 10 }, { -100, 1, (i - 2) * 6 })
		part("SpawnBravo_" .. i, { 10, 1, 10 }, { 100, 1, (i - 2) * 6 })
	end
	for i = 1, 4 do
		part("SpawnSquad_" .. i, { 10, 1, 10 }, { (i - 2) * 8, 1, 104 })
	end
	for i = 1, 4 do
		part("EnemySpawn_" .. i, { 1, 1, 1 }, { (-1) ^ i * 80, 1, -60 - i * 5 })
	end
	part("LootCrate_1", { 2.2, 2.2, 2.2 }, { -18, 1.1, -8 })
	part("LootCrate_2", { 2.2, 2.2, 2.2 }, { 8, 1.1, -12 })
	part("SupplyCrate_1", { 2.6, 2.6, 2.6 }, { 2, 1.3, 4 })
	part("IntelCache_1", { 1.6, 1, 1.2 }, { -22, 0.5, -34 })
	part("IntelCache_2", { 1.6, 1, 1.2 }, { 24, 0.5, -40 })
	part("SurveyZone_1", { 24, 0.3, 24 }, { -70, 0.2, 60 })
	part("SurveyZone_2", { 24, 0.3, 24 }, { 70, 0.2, 60 })
	part("ExtractionZone", { 30, 0.3, 30 }, { 0, 0.25, 95 })
	return Map
end

-- --------------------------------------------------------------------------- #
--  Util / Progression / data modules
-- --------------------------------------------------------------------------- #
TESTS["Util: formatting, sanitising and timeouts"] = function()
	local Util = module("Util")
	eq(Util.FormatTime(95), "01:35", "FormatTime")
	eq(Util.FormatTime(3720), "1:02:00", "FormatTime hours")
	eq(Util.FormatNumber(1234567), "1,234,567", "FormatNumber")
	local schema = { Name = "x", Count = 1, Nested = { Flag = false }, List = { "a" } }
	local cleaned = Util.Sanitize(schema, { Name = 5, Count = "nope", Nested = { Flag = true }, Extra = true, List = { "b", 7, "c" } })
	eq(cleaned.Name, "x", "wrong-typed value reverts to default")
	eq(cleaned.Count, 1, "count default")
	eq(cleaned.Nested.Flag, true, "nested sanitized")
	eq(cleaned.Extra, nil, "unknown key dropped")
	eq(#cleaned.List, 2, "list keeps only typed entries")
	local value, status = Util.RunWithTimeout(function()
		task.wait(5)
		return "late"
	end, 0.5)
	eq(value, nil, "timeout returns nil")
	eq(status, "timeout", "timeout status")
	local ok, err = Util.RunWithTimeout(function()
		error("boom")
	end, 1)
	eq(ok, nil, "error returns nil")
	eq(err, "error", "error status")
end

TESTS["Progression: levels, unlocks, missions and profile sanitising"] = function()
	local Progression = module("Progression")
	local prev = 0
	for level = 1, 10 do
		local need = Progression.XpForLevel(level)
		expect(need > prev, "xp curve must grow")
		prev = need
	end
	local profile = Progression.DefaultProfile()
	eq(Progression.LevelFromXp(0), 1, "starts at level 1")
	eq(profile.inventory.ak_platform, nil, "level 3 item locked for a new account")
	local levels = Progression.AddXp(profile, Progression.XpForLevel(1) + Progression.XpForLevel(2))
	eq(#levels, 2, "two level-ups")
	eq(Progression.LevelFromXp(profile.xp), 3, "level 3 reached")
	eq(profile.inventory.ak_platform, 1, "level 3 weapon unlocked on level-up")
	eq(profile.inventory.mk12_dmr, nil, "level 6 weapon still locked")
	Progression.AddXp(profile, Progression.XpForLevel(3))
	eq(Progression.LevelFromXp(profile.xp), 4, "level after unlock")
	-- missions
	local credits = profile.credits
	for _ = 1, 10 do
		Progression.ApplyStat(profile, "Kills", 1)
	end
	eq(profile.stats.Kills, 10, "kills counted")
	eq(profile.missionProgress.m_kills_10, nil, "kill mission completed and reset")
	eq(profile.missionsCompleted, 1, "mission completed")
	expect(profile.credits > credits, "mission credits granted")
	eq(profile.achievements.a_first_blood, true, "first blood achievement")
	-- corrupt data from a DataStore never reaches the client
	local sanitized = Progression.SanitizeProfile({ xp = "lots", credits = -5, inventory = { m4_carbine = 2, fake_item = 9, bandage = 3 }, loadout = { Primary = "fake" }, operator = "nobody" })
	eq(sanitized.xp, 0, "bad xp dropped")
	eq(sanitized.credits, 150, "negative credits dropped")
	eq(sanitized.inventory.fake_item, nil, "unknown item dropped")
	eq(sanitized.loadout.Primary, "m4_carbine", "invalid loadout reverts")
	eq(sanitized.operator, "vanguard", "invalid operator reverts")
end

TESTS["GameModes: every mode resolves; unimplemented modes are hidden"] = function()
	local GameModes = module("GameModes")
	for _, id in ipairs({ "tdm", "extraction", "survival", "recon" }) do
		local mode, err = GameModes.Resolve(id)
		expect(mode ~= nil, "mode " .. id .. " should resolve: " .. tostring(err))
	end
	local noBase, baseErr = GameModes.Resolve("private")
	eq(noBase, nil, "private match needs a ruleset")
	expect(baseErr ~= nil, "ruleset error message")
	eq(#GameModes.Selectable(), 5, "five selectable modes")
	local private = GameModes.Resolve("private", "survival")
	eq(private.BaseMode, "survival", "private inherits base")
	eq(private.HasExtraction, true, "private inherits extraction rule")
	eq(private.MaxPlayers, 4, "private capped to base max")
	local bad, err = GameModes.Resolve("private", "private")
	eq(bad, nil, "private cannot use private as base")
	expect(err ~= nil, "error message for invalid base")
	GameModes.Modes.recon.Implemented = false
	eq(#GameModes.Selectable(), 4, "unimplemented mode hidden")
	GameModes.Modes.recon.Implemented = true
end

TESTS["Items: loot rolls produce real items"] = function()
	local Items = module("Items")
	math.randomseed(1)
	for _ = 1, 50 do
		for _, roll in ipairs(Items.Roll("crate")) do
			local item = Items.Get(roll.Id)
			expect(item ~= nil, "rolled item exists: " .. tostring(roll.Id))
			expect(roll.Count >= 1, "positive count")
		end
	end
	local starter = Items.StarterInventory()
	eq(starter.m4_carbine, 1, "starter rifle")
	eq(starter.ak_platform, nil, "locked rifle not in starter inventory")
	expect(starter.bandage >= 1, "starter bandages")
end

TESTS["RateLimiter: burst then throttle, refill over time"] = function()
	local RateLimiter = serverModule("RateLimiter")
	local limiter = RateLimiter.new()
	local player = Mock.NewPlayer(9001, "Limiter")
	for _ = 1, 8 do
		expect(limiter:Check(player, "default"), "burst allowed")
	end
	expect(not limiter:Check(player, "default"), "ninth request in the burst is throttled")
	Mock.Advance(1)
	expect(limiter:Check(player, "default"), "tokens refill over time")
	player:Destroy()
end

TESTS["Validation: settings sanitising and id checks"] = function()
	local Validation = serverModule("Validation")
	local settings = Validation.SanitizeSettings({ Master = 5, FOV = 999, Sensitivity = 0, CrosshairStyle = "hack", CrosshairColor = "x", GraphicsQuality = "ultra", Keybinds = { Reload = 42 } })
	eq(settings.Master, 1, "master clamped")
	eq(settings.FOV, 120, "fov clamped")
	eq(settings.Sensitivity, 0.1, "sensitivity clamped")
	eq(settings.CrosshairStyle, "cross", "invalid style reverts")
	eq(settings.CrosshairColor, "accent", "invalid colour reverts")
	eq(settings.GraphicsQuality, "auto", "invalid quality reverts")
	eq(settings.Keybinds.Reload, "R", "bad keybind reverts")
	eq(Validation.SanitizeSettings("nope"), nil, "non-table rejected")
	expect(Validation.IsModeId("tdm"), "tdm valid")
	expect(not Validation.IsModeId("nope"), "unknown mode invalid")
	expect(not Validation.IsUserId(1.5), "fractional user id invalid")
	expect(Validation.IsUserId(123), "user id valid")
end

-- --------------------------------------------------------------------------- #
--  Parties
-- --------------------------------------------------------------------------- #
TESTS["PartyService: full lifecycle"] = function()
	freshWorld()
	local PartyService = serverModule("PartyService")
	local A, B, C = Mock.NewPlayer(1, "Alpha"), Mock.NewPlayer(2, "Bravo"), Mock.NewPlayer(3, "Charlie")
	local ok, err = PartyService.Create(A)
	expect(ok, err)
	ok, err = PartyService.Invite(A, B)
	expect(ok, err)
	local snapshotB = PartyService.Snapshot(B)
	eq(#snapshotB.Invites, 1, "B has one invite")
	eq(snapshotB.Invites[1].FromName, "Alpha", "invite from leader")
	local partyId = PartyService.Snapshot(A).Party.Id
	ok, err = PartyService.Invite(A, C)
	expect(ok, err)
	ok, err = PartyService.Accept(B, partyId)
	expect(ok, err)
	local party = PartyService.GetPartyOf(A)
	eq(#party.Members, 2, "two members")
	expect(not PartyService.AllReady(party), "B not ready yet")
	ok, err = PartyService.SetReady(B, true)
	expect(ok, err)
	expect(PartyService.AllReady(party), "all ready")
	ok, err = PartyService.SetReady(A, false)
	expect(not ok, "leader is always ready")
	ok, err = PartyService.Kick(B, A.UserId)
	expect(not ok, "only leader can kick")
	ok, err = PartyService.Kick(A, B.UserId)
	expect(ok, err)
	eq(#PartyService.GetPartyOf(A).Members, 1, "B kicked")
	ok, err = PartyService.Accept(C, partyId)
	expect(ok, err)
	ok, err = PartyService.Leave(A)
	expect(ok, err)
	party = PartyService.GetPartyOf(C)
	expect(party ~= nil, "party survives leader leaving")
	eq(party.LeaderUserId, 3, "leadership promoted")
	ok, err = PartyService.Leave(C)
	expect(ok, err)
	eq(PartyService.GetPartyOf(C), nil, "party dissolved")
	-- Expired invites disappear from snapshots
	PartyService.Create(A)
	PartyService.Invite(A, B)
	Mock.Advance(module("Config").Party.InviteExpireSec + 1)
	eq(#PartyService.Snapshot(B).Invites, 0, "expired invite removed")
end

-- --------------------------------------------------------------------------- #
--  Player data
-- --------------------------------------------------------------------------- #
TESTS["PlayerData: load, commit, save, and never overwrite on failed load"] = function()
	freshWorld()
	local PlayerData = serverModule("PlayerData")
	PlayerData.Start()
	-- Returning player with existing data
	game:GetService("DataStoreService"):GetDataStore("MRW_Profile_v1"):SetAsync("u_10", { xp = 500, credits = 777 })
	local A = Mock.NewPlayer(10, "Returner")
	Mock.JoinPlayer(A)
	Mock.Advance(0.2)
	local profile = PlayerData.Get(A)
	expect(profile ~= nil, "profile loaded")
	eq(profile.credits, 777, "existing credits loaded")
	expect(profile.xp >= 500, "existing xp kept")
	PlayerData.Commit(A, function(p)
		p.credits += 1
	end)
	eq(PlayerData.Get(A).credits, 778, "commit applied")
	local store = game:GetService("DataStoreService"):GetDataStore("MRW_Profile_v1")
	expect(PlayerData.Save(A), "save succeeds")
	eq(store.data.u_10.credits, 778, "persisted")
	-- Outage: load fails, saving must be blocked to protect real data
	Mock.dataStoreFail = true
	local Config = module("Config")
	local B = Mock.NewPlayer(20, "Outage")
	Mock.JoinPlayer(B)
	Mock.Advance(3 * Config.Profile.SaveRetries) -- retries back off (1.5 s, 3 s, ...)
	expect(PlayerData.IsFailed(B), "load marked failed")
	local writes = store.writes
	expect(not PlayerData.Save(B), "save refused after failed load")
	eq(store.writes, writes, "no write happened")
	Mock.dataStoreFail = false
	Mock.JoinPlayer(A)
end

-- --------------------------------------------------------------------------- #
--  Matchmaking
-- --------------------------------------------------------------------------- #
TESTS["MatchmakingService: queue, cancel, timeout"] = function()
	freshWorld()
	local PlayerData = serverModule("PlayerData")
	local MatchmakingService = serverModule("MatchmakingService")
	local Config = module("Config")
	Config.Matchmaking.MatchFoundDisplaySec = 0.2
	Config.Places.MatchPlaceId = 4242
	Config.Places.LobbyPlaceId = 1111
	game:GetService("RunService").Studio = false
	PlayerData.Start()
	MatchmakingService.Start()
	local A, B, C = Mock.NewPlayer(1, "Alpha"), Mock.NewPlayer(2, "Bravo"), Mock.NewPlayer(3, "Charlie")
	for _, p in ipairs({ A, B, C }) do
		Mock.JoinPlayer(p)
	end
	Mock.Advance(0.3)
	local available, reason = MatchmakingService.Available()
	expect(available, reason)
	local ok, err = MatchmakingService.Queue(A, "tdm")
	expect(ok, err)
	ok, err = MatchmakingService.Queue(A, "tdm")
	expect(not ok, "no duplicate queue")
	ok, err = MatchmakingService.Queue(B, "nope")
	expect(not ok, "unknown mode rejected")
	eq(MatchmakingService.GetState(A).State, "searching", "state searching")
	local map = Mock.sortedMaps["MRW_Matchmaking_v1"]
	expect(map.items["q:user:1"] ~= nil, "entry stored in MemoryStore")
	ok = MatchmakingService.Cancel(A)
	expect(ok, "cancel")
	eq(map.items["q:user:1"], nil, "entry removed")
	eq(MatchmakingService.GetState(A).State, "idle", "idle after cancel")
	-- Timeout: nothing else queued, expire quickly
	Config.Matchmaking.QueueTimeoutSec = 1
	ok, err = MatchmakingService.Queue(C, "tdm")
	expect(ok, err)
	Mock.Advance(1.5)
	MatchmakingService.Tick()
	Mock.Advance(0.1)
	eq(MatchmakingService.GetState(C).State, "error", "timeout leads to error state")
	expect(MatchmakingService.GetState(C).Error:find("No match found"), "timeout message")
	Config.Matchmaking.QueueTimeoutSec = 180
end

TESTS["MatchmakingService: two solo players are grouped onto one reserved server"] = function()
	freshWorld()
	local PlayerData = serverModule("PlayerData")
	local MatchmakingService = serverModule("MatchmakingService")
	local Config = module("Config")
	Config.Matchmaking.MatchFoundDisplaySec = 0.2
	Config.Places.MatchPlaceId = 4242
	Config.Places.LobbyPlaceId = 1111
	game:GetService("RunService").Studio = false
	PlayerData.Start()
	MatchmakingService.Start()
	local A, B = Mock.NewPlayer(1, "Alpha"), Mock.NewPlayer(2, "Bravo")
	for _, p in ipairs({ A, B }) do
		Mock.JoinPlayer(p)
	end
	Mock.Advance(0.3)
	expect(MatchmakingService.Queue(A, "tdm"), "A queued")
	expect(MatchmakingService.Queue(B, "tdm"), "B queued")
	MatchmakingService.Tick()
	local TeleportService = game:GetService("TeleportService")
	eq(#TeleportService.calls.reserves, 1, "one server reserved")
	local matches = Mock.sortedMaps["MRW_Matches_v1"]
	local matchId, record = next(matches.items)
	expect(record ~= nil, "match record written")
	table.sort(record.value.Roster)
	eq(table.concat(record.value.Roster, ","), "1,2", "roster holds both players")
	eq(record.value.Mode, "tdm", "record mode")
	eq(record.value.AccessCode, "RESERVED1", "record carries the access code")
	eq(MatchmakingService.GetState(A).State, "assigned", "A assigned")
	eq(MatchmakingService.GetState(B).State, "assigned", "B assigned")
	Mock.Advance(0.5)
	eq(#TeleportService.calls.teleports, 1, "one teleport call")
	local call = TeleportService.calls.teleports[1]
	eq(#call.players, 2, "both players teleported together")
	eq(call.placeId, 4242, "teleport to the match place")
	eq(call.options.ReservedServerAccessCode, "RESERVED1", "teleport to the reserved server")
	eq(call.options.TeleportData.Kind, "match", "teleport data marks the match")
	eq(call.options.TeleportData.MatchId, record.value.Id, "teleport data carries the match id")
	local map = Mock.sortedMaps["MRW_Matchmaking_v1"]
	eq(map.items["q:user:1"].value.Status, "assigned", "entry assigned")
end

TESTS["MatchmakingService: party queues as one unit; private match reserves immediately"] = function()
	freshWorld()
	local PlayerData = serverModule("PlayerData")
	local PartyService = serverModule("PartyService")
	local MatchmakingService = serverModule("MatchmakingService")
	local Config = module("Config")
	Config.Matchmaking.MatchFoundDisplaySec = 0.2
	Config.Places.MatchPlaceId = 4242
	Config.Places.LobbyPlaceId = 1111
	game:GetService("RunService").Studio = false
	PlayerData.Start()
	MatchmakingService.Start()
	local A, B = Mock.NewPlayer(1, "Alpha"), Mock.NewPlayer(2, "Bravo")
	for _, p in ipairs({ A, B }) do
		Mock.JoinPlayer(p)
	end
	Mock.Advance(0.3)
	PartyService.Create(A)
	PartyService.Invite(A, B)
	PartyService.Accept(B, PartyService.Snapshot(A).Party.Id)
	local ok, err = MatchmakingService.Queue(B, "tdm")
	expect(not ok, "only the leader can queue")
	ok, err = MatchmakingService.Queue(A, "tdm")
	expect(not ok, "members must be ready first")
	PartyService.SetReady(B, true)
	ok, err = MatchmakingService.Queue(A, "tdm")
	expect(ok, err)
	eq(MatchmakingService.GetState(B).State, "searching", "member entered searching state")
	local map = Mock.sortedMaps["MRW_Matchmaking_v1"]
	local key, entry = next(map.items)
	expect(key:find("party:", 1, true), "party entry keyed by party")
	eq(#entry.value.Users, 2, "party entry lists both users")
	-- Not enough players for TDM (min 2 reached actually) -> a match forms with the party alone
	MatchmakingService.Tick()
	eq(MatchmakingService.GetState(A).State, "assigned", "party assigned to a match")
	-- Private match for the leader alone
	local C = Mock.NewPlayer(3, "Host")
	Mock.JoinPlayer(C)
	Mock.Advance(0.3)
	local reserves = #game:GetService("TeleportService").calls.reserves
	ok, err = MatchmakingService.Queue(C, "private", { BaseMode = "extraction", MaxPlayers = 3 })
	expect(ok, err)
	Mock.Advance(0.5)
	eq(#game:GetService("TeleportService").calls.reserves, reserves + 1, "private match reserved its own server")
	local record
	for _, item in pairs(Mock.sortedMaps["MRW_Matches_v1"].items) do
		if item.value.Mode == "private" then
			record = item.value
		end
	end
	expect(record ~= nil, "private record exists")
	eq(record.BaseMode, "extraction", "private ruleset stored")
	eq(table.concat(record.Roster, ","), "3", "private roster is the host")
end

-- --------------------------------------------------------------------------- #
--  Combat rules
-- --------------------------------------------------------------------------- #
TESTS["CombatService: action validation and ammo bookkeeping"] = function()
	freshWorld()
	buildMap()
	local CombatService = matchModule("CombatService")
	local Items = module("Items")
	local A = Mock.NewPlayer(1, "Alpha")
	Mock.JoinPlayer(A)
	Mock.Advance(0.2)
	local PlayerData = serverModule("PlayerData")
	local session = { Phase = "active", Mode = module("GameModes").Resolve("tdm"), Score = { ALPHA = 0, BRAVO = 0 }, Players = {}, Units = {} }
	local info = { UserId = 1, Team = "ALPHA", Kills = 0, Deaths = 0, Damage = 0, Objectives = 0, Loot = {}, LootValue = 0, Dead = false, OperatorId = "vanguard", Level = 1 }
	CombatService.InitSessionInfo(info, PlayerData.Get(A))
	session.Players[A] = info
	A:LoadCharacter()
	CombatService.SetupPlayer(session, A, PlayerData.Get(A))
	local ws = info.Weapons
	eq(ws.Slots.Primary.Id, "m4_carbine", "primary from loadout")
	eq(ws.Slots.Primary.Mag, 30, "full magazine")
	local events = Mock.Remote("RE_MatchEvent").firedClients or {}
	-- Fire rejected while not active / bad direction
	session.Phase = "briefing"
	CombatService.HandleAction(session, A, { Action = "Fire", WeaponId = "m4_carbine", Direction = Vector3.new(0, 0, -1) })
	eq(ws.Slots.Primary.Mag, 30, "no fire before the match is active")
	session.Phase = "active"
	CombatService.HandleAction(session, A, { Action = "Fire", WeaponId = "m4_carbine", Direction = Vector3.new(0, 5, 0) })
	eq(ws.Slots.Primary.Mag, 30, "non-unit direction rejected")
	CombatService.HandleAction(session, A, { Action = "Fire", WeaponId = "ak_platform", Direction = Vector3.new(0, 0, -1) })
	eq(ws.Slots.Primary.Mag, 30, "weapon id must match the equipped slot")
	CombatService.HandleAction(session, A, { Action = "Fire", WeaponId = "m4_carbine", Direction = Vector3.new(0, 0, -1) })
	eq(ws.Slots.Primary.Mag, 29, "one round spent")
	CombatService.HandleAction(session, A, { Action = "Fire", WeaponId = "m4_carbine", Direction = Vector3.new(0, 0, -1) })
	eq(ws.Slots.Primary.Mag, 29, "rate limit blocks an immediate second shot")
	Mock.Advance(0.2)
	CombatService.HandleAction(session, A, { Action = "Fire", WeaponId = "m4_carbine", Direction = Vector3.new(0, 0, -1) })
	eq(ws.Slots.Primary.Mag, 28, "fires again after the interval")
	-- Reload
	CombatService.HandleAction(session, A, { Action = "Reload" })
	expect(ws.Reloading, "reload started")
	Mock.Advance(Items.GetWeapon("m4_carbine").ReloadTime + 0.2)
	CombatService.Tick(session, 0.1)
	eq(ws.Slots.Primary.Mag, 30, "magazine refilled")
	eq(ws.Slots.Primary.Reserve, 118, "reserve decreased")
	-- Weapon switch and fire mode
	CombatService.HandleAction(session, A, { Action = "SwitchWeapon", Slot = "Secondary" })
	eq(ws.Equipped, "Secondary", "switched to secondary")
	CombatService.HandleAction(session, A, { Action = "SetFireMode", FireMode = "BURST" })
	eq(ws.FireMode, "SEMI", "invalid fire mode ignored")
	-- Medical: nothing to use
	info.Medical.bandage = 0
	CombatService.HandleAction(session, A, { Action = "UseMedical", ItemId = "bandage" })
	local lastEvent = Mock.Remote("RE_MatchEvent").firedClients[#Mock.Remote("RE_MatchEvent").firedClients]
	eq(lastEvent.args[1].Type, "Medical", "medical feedback sent")
	eq(lastEvent.args[1].Reason, "None left", "reason given")
	-- Damage & death with respawn scheduling
	CombatService.ApplyDamageToPlayer(session, A, 1000, 0)
	expect(info.Dead, "player died")
	eq(info.Deaths, 1, "death counted")
	expect(info.RespawnAt ~= nil, "respawn scheduled for respawn modes")
end

TESTS["CombatService: hit validation credits kills and enforces no friendly fire"] = function()
	freshWorld()
	buildMap()
	local CombatService = matchModule("CombatService")
	local PlayerData = serverModule("PlayerData")
	local A, B, E = Mock.NewPlayer(1, "Alpha"), Mock.NewPlayer(2, "Bravo"), Mock.NewPlayer(3, "Enemy")
	for _, p in ipairs({ A, B, E }) do
		Mock.JoinPlayer(p)
	end
	Mock.Advance(0.3)
	local session = { Phase = "active", Mode = module("GameModes").Resolve("tdm"), Score = { ALPHA = 0, BRAVO = 0 }, Players = {}, Units = {} }
	for _, pair in ipairs({ { A, "ALPHA" }, { B, "ALPHA" }, { E, "BRAVO" } }) do
		local info = { UserId = pair[1].UserId, Team = pair[2], Kills = 0, Deaths = 0, Damage = 0, Objectives = 0, Loot = {}, LootValue = 0, Dead = false, OperatorId = "vanguard", Level = 1 }
		CombatService.InitSessionInfo(info, PlayerData.Get(pair[1]))
		session.Players[pair[1]] = info
		pair[1]:LoadCharacter()
		CombatService.SetupPlayer(session, pair[1], PlayerData.Get(pair[1]))
	end
	-- Shots go through the server raycast: aim at the teammate first
	Mock.RaycastResult = { Position = Vector3.new(0, 4, 0), Instance = B.Character.Head, Distance = 10, Material = Enum.Material.Plastic }
	A.Character.Head.Position = Vector3.new(0, 4, 0)
	CombatService.HandleAction(session, A, { Action = "Fire", WeaponId = "m4_carbine", Direction = Vector3.new(0, 0, -1) })
	eq(B.Character.Humanoid.Health, 100, "friendly fire is ignored in team modes")
	-- Now aim at the enemy: damage applies and the kill credits the attacker
	Mock.Advance(0.2) -- respect the weapon's fire interval
	Mock.RaycastResult = { Position = Vector3.new(0, 4, 0), Instance = E.Character.Head, Distance = 10, Material = Enum.Material.Plastic }
	E.Character.Humanoid.Health = 10
	CombatService.HandleAction(session, A, { Action = "Fire", WeaponId = "m4_carbine", Direction = Vector3.new(0, 0, -1) })
	eq(E.Character.Humanoid.Health, 0, "enemy eliminated by the shot")
	eq(session.Players[A].Kills, 1, "kill credited to attacker")
	Mock.RaycastResult = nil
	local died = CombatService.ApplyDamageToPlayer(session, E, 10, A.UserId)
	expect(not died, "already-dead player is not re-killed")
	eq(session.Players[A].Kills, 1, "kill credited to attacker")
	eq(session.Score.ALPHA, 1, "team score increased")
	eq(session.Players[E].Deaths, 1, "death recorded")
	local feed = Mock.Remote("RE_MatchEvent").firedAll
	local kill = feed[#feed]
	eq(kill[1].Type, "Kill", "kill event broadcast")
	eq(kill[1].AttackerUserId, 1, "attacker id in kill feed")
end

-- --------------------------------------------------------------------------- #
--  Objectives / loot / extraction
-- --------------------------------------------------------------------------- #
local function objectiveSession(modeId)
	local GameModes = module("GameModes")
	local ObjectiveService = matchModule("ObjectiveService")
	local PlayerData = serverModule("PlayerData")
	local Config = module("Config")
	local session = { Phase = "active", Mode = GameModes.Resolve(modeId), Score = { ALPHA = 0, BRAVO = 0 }, Players = {}, Units = {}, Objectives = {} }
	local A = Mock.NewPlayer(1, "Alpha")
	Mock.JoinPlayer(A)
	Mock.Advance(0.2)
	local info = { UserId = 1, Team = "ALPHA", Kills = 0, Deaths = 0, Damage = 0, Objectives = 0, Loot = {}, LootValue = 0, LootItems = 0, Medical = {}, MedicalUsed = {}, EquipmentCounts = {}, EquipmentUsed = {}, Dead = false, Extracted = false, OperatorId = "vanguard", Level = 1 }
	session.Players[A] = info
	A:LoadCharacter()
	ObjectiveService.Init(session)
	return session, A, info, ObjectiveService, Config
end

TESTS["Objectives: loot crates, intel, extraction lock and hold"] = function()
	freshWorld()
	buildMap()
	local session, A, info, ObjectiveService, Config = objectiveSession("extraction")
	local map = Mock.workspace:FindFirstChild("Map")
	local crate = map:FindFirstChild("LootCrate_1")
	expect(game:GetService("CollectionService"):HasTag(crate, "MRW_Interactable"), "crate tagged as interactable")
	-- Out of range: ignored
	A.Character.HumanoidRootPart.Position = Vector3.new(100, 3, 100)
	ObjectiveService.HandleInteract(session, A, { Action = "Interact", Target = crate })
	eq(crate:GetAttribute("Opened"), false, "too far to open")
	A.Character.HumanoidRootPart.Position = Vector3.new(-18, 3, -8)
	ObjectiveService.HandleInteract(session, A, { Action = "Interact", Target = crate })
	eq(crate:GetAttribute("Opened"), true, "crate opened")
	local lootObjective = session.Objectives[3]
	eq(lootObjective.Id, "loot", "loot objective exists")
	eq(lootObjective.Progress, 1, "loot progress incremented")
	-- Intel: two caches unlock extraction
	local extractObjective = session.Objectives[2]
	expect(extractObjective.Locked, "extraction locked before intel")
	A.Character.HumanoidRootPart.Position = Vector3.new(-22, 3, -34)
	ObjectiveService.HandleInteract(session, A, { Action = "Interact", Target = map:FindFirstChild("IntelCache_1") })
	A.Character.HumanoidRootPart.Position = Vector3.new(24, 3, -40)
	ObjectiveService.HandleInteract(session, A, { Action = "Interact", Target = map:FindFirstChild("IntelCache_2") })
	eq(session.Objectives[1].Progress, 2, "intel progress")
	expect(session.Objectives[1].Completed, "intel objective complete")
	expect(not extractObjective.Locked, "extraction unlocked after intel")
	expect(session.Extraction.Unlocked, "extraction flag set")
	-- Hold the zone for the configured time
	A.Character.HumanoidRootPart.Position = Vector3.new(0, 3, 95)
	local result
	for _ = 1, math.ceil(Config.Match.ExtractionHoldSec) + 1 do
		result = ObjectiveService.Tick(session, 1)
	end
	expect(info.Extracted, "player extracted after holding the zone")
	eq(result, "Extracted", "mission outcome reported")
	eq(extractObjective.Progress, 1, "extraction objective progressed")
	-- Squad wipe: a separate squad where nobody extracted and everyone is down.
	local session2 = { Phase = "active", Mode = module("GameModes").Resolve("extraction"), Score = { ALPHA = 0, BRAVO = 0 }, Players = {}, Units = {}, Objectives = {} }
	ObjectiveService.Init(session2)
	local members = {}
	for i = 1, 2 do
		local member = Mock.NewPlayer(10 + i, "Squad" .. i)
		Mock.JoinPlayer(member)
		member:LoadCharacter()
		member.Character.HumanoidRootPart.Position = Vector3.new(0, 3, 0)
		local memberInfo = { UserId = member.UserId, Team = "ALPHA", Kills = 0, Deaths = 0, Damage = 0, Objectives = 0, Loot = {}, LootValue = 0, Dead = false, Extracted = false, Surveyed = {}, SurveyHold = {} }
		session2.Players[member] = memberInfo
		table.insert(members, memberInfo)
	end
	eq(ObjectiveService.Tick(session2, 1), nil, "squad still standing")
	members[1].Dead = true
	eq(ObjectiveService.Tick(session2, 1), nil, "still someone alive")
	members[2].Dead = true
	eq(ObjectiveService.Tick(session2, 1), "SquadWipe", "everyone down -> squad wipe")
	-- An extraction that already succeeded stands even if a squadmate dies later.
	info.Dead = true
	eq(ObjectiveService.Tick(session, 1), "Extracted", "successful extraction is final")
end

TESTS["Objectives: survey zones map after holding"] = function()
	freshWorld()
	buildMap()
	local session, A, info, ObjectiveService, Config = objectiveSession("recon")
	eq(#session.SurveyZones, 2, "survey zones registered")
	A.Character.HumanoidRootPart.Position = Vector3.new(-70, 3, 60)
	for _ = 1, 3 do
		ObjectiveService.Tick(session, 1)
	end
	eq(info.SurveyHold["SurveyZone_1"], 3, "hold time accumulates")
	A.Character.HumanoidRootPart.Position = Vector3.new(0, 3, 0)
	ObjectiveService.Tick(session, 1)
	eq(info.SurveyHold["SurveyZone_1"], 0, "hold resets when leaving")
	A.Character.HumanoidRootPart.Position = Vector3.new(-70, 3, 60)
	for _ = 1, module("GameModes").Get("recon").SurveyHoldSec + 1 do
		ObjectiveService.Tick(session, 1)
	end
	expect(info.Surveyed["SurveyZone_1"], "zone surveyed after holding")
	eq(session.Objectives[1].Progress, 1, "survey objective progressed")
	eq(info.Objectives, 1, "player objective credit")
end

-- --------------------------------------------------------------------------- #
--  Results
-- --------------------------------------------------------------------------- #
TESTS["ResultsService: rewards are computed on the server and persisted"] = function()
	freshWorld()
	local PlayerData = serverModule("PlayerData")
	PlayerData.Start()
	local ResultsService = matchModule("ResultsService")
	local A, B = Mock.NewPlayer(1, "Extractor"), Mock.NewPlayer(2, "Lost")
	for _, p in ipairs({ A, B }) do
		Mock.JoinPlayer(p)
	end
	Mock.Advance(0.3)
	local mode = module("GameModes").Resolve("extraction")
	local session = { Mode = mode, Map = module("GameModes").GetMap(), Score = { ALPHA = 0, BRAVO = 0 }, StartedAt = os.time() - 600, Players = {} }
	session.Players[A] = { UserId = 1, Team = "ALPHA", Kills = 3, Deaths = 0, Damage = 240, Objectives = 2, Loot = {}, LootValue = 0, ExtractedLoot = { intel_documents = 2 }, ExtractedLootValue = 360, MedicalUsed = { bandage = 1 }, EquipmentUsed = {}, Extracted = true }
	session.Players[B] = { UserId = 2, Team = "ALPHA", Kills = 1, Deaths = 1, Damage = 60, Objectives = 0, Loot = {}, LootValue = 0, ExtractedLoot = {}, ExtractedLootValue = 0, MedicalUsed = {}, EquipmentUsed = {}, Extracted = false }
	local board = ResultsService.Finalize(session, { Outcome = "EXTRACTED", Detail = "ok", Success = true })
	eq(#board, 2, "leaderboard has both players")
	eq(board[1].Name, "Extractor", "leaderboard sorted by score")
	local fired = Mock.Remote("RE_Results").firedClients
	eq(#fired, 2, "results sent to both players")
	local rewards = module("Config").Progression.Rewards
	local expectedXp = rewards.MatchComplete + 3 * rewards.Kill + 2 * rewards.Objective + rewards.Extraction + rewards.WinBonus
	local resultA = nil
	for _, entry in ipairs(fired) do
		if entry.player == A then
			resultA = entry.args[1]
		end
	end
	expect(resultA ~= nil, "results sent to the extractor")
	eq(resultA.Rewards.XP, expectedXp, "XP for the extractor")
	eq(resultA.Rewards.Credits, rewards.CreditsPerMatch + 3 * rewards.CreditsPerKill + 360, "credits include extracted loot")
	eq(resultA.MyStats.Extracted, true, "extraction status shown")
	local profileA = PlayerData.Get(A)
	eq(profileA.inventory.intel_documents, 2, "extracted loot added to inventory")
	eq(profileA.inventory.bandage, module("Items").StarterInventory().bandage - 1, "used bandage consumed")
	eq(profileA.stats.Matches, 1, "match counted")
	eq(profileA.stats.Extractions, 1, "extraction counted")
	eq(profileA.history[#profileA.history].result, "EXTRACTED", "history recorded")
	eq(PlayerData.Get(B).inventory.intel_documents, nil, "no loot for the player who did not extract")
	eq(resultA.PersonalOutcome, "EXTRACTED", "co-op modes keep the squad outcome as the headline")
	-- Team mode: the headline is personal
	local tdm = { Mode = module("GameModes").Resolve("tdm"), Map = module("GameModes").GetMap(), Score = { ALPHA = 50, BRAVO = 30 }, StartedAt = os.time() - 300, Players = {} }
	tdm.Players[A] = { UserId = 1, Team = "ALPHA", Kills = 2, Deaths = 1, Damage = 100, Objectives = 0, Loot = {}, LootValue = 0, MedicalUsed = {}, EquipmentUsed = {} }
	tdm.Players[B] = { UserId = 2, Team = "BRAVO", Kills = 1, Deaths = 2, Damage = 50, Objectives = 0, Loot = {}, LootValue = 0, MedicalUsed = {}, EquipmentUsed = {} }
	ResultsService.Finalize(tdm, { Outcome = "VICTORY", Detail = "ALPHA wins 50 – 30", WinTeam = "ALPHA", Success = true })
	local sent = Mock.Remote("RE_Results").firedClients
	local latestA, latestB
	for i = #sent, 1, -1 do
		if sent[i].player == A and not latestA then latestA = sent[i].args[1] end
		if sent[i].player == B and not latestB then latestB = sent[i].args[1] end
		if latestA and latestB then break end
	end
	eq(latestA.PersonalOutcome, "VICTORY", "winning team sees VICTORY")
	eq(latestB.PersonalOutcome, "DEFEAT", "losing team sees DEFEAT")
	eq(latestB.Rewards.XP, rewards.MatchComplete + rewards.Kill, "no win bonus for the losing team")
	eq(PlayerData.Get(B).stats.Wins, 0, "loss recorded as no win")
end

-- --------------------------------------------------------------------------- #
--  Enemy AI smoke test
-- --------------------------------------------------------------------------- #
TESTS["EnemyAI: TDM spawns bots per team and stops cleanly"] = function()
	freshWorld()
	buildMap()
	local EnemyAI = matchModule("EnemyAI")
	local session = { Mode = module("GameModes").Resolve("tdm"), Players = {}, Units = {}, Score = { ALPHA = 0, BRAVO = 0 }, Phase = "active" }
	local A = Mock.NewPlayer(1, "Alpha")
	Mock.JoinPlayer(A)
	A:LoadCharacter()
	session.Players[A] = { UserId = 1, Team = "ALPHA", Dead = false, OperatorId = "vanguard" }
	local handles = EnemyAI.Start(session)
	local total = 0
	local perTeam = { ALPHA = 0, BRAVO = 0 }
	for _, unit in pairs(session.Units) do
		total += 1
		perTeam[unit.Team] += 1
	end
	eq(total, 6, "three bots per team")
	eq(perTeam.ALPHA, 3, "ALPHA bots")
	eq(perTeam.BRAVO, 3, "BRAVO bots")
	eq(session.HostileTarget, 0, "no hostiles in TDM")
	expect(handles.SpawnBot ~= nil, "spawn handles returned")
	session.StopAI()
	for _, cleanup in ipairs(session.Cleanups) do
		cleanup()
	end
end

-- --------------------------------------------------------------------------- #
--  Match lifecycle (Studio debug match path)
-- --------------------------------------------------------------------------- #
TESTS["MatchServer: direct visits are returned; debug match reaches active and ends with results"] = function()
	freshWorld()
	buildMap()
	local MatchServer = serverModule("MatchServer")
	local Config = module("Config")
	Config.Match.BriefingSec = 0.5
	Config.Match.ResultsScreenSec = 0.5
	Config.Places.LobbyPlaceId = 1111
	Config.Places.MatchPlaceId = 4242
	game:GetService("RunService").Studio = false
	MatchServer.Start() -- also starts player data and routes arrivals automatically
	local TeleportService = game:GetService("TeleportService")
	-- Direct visit in production: no teleport data, not Studio -> back to the lobby
	local A = Mock.NewPlayer(1, "Visitor")
	Mock.JoinPlayer(A)
	Mock.Advance(2.5)
	eq(#TeleportService.calls.teleports, 1, "direct visit returned to lobby")
	eq(TeleportService.calls.teleports[1].placeId, 1111, "returned to the lobby place")
	-- Studio debug match
	game:GetService("RunService").Studio = true
	local B = Mock.NewPlayer(2, "Tester")
	Mock.JoinPlayer(B)
	Mock.Advance(0.7) -- the roster check runs every 0.5 s
	local session = MatchServer.GetSession()
	expect(session ~= nil, "debug session created")
	expect(session.Debug, "session flagged as debug")
	eq(session.Phase, "briefing", "briefing once the roster has arrived")
	Mock.Advance(Config.Match.BriefingSec + 0.3)
	eq(session.Phase, "active", "active after the briefing")
	expect(session.Players[B].Weapons ~= nil, "weapons issued")
	local states = Mock.Remote("RE_MatchState").firedClients
	expect(#states > 0, "state broadcast to players")
	eq(states[#states].args[1].Mode.Id, "tdm", "debug match is team deathmatch")
	local units = 0
	for _ in pairs(session.Units) do
		units += 1
	end
	eq(units, 6, "bots spawned for both teams")
	-- Reaching the score limit ends the match; the heartbeat loop is driven by hand
	game:GetService("RunService").Studio = false
	session.Score.ALPHA = module("GameModes").Get("tdm").ScoreLimit
	game:GetService("RunService").Heartbeat:Fire(0.016)
	eq(session.Phase, "results", "match finished after the score limit")
	local results = Mock.Remote("RE_Results").firedClients
	eq(#results, 1, "results delivered")
	eq(results[1].args[1].Outcome, "VICTORY", "outcome computed on the server")
	eq(results[1].args[1].WinTeam, "ALPHA", "winning team recorded")
	Mock.Advance(Config.Match.ResultsScreenSec + 0.2)
	local returns = TeleportService.calls.teleports
	eq(#returns, 2, "player returned to the lobby after the results screen")
	eq(returns[2].placeId, 1111, "returned to the lobby place")
	Mock.Advance(8.5) -- grace period before the finished session is cleaned up
	eq(MatchServer.GetSession(), nil, "finished session cleaned up")
	-- PLAY AGAIN in a published match (real match record, not the debug match)
	local MatchmakingService = serverModule("MatchmakingService")
	MatchmakingService.Start() -- connects the sorted maps
	local record = MatchmakingService.CreateMatch("tdm", { 3, 4 })
	expect(record ~= nil, "match record created for the production path")
	local C, D = Mock.NewPlayer(3, "Again"), Mock.NewPlayer(4, "Mate")
	C.TeleportData = { MRW = true, Kind = "match", MatchId = record.Id }
	D.TeleportData = { MRW = true, Kind = "match", MatchId = record.Id }
	Mock.JoinPlayer(C)
	Mock.JoinPlayer(D)
	Mock.Advance(0.7)
	local session2 = MatchServer.GetSession()
	expect(session2 ~= nil and not session2.Debug, "session created from the match record")
	eq(session2.Id, record.Id, "session id matches the record")
	eq(session2.Phase, "briefing", "briefing after the roster arrived")
	Mock.Advance(Config.Match.BriefingSec + 0.3)
	eq(session2.Phase, "active", "production match active")
	session2.Score.ALPHA = module("GameModes").Get("tdm").ScoreLimit
	game:GetService("RunService").Heartbeat:Fire(0.016)
	eq(session2.Phase, "results", "production match finished")
	Mock.Advance(0.1)
	local remote = Mock.Remote("RE_GameAction")
	remote.OnServerEvent:Fire(C, { Action = "PlayAgain" })
	Mock.Advance(0.1)
	local again = nil
	for _, call in ipairs(TeleportService.calls.teleports) do
		if call.options and call.options.TeleportData and call.options.TeleportData.Action == "Requeue" then
			again = call
		end
	end
	expect(again ~= nil, "play again teleports the player to the lobby")
	eq(again.options.TeleportData.Action, "Requeue", "play again carries the requeue action")
	eq(again.options.TeleportData.Mode, "tdm", "requeue keeps the mode")
	eq(again.placeId, 1111, "play again goes to the lobby place")
	-- A player whose teleport data names a match that does not exist is sent back
	local outsider = Mock.NewPlayer(5, "Stray")
	outsider.TeleportData = { MRW = true, Kind = "match", MatchId = "not-a-real-match" }
	Mock.JoinPlayer(outsider)
	Mock.Advance(2)
	local returned = false
	for _, call in ipairs(TeleportService.calls.teleports) do
		if table.find(call.players, outsider) and call.placeId == 1111 then
			returned = true
		end
	end
	expect(returned, "player with an invalid match id is returned to the lobby")
	expect(MatchServer.GetSession() == session2, "the running match is unaffected by the stray arrival")
end

return TESTS, results, runTest

