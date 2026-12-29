local Players = game:GetService("Players")
local Teams = game:GetService("Teams")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local TeamService = {}

local function getOrCreateTeam(key, data)
    local team = Teams:FindFirstChild(key)
    if not team then
        team = Instance.new("Team")
        team.Name = key
        team.Parent = Teams
    end
    team.TeamColor = data.BrickColor
    team.AutoAssignable = false
    return team
end

function TeamService.Init()
    local alpha = getOrCreateTeam("Alpha", Config.Teams.Alpha)
    local bravo = getOrCreateTeam("Bravo", Config.Teams.Bravo)

    for _, player in ipairs(Players:GetPlayers()) do
        TeamService.Assign(player, alpha, bravo)
    end
    Players.PlayerAdded:Connect(function(player)
        TeamService.Assign(player, alpha, bravo)
    end)
end

function TeamService.Assign(player, alpha, bravo)
    local aCount, bCount = #alpha:GetPlayers(), #bravo:GetPlayers()
    player.Team = (aCount <= bCount) and alpha or bravo
    player.Neutral = false
end

return TeamService
