--!nonstrict
-- ============================================================================
--  MATCH TRANSPORT — TeleportService integration.
--
--  Flow:  Lobby server reserves a private server (access code) → writes the
--  match record to MemoryStore → teleports its local players with
--  TeleportAsync + TeleportOptions.ReservedServerAccessCode → players on
--  OTHER lobby servers with the same assignment do the same → they all
--  arrive on the SAME reserved match server.
--
--  Teleports never work inside Studio. Every function reports failure
--  instead of pretending success.
-- ============================================================================

local TeleportService = game:GetService("TeleportService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Signal = require(Shared:WaitForChild("Signal"))

local MatchTransport = {}

MatchTransport.InitFailed = Signal.new() -- (player, result, errorMessage)
MatchTransport.IsStudio = RunService:IsStudio()

TeleportService.TeleportInitFailed:Connect(function(player, result, errorMessage)
	MatchTransport.InitFailed:Fire(player, result, errorMessage)
end)

function MatchTransport.CheckConfigured(): (boolean, string?)
	if MatchTransport.IsStudio then
		return false, "Teleports are not available in Roblox Studio. Publish both places to test."
	end
	local places = Config.Places
	if places.LobbyPlaceId <= 0 then
		return false, "Lobby PlaceId is not configured (Config.Places.LobbyPlaceId)."
	end
	if places.MatchPlaceId <= 0 then
		return false, "Match PlaceId is not configured (Config.Places.MatchPlaceId)."
	end
	return true
end

-- Reserves a private server on `placeId`. Returns accessCode or nil + error.
function MatchTransport.ReserveServer(placeId: number): (string?, string?)
	local ok, result = pcall(function()
		return TeleportService:ReserveServer(placeId)
	end)
	if ok and type(result) == "string" then
		return result, nil
	end
	return nil, tostring(result)
end

-- Sends `players` (all on this server) to a reserved server.
function MatchTransport.TeleportToReserved(placeId: number, players: { Player }, accessCode: string, teleportData: { [string]: any }): (boolean, string?)
	if #players == 0 then
		return false, "No players to teleport"
	end
	local options = TeleportOptions.new()
	options.ReservedServerAccessCode = accessCode
	options:SetTeleportData(teleportData)
	local ok, err = pcall(function()
		TeleportService:TeleportAsync(placeId, players, options)
	end)
	if ok then
		return true
	end
	-- Fallback to the legacy API, which is still supported.
	local legacyOk, legacyErr = pcall(function()
		TeleportService:TeleportToPrivateServer(placeId, accessCode, players, nil, teleportData)
	end)
	if legacyOk then
		return true
	end
	return false, tostring(err) .. " / " .. tostring(legacyErr)
end

-- Sends players back to the lobby place (public server).
function MatchTransport.TeleportToLobby(players: { Player }, teleportData: { [string]: any }?): (boolean, string?)
	local configured, reason = MatchTransport.CheckConfigured()
	if not configured then
		return false, reason
	end
	if #players == 0 then
		return false, "No players to teleport"
	end
	local options = TeleportOptions.new()
	if teleportData then
		options:SetTeleportData(teleportData)
	end
	local ok, err = pcall(function()
		TeleportService:TeleportAsync(Config.Places.LobbyPlaceId, players, options)
	end)
	if ok then
		return true
	end
	return false, tostring(err)
end

-- Best-effort place instance info for a user (used for diagnostics only).
function MatchTransport.GetPlaceInstanceInfo(userId: number): (any, string?)
	local ok, result = pcall(function()
		return TeleportService:GetPlayerPlaceInstanceAsync(userId)
	end)
	if ok then
		return result, nil
	end
	return nil, tostring(result)
end

return MatchTransport
