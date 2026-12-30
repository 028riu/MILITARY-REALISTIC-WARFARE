--!nonstrict
-- ============================================================================
--  MATCH LOADING — shown when arriving on the match place: loading status
--  with roster readiness and connection info, then a short MISSION BRIEFING
--  before the match starts, then a "DEPLOYED" banner.
-- ============================================================================

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Theme = require(script.Parent.Parent:WaitForChild("Theme"))
local Widgets = require(script.Parent.Parent:WaitForChild("Widgets"))
local UIAnimator = require(script.Parent.Parent:WaitForChild("UIAnimator"))
local ClientState = require(script.Parent.Parent:WaitForChild("ClientState"))
local MatchmakingUI = require(script.Parent.Parent.Menu:WaitForChild("MatchmakingUI"))

local MatchLoading = {}

local gui, overlay, loadingCard, briefingCard, rosterList, statusLabel, pingLabel, countdownLabel, deployedBanner
local lastPhase = nil
local rosterRows = {}

local function build(guiParent)
	gui = Instance.new("ScreenGui")
	gui.Name = "MRW_MatchLoading"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 30
	gui.Parent = guiParent
	overlay = Widgets.Frame(gui, { BackgroundColor3 = Color3.fromRGB(8, 9, 11), Size = UDim2.fromScale(1, 1), BackgroundTransparency = 0.15, Visible = false })

	loadingCard = Widgets.Frame(overlay, { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) })
	Widgets.Label(loadingCard, { Text = "MATCH LOADING", Font = Theme.Fonts.Title, TextSize = 56, TextColor3 = Theme.Colors.Text, Size = UDim2.new(1, 0, 0, 60), Position = UDim2.new(0, 0, 0.22, 0), TextXAlignment = Enum.TextXAlignment.Center })
	local mapLabel = Widgets.Label(loadingCard, { Text = "", Font = Theme.Fonts.Tech, TextSize = Theme.Text.Lg, TextColor3 = Theme.Colors.Accent, Size = UDim2.new(1, 0, 0, 24), Position = UDim2.new(0, 0, 0.22, 66), TextXAlignment = Enum.TextXAlignment.Center })
	MatchLoading.MapLabel = mapLabel
	rosterList = Widgets.Frame(loadingCard, { BackgroundTransparency = 1, Size = UDim2.fromOffset(420, 240), Position = UDim2.new(0.5, -210, 0.42, 0) })
	Widgets.List(rosterList, true, 6)
	statusLabel = Widgets.Label(loadingCard, { Text = "", Font = Theme.Fonts.Body, TextSize = Theme.Text.Md, TextColor3 = Theme.Colors.TextDim, Size = UDim2.new(1, 0, 0, 20), Position = UDim2.new(0, 0, 0.42, 256), TextXAlignment = Enum.TextXAlignment.Center })
	pingLabel = Widgets.Label(loadingCard, { Text = "", Font = Theme.Fonts.Mono, TextSize = Theme.Text.Sm, TextColor3 = Theme.Colors.TextFaint, Size = UDim2.new(1, 0, 0, 16), Position = UDim2.new(0, 0, 0.42, 280), TextXAlignment = Enum.TextXAlignment.Center })
	local spinner = Widgets.Spinner(loadingCard, 22)
	spinner.Position = UDim2.new(0.5, -11, 0.42, 308)

	-- Briefing
	briefingCard = Widgets.Frame(overlay, { BackgroundColor3 = Theme.Colors.Panel, BackgroundTransparency = 1, Size = UDim2.fromOffset(720, 380), Position = UDim2.new(0.5, -360, 0.5, -190), Visible = false, Stroke = true, StrokeColor = Theme.Colors.Accent, Corner = Theme.Radius })
	Widgets.Frame(briefingCard, { BackgroundColor3 = Theme.Colors.Accent, Size = UDim2.new(1, 0, 0, 3), Corner = 0 })
	Widgets.Label(briefingCard, { Text = "MISSION BRIEFING", Font = Theme.Fonts.Tech, TextSize = Theme.Text.Xs, TextColor3 = Theme.Colors.Accent, Size = UDim2.new(1, -40, 0, 14), Position = UDim2.fromOffset(24, 20) })
	MatchLoading.BriefMode = Widgets.Label(briefingCard, { Text = "", Font = Theme.Fonts.Title, TextSize = Theme.Text.Xxl, TextColor3 = Theme.Colors.Text, Size = UDim2.new(1, -40, 0, 36), Position = UDim2.fromOffset(24, 38) })
	MatchLoading.BriefMap = Widgets.Label(briefingCard, { Text = "", Font = Theme.Fonts.Tech, TextSize = Theme.Text.Sm, TextColor3 = Theme.Colors.TextDim, Size = UDim2.new(1, -40, 0, 16), Position = UDim2.fromOffset(24, 76) })
	MatchLoading.BriefText = Widgets.Label(briefingCard, { Text = "", Font = Theme.Fonts.Body, TextSize = Theme.Text.Md, TextColor3 = Theme.Colors.Text, TextWrapped = true, Size = UDim2.new(1, -48, 0, 110), Position = UDim2.fromOffset(24, 100), TextYAlignment = Enum.TextYAlignment.Top })
	MatchLoading.BriefRules = Widgets.Frame(briefingCard, { BackgroundTransparency = 1, Size = UDim2.new(1, -48, 0, 110), Position = UDim2.fromOffset(24, 212) })
	Widgets.List(MatchLoading.BriefRules, true, 4)
	countdownLabel = Widgets.Label(briefingCard, { Text = "", Font = Theme.Fonts.Mono, TextSize = Theme.Text.Lg, TextColor3 = Theme.Colors.Accent, Size = UDim2.new(1, -40, 0, 24), Position = UDim2.new(1, 0, 1, -44), AnchorPoint = Vector2.new(1, 1), TextXAlignment = Enum.TextXAlignment.Right })

	-- Deployed banner
	deployedBanner = Widgets.Frame(overlay, { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false })
	Widgets.Label(deployedBanner, { Text = "DEPLOYED", Font = Theme.Fonts.Title, TextSize = 72, TextColor3 = Theme.Colors.Text, Size = UDim2.new(1, 0, 0, 80), Position = UDim2.new(0, 0, 0.18, 0), TextXAlignment = Enum.TextXAlignment.Center })
