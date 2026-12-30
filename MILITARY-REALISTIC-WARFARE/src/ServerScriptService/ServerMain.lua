--!nonstrict
-- ============================================================================
--  SERVER MAIN — bootstrap for both places.
--  The role (Lobby / Match) comes from Shared.Config, which reads the
--  PlaceSettings module written by the build script for each place.
-- ============================================================================

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Server = script:WaitForChild("Server")

-- Characters are only spawned when gameplay needs them.
Players.CharacterAutoLoads = false

if Config.IsLobby then
	require(Server:WaitForChild("LobbyServer")).Start()
else
	require(Server:WaitForChild("MatchServer")).Start()
end
