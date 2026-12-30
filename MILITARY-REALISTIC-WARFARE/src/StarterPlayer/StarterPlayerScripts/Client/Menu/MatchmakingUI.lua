--!nonstrict
-- ============================================================================
--  MATCHMAKING UI — mode selection, queue states, MATCH FOUND overlay.
--
--  Client-side states:
--    IDLE → SELECTING_MODE → SEARCHING ⇄ WAITING_FOR_PLAYERS → MATCH_FOUND
--    → CONNECTING → TELEPORTING → LOADING_MATCH → IN_MATCH → MATCH_COMPLETE
--    → RETURNING_TO_LOBBY
--  Server states arrive through ClientState.Matchmaking; this module maps
--  them onto the presentation and never fabricates data (queue depth is only
--  shown when the server has actually measured it).
-- ============================================================================

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GameModes = require(Shared:WaitForChild("GameModes"))
local Net = require(Shared:WaitForChild("Net"))
local Theme = require(script.Parent.Parent:WaitForChild("Theme"))
local Widgets = require(script.Parent.Parent:WaitForChild("Widgets"))
local UIAnimator = require(script.Parent.Parent:WaitForChild("UIAnimator"))
local ClientState = require(script.Parent.Parent:WaitForChild("ClientState"))

local MatchmakingUI = {}

MatchmakingUI.State = "IDLE"
MatchmakingUI.SelectedMode = "tdm"
MatchmakingUI.PrivateBase = "tdm"
MatchmakingUI.PrivateMax = 8

local overlay = nil
local modeButtons = {}
local statusTitle, statusText, statusTimer, statusDepth, findButton, cancelButton, privateBox

local STATE_TEXT = {
	IDLE = { "READY TO DEPLOY", "Select a game mode and find a match." },
	SELECTING_MODE = { "SELECT MODE", "Choose a game mode to continue." },
	SEARCHING = { "SEARCHING", "Looking for players…" },
	WAITING_FOR_PLAYERS = { "WAITING FOR PLAYERS", "Not enough players queued yet." },
	MATCH_FOUND = { "MATCH FOUND", "Preparing the match server…" },
	CONNECTING = { "CONNECTING", "Connecting to the match server…" },
	TELEPORTING = { "TELEPORTING", "Moving your squad to the match server…" },
	LOADING_MATCH = { "LOADING MATCH", "Initializing the match…" },
	IN_MATCH = { "IN MATCH", "Good luck out there." },
	MATCH_COMPLETE = { "MATCH COMPLETE", "Review your results." },
	RETURNING_TO_LOBBY = { "RETURNING TO LOBBY", "Heading back to the lobby…" },
	ERROR = { "MATCHMAKING ERROR", "" },
}

local function send(payload)
	local remote = Net.RE("RE_MatchmakingAction")
	if remote then
		remote:FireServer(payload)
	end
end

local function setStatus(state, detail)
	MatchmakingUI.State = state
	local text = STATE_TEXT[state] or STATE_TEXT.IDLE
	if statusTitle then
		statusTitle.Text = text[1]
		statusTitle.TextColor3 = if state == "ERROR" then Theme.Colors.Danger elseif state == "MATCH_FOUND" or state == "CONNECTING" or state == "TELEPORTING" then Theme.Colors.Accent else Theme.Colors.Text
	end
	if statusText then
		statusText.Text = detail or text[2]
	end
	local searching = state == "SEARCHING" or state == "WAITING_FOR_PLAYERS"
	if findButton then
		findButton:SetEnabled(not searching)
	end
	if cancelButton then
		cancelButton.Instance.Visible = searching
	end
	if state == "IDLE" or state == "SELECTING_MODE" then
		MatchmakingUI.HideMatchFound()
	end
end
MatchmakingUI.SetStatus = setStatus

