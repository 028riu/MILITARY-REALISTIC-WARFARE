--!nonstrict
-- ============================================================================
--  CLIENT STATE — single source of truth on the client. Remote payloads are
--  stored here and announced through signals; UI modules never talk to the
--  server directly for state.
-- ============================================================================

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Signal = require(Shared:WaitForChild("Signal"))
local Net = require(Shared:WaitForChild("Net"))

local ClientState = {}

ClientState.Role = Config.PlaceRole
ClientState.Profile = nil
ClientState.Boot = nil
ClientState.Party = { Party = nil, Invites = {} }
ClientState.Matchmaking = { State = "idle" }
ClientState.Match = nil
ClientState.Results = nil
ClientState.LoadWarnings = {}
ClientState.Services = nil
ClientState.Ammo = nil

ClientState.ProfileChanged = Signal.new()
ClientState.BootChanged = Signal.new()
ClientState.PartyChanged = Signal.new()
ClientState.MatchmakingChanged = Signal.new()
ClientState.MatchChanged = Signal.new()
ClientState.MatchEvent = Signal.new()
ClientState.FireFX = Signal.new()
ClientState.ResultsChanged = Signal.new()
ClientState.AutoAction = Signal.new()
ClientState.Notice = Signal.new()

local bound = false

function ClientState.Bind()
	if bound then
		return
	end
	bound = true

	local profile = Net.RE("RE_Profile")
	if profile then
		profile.OnClientEvent:Connect(function(payload)
			ClientState.Profile = payload
			ClientState.ProfileChanged:Fire(payload)
		end)
	end
	local boot = Net.RE("RE_Boot")
	if boot then
		boot.OnClientEvent:Connect(function(payload)
			ClientState.Boot = payload
			ClientState.BootChanged:Fire(payload)
		end)
	end
	local party = Net.RE("RE_PartyUpdate")
	if party then
		party.OnClientEvent:Connect(function(payload)
			ClientState.Party = payload
			ClientState.PartyChanged:Fire(payload)
		end)
	end
	local mm = Net.RE("RE_MatchmakingState")
	if mm then
		mm.OnClientEvent:Connect(function(payload)
			ClientState.Matchmaking = payload
			ClientState.MatchmakingChanged:Fire(payload)
		end)
	end
	local state = Net.RE("RE_MatchState")
	if state then
		state.OnClientEvent:Connect(function(payload)
			ClientState.Match = payload
			ClientState.MatchChanged:Fire(payload)
			if payload and payload.Phase == "results" then
				ClientState.Matchmaking.State = "MATCH_COMPLETE"
			elseif payload and payload.Phase == "active" then
				ClientState.Matchmaking.State = "IN_MATCH"
			elseif payload and (payload.Phase == "waiting" or payload.Phase == "briefing") then
				ClientState.Matchmaking.State = "LOADING_MATCH"
			end
			if payload then
				ClientState.MatchmakingChanged:Fire(ClientState.Matchmaking)
			end
		end)
	end
	local evt = Net.RE("RE_MatchEvent")
	if evt then
		evt.OnClientEvent:Connect(function(payload)
			if payload and payload.Type == "Ammo" then
				ClientState.Ammo = payload
			end
			ClientState.MatchEvent:Fire(payload)
		end)
	end
	local fx = Net.RE("RE_FireFX")
	if fx then
		fx.OnClientEvent:Connect(function(payload)
			ClientState.FireFX:Fire(payload)
		end)
	end
	local results = Net.RE("RE_Results")
	if results then
		results.OnClientEvent:Connect(function(payload)
			ClientState.Results = payload
			ClientState.ResultsChanged:Fire(payload)
		end)
	end
	local auto = Net.RE("RE_AutoAction")
	if auto then
		auto.OnClientEvent:Connect(function(payload)
			ClientState.AutoAction:Fire(payload)
		end)
	end
	local notice = Net.RE("RE_Notice")
	if notice then
		notice.OnClientEvent:Connect(function(payload)
			ClientState.Notice:Fire(payload)
		end)
	end

	-- Ask the server to resend the profile in case it loaded before binding.
	task.delay(0.5, function()
		local action = Net.RE("RE_ProfileAction")
		if action then
			action:FireServer({ Action = "Sync" })
		end
	end)
end

-- Real connection information for the "connection status" display.
function ClientState.GetPing(): number
	local player = game:GetService("Players").LocalPlayer
	return player:GetNetworkPing() * 1000
end

return ClientState
