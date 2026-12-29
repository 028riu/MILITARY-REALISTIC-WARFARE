local ReplicatedStorage = game:GetService("ReplicatedStorage")

local shared = ReplicatedStorage:WaitForChild("Shared")
local remotes = ReplicatedStorage:FindFirstChild("Remotes")
if not remotes then
    remotes = Instance.new("Folder")
    remotes.Name = "Remotes"
    remotes.Parent = ReplicatedStorage
end

local roundState = remotes:FindFirstChild("RoundState")
if not roundState then
    roundState = Instance.new("RemoteEvent")
    roundState.Name = "RoundState"
    roundState.Parent = remotes
end

local TeamService = require(script.Parent.Services.TeamService)
local RoundService = require(script.Parent.Services.RoundService)
local ObjectiveService = require(script.Parent.Services.ObjectiveService)

TeamService.Init()
RoundService.Init(remotes)
ObjectiveService.Init(RoundService)

print("[MRW] Server systems initialized.")
