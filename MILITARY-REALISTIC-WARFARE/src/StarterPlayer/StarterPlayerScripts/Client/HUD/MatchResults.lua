--!nonstrict
-- ============================================================================
--  MATCH RESULTS — post-match experience: outcome, mission result,
--  extraction status, player statistics, team results, rewards and the
--  leaderboard. RETURN TO LOBBY and PLAY AGAIN are real server actions.
-- ============================================================================

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Util = require(Shared:WaitForChild("Util"))
local Net = require(Shared:WaitForChild("Net"))
local Theme = require(script.Parent.Parent:WaitForChild("Theme"))
local Widgets = require(script.Parent.Parent:WaitForChild("Widgets"))
local UIAnimator = require(script.Parent.Parent:WaitForChild("UIAnimator"))
local ClientState = require(script.Parent.Parent:WaitForChild("ClientState"))
local MatchmakingUI = require(script.Parent.Parent.Menu:WaitForChild("MatchmakingUI"))
local SoundManager = require(script.Parent.Parent:WaitForChild("SoundManager"))

local MatchResults = {}

local gui, overlay, detailsPanel, detailsVisible = nil, nil, nil, false

local function send(payload)
	local remote = Net.RE("RE_GameAction")
	if remote then
		remote:FireServer(payload)
	end
end

local OUTCOME_COLORS = {
	VICTORY = "Success",
	EXTRACTED = "Extraction",
	["MISSION ACCOMPLISHED"] = "Success",
	DRAW = "Warning",
	DEFEAT = "Danger",
	["MISSION FAILED"] = "Danger",
	["EXTRACTION FAILED"] = "Danger",
}

local function statCell(parent, label, value, order)
	local cell = Widgets.Frame(parent, { BackgroundColor3 = Theme.Colors.PanelLight, BackgroundTransparency = 0.1, Size = UDim2.new(0, 150, 0, 64), Stroke = true, StrokeColor = Theme.Colors.Border, LayoutOrder = order })
	Widgets.Padding(cell, 10, 8, 10, 6)
	Widgets.Label(cell, { Text = label, Font = Theme.Fonts.Tech, TextSize = Theme.Text.Xs, TextColor3 = Theme.Colors.TextDim, Size = UDim2.new(1, 0, 0, 12) })
	Widgets.Label(cell, { Text = tostring(value), Font = Theme.Fonts.Mono, TextSize = Theme.Text.Xl, TextColor3 = Theme.Colors.Text, Size = UDim2.new(1, 0, 0, 30), Position = UDim2.fromOffset(0, 18) })
end

