--!nonstrict
-- ============================================================================
--  PLAYER DATA — persistent account progression (DataStoreService).
--
--  Security model
--    * The server is the only reader/writer of profile data.
--    * Clients receive a read-only snapshot of their OWN profile and request
--      changes through validated remote calls. They never send a profile.
--    * A profile whose load FAILED is never saved (prevents overwriting real
--      data with defaults after a transient DataStore error).
--    * Autosave, save-on-leave and BindToClose protect progress.
--
--  DataStores are used ONLY for this persistent data. Matchmaking uses
--  MemoryStoreService (see MatchmakingService).
-- ============================================================================

local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Progression = require(Shared:WaitForChild("Progression"))
local Signal = require(Shared:WaitForChild("Signal"))
local Net = require(Shared:WaitForChild("Net"))

local PlayerData = {}
PlayerData.RateLimiter = nil :: any -- set by ServerMain (RateLimiter instance)
PlayerData.ServicesStatus = {} :: { [string]: boolean } -- set by ServerMain after probing services

PlayerData.Loaded = Signal.new() -- (player, profile)
PlayerData.Changed = Signal.new() -- (player, profile)
PlayerData.Notified = Signal.new() -- (player, notice)

local profiles: { [Player]: any } = {}
local loadState: { [Player]: string } = {} -- "loading" | "ready" | "failed"
local saveAllowed: { [Player]: boolean } = {}
local lastSend: { [Player]: number } = {}
local pendingSend: { [Player]: boolean } = {}

local store: DataStore? = nil

local function getStore(): DataStore?
	if store then
		return store
	end
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(Config.Services.ProfileDataStore)
	end)
	if ok then
		store = result
	end
	return store
end

local function keyFor(player: Player): string
	return "u_" .. player.UserId
end

local function sendProfile(player: Player)
	local remote = Net.RE("RE_Profile")
	if remote then
		remote:FireClient(player, profiles[player])
	end
end

local function sendNotice(player: Player, notice)
	local remote = Net.RE("RE_Notice")
	if remote then
		remote:FireClient(player, notice)
	end
	PlayerData.Notified:Fire(player, notice)
end

-- Loads the profile for a player. Returns true when the load succeeded
-- (including "no data yet"), false when the DataStore could not be read.
local function loadFor(player: Player): boolean
	loadState[player] = "loading"
	local profile: any = nil
	local loadedOk = false
	local dataStore = getStore()
	if dataStore then
		for attempt = 1, Config.Profile.SaveRetries do
			local ok, result = pcall(function()
				return dataStore:GetAsync(keyFor(player))
			end)
			if ok then
				profile = Progression.SanitizeProfile(result)
				loadedOk = true
				break
			end
			warn(string.format("[MRW] Profile load failed for %s (attempt %d)", tostring(player.Name), attempt))
			task.wait(attempt * 1.5)
		end
	else
		warn("[MRW] DataStore unavailable; running with in-memory profile for " .. player.Name)
	end
	if not loadedOk then
		profile = Progression.DefaultProfile()
	end
	saveAllowed[player] = loadedOk
	profile.lastLogin = os.time()
	profiles[player] = profile
	loadState[player] = if loadedOk then "ready" else "failed"

	-- Intro preference is exposed early so the ReplicatedFirst loader can
	-- decide whether to play the cinematic intro.
	player:SetAttribute("MRW_SkipIntroPref", profile.settings.SkipIntro == true)
	player:SetAttribute("MRW_ProfileReady", true)
	local boot = Net.RE("RE_Boot")
	if boot then
		boot:FireClient(player, { SkipIntroPref = profile.settings.SkipIntro == true, Persistent = loadedOk })
	end
	if not loadedOk then
		sendNotice(player, {
			Category = "WARNING",
			Title = "PROGRESS NOT LOADED",
			Text = "Your saved progress could not be read. Nothing will be saved this session.",
		})
	end
	sendProfile(player)
	PlayerData.Loaded:Fire(player, profile)
	return loadedOk
end

local function saveNow(player: Player): boolean
	local profile = profiles[player]
	if not profile or not saveAllowed[player] then
		return false
	end
	local dataStore = getStore()
	if not dataStore then
		return false
	end
	for attempt = 1, Config.Profile.SaveRetries do
		local ok = pcall(function()
			dataStore:SetAsync(keyFor(player), profile)
		end)
		if ok then
			return true
		end
		task.wait(attempt * 1.5)
	end
	warn("[MRW] Profile save failed for " .. player.Name)
	return false
end

