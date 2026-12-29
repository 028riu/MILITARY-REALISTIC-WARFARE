local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local RoundService = {}
local state = "Waiting"
local timeLeft = 0
local scores = { Alpha = 0, Bravo = 0 }
local stateEvent

local function publish()
    if stateEvent then
        stateEvent:FireAllClients({
            State = state,
            TimeLeft = timeLeft,
            AlphaScore = scores.Alpha,
            BravoScore = scores.Bravo,
            ScoreLimit = Config.Round.ScoreLimit,
        })
    end
end

function RoundService.AddScore(teamName, amount)
    if scores[teamName] == nil then return end
    scores[teamName] += amount
    publish()
end

function RoundService.GetState()
    return state, scores
end

function RoundService.Init(remotes)
    stateEvent = remotes:WaitForChild("RoundState")
    task.spawn(function()
        while true do
            while #Players:GetPlayers() < Config.Round.MinimumPlayers do
                state = "Waiting"
                timeLeft = 0
                publish()
                task.wait(2)
            end

            state = "Intermission"
            timeLeft = Config.Round.IntermissionSeconds
            while timeLeft > 0 and #Players:GetPlayers() >= Config.Round.MinimumPlayers do
                publish()
                task.wait(1)
                timeLeft -= 1
            end

            if #Players:GetPlayers() >= Config.Round.MinimumPlayers then
                scores = { Alpha = 0, Bravo = 0 }
                state = "InProgress"
                timeLeft = Config.Round.DurationSeconds
                while timeLeft > 0 do
                    publish()
                    if scores.Alpha >= Config.Round.ScoreLimit or scores.Bravo >= Config.Round.ScoreLimit then
                        break
                    end
                    task.wait(1)
                    timeLeft -= 1
                end
                state = "Ended"
                publish()
                task.wait(8)
            end
        end
    end)
end

return RoundService
