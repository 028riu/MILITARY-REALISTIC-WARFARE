--!nonstrict
-- ============================================================================
--  NET — typed access to the RemoteEvents / RemoteFunctions in
--  ReplicatedStorage.Remotes. The server creates any that are missing so the
--  project also works if the Remotes folder is copied by hand.
--
--  Naming:  RE_  RemoteEvent      RF_  RemoteFunction
--           C2S  client → server S2C  server → client
-- ============================================================================

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Net = {}

Net.Events = {
	-- server → client
	RE_Profile = "S2C", -- full profile snapshot for the owning player
	RE_Notice = "S2C", -- { Category, Title, Text }
	RE_PartyUpdate = "S2C", -- party / invite snapshot
	RE_MatchmakingState = "S2C", -- matchmaking state for one player
	RE_MatchState = "S2C", -- periodic match snapshot
	RE_MatchEvent = "S2C", -- discrete gameplay events (hit, damage, loot, objective...)
	RE_FireFX = "S2C", -- weapon fire visual/audio event
	RE_Results = "S2C", -- match results for one player
	RE_AutoAction = "S2C", -- e.g. { Action = "Requeue", Mode = "tdm" }
	RE_Boot = "S2C", -- { SkipIntroPref = bool } sent as soon as a profile loads
	-- client → server
	RE_ProfileAction = "C2S", -- loadout / operator / settings changes
	RE_PartyAction = "C2S", -- party requests
	RE_MatchmakingAction = "C2S", -- queue / cancel
	RE_GameAction = "C2S", -- in-match requests (interact, reload, fire, ...)
	RE_Settings = "C2S", -- settings save
}

Net.Functions = {
	RF_GetBootstrap = "C2S", -- returns { Services = {...}, ProfileLoaded = bool }
	RF_Ping = "C2S", -- latency measurement
}

local folder = ReplicatedStorage:WaitForChild("Remotes")

if RunService:IsServer() then
	local function ensure(className, name)
		local existing = folder:FindFirstChild(name)
		if existing and existing:IsA(className) then
			return existing
		end
		if existing then
			existing:Destroy()
		end
		local inst = Instance.new(className)
		inst.Name = name
		inst.Parent = folder
		return inst
	end
	for name in pairs(Net.Events) do
		ensure("RemoteEvent", name)
	end
	for name in pairs(Net.Functions) do
		ensure("RemoteFunction", name)
	end
end

function Net.RE(name)
	local inst = folder:WaitForChild(name, 30)
	return inst :: RemoteEvent?
end

function Net.RF(name)
	local inst = folder:WaitForChild(name, 30)
	return inst :: RemoteFunction?
end

return Net
