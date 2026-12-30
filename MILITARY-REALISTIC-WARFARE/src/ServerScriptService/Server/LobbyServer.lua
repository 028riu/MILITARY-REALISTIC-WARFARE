--!nonstrict
-- ============================================================================
--  LOBBY SERVER — orchestrates the Main Lobby place.
--    * persistent profiles, parties, matchmaking
--    * validated remote handlers (never trusts the client)
--    * menu scene animation
--    * handles players returning from a match (PLAY AGAIN requeue etc.)
-- ============================================================================

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local DataStoreService = game:GetService("DataStoreService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Items = require(Shared:WaitForChild("Items"))
local Operators = require(Shared:WaitForChild("Operators"))
local Progression = require(Shared:WaitForChild("Progression"))
local Net = require(Shared:WaitForChild("Net"))

local Server = script.Parent
local PlayerData = require(Server:WaitForChild("PlayerData"))
local PartyService = require(Server:WaitForChild("PartyService"))
local MatchmakingService = require(Server:WaitForChild("MatchmakingService"))
local MatchTransport = require(Server:WaitForChild("MatchTransport"))
local RateLimiter = require(Server:WaitForChild("RateLimiter"))
local Validation = require(Server:WaitForChild("Validation"))
local SceneAnimator = require(Server:WaitForChild("SceneAnimator"))

local LobbyServer = {}

local rateLimiter = RateLimiter.new()

local function notice(player, category, title, text)
	local remote = Net.RE("RE_Notice")
	if remote then
		remote:FireClient(player, { Category = category, Title = title, Text = text })
	end
end

local function playerLevel(profile)
	local level = Progression.LevelFromXp(profile.xp)
	return level
end

-- --------------------------------------------------------------- profile ---
local function handleProfileAction(player, payload)
	if not Validation.IsTable(payload) or not Validation.IsString(payload.Action, 30) then
		return
	end
	local profile = PlayerData.Get(player)
	if not profile then
		return
	end
	local action = payload.Action
	if action == "Sync" then
		return -- handled by PlayerData
	elseif action == "Loadout" then
		local slot = payload.Slot
		local itemId = payload.ItemId
		if not Validation.IsString(itemId, 60) then
			return
		end
		if slot == "Equipment" then
			if not Progression.Owns(profile, itemId) or not Items.Get(itemId) or Items.Get(itemId).Category ~= "equipment" then
				notice(player, "ERROR", "LOADOUT", "You do not own that equipment")
				return
			end
			local equipment = profile.loadout.Equipment
			local index = table.find(equipment, itemId)
			if index then
				table.remove(equipment, index)
			else
				if #equipment >= 2 then
					table.remove(equipment, 1)
				end
				table.insert(equipment, itemId)
			end
			PlayerData.Commit(player, function() end)
			return
		end
		if not Progression.ItemFitsSlot(itemId, slot) or not Progression.Owns(profile, itemId) then
			notice(player, "ERROR", "LOADOUT", "That item cannot go in this slot")
			return
		end
		PlayerData.Commit(player, function(p)
			p.loadout[slot] = itemId
		end)
		notice(player, "SUCCESS", "LOADOUT UPDATED", Items.Get(itemId).Name .. " equipped")
	elseif action == "Operator" then
		local op = Operators.Get(payload.OperatorId)
		if not op then
			return
		end
		if playerLevel(profile) < op.UnlockLevel then
			notice(player, "ERROR", "OPERATOR LOCKED", op.Name .. " unlocks at level " .. op.UnlockLevel)
			return
		end
		PlayerData.Commit(player, function(p)
			p.operator = op.Id
		end)
		notice(player, "SUCCESS", "OPERATOR SELECTED", op.Name .. " — " .. op.Role)
	end
end

local function handleSettings(player, payload)
	local settings = Validation.SanitizeSettings(payload)
	if not settings then
		return
	end
	PlayerData.Commit(player, function(p)
		p.settings = settings
	end)
end

-- ----------------------------------------------------------------- party ---
local function handlePartyAction(player, payload)
	if not Validation.IsTable(payload) or not Validation.IsString(payload.Action, 30) then
		return
	end
	local action = payload.Action
	local ok, err
	if action == "Create" then
		ok, err = PartyService.Create(player)
	elseif action == "Invite" then
		local target = Validation.IsUserId(payload.TargetUserId) and Players:GetPlayerByUserId(payload.TargetUserId) or nil
		if not target then
			return
		end
		ok, err = PartyService.Invite(player, target)
	elseif action == "Accept" then
		if Validation.IsString(payload.PartyId, 40) then
			ok, err = PartyService.Accept(player, payload.PartyId)
		end
	elseif action == "Decline" then
		if Validation.IsString(payload.PartyId, 40) then
			ok, err = PartyService.Decline(player, payload.PartyId)
		end
	elseif action == "Leave" then
		ok, err = PartyService.Leave(player)
	elseif action == "Kick" then
		if Validation.IsUserId(payload.TargetUserId) then
			ok, err = PartyService.Kick(player, payload.TargetUserId)
		end
	elseif action == "Ready" then
		ok, err = PartyService.SetReady(player, payload.Ready == true)
	end
	if ok == false and err then
		notice(player, "PARTY", "PARTY", err)
	end
end

-- ----------------------------------------------------------- matchmaking ---
local function handleMatchmakingAction(player, payload)
	if not Validation.IsTable(payload) or not Validation.IsString(payload.Action, 30) then
		return
	end
	if payload.Action == "Queue" then
		local ok, err = MatchmakingService.Queue(player, payload.ModeId, payload.Options)
		if not ok then
			notice(player, "MATCHMAKING", "MATCHMAKING", tostring(err))
		end
	elseif payload.Action == "Cancel" then
		MatchmakingService.Cancel(player)
	end
end

-- ------------------------------------------------------------- services ----
local function probeServices()
	local status = {
		DataStore = false,
		MemoryStore = false,
		Teleport = false,
		Studio = RunService:IsStudio(),
	}
	pcall(function()
		DataStoreService:GetDataStore(Config.Services.ProfileDataStore)
		status.DataStore = true
	end)
	pcall(function()
		local map = MemoryStoreService:GetSortedMap(Config.Services.MatchmakingSortedMap)
		local key = "probe:" .. tostring(os.clock())
		map:SetAsync(key, 1, 5)
		map:RemoveAsync(key)
		status.MemoryStore = true
	end)
	local configured = MatchTransport.CheckConfigured()
	status.Teleport = configured
	return status
end

-- ------------------------------------------------------------- lifecycle ---
local function onPlayerAdded(player)
	-- Players arriving from a match (PLAY AGAIN) carry an action.
	local joinData = player:GetJoinData()
	local data = joinData and joinData.TeleportData
	if type(data) == "table" and data.MRW == true and type(data.Action) == "string" then
		local action = data.Action
		local mode = data.Mode
		task.spawn(function()
			PlayerData.Wait(player, 15)
			task.wait(1.5) -- let the menu settle before auto-acting
			local remote = Net.RE("RE_AutoAction")
			if remote and player.Parent then
				remote:FireClient(player, { Action = action, Mode = mode })
			end
		end)
	end
end

function LobbyServer.Start()
	PlayerData.RateLimiter = rateLimiter
	PlayerData.Start()
	PlayerData.ServicesStatus = probeServices()
	PartyService.Start()
	MatchmakingService.Start()

	local scene = workspace:FindFirstChild("Scene")
	if scene then
		task.defer(SceneAnimator.Start, scene)
	end

	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in ipairs(Players:GetPlayers()) do
		onPlayerAdded(player)
	end

	local profileAction = Net.RE("RE_ProfileAction")
	if profileAction then
		profileAction.OnServerEvent:Connect(function(player, payload)
			if not rateLimiter:Check(player, "profile") then
				return
			end
			handleProfileAction(player, payload)
		end)
	end
	local settings = Net.RE("RE_Settings")
	if settings then
		settings.OnServerEvent:Connect(function(player, payload)
			if not rateLimiter:Check(player, "profile") then
				return
			end
			handleSettings(player, payload)
		end)
	end
	local party = Net.RE("RE_PartyAction")
	if party then
		party.OnServerEvent:Connect(function(player, payload)
			if not rateLimiter:Check(player, "party") then
				return
			end
			handlePartyAction(player, payload)
		end)
	end
	local matchmaking = Net.RE("RE_MatchmakingAction")
	if matchmaking then
		matchmaking.OnServerEvent:Connect(function(player, payload)
			if not rateLimiter:Check(player, "matchmaking") then
				return
			end
			handleMatchmakingAction(player, payload)
		end)
	end

	-- Keep the lobby a menu-only space: no characters are spawned here.
	Players.CharacterAutoLoads = false

	-- Push fresh party snapshots periodically (cheap) so late joiners sync.
	task.spawn(function()
		while true do
			task.wait(3)
			for _, player in ipairs(Players:GetPlayers()) do
				local remote = Net.RE("RE_PartyUpdate")
				if remote and PartyService.GetPartyOf(player) then
					remote:FireClient(player, PartyService.Snapshot(player))
				end
			end
		end
	end)
end

return LobbyServer