-- ------------------------------------------------------- match found ------
function MatchmakingUI.ShowMatchFound(info)
	if overlay then
		return
	end
	local player = Players.LocalPlayer
	local gui = player:WaitForChild("PlayerGui")
	overlay = Widgets.Frame(gui, {
		BackgroundColor3 = Color3.fromRGB(8, 9, 11),
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		IgnoreGuiInset = true,
	})
	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "MRW_MatchFound"
	screenGui.IgnoreGuiInset = true
	screenGui.ResetOnSpawn = false
	screenGui.DisplayOrder = 60
	screenGui.Parent = gui
	overlay.Parent = screenGui
	local mode = GameModes.Get(info and info.Mode or MatchmakingUI.SelectedMode) or GameModes.Get("tdm")
	local map = GameModes.GetMap(mode.MapId)

	local center = Widgets.Frame(overlay, { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) })
	local title = Widgets.Label(center, { Text = "MATCH FOUND", Font = Theme.Fonts.Title, TextSize = 84, TextColor3 = Theme.Colors.Text, Size = UDim2.new(1, 0, 0, 90), Position = UDim2.new(0, 0, 0.3, 0), TextXAlignment = Enum.TextXAlignment.Center })
	local rule = Widgets.Frame(center, { BackgroundColor3 = Theme.Colors.Accent, Size = UDim2.new(0, 0, 0, 2), Position = UDim2.new(0.5, 0, 0.3, 100), AnchorPoint = Vector2.new(0.5, 0) })
	Widgets.Label(center, { Text = mode.Name, Font = Theme.Fonts.Tech, TextSize = 20, TextColor3 = Theme.Colors.Accent, Size = UDim2.new(1, 0, 0, 24), Position = UDim2.new(0, 0, 0.3, 118), TextXAlignment = Enum.TextXAlignment.Center })
	Widgets.Label(center, { Text = "MAP  •  " .. map.Name, Font = Theme.Fonts.Body, TextSize = Theme.Text.Md, TextColor3 = Theme.Colors.TextDim, Size = UDim2.new(1, 0, 0, 20), Position = UDim2.new(0, 0, 0.3, 148), TextXAlignment = Enum.TextXAlignment.Center })

	local party = ClientState.Party and ClientState.Party.Party
	local members = party and party.Members or { { Name = player.Name, IsLeader = true, Ready = true } }
	local roster = Widgets.Frame(center, { BackgroundTransparency = 1, Size = UDim2.fromOffset(360, #members * 26 + 10), Position = UDim2.new(0.5, -180, 0.3, 186) })
	Widgets.List(roster, true, 4)
	for index, member in ipairs(members) do
		local row = Widgets.Frame(roster, { BackgroundColor3 = Theme.Colors.Panel, BackgroundTransparency = 0.2, Size = UDim2.new(1, 0, 0, 22), LayoutOrder = index, Corner = 3 })
		Widgets.Label(row, { Text = (member.IsLeader and "★ " or "") .. tostring(member.Name or "PLAYER"), Font = Theme.Fonts.Body, TextSize = Theme.Text.Sm, TextColor3 = Theme.Colors.Text, Size = UDim2.new(1, -100, 1, 0), Position = UDim2.fromOffset(8, 0) })
		Widgets.Label(row, { Text = member.Ready and "READY" or "JOINING", Font = Theme.Fonts.Mono, TextSize = Theme.Text.Xs, TextColor3 = member.Ready and Theme.Colors.Success or Theme.Colors.Warning, Size = UDim2.new(0, 90, 1, 0), Position = UDim2.new(1, -98, 0, 0), TextXAlignment = Enum.TextXAlignment.Right })
	end
	local connection = Widgets.Label(center, { Text = "", Font = Theme.Fonts.Mono, TextSize = Theme.Text.Sm, TextColor3 = Theme.Colors.TextDim, Size = UDim2.new(1, 0, 0, 18), Position = UDim2.new(0, 0, 0.3, 186 + #members * 26 + 20), TextXAlignment = Enum.TextXAlignment.Center })
	local spinner = Widgets.Spinner(center, 18)
	spinner.Position = UDim2.new(0.5, -9, 0.3, 186 + #members * 26 + 46)
	local progress = Widgets.Bar(center, { Height = 3, Size = UDim2.new(0, 360, 0, 3), Position = UDim2.new(0.5, -180, 0.3, 186 + #members * 26 + 74), Color = Theme.Colors.Accent, Value = 0 })
	local start = os.clock()
	task.spawn(function()
		while overlay and overlay.Parent do
			local ping = ClientState.GetPing()
			connection.Text = string.format("CONNECTION  •  %d ms  •  %s", ping, if ping < 120 then "STRONG" elseif ping < 250 then "OK" else "WEAK")
			local elapsed = os.clock() - start
			local phase = MatchmakingUI.State
			progress:SetValue(math.clamp(elapsed / (Config.Matchmaking.MatchFoundDisplaySec + 4), 0, 1), true)
			if phase == "TELEPORTING" then
				connection.Text = "TELEPORTING…"
			end
			task.wait(0.25)
		end
	end)
	UIAnimator.FadeIn(overlay, Theme.Duration("Slow"))
	UIAnimator.ScaleIn(title, 0.8, Theme.Duration("Slow"))
	title.Size = UDim2.new(1, 0, 0, 90)
	UIAnimator.To(rule, { Size = UDim2.new(0, 520, 0, 2) }, Theme.Duration("Slow"), Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
end

function MatchmakingUI.HideMatchFound()
	if not overlay then
		return
	end
	local current = overlay
	overlay = nil
	local gui = current.Parent
	local t = UIAnimator.FadeOut(current, Theme.Duration("Normal"))
	t.Completed:Once(function()
		if gui then
			gui:Destroy()
		end
	end)
end

-- Maps the server state onto the presentation state.
local function present(info)
	if not info or info.State == "idle" then
		if MatchmakingUI.State ~= "SELECTING_MODE" then
			setStatus("IDLE")
		end
		return
	end
	if info.State == "error" then
		setStatus("ERROR", info.Error or "Matchmaking failed. Try again.")
		return
	end
	if info.State == "searching" then
		local mode = GameModes.Get(info.Mode)
		local minPlayers = mode and mode.MinPlayers or 1
		local depth = info.Depth
		if depth ~= nil and depth < minPlayers then
			setStatus("WAITING_FOR_PLAYERS", string.format("%d player(s) queued for %s — at least %d needed.", depth, mode and mode.ShortName or "this mode", minPlayers))
		else
			local text = "Looking for players…"
			if depth ~= nil then
				text = string.format("%d player(s) queued for %s.", depth, mode and mode.ShortName or "this mode")
			end
			setStatus("SEARCHING", text)
		end
		return
	end
	if info.State == "assigned" then
		setStatus("MATCH_FOUND")
		MatchmakingUI.ShowMatchFound(info)
		task.delay(Config.Matchmaking.MatchFoundDisplaySec * 0.5, function()
			if MatchmakingUI.State == "MATCH_FOUND" then
				setStatus("CONNECTING")
			end
		end)
		return
	end
	if info.State == "teleporting" then
		setStatus("TELEPORTING")
		return
	end
end

local function queueTimeLabel()
	local info = ClientState.Matchmaking
	if not info or not info.QueueSeconds then
		return ""
	end
	return string.format("IN QUEUE  %s", require(Shared:WaitForChild("Util")).FormatTime(info.QueueSeconds))
end

-- ---------------------------------------------------------------- build ---
function MatchmakingUI.Build(body)
	body:ClearAllChildren()
	local connections = {} -- disconnected when the panel closes
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 10)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = body

	-- Mode selection
	Widgets.Label(body, { Text = "SELECT GAME MODE", Font = Theme.Fonts.Tech, TextSize = Theme.Text.Xs, TextColor3 = Theme.Colors.Accent, Size = UDim2.new(1, 0, 0, 14), LayoutOrder = 1 })
	local modes = Widgets.Frame(body, { BackgroundTransparency = 1, Size = UDim2.new(1, -8, 0, 150), LayoutOrder = 2 })
	local modesGrid = Instance.new("UIGridLayout")
	modesGrid.CellSize = UDim2.new(0.2, -8, 1, 0)
	modesGrid.CellPadding = UDim2.fromOffset(8, 8)
	modesGrid.Parent = modes
	modeButtons = {}
	local selectable = GameModes.Selectable()
	for index, mode in ipairs(selectable) do
		local players = if mode.MinPlayers == mode.MaxPlayers then tostring(mode.MinPlayers) else string.format("%d–%d", mode.MinPlayers, mode.MaxPlayers)
		local card = Widgets.Frame(modes, { BackgroundColor3 = Theme.Colors.PanelLight, BackgroundTransparency = 0.1, Stroke = true, StrokeColor = Theme.Colors.Border, LayoutOrder = index })
		Widgets.Padding(card, 10, 10, 10, 10)
		Widgets.Label(card, { Text = mode.ShortName or mode.Name, Font = Theme.Fonts.Heading, TextSize = Theme.Text.Lg, Size = UDim2.new(1, 0, 0, 20), TextTruncate = Enum.TextTruncate.AtEnd })
		Widgets.Label(card, { Text = mode.Name, Font = Theme.Fonts.Body, TextSize = Theme.Text.Xs, TextColor3 = Theme.Colors.TextDim, Size = UDim2.new(1, 0, 0, 28), Position = UDim2.fromOffset(0, 22), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
		Widgets.Label(card, { Text = players .. " PLAYERS", Font = Theme.Fonts.Mono, TextSize = Theme.Text.Xs, TextColor3 = Theme.Colors.Accent, Size = UDim2.new(1, 0, 0, 12), Position = UDim2.new(1, 0, 1, -12), AnchorPoint = Vector2.new(1, 0), TextXAlignment = Enum.TextXAlignment.Right })
		local button = Instance.new("TextButton")
		button.BackgroundTransparency = 1
		button.Text = ""
		button.Size = UDim2.fromScale(1, 1)
		button.Parent = card
		local entry = { Card = card, Mode = mode }
		modeButtons[mode.Id] = entry
		button.Activated:Connect(function()
			MatchmakingUI.SelectedMode = mode.Id
			for _, other in pairs(modeButtons) do
				other.Card.BackgroundColor3 = Theme.Colors.PanelLight
				other.Card.BackgroundTransparency = 0.1
			end
			card.BackgroundColor3 = Theme.Colors.AccentDim
			card.BackgroundTransparency = 0
			if privateBox then
				privateBox.Visible = mode.Id == "private"
			end
			if MatchmakingUI.State == "IDLE" or MatchmakingUI.State == "SELECTING_MODE" then
				setStatus("IDLE")
			end
		end)
	end

	-- Private match options
	privateBox = Widgets.Frame(body, { BackgroundColor3 = Theme.Colors.PanelLight, BackgroundTransparency = 0.1, Size = UDim2.new(1, -8, 0, 110), Visible = false, LayoutOrder = 3, Stroke = true, StrokeColor = Theme.Colors.Border })
	Widgets.Padding(privateBox, 12, 8, 12, 8)
	local privateLabel = Widgets.Label(privateBox, { Text = "PRIVATE SESSION  •  only players on the roster can join", Font = Theme.Fonts.Tech, TextSize = Theme.Text.Xs, TextColor3 = Theme.Colors.Accent, Size = UDim2.new(1, 0, 0, 14) })
	local baseOptions = {}
	for _, id in ipairs(GameModes.Get("private").BaseModes) do
		local m = GameModes.Get(id)
		table.insert(baseOptions, { Text = m.Name, Value = id })
	end
	local baseDropdown = Widgets.Dropdown(privateBox, { Label = "RULESET", Options = baseOptions, Value = MatchmakingUI.PrivateBase, Width = 200, OnChange = function(v)
		MatchmakingUI.PrivateBase = v
	end })
	baseDropdown.Instance.Size = UDim2.new(0.45, 0, 0, 40)
	baseDropdown.Instance.Position = UDim2.fromOffset(12, 20)
	local maxSlider = Widgets.Slider(privateBox, { Label = "MAX PLAYERS", Min = 1, Max = Config.PrivateMatch.MaxPlayers, Step = 1, Value = MatchmakingUI.PrivateMax, OnChange = function(v)
		MatchmakingUI.PrivateMax = v
	end })
	maxSlider.Instance.Size = UDim2.new(0.45, 0, 0, 40)
	maxSlider.Instance.Position = UDim2.new(0.5, 12, 0, 20)
	_ = privateLabel

	-- Map + party summary
	local summary = Widgets.Frame(body, { BackgroundTransparency = 1, Size = UDim2.new(1, -8, 0, 120), LayoutOrder = 4 })
	local map = GameModes.GetMap(GameModes.DefaultMapId)
	local mapCard = Widgets.Frame(summary, { BackgroundColor3 = Theme.Colors.PanelLight, BackgroundTransparency = 0.1, Size = UDim2.new(0.49, -4, 1, 0), Stroke = true, StrokeColor = Theme.Colors.Border })
	Widgets.Padding(mapCard, 12, 10, 12, 10)
	Widgets.Label(mapCard, { Text = "MAP", Font = Theme.Fonts.Tech, TextSize = Theme.Text.Xs, TextColor3 = Theme.Colors.Accent, Size = UDim2.new(1, 0, 0, 12) })
	Widgets.Label(mapCard, { Text = map.Name, Font = Theme.Fonts.Heading, TextSize = Theme.Text.Xl, Size = UDim2.new(1, 0, 0, 24), Position = UDim2.fromOffset(0, 16) })
	Widgets.Label(mapCard, { Text = map.Description, Font = Theme.Fonts.Body, TextSize = Theme.Text.Xs, TextColor3 = Theme.Colors.TextDim, TextWrapped = true, Size = UDim2.new(1, 0, 0, 50), Position = UDim2.fromOffset(0, 44), TextYAlignment = Enum.TextYAlignment.Top })
	local partyCard = Widgets.Frame(summary, { BackgroundColor3 = Theme.Colors.PanelLight, BackgroundTransparency = 0.1, Size = UDim2.new(0.49, -4, 1, 0), Position = UDim2.new(0.51, 0, 0, 0), Stroke = true, StrokeColor = Theme.Colors.Border })
	Widgets.Padding(partyCard, 12, 10, 12, 10)
	local partyTitle = Widgets.Label(partyCard, { Text = "PARTY", Font = Theme.Fonts.Tech, TextSize = Theme.Text.Xs, TextColor3 = Theme.Colors.Accent, Size = UDim2.new(1, 0, 0, 12) })
	local partySummary = Widgets.Label(partyCard, { Text = "", Font = Theme.Fonts.Body, TextSize = Theme.Text.Sm, TextColor3 = Theme.Colors.Text, TextWrapped = true, Size = UDim2.new(1, 0, 0, 40), Position = UDim2.fromOffset(0, 18), TextYAlignment = Enum.TextYAlignment.Top })
	Widgets.Button(partyCard, { Text = "MANAGE PARTY", Size = UDim2.new(1, 0, 0, 30), Position = UDim2.new(1, 0, 1, -40), AnchorPoint = Vector2.new(1, 0), Style = "quiet", TextSize = Theme.Text.Xs, TextXAlignment = Enum.TextXAlignment.Center, OnClick = function()
		require(script.Parent:WaitForChild("MainMenu")).OpenPanel("Party")
	end })
	_ = partyTitle
	local function refreshParty()
		local party = ClientState.Party and ClientState.Party.Party
		if party then
			local names = {}
			for _, m in ipairs(party.Members) do
				table.insert(names, m.Name .. (m.IsLeader and " (leader)" or (m.Ready and "" or " (not ready)")))
			end
			partySummary.Text = string.format("%d / %d MEMBERS\n%s", #party.Members, party.MaxSize, table.concat(names, ", "))
		else
			partySummary.Text = "Solo. Create or join a party (up to " .. Config.Party.MaxSize .. ") to play with friends."
		end
	end
	table.insert(connections, ClientState.PartyChanged:Connect(refreshParty))
	refreshParty()

	-- Status
	local statusCard = Widgets.Frame(body, { BackgroundColor3 = Theme.Colors.Bg, BackgroundTransparency = 0.05, Size = UDim2.new(1, -8, 0, 130), LayoutOrder = 5, Stroke = true, StrokeColor = Theme.Colors.Border })
	Widgets.Padding(statusCard, 16, 12, 16, 12)
	statusTitle = Widgets.Label(statusCard, { Text = "", Font = Theme.Fonts.Title, TextSize = Theme.Text.Xl, Size = UDim2.new(1, -140, 0, 26) })
	statusText = Widgets.Label(statusCard, { Text = "", Font = Theme.Fonts.Body, TextSize = Theme.Text.Sm, TextColor3 = Theme.Colors.TextDim, TextWrapped = true, Size = UDim2.new(1, 0, 0, 40), Position = UDim2.fromOffset(0, 30), TextYAlignment = Enum.TextYAlignment.Top })
	statusTimer = Widgets.Label(statusCard, { Text = "", Font = Theme.Fonts.Mono, TextSize = Theme.Text.Lg, TextColor3 = Theme.Colors.Accent, Size = UDim2.new(0, 130, 0, 26), Position = UDim2.new(1, -130, 0, 0), TextXAlignment = Enum.TextXAlignment.Right })
	statusDepth = Widgets.Label(statusCard, { Text = "", Font = Theme.Fonts.Tech, TextSize = Theme.Text.Xs, TextColor3 = Theme.Colors.TextFaint, Size = UDim2.new(1, 0, 0, 12), Position = UDim2.fromOffset(0, 104) })
	findButton = Widgets.Button(statusCard, { Text = "FIND MATCH", Size = UDim2.new(0, 200, 0, 40), Position = UDim2.new(1, -200, 1, -56), Style = "primary", TextXAlignment = Enum.TextXAlignment.Center, OnClick = function()
		local modeId = MatchmakingUI.SelectedMode
		local options = nil
		if modeId == "private" then
			options = { BaseMode = MatchmakingUI.PrivateBase, MaxPlayers = MatchmakingUI.PrivateMax }
		end
		findButton:SetText("SEARCHING")
		send({ Action = "Queue", ModeId = modeId, Options = options })
	end })
	cancelButton = Widgets.Button(statusCard, { Text = "CANCEL", Size = UDim2.new(0, 200, 0, 40), Position = UDim2.new(1, -200, 1, -56), Style = "danger", TextXAlignment = Enum.TextXAlignment.Center, OnClick = function()
		send({ Action = "Cancel" })
		findButton:SetText("FIND MATCH")
	end })
	cancelButton.Instance.Visible = false
	local retryButton = Widgets.Button(statusCard, { Text = "RETRY", Size = UDim2.new(0, 100, 0, 40), Position = UDim2.new(1, -310, 1, -56), Style = "ghost", TextXAlignment = Enum.TextXAlignment.Center, OnClick = function()
		setStatus("IDLE")
	end })
	retryButton.Instance.Visible = false

	-- Live timer
	task.spawn(function()
		while statusCard.Parent do
			local searching = MatchmakingUI.State == "SEARCHING" or MatchmakingUI.State == "WAITING_FOR_PLAYERS"
			statusTimer.Text = if searching then queueTimeLabel() else ""
			local info = ClientState.Matchmaking
			statusDepth.Text = if searching and info and info.Depth ~= nil then string.format("SERVER QUEUE DEPTH  %d", info.Depth) elseif searching then "QUEUE DEPTH  —  (waiting for data)" else ""
			retryButton.Instance.Visible = MatchmakingUI.State == "ERROR"
			findButton.Instance.Visible = MatchmakingUI.State ~= "ERROR"
			task.wait(0.5)
		end
	end)

	table.insert(connections, ClientState.MatchmakingChanged:Connect(present))
	present(ClientState.Matchmaking)
	-- Restore a search that was already running when the panel opened
	if MatchmakingUI.State == "IDLE" or MatchmakingUI.State == "SELECTING_MODE" then
		setStatus("IDLE")
	end
	-- Default selection highlight
	local defaultCard = modeButtons[MatchmakingUI.SelectedMode]
	if defaultCard then
		defaultCard.Card.BackgroundColor3 = Theme.Colors.AccentDim
		defaultCard.Card.BackgroundTransparency = 0
		if MatchmakingUI.SelectedMode == "private" then
			privateBox.Visible = true
		end
	end
	return {
		Stop = function()
			for _, connection in ipairs(connections) do
				connection:Disconnect()
			end
			table.clear(connections)
		end,
	}
end

function MatchmakingUI.RequestQueue(modeId)
	if modeButtons[modeId] then
		MatchmakingUI.SelectedMode = modeId
	end
	local options = nil
	if modeId == "private" then
		options = { BaseMode = MatchmakingUI.PrivateBase, MaxPlayers = MatchmakingUI.PrivateMax }
	end
	send({ Action = "Queue", ModeId = modeId, Options = options })
end

return MatchmakingUI
