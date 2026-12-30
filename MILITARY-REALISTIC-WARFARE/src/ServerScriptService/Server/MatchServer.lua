--!nonstrict
-- ============================================================================
--  MATCH SERVER — orchestrates one isolated match on a reserved server.
--
--  Lifecycle
--    waiting  → validate arriving players against the MemoryStore roster
--    briefing → deploy characters, freeze, mission briefing on the client
--    active   → gameplay (combat, AI, objectives, extraction)
--    ending   → stop gameplay, finalise results & rewards server-side
--    results  → results screen; RETURN TO LOBBY / PLAY AGAIN teleport out
--
--  In Studio (no teleports) the place runs a local debug match with bots
--  so the HUD and gameplay can be tested. Cross-server matchmaking itself
--  can only be tested in the published experience.
-- ============================================================================

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GameModes = require(Shared:WaitForChild("GameModes"))
local Util = require(Shared:WaitForChild("Util"))
local Net = require(Shared:WaitForChild("Net"))
local Progression = require(Shared:WaitForChild("Progression"))
local Operators = require(Shared:WaitForChild("Operators"))

local Server = script.Parent
local Match = Server:WaitForChild("Match")
local PlayerData = require(Server:WaitForChild("PlayerData"))
local MatchTransport = require(Server:WaitForChild("MatchTransport"))
local RateLimiter = require(Server:WaitForChild("RateLimiter"))
local Validation = require(Server:WaitForChild("Validation"))
local SceneAnimator = require(Server:WaitForChild("SceneAnimator"))
local CombatService = require(Match:WaitForChild("CombatService"))
local EnemyAI = require(Match:WaitForChild("EnemyAI"))
local ObjectiveService = require(Match:WaitForChild("ObjectiveService"))
local ResultsService = require(Match:WaitForChild("ResultsService"))

local MatchServer = {}

local rateLimiter = RateLimiter.new()
local session: any = nil
local matchesMap: MemoryStoreSortedMap? = nil

local PHASES = GameModes.Phases

local function notice(player, category, title, text)
	local remote = Net.RE("RE_Notice")
	if remote and player.Parent then
		remote:FireClient(player, { Category = category, Title = title, Text = text })
	end
end

local function withRetries(fn)
	local lastErr
	for attempt = 1, Config.Services.MemoryStoreRetries do
		local ok, result = pcall(fn)
		if ok then
			return true, result
		end
		lastErr = result
		task.wait(0.5 * attempt)
	end
	return false, lastErr
end

-- ------------------------------------------------------------ sessions ----
local function newSession(record, modeId, baseMode)
	local mode, err = GameModes.Resolve(modeId, baseMode)
	if not mode then
		return nil, err
	end
	local map = GameModes.GetMap(record and record.MapId or mode.MapId)
	session = {
		Id = record and record.Id or ("debug-" .. Util.Id("")),
		Record = record,
		Mode = mode,
		Map = map,
		Phase = PHASES.Waiting,
		Players = {},
		Score = { ALPHA = 0, BRAVO = 0 },
		Units = {},
		TeamInstances = {},
		Cleanups = {},
		Debug = record == nil,
		CreatedAt = os.clock(),
	}
	-- Teams
	local teamsService = game:GetService("Teams")
	for _, name in ipairs({ "ALPHA", "BRAVO", "HOSTILE" }) do
		local team = Instance.new("Team")
		team.Name = name
		team.TeamColor = name == "ALPHA" and BrickColor.new("Bright blue") or name == "BRAVO" and BrickColor.new("Bright red") or BrickColor.new("Dark stone grey")
		team.AutoAssignable = false
		team.Parent = teamsService
		session.TeamInstances[name] = team
	end
	return session
end

local function teamFor(session, userId)
	if not session.Mode.TeamBased then
		return "ALPHA"
	end
	local roster = session.Record and session.Record.Roster
	local index = roster and table.find(roster, userId) or (userId % 2)
	if index == nil then
		index = userId % 2
	end
	return index % 2 == 0 and "BRAVO" or "ALPHA"
end