local function build(result)
	local player = Players.LocalPlayer
	gui = Instance.new("ScreenGui")
	gui.Name = "MRW_Results"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 40
	gui.Parent = player:WaitForChild("PlayerGui")
	overlay = Widgets.Frame(gui, { BackgroundColor3 = Color3.fromRGB(8, 9, 11), Size = UDim2.fromScale(1, 1), BackgroundTransparency = 0.08 })

	local headline = result.PersonalOutcome or result.Outcome
	local colorKey = OUTCOME_COLORS[headline] or "Info"
	local outcomeColor = Theme.Colors[colorKey] or Theme.Colors.Text

	-- Header
	Widgets.Label(overlay, { Text = headline, Font = Theme.Fonts.Title, TextSize = 64, TextColor3 = outcomeColor, Size = UDim2.new(1, 0, 0, 70), Position = UDim2.new(0, 0, 0.1, 0), TextXAlignment = Enum.TextXAlignment.Center })
	Widgets.Label(overlay, { Text = result.OutcomeDetail or "", Font = Theme.Fonts.Body, TextSize = Theme.Text.Lg, TextColor3 = Theme.Colors.TextDim, Size = UDim2.new(1, 0, 0, 22), Position = UDim2.new(0, 0, 0.1, 76), TextXAlignment = Enum.TextXAlignment.Center })
	Widgets.Label(overlay, { Text = string.format("%s  •  %s  •  %s", result.Mode.Name, result.Map.Name, Util.FormatTime(result.Duration or 0)), Font = Theme.Fonts.Tech, TextSize = Theme.Text.Sm, TextColor3 = Theme.Colors.Accent, Size = UDim2.new(1, 0, 0, 16), Position = UDim2.new(0, 0, 0.1, 104), TextXAlignment = Enum.TextXAlignment.Center })
	local rule = Widgets.Frame(overlay, { BackgroundColor3 = outcomeColor, Size = UDim2.new(0, 0, 0, 2), Position = UDim2.new(0.5, 0, 0.1, 128), AnchorPoint = Vector2.new(0.5, 0) })

	-- Team results
	local teamPlate = Widgets.Frame(overlay, { BackgroundColor3 = Theme.Colors.Panel, BackgroundTransparency = 0.15, Size = UDim2.fromOffset(420, 48), Position = UDim2.new(0.5, -210, 0.1, 146), Visible = false, Corner = Theme.Radius, Stroke = true, StrokeColor = Theme.Colors.Border })
	if result.TeamScores and (result.TeamScores.ALPHA or 0) + (result.TeamScores.BRAVO or 0) > 0 or (result.Mode and result.Mode.TeamBased) then
		teamPlate.Visible = true
		local a, b = result.TeamScores.ALPHA or 0, result.TeamScores.BRAVO or 0
		Widgets.Label(teamPlate, { Text = "ALPHA  " .. a, Font = Theme.Fonts.Mono, TextSize = Theme.Text.Lg, TextColor3 = Theme.Colors.TeamAlpha, Size = UDim2.new(0.5, -10, 1, 0), TextXAlignment = Enum.TextXAlignment.Right })
		Widgets.Label(teamPlate, { Text = b .. "  BRAVO", Font = Theme.Fonts.Mono, TextSize = Theme.Text.Lg, TextColor3 = Theme.Colors.TeamBravo, Size = UDim2.new(0.5, -10, 1, 0), Position = UDim2.new(0.5, 10, 0, 0) })
	end

	-- Stats + rewards
	local center = Widgets.Frame(overlay, { BackgroundTransparency = 1, Size = UDim2.fromOffset(640, 300), Position = UDim2.new(0.5, -320, 0.1, 210) })
	Widgets.Label(center, { Text = "PERFORMANCE", Font = Theme.Fonts.Tech, TextSize = Theme.Text.Xs, TextColor3 = Theme.Colors.Accent, Size = UDim2.new(1, 0, 0, 14) })
	local stats = Widgets.Frame(center, { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 140), Position = UDim2.fromOffset(0, 20) })
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.new(0, 152, 0, 64)
	grid.CellPadding = UDim2.fromOffset(10, 8)
	grid.Parent = stats
	local s = result.MyStats or {}
	statCell(stats, "ELIMINATIONS", s.Kills or 0, 1)
	statCell(stats, "DEATHS", s.Deaths or 0, 2)
	statCell(stats, "DAMAGE", s.Damage or 0, 3)
	statCell(stats, "OBJECTIVES", s.Objectives or 0, 4)
	if result.Extraction then
		statCell(stats, "EXTRACTION", s.Extracted and "SUCCESS" or "FAILED", 5)
		statCell(stats, "LOOT VALUE", s.Extracted and (s.LootValue or 0) or (s.LostLoot or 0), 6)
		statCell(stats, "LOOT ITEMS", s.LootItems or 0, 7)
	end
	Widgets.Label(center, { Text = "REWARDS", Font = Theme.Fonts.Tech, TextSize = Theme.Text.Xs, TextColor3 = Theme.Colors.Accent, Size = UDim2.new(1, 0, 0, 14), Position = UDim2.fromOffset(0, 176) })
	local rewards = Widgets.Frame(center, { BackgroundColor3 = Theme.Colors.Panel, BackgroundTransparency = 0.1, Size = UDim2.new(1, 0, 0, 60), Position = UDim2.fromOffset(0, 194), Corner = Theme.Radius, Stroke = true, StrokeColor = Theme.Colors.AccentDim })
	Widgets.Padding(rewards, 16, 10, 16, 10)
	Widgets.Label(rewards, { Text = string.format("+%d XP", result.Rewards and result.Rewards.XP or 0), Font = Theme.Fonts.Mono, TextSize = Theme.Text.Xl, TextColor3 = Theme.Colors.AccentBright, Size = UDim2.new(0.5, 0, 0, 26) })
	Widgets.Label(rewards, { Text = string.format("+%d CREDITS", result.Rewards and result.Rewards.Credits or 0), Font = Theme.Fonts.Mono, TextSize = Theme.Text.Xl, TextColor3 = Theme.Colors.AccentBright, Size = UDim2.new(0.5, 0, 0, 26), Position = UDim2.new(0.5, 0, 0, 0), TextXAlignment = Enum.TextXAlignment.Right })
	Widgets.Label(rewards, { Text = string.format("LEVEL %d", result.Level or 1), Font = Theme.Fonts.Tech, TextSize = Theme.Text.Xs, TextColor3 = Theme.Colors.TextDim, Size = UDim2.new(1, 0, 0, 14), Position = UDim2.new(0, 0, 0, 32) })
	local levelUps = result.Rewards and result.Rewards.LevelUps or {}
	if #levelUps > 0 then
		Widgets.Label(rewards, { Text = "LEVEL UP  →  " .. levelUps[#levelUps].Level, Font = Theme.Fonts.Tech, TextSize = Theme.Text.Sm, TextColor3 = Theme.Colors.Success, Size = UDim2.new(1, 0, 0, 14), Position = UDim2.new(1, 0, 0, 32), AnchorPoint = Vector2.new(1, 0), TextXAlignment = Enum.TextXAlignment.Right })
	end

	-- Details (leaderboard) — toggled by VIEW RESULTS
	detailsPanel = Widgets.Frame(overlay, { BackgroundColor3 = Theme.Colors.Panel, BackgroundTransparency = 0.05, Size = UDim2.fromOffset(640, 250), Position = UDim2.new(0.5, -320, 1, -330), Visible = false, Corner = Theme.Radius, Stroke = true, StrokeColor = Theme.Colors.Border })
	Widgets.Label(detailsPanel, { Text = "MATCH LEADERBOARD", Font = Theme.Fonts.Tech, TextSize = Theme.Text.Xs, TextColor3 = Theme.Colors.Accent, Size = UDim2.new(1, -32, 0, 14), Position = UDim2.fromOffset(16, 10) })
	local rows = Widgets.Frame(detailsPanel, { BackgroundTransparency = 1, Size = UDim2.new(1, -32, 1, -40), Position = UDim2.fromOffset(16, 30) })
	Widgets.List(rows, true, 2)
	for index, entry in ipairs(result.Leaderboard or {}) do
		local mine = entry.UserId == player.UserId
		local row = Widgets.Frame(rows, { BackgroundColor3 = mine and Theme.Colors.AccentDim or Theme.Colors.PanelLight, BackgroundTransparency = if mine then 0.3 else 0.2, Size = UDim2.new(1, 0, 0, 26), LayoutOrder = index, Corner = 2 })
		Widgets.Label(row, { Text = string.format("%d.  %s%s", index, entry.Name, entry.Team and ("  [" .. entry.Team .. "]") or ""), Font = Theme.Fonts.Body, TextSize = Theme.Text.Sm, TextColor3 = Theme.Colors.Text, Size = UDim2.new(0.5, 0, 1, 0), Position = UDim2.fromOffset(8, 0) })
		Widgets.Label(row, { Text = string.format("%d K   %d D   %d OBJ   %d DMG%s", entry.Kills, entry.Deaths, entry.Objectives, entry.Damage, entry.Extracted and "   EXTRACTED" or ""), Font = Theme.Fonts.Mono, TextSize = Theme.Text.Xs, TextColor3 = Theme.Colors.TextDim, Size = UDim2.new(0.5, -16, 1, 0), Position = UDim2.new(1, -8, 0, 0), AnchorPoint = Vector2.new(1, 0), TextXAlignment = Enum.TextXAlignment.Right })
	end

	-- Actions
	local actions = Widgets.Frame(overlay, { BackgroundTransparency = 1, Size = UDim2.fromOffset(660, 46), Position = UDim2.new(0.5, -330, 1, -70) })
	Widgets.List(actions, false, 12)
	Widgets.Button(actions, { Text = "RETURN TO LOBBY", Size = UDim2.new(0, 260, 1, 0), Style = "primary", TextXAlignment = Enum.TextXAlignment.Center, LayoutOrder = 1, OnClick = function()
		MatchmakingUI.SetStatus("RETURNING_TO_LOBBY")
		send({ Action = "ReturnLobby" })
	end })
	Widgets.Button(actions, { Text = "PLAY AGAIN", Size = UDim2.new(0, 200, 1, 0), Style = "ghost", TextXAlignment = Enum.TextXAlignment.Center, LayoutOrder = 2, OnClick = function()
		send({ Action = "PlayAgain" })
	end })
	Widgets.Button(actions, { Text = "VIEW RESULTS", Size = UDim2.new(0, 176, 1, 0), Style = "quiet", TextXAlignment = Enum.TextXAlignment.Center, LayoutOrder = 3, OnClick = function()
		detailsVisible = not detailsVisible
		if detailsVisible then
			UIAnimator.Expand(detailsPanel)
		else
			UIAnimator.Collapse(detailsPanel)
		end
	end })

	-- Entrance
	overlay.BackgroundTransparency = 1
	UIAnimator.To(overlay, { BackgroundTransparency = 0.08 }, Theme.Duration("Slow"))
	UIAnimator.To(rule, { Size = UDim2.new(0, 520, 0, 2) }, Theme.Duration("Slow"), Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
end

function MatchResults.Init()
	ClientState.MatchChanged:Connect(function(state)
		if state and state.Phase == "results" and ClientState.Results and not gui then
			build(ClientState.Results)
			MatchmakingUI.SetStatus("MATCH_COMPLETE")
			SoundManager.Play("LevelUp", 0.8)
		elseif state and state.Phase ~= "results" and gui then
			gui:Destroy()
			gui = nil
		end
	end)
	ClientState.ResultsChanged:Connect(function()
		if ClientState.Match and ClientState.Match.Phase == "results" and not gui then
			build(ClientState.Results)
		end
	end)
end

return MatchResults