end

local function rosterRow(name, order)
	local row = Widgets.Frame(rosterList, { BackgroundColor3 = Theme.Colors.Panel, BackgroundTransparency = 0.2, Size = UDim2.new(1, 0, 0, 28), LayoutOrder = order, Corner = 3 })
	local label = Widgets.Label(row, { Text = name, Font = Theme.Fonts.Body, TextSize = Theme.Text.Sm, TextColor3 = Theme.Colors.Text, Size = UDim2.new(0.6, -16, 1, 0), Position = UDim2.fromOffset(10, 0) })
	local state = Widgets.Label(row, { Text = "JOINING", Font = Theme.Fonts.Mono, TextSize = Theme.Text.Xs, TextColor3 = Theme.Colors.Warning, Size = UDim2.new(0.4, -16, 1, 0), Position = UDim2.new(1, -10, 0, 0), AnchorPoint = Vector2.new(1, 0), TextXAlignment = Enum.TextXAlignment.Right })
	return { Frame = row, Name = label, State = state }
end

local function updateRoster(state)
	local seen = {}
	for index, member in ipairs(state.Roster or {}) do
		seen[member.UserId] = true
		local row = rosterRows[member.UserId]
		if not row then
			row = rosterRow(member.Name, index)
			rosterRows[member.UserId] = row
		end
		row.Frame.LayoutOrder = index
		if member.Connected then
			row.State.Text = if member.Team and state.Mode.TeamBased then "READY  •  " .. member.Team else "READY"
			row.State.TextColor3 = Theme.Colors.Success
		else
			row.State.Text = "JOINING"
			row.State.TextColor3 = Theme.Colors.Warning
		end
	end
	for userId, row in pairs(rosterRows) do
		if not seen[userId] then
			row.Frame:Destroy()
			rosterRows[userId] = nil
		end
	end
