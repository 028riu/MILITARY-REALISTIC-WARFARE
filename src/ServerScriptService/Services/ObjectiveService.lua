local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local ObjectiveService = {}
local RoundService

local function getZone()
    local zone = workspace:FindFirstChild(Config.Objective.PartName, true)
    if zone and zone:IsA("BasePart") then return zone end
    return nil
end

local function getCapturingTeam(zone)
    local counts = { Alpha = 0, Bravo = 0 }
    for _, player in ipairs(Players:GetPlayers()) do
        local character = player.Character
        local root = character and character:FindFirstChild("HumanoidRootPart")
        local humanoid = character and character:FindFirstChildOfClass("Humanoid")
        if root and humanoid and humanoid.Health > 0 then
            local delta = root.Position - zone.Position
            if Vector3.new(delta.X, 0, delta.Z).Magnitude <= Config.Objective.Radius then
                if player.Team and counts[player.Team.Name] ~= nil then
                    counts[player.Team.Name] += 1
                end
            end
        end
    end
    if counts.Alpha > counts.Bravo then return "Alpha" end
    if counts.Bravo > counts.Alpha then return "Bravo" end
    return nil -- contested or empty: no points.
end

function ObjectiveService.Init(roundService)
    RoundService = roundService
    task.spawn(function()
        while true do
            task.wait(Config.Round.ObjectiveTickSeconds)
            local state = RoundService.GetState()
            local zone = getZone()
            if state == "InProgress" and zone then
                local teamName = getCapturingTeam(zone)
                if teamName then
                    RoundService.AddScore(teamName, Config.Round.ObjectivePointsPerTick)
                end
            end
        end
    end)
end

return ObjectiveService