function PlayerData.Start()
	local rateLimiter = PlayerData.RateLimiter
	local bootstrap = Net.RF("RF_GetBootstrap")
	if bootstrap then
		bootstrap.OnServerInvoke = function(player)
			local services = PlayerData.ServicesStatus or {}
			local loaded = loadState[player] == "ready" or loadState[player] == "failed"
			if not loaded then
				-- Bounded wait: the loading screen uses this to reflect the real
				-- state of "Loading player configuration".
				local deadline = os.clock() + Config.Profile.LoadTimeoutSec
				while loadState[player] == "loading" and os.clock() < deadline do
					task.wait(0.1)
				end
				loaded = true
			end
			return {
				Services = services,
				ProfileLoaded = loadState[player] == "ready",
				ProfileFailed = loadState[player] == "failed",
				Persistent = saveAllowed[player] == true,
			}
		end
	end
	local ping = Net.RF("RF_Ping")
	if ping then
		ping.OnServerInvoke = function(player)
			return os.clock(), player:GetNetworkPing()
		end
	end
	-- Clients ask for a resend when they bind after the profile loaded.
	local profileAction = Net.RE("RE_ProfileAction")
	if profileAction then
		profileAction.OnServerEvent:Connect(function(player, payload)
			if type(payload) == "table" and payload.Action == "Sync" and profiles[player] then
				sendProfile(player)
			end
		end)
	end

	Players.PlayerAdded:Connect(function(player)
		task.spawn(loadFor, player)
	end)
	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(loadFor, player)
	end

	Players.PlayerRemoving:Connect(function(player)
		PlayerData.Release(player)
		if rateLimiter then
			rateLimiter:Remove(player)
		end
	end)

	game:BindToClose(function()
		local deadline = os.clock() + 25
		for player in pairs(profiles) do
			if os.clock() > deadline then
				break
			end
			saveNow(player)
		end
	end)

	task.spawn(function()
		while true do
			task.wait(Config.Profile.AutosaveSec)
			for player in pairs(profiles) do
				task.spawn(saveNow, player)
			end
		end
	end)

	-- Throttled snapshot delivery (at most ~4 snapshots/second per player).
	task.spawn(function()
		while true do
			task.wait(0.25)
			local now = os.clock()
			for player in pairs(pendingSend) do
				if pendingSend[player] and now - (lastSend[player] or 0) >= 0.25 then
					pendingSend[player] = false
					lastSend[player] = now
					if player.Parent then
						sendProfile(player)
					end
				end
			end
		end
	end)
end

function PlayerData.IsReady(player: Player): boolean
	return loadState[player] == "ready"
end

function PlayerData.IsFailed(player: Player): boolean
	return loadState[player] == "failed"
end

function PlayerData.Get(player: Player)
	return profiles[player]
end

-- Yields until the profile is loaded or `timeout` elapses. Returns the
-- profile (which may be an in-memory fallback) or nil.
function PlayerData.Wait(player: Player, timeout: number?)
	local deadline = os.clock() + (timeout or Config.Profile.LoadTimeoutSec)
	while loadState[player] == "loading" and os.clock() < deadline do
		task.wait(0.1)
	end
	return profiles[player]
end

-- Applies `mutate(profile)` to the player's profile, then notifies listeners
-- and (eventually) the client. Returns the profile or nil when unavailable.
function PlayerData.Commit(player: Player, mutate: (profile: any) -> ()): any
	local profile = profiles[player]
	if not profile then
		return nil
	end
	local ok, err = pcall(mutate, profile)
	if not ok then
		warn("[MRW] Commit failed for " .. player.Name .. ": " .. tostring(err))
	end
	PlayerData.Changed:Fire(player, profile)
	pendingSend[player] = true
	return profile
end

-- Applies progression notifications produced by Progression.ApplyStat etc.
function PlayerData.PushNotices(player: Player, notices: { any })
	for _, notice in ipairs(notices) do
		sendNotice(player, notice)
	end
	if #notices > 0 then
		pendingSend[player] = true
	end
end

function PlayerData.Save(player: Player): boolean
	return saveNow(player)
end

-- Saves and unloads the profile (used before teleporting a player out and
-- when the player leaves), so the destination server loads fresh data.
function PlayerData.Release(player: Player)
	if profiles[player] then
		saveNow(player)
	end
	profiles[player] = nil
	loadState[player] = nil
	saveAllowed[player] = nil
	pendingSend[player] = nil
	lastSend[player] = nil
end

-- Unloads and reloads the profile (used after a failed teleport, where the
-- profile was saved and released right before the teleport attempt).
function PlayerData.Reload(player: Player)
	PlayerData.Release(player)
	return loadFor(player)
end

function PlayerData.SaveAll()
	for player in pairs(profiles) do
		saveNow(player)
	end
end

return PlayerData