end

local function showLoading(state)
	overlay.Visible = true
	overlay.BackgroundColor3 = Color3.fromRGB(8, 9, 11)
	UIAnimator.To(overlay, { BackgroundTransparency = 0.15 }, Theme.Duration("Normal"))
	loadingCard.Visible = true
	briefingCard.Visible = false
	deployedBanner.Visible = false
	MatchLoading.MapLabel.Text = state.Map.Name .. "  •  " .. state.Mode.Name
	local ready = 0
	for _, member in ipairs(state.Roster or {}) do
		if member.Connected then
			ready += 1
		end
	end
	statusLabel.Text = string.format("WAITING FOR PLAYERS  %d / %d%s", ready, #state.Roster or 0, state.Debug and "   [STUDIO DEBUG MATCH]" or "")
	pingLabel.Text = string.format("CONNECTION  %d ms", ClientState.GetPing())
	updateRoster(state)
end

local function showBriefing(state)
	loadingCard.Visible = false
	deployedBanner.Visible = false
	overlay.BackgroundColor3 = Color3.fromRGB(8, 9, 11)
	UIAnimator.To(overlay, { BackgroundTransparency = 0.45 }, Theme.Duration("Slow"))
	briefingCard.Visible = true
	MatchLoading.BriefMode.Text = state.Mode.Name
	MatchLoading.BriefMap.Text = "MAP  •  " .. state.Map.Name .. (state.You and state.You.Team and state.Mode.TeamBased and ("   •   TEAM " .. state.You.Team) or "")
	MatchLoading.BriefText.Text = state.Mode.Briefing or ""
	for _, child in ipairs(MatchLoading.BriefRules:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	for index, rule in ipairs(state.Mode.Rules or {}) do
		Widgets.Label(MatchLoading.BriefRules, { Text = "—  " .. rule, Font = Theme.Fonts.Body, TextSize = Theme.Text.Sm, TextColor3 = Theme.Colors.TextDim, Size = UDim2.new(1, 0, 0, 18), LayoutOrder = index, TextWrapped = true })
	end
	UIAnimator.ScaleIn(briefingCard, 0.94, Theme.Duration("Slow"))
end

local function showDeployed()
	briefingCard.Visible = false
	deployedBanner.Visible = true
	UIAnimator.To(overlay, { BackgroundTransparency = 1 }, Theme.Duration("Slow"))
	local title = deployedBanner:FindFirstChildWhichIsA("TextLabel")
	if title then
		UIAnimator.ScaleIn(title, 0.8, Theme.Duration("Normal"))
		UIAnimator.To(title, { TextTransparency = 1 }, Theme.Duration("Slow"), Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	end
	task.delay(Theme.Duration("Slow") + 0.4, function()
		overlay.Visible = false
	end)
end

function MatchLoading.Init(guiParent)
	if gui then
		return
	end
	build(guiParent)
	ClientState.MatchChanged:Connect(function(state)
		if not state then
			return
		end
		local phase = state.Phase
		if phase == lastPhase and phase ~= "waiting" then
			if phase == "briefing" then
				countdownLabel.Text = string.format("DEPLOYING IN %d", math.ceil(state.TimeLeft))
			end
			return
		end
		lastPhase = phase
		MatchmakingUI.SetStatus(if phase == "waiting" then "LOADING_MATCH" elseif phase == "briefing" then "LOADING_MATCH" elseif phase == "active" then "IN_MATCH" else "IN_MATCH")
		if phase == "waiting" then
			showLoading(state)
		elseif phase == "briefing" then
			showBriefing(state)
		elseif phase == "active" then
			showDeployed()
		elseif phase == "ending" or phase == "results" then
			overlay.Visible = false
		end
	end)
	-- Refresh waiting details every second (connection info is real)
	task.spawn(function()
		while gui.Parent do
			task.wait(1)
			local state = ClientState.Match
			if state and state.Phase == "waiting" and loadingCard.Visible then
				showLoading(state)
			end
		end
	end)
end

return MatchLoading
