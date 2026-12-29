local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local event = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RoundState")

local gui = Instance.new("ScreenGui")
gui.Name = "MRW_HUD"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")

local panel = Instance.new("Frame")
panel.Name = "StatusPanel"
panel.AnchorPoint = Vector2.new(0.5, 0)
panel.Position = UDim2.fromScale(0.5, 0.025)
panel.Size = UDim2.fromOffset(360, 76)
panel.BackgroundColor3 = Color3.fromRGB(18, 23, 30)
panel.BackgroundTransparency = 0.12
panel.BorderSizePixel = 0
panel.Parent = gui

local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 8)
corner.Parent = panel

local label = Instance.new("TextLabel")
label.BackgroundTransparency = 1
label.Size = UDim2.new(1, -20, 1, -12)
label.Position = UDim2.fromOffset(10, 6)
label.Font = Enum.Font.GothamBold
label.TextColor3 = Color3.fromRGB(235, 240, 245)
label.TextScaled = true
label.TextWrapped = true
label.Text = "MRW | Connecting..."
label.Parent = panel

event.OnClientEvent:Connect(function(data)
    local minutes = math.floor((data.TimeLeft or 0) / 60)
    local seconds = (data.TimeLeft or 0) % 60
    label.Text = string.format(
        "%s  |  %02d:%02d\nALPHA %d  —  BRAVO %d",
        tostring(data.State),
        minutes,
        seconds,
        data.AlphaScore or 0,
        data.BravoScore or 0
    )
end)