local function spawnParts(prefix)
	local list = {}
	local map = workspace:FindFirstChild("Map")
	for _, part in ipairs(map and map:GetDescendants() or {}) do
		if part:IsA("BasePart") and part.Name:match("^" .. prefix) then
			table.insert(list, part)
		end
	end
	return list
end

local function spawnCFrame(session, player)
	local info = session.Players[player]
	local prefixes = {}
	if session.Mode.TeamBased and info then
		table.insert(prefixes, info.Team == "ALPHA" and "SpawnAlpha_" or "SpawnBravo_")
	end
	table.insert(prefixes, "SpawnSquad_")
	for _, prefix in ipairs(prefixes) do
		local list = spawnParts(prefix)
		if #list > 0 then
			local part = list[math.random(1, #list)]
			return part.CFrame * CFrame.new(0, 3.5, 0)
		end
	end
	local location = workspace:FindFirstChildWhichIsA("SpawnLocation", true)
	if location then
		return (location :: SpawnLocation).CFrame * CFrame.new(0, 4, 0)
	end
	return CFrame.new(0, 8, 0)
end

local function freeze(player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.WalkSpeed = 0
		humanoid.JumpPower = 0
	end
end

local function unfreeze(player)
	local info = session.Players[player]
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		local op = info and info.OperatorBonus or {}
		humanoid.WalkSpeed = Config.Match.MaxWalkSpeed * (op.WalkSpeedMultiplier or 1)
		humanoid.JumpPower = 50
	end
end

local function deploy(session, player)
	local info = session.Players[player]
	player:LoadCharacter()
	local character = player.Character
	if not character then
		return
	end
	if session.Mode.TeamBased and info.Team then
		player.Team = session.TeamInstances[info.Team]
	end
	character:PivotTo(spawnCFrame(session, player))
	freeze(player)
	local profile = PlayerData.Get(player)
	CombatService.SetupPlayer(session, player, profile)
	info.Dead = false
end

local function snapshotFor(session, player)
	local info = session.Players[player]
	local mode = session.Mode
	local objectives, extraction = {}, nil
	if session.Phase == PHASES.Active or session.Phase == PHASES.Ending or session.Phase == PHASES.Results then
		objectives, extraction = ObjectiveService.Snapshot(session, player)
	end
	local roster = {}
	for other, otherInfo in pairs(session.Players) do
		table.insert(roster, {
			UserId = other.UserId,
			Name = other.Name,
			Team = otherInfo.Team,
			Alive = not otherInfo.Dead and other.Parent ~= nil,
			Kills = otherInfo.Kills,
			Deaths = otherInfo.Deaths,
			Extracted = otherInfo.Extracted,
			Connected = other.Parent ~= nil,
		})
	end
	table.sort(roster, function(a, b)
		return a.Name < b.Name
	end)
	local remaining = 0
	if session.Phase == PHASES.Waiting then
		remaining = math.max(0, (session.WaitingEndsAt or 0) - os.clock())
	elseif session.Phase == PHASES.Briefing then
		remaining = math.max(0, (session.PhaseEndsAt or 0) - os.clock())
	elseif session.Phase == PHASES.Active then
		remaining = session.TimeLeft or 0
	elseif session.Phase == PHASES.Results then
		remaining = math.max(0, (session.ResultsEndsAt or 0) - os.clock())
	end
	local surveyZones = {}
	for _, zone in ipairs(session.SurveyZones or {}) do
		table.insert(surveyZones, { Id = zone.Id, Position = zone.Position, Radius = zone.Radius, Surveyed = info and info.Surveyed and info.Surveyed[zone.Id] == true or false, Hold = info and info.SurveyHold and info.SurveyHold[zone.Id] or 0 })
	end
	return {
		Phase = session.Phase,
		TimeLeft = remaining,
		Mode = {
			Id = mode.Id,
			Name = mode.Name,
			ShortName = mode.ShortName,
			TeamBased = mode.TeamBased == true,
			Respawn = mode.Respawn == true,
			HasExtraction = mode.HasExtraction == true,
			UsesMinimap = mode.UsesMinimap ~= false,
			ShowEnemiesOnMinimap = mode.ShowEnemiesOnMinimap or "Never",
			ScoreLimit = mode.ScoreLimit,
			Briefing = mode.Briefing,
			Rules = mode.Rules,
			Duration = mode.Duration,
		},
		Map = { Id = session.Map.Id, Name = session.Map.Name, Description = session.Map.Description },
		MatchId = session.Id,
		Scores = Util.Copy(session.Score),
		Objectives = objectives,
		Extraction = extraction,
		SurveyZones = surveyZones,
		Roster = roster,
		Debug = session.Debug,
		ServerTime = os.clock(),
		Ping = player:GetNetworkPing(),
		You = info and {
			Dead = info.Dead == true,
			RespawnIn = info.RespawnAt and math.max(0, info.RespawnAt - os.clock()) or 0,
			Extracted = info.Extracted == true,
			Extracting = info.Extracting == true,
			LootValue = info.LootValue or 0,
			Team = info.Team,
		} or nil,
	}
end

local function broadcastState()
	if not session then
		return
	end
	local remote = Net.RE("RE_MatchState")
	if not remote then
		return
	end
	for player in pairs(session.Players) do
		if player.Parent then
			remote:FireClient(player, snapshotFor(session, player))
		end
	end
end

local function cleanupSession()
	if not session then
		return
	end
	for _, fn in ipairs(session.Cleanups or {}) do
		pcall(fn)
	end
	if session.StopAI then
		pcall(session.StopAI)
	end
	for model in pairs(session.Units or {}) do
		if model.Parent then
			model:Destroy()
		end
	end
	if session.UnitFolder then
		session.UnitFolder:Destroy()
	end
	for _, team in pairs(session.TeamInstances or {}) do
		if team.Parent then
			team:Destroy()
		end
	end
	session = nil
end

-- -------------------------------------------------------------- leaving ----
local function returnToLobby(player, extra)
	local configured, reason = MatchTransport.CheckConfigured()
	if not configured then
		notice(player, "WARNING", "LOBBY UNAVAILABLE", reason or "Teleport unavailable")
		return false
	end
	PlayerData.Save(player)
	local ok, err = MatchTransport.TeleportToLobby({ player }, Util.Merge({ MRW = true, Kind = "return" }, extra or {}))
	if not ok then
		notice(player, "ERROR", "TELEPORT FAILED", tostring(err))
	end
	return ok
end

local function playAgain(player)
	local mode = session and session.Mode
	local baseId = mode and (mode.BaseMode or mode.Id) or "tdm"
	if session and session.Debug then
		notice(player, "INFO", "PLAY AGAIN", "Restarting the Studio debug match")
		if session.Players[player] then
			session.Players[player] = nil
		end
		task.delay(0.5, function()
			if session and next(session.Players) == nil then
				cleanupSession()
			end
			if player.Parent then
				MatchServer.OnArrive(player)
			end
		end)
		return true
	end
	local configured, reason = MatchTransport.CheckConfigured()
	if not configured then
		notice(player, "WARNING", "LOBBY UNAVAILABLE", reason or "Teleport unavailable")
		return false
	end
	PlayerData.Save(player)
	local ok, err = MatchTransport.TeleportToLobby({ player }, { MRW = true, Kind = "return", Action = "Requeue", Mode = baseId })
	if not ok then
		notice(player, "ERROR", "TELEPORT FAILED", tostring(err))
	end
	return ok
end

-- ----------------------------------------------------------- outcomes ------
local function evaluate(objectiveResult)
	local mode = session.Mode
	if mode.Id == "tdm" or (mode.BaseMode == "tdm") then
		local a, b = session.Score.ALPHA or 0, session.Score.BRAVO or 0
		local limit = mode.ScoreLimit or 50
		if a >= limit or b >= limit or session.TimeLeft <= 0 then
			if a > b then
				return { Outcome = "VICTORY", Detail = "ALPHA wins " .. a .. " – " .. b, WinTeam = "ALPHA", Success = true }
			elseif b > a then
				return { Outcome = "VICTORY", Detail = "BRAVO wins " .. b .. " – " .. a, WinTeam = "BRAVO", Success = true }
			end
			return { Outcome = "DRAW", Detail = "Teams tied " .. a .. " – " .. b, Success = false }
		end
		return nil
	end
	local base = mode.BaseMode or mode.Id
	local surveysDone = false
	for _, obj in ipairs(session.Objectives or {}) do
		if obj.Id == "survey" and obj.Completed then
			surveysDone = true
		end
	end
	if objectiveResult == "SquadWipe" then
		return { Outcome = "MISSION FAILED", Detail = "The squad was wiped out", Success = false }
	end
	if base == "recon" then
		if objectiveResult == "Extracted" then
			if surveysDone then
				return { Outcome = "MISSION ACCOMPLISHED", Detail = "All survey points mapped. Squad extracted.", Success = true }
			end
			return { Outcome = "EXTRACTED", Detail = "Squad extracted before the survey was complete", Success = false }
		end
		if session.TimeLeft <= 0 then
			if surveysDone then
				return { Outcome = "MISSION ACCOMPLISHED", Detail = "All survey points mapped", Success = true }
			end
			return { Outcome = "MISSION FAILED", Detail = "Not all survey points were mapped in time", Success = false }
		end
		return nil
	end
	if objectiveResult == "Extracted" then
		return { Outcome = "EXTRACTED", Detail = "Squad extracted with their gear", Success = true }
	end
	if session.TimeLeft <= 0 then
		return { Outcome = "EXTRACTION FAILED", Detail = "Time expired before extraction", Success = false }
	end
	return nil
end

-- ------------------------------------------------------------- phases ------
local function endMatch(outcome)
	if not session or session.Phase ~= PHASES.Active then
		return
	end
	session.Phase = PHASES.Ending
	if session.StopAI then
		session.StopAI()
	end
	for player in pairs(session.Players) do
		if player.Parent then
			freeze(player)
		end
	end
	pcall(ObjectiveService.Stop, session)
	broadcastState()
	local ok, err = pcall(ResultsService.Finalize, session, outcome)
	if not ok then
		warn("[MRW] Results finalisation failed: " .. tostring(err))
	end
	session.Phase = PHASES.Results
	session.ResultsEndsAt = os.clock() + Config.Match.ResultsScreenSec
	if session.Record and matchesMap then
		pcall(function()
			matchesMap:RemoveAsync("match:" .. session.Id)
		end)
	end
	broadcastState()
	task.delay(Config.Match.ResultsScreenSec, function()
		if session and session.Phase == PHASES.Results then
			for player in pairs(session.Players) do
				if player.Parent then
					returnToLobby(player)
				end
			end
			task.wait(8)
			if session and session.Phase == PHASES.Results then
				cleanupSession()
			end
		end
	end)
end

local function startActive()
	if not session or session.Phase ~= PHASES.Briefing then
		return
	end
	session.Phase = PHASES.Active
	session.StartedAt = os.time()
	session.TimeLeft = session.Mode.Duration
	for player in pairs(session.Players) do
		if player.Parent then
			unfreeze(player)
		end
	end
	pcall(ObjectiveService.Init, session)
	pcall(EnemyAI.Start, session)
	session.Escalate = function()
		local mode = session.Mode
		if not mode.EnemyEscalation then
			return
		end
		local elapsed = os.time() - session.StartedAt
		local level = math.floor(elapsed / (mode.EscalationSec or 120))
		local target = (mode.Enemies or 0) + level * mode.EnemyEscalation
		if target > (session.HostileTarget or 0) then
			session.HostileTarget = math.min(target, Config.Match.MaxEnemies)
		end
	end
	local map = workspace:FindFirstChild("Map")
	if map then
		task.defer(function()
			pcall(SceneAnimator.Start, map)
		end)
	end
	local accumulator = 0
	local broadcastAcc = 0
	local conn = RunService.Heartbeat:Connect(function(dt)
		if not session or session.Phase ~= PHASES.Active then
			return
		end
		session.TimeLeft = math.max(0, (session.TimeLeft or 0) - dt)
		CombatService.Tick(session, dt)
		local objectiveResult = ObjectiveService.Tick(session, dt)
		local outcome = evaluate(objectiveResult)
		if outcome then
			endMatch(outcome)
			return
		end
		-- Squad wipe with respawns enabled is not a loss: nothing to do.
		accumulator += dt
		broadcastAcc += dt
		if broadcastAcc >= Config.Match.StateBroadcastSec then
			broadcastAcc = 0
			broadcastState()
		end
	end)
	table.insert(session.Cleanups, function()
		conn:Disconnect()
	end)
	session.OnPlayerDeath = function(player)
		broadcastState()
	end
	session.RespawnPlayer = function(player)
		deploy(session, player)
		unfreeze(player)
		broadcastState()
	end
	broadcastState()
end

local function startBriefing()
	if not session or session.Phase ~= PHASES.Waiting then
		return
	end
	session.Phase = PHASES.Briefing
	session.PhaseEndsAt = os.clock() + Config.Match.BriefingSec
	broadcastState()
	local current = session
	task.spawn(function()
		for player in pairs(current.Players) do
			if player.Parent then
				pcall(deploy, current, player)
			end
		end
	end)
	task.delay(Config.Match.BriefingSec, function()
		if session == current and session.Phase == PHASES.Briefing then
			startActive()
		end
	end)
end

local function failSession(reason)
	if not session then
		return
	end
	-- Mark the session closed immediately so the waiting loop, heartbeat and
	-- late handlers stop treating it as live while players are sent back.
	session.Phase = PHASES.Closed
	for player in pairs(session.Players) do
		if player.Parent then
			notice(player, "ERROR", "MATCH UNAVAILABLE", reason)
			returnToLobby(player)
		end
	end
	task.delay(3, cleanupSession)
end

local function beginWaiting()
	local current = session
	current.WaitingEndsAt = os.clock() + Config.Match.WaitingForPlayersSec
	broadcastState()
	task.spawn(function()
		while session == current and current.Phase == PHASES.Waiting do
			task.wait(0.5)
			local present, total = 0, 0
			for _, info in pairs(current.Players) do
				total += 1
			end
			for _, player in ipairs(Players:GetPlayers()) do
				if current.Players[player] then
					present += 1
				end
			end
			local rosterSize = current.Record and #current.Record.Roster or total
			local everyone = present >= rosterSize
			local timedOut = os.clock() >= (current.WaitingEndsAt or 0)
			if everyone or timedOut then
				local minPlayers = current.Mode.MinPlayers or 1
				if present >= minPlayers or current.Debug then
					startBriefing()
				else
					failSession("Not enough players arrived for the match")
				end
				return
			end
		end
	end)
end

-- ------------------------------------------------------------- arrival -----
function MatchServer.OnArrive(player)
	local joinData = player:GetJoinData()
	local data = joinData and joinData.TeleportData
	local isMatch = type(data) == "table" and data.MRW == true and data.Kind == "match" and type(data.MatchId) == "string"
	if not isMatch then
		if RunService:IsStudio() and Config.Debug.StudioDebugMatches then
			if session == nil then
				local created = newSession(nil, "tdm", nil)
				if not created then
					return
				end
				beginWaiting()
			end
			player:SetAttribute("MRW_MatchDebug", true)
		else
			-- Direct visits to the match place are not allowed in production.
			task.delay(2, function()
				if player.Parent then
					local ok = returnToLobby(player)
					if not ok then
						player:Kick("This place can only be joined through matchmaking.")
					end
				end
			end)
			return
		end
	end
	if isMatch then
		if session == nil or session.Id ~= data.MatchId then
			if session then
				-- A different match on this server: not authorized.
				returnToLobby(player)
				return
			end
			pcall(function()
				matchesMap = MemoryStoreService:GetSortedMap(Config.Services.MatchesSortedMap)
			end)
			local record
			if matchesMap then
				local ok, result = withRetries(function()
					return matchesMap:GetAsync("match:" .. data.MatchId)
				end)
				record = ok and result or nil
			end
			if type(record) ~= "table" then
				notice(player, "ERROR", "MATCH EXPIRED", "This match session is no longer valid")
				task.delay(1.5, function()
					if player.Parent then
						local ok = returnToLobby(player)
						if not ok then
							player:Kick("Match session expired.")
						end
					end
				end)
				return
			end
			if not newSession(record, record.Mode, record.BaseMode) then
				return
			end
			beginWaiting()
		end
		if not table.find(session.Record.Roster, player.UserId) then
			notice(player, "ERROR", "NOT AUTHORIZED", "You are not on the roster for this match")
			task.delay(1.5, function()
				if player.Parent then
					local ok = returnToLobby(player)
					if not ok then
						player:Kick("Not authorized for this match.")
					end
				end
			end)
			return
		end
	end
	if not session then
		return
	end
	-- Join the session
	local profile = PlayerData.Wait(player, 10)
	local info = {
		UserId = player.UserId,
		Team = teamFor(session, player.UserId),
		Kills = 0,
		Deaths = 0,
		Damage = 0,
		Objectives = 0,
		Loot = {},
		LootValue = 0,
		LootItems = 0,
		Extracted = false,
		Dead = false,
		OperatorId = profile and profile.operator or nil,
		Level = profile and Progression.LevelFromXp(profile.xp) or 1,
	}
	local op = Operators.Get(info.OperatorId)
	info.OperatorBonus = op and op.Bonus or {}
	CombatService.InitSessionInfo(info, profile)
	session.Players[player] = info
	local remote = Net.RE("RE_MatchState")
	if remote then
		remote:FireClient(player, snapshotFor(session, player))
	end
	if session.Phase == PHASES.Briefing or session.Phase == PHASES.Active then
		-- Late arrival (roster member who loaded slowly): deploy straight away.
		task.spawn(function()
			pcall(deploy, session, player)
			if session and session.Phase == PHASES.Active then
				unfreeze(player)
			end
			broadcastState()
		end)
	end
end

-- Current session (read-only use; exposed for diagnostics and tests).
function MatchServer.GetSession()
	return session
end

-- ---------------------------------------------------------------- start ----
function MatchServer.Start()
	PlayerData.RateLimiter = rateLimiter
	PlayerData.Start()
	pcall(function()
		matchesMap = MemoryStoreService:GetSortedMap(Config.Services.MatchesSortedMap)
	end)

	Players.PlayerAdded:Connect(function(player)
		task.spawn(MatchServer.OnArrive, player)
	end)
	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(MatchServer.OnArrive, player)
	end

	Players.PlayerRemoving:Connect(function(player)
		rateLimiter:Remove(player)
		if session and session.Players[player] then
			session.Players[player].Connected = false
			session.Players[player].Disconnected = true
			if session.Phase == PHASES.Active then
				session.Players[player].Dead = true
			end
			if session.Phase == PHASES.Waiting then
				session.Players[player] = nil
			end
			local anyLeft = false
			for other in pairs(session.Players) do
				if other.Parent then
					anyLeft = true
				end
			end
			if not anyLeft and session.Phase == PHASES.Waiting then
				cleanupSession()
			end
		end
	end)

	game:BindToClose(function()
		PlayerData.SaveAll()
		if session and session.Record and matchesMap then
			pcall(function()
				matchesMap:RemoveAsync("match:" .. session.Id)
			end)
		end
	end)

	local gameAction = Net.RE("RE_GameAction")
	if gameAction then
		gameAction.OnServerEvent:Connect(function(player, payload)
			if not Validation.IsTable(payload) or not Validation.IsString(payload.Action, 30) then
				return
			end
			local action = payload.Action
			local bucket = action == "Fire" and "fire" or action == "Interact" and "interact" or "default"
			if not rateLimiter:Check(player, bucket) then
				return
			end
			if not session or not session.Players[player] then
				return
			end
			if action == "Interact" then
				ObjectiveService.HandleInteract(session, player, payload)
			elseif action == "ReturnLobby" then
				if session.Phase == PHASES.Results or session.Phase == PHASES.Ending then
					if not returnToLobby(player) then
						notice(player, "INFO", "STUDIO", "Returning to the lobby is unavailable in Studio. Press Stop to end the test.")
					end
				end
			elseif action == "PlayAgain" then
				if session.Phase == PHASES.Results or session.Phase == PHASES.Ending then
					playAgain(player)
				end
			else
				CombatService.HandleAction(session, player, payload)
			end
		end)
	end

	-- Keep state flowing even during waiting/briefing/results.
	task.spawn(function()
		while true do
			task.wait(Config.Match.StateBroadcastSec)
			if session and session.Phase ~= PHASES.Active then
				broadcastState()
			end
		end
	end)
end

return MatchServer
