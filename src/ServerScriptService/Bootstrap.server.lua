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

-- Create a visible objective marker on a fresh Baseplate so the first test can run.
if not workspace:FindFirstChild("CaptureZone", true) then
    local zone = Instance.new("Part")
    zone.Name = "CaptureZone"
    zone.Shape = Enum.PartType.Cylinder
    zone.Size = Vector3.new(1, 56, 56)
    zone.CFrame = CFrame.new(0, 1, 0) * CFrame.Angles(0, 0, math.rad(90))
    zone.Anchored = true
    zone.CanCollide = false
    zone.CanTouch = false
    zone.Material = Enum.Material.Neon
    zone.Color = Color3.fromRGB(65, 160, 230)
    zone.Transparency = 0.65
    zone.Parent = workspace
end

local TeamService = require(script.Parent.Services.TeamService)
local RoundService = require(script.Parent.Services.RoundService)
local ObjectiveService = require(script.Parent.Services.ObjectiveService)

TeamService.Init()
RoundService.Init(remotes)
ObjectiveService.Init(RoundService)

print("[MRW] Server systems initialized.")
