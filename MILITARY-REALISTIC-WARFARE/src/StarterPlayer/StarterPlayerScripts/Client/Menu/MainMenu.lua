--!nonstrict
-- ============================================================================
--  MAIN MENU — cinematic 3D background, navigation, player information card
--  and hosted section panels (Operators, Loadout, Inventory, Missions,
--  Progression, Settings, Credits). Play opens the matchmaking interface.
-- ============================================================================

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Progression = require(Shared:WaitForChild("Progression"))
local Items = require(Shared:WaitForChild("Items"))
local Operators = require(Shared:WaitForChild("Operators"))
local RigBuilder = require(Shared:WaitForChild("RigBuilder"))
local SoundManager = require(script.Parent:WaitForChild("SoundManager"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local Widgets = require(script.Parent:WaitForChild("Widgets"))
local UIAnimator = require(script.Parent:WaitForChild("UIAnimator"))
local ClientState = require(script.Parent:WaitForChild("ClientState"))
local CharacterPreview = require(script.Parent:WaitForChild("CharacterPreview"))
local Panels = require(script.Parent.Menu:WaitForChild("Panels"))
local MatchmakingUI = require(script.Parent.Menu:WaitForChild("MatchmakingUI"))

local MainMenu = {}

-- Camera keyframes over the lobby scene (see tools/environment.py for the scene layout).
local CAMERA = {
	Home = { Position = Vector3.new(-6, 9, 46), Look = Vector3.new(-2, 6, -8) },
	Play = { Position = Vector3.new(-12, 7, 36), Look = Vector3.new(20, 10, -40) },
	Operators = { Position = Vector3.new(-10, 5.5, 12), Look = Vector3.new(-16, 4.5, 4) },
	Loadout = { Position = Vector3.new(2, 4, 18), Look = Vector3.new(12, 3, 4) },
	Inventory = { Position = Vector3.new(-4, 5, 22), Look = Vector3.new(8, 3, -2) },
	Missions = { Position = Vector3.new(-14, 6, 18), Look = Vector3.new(-20, 5, -10) },
	Progression = { Position = Vector3.new(8, 6, 28), Look = Vector3.new(0, 8, -30) },
	Settings = { Position = Vector3.new(20, 8, 30), Look = Vector3.new(35, 22, -40) },
	Credits = { Position = Vector3.new(0, 14, 70), Look = Vector3.new(0, 10, -60) },
}

local gui, root, navColumn, panelHost, playerCard, avatarViewport, statusLabel
local currentPanel = nil
local currentPanelName = nil
local cameraValue = Instance.new("CFrameValue")
local cameraTween = nil
local menuRigAnims = {}
local started = false

local function playerLevel()
	if not ClientState.Profile then
		return 1, 0, Progression.XpForLevel(1)
	end
	return Progression.LevelFromXp(ClientState.Profile.xp)
end

-- ---------------------------------------------------------------- camera --
local function moveCamera(key, instant)
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local frame = CAMERA[key] or CAMERA.Home
	local target = CFrame.lookAt(frame.Position, frame.Look)
	if instant then
		cameraValue.Value = target
		return
	end
	if cameraTween then
		cameraTween:Cancel()
	end
	local duration = Theme.Duration("Slow") * 2.2
	cameraTween = TweenService:Create(cameraValue, TweenInfo.new(duration, Enum.EasingStyle.Quint, Enum.EasingDirection.InOut), { Value = target })
	cameraTween:Play()
end

local function startCamera()
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	cam.CameraType = Enum.CameraType.Scriptable
	cam.FieldOfView = 55
	cameraValue.Value = CFrame.lookAt(CAMERA.Home.Position, CAMERA.Home.Look)
	local start = os.clock()
	RunService.RenderStepped:Connect(function()
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		-- Subtle breathing so the shot never feels frozen
		local t = os.clock() - start
		local sway = Vector3.new(math.sin(t * 0.23) * 0.35, math.sin(t * 0.37) * 0.18, 0)
		camera.CFrame = cameraValue.Value * CFrame.new(sway) * CFrame.Angles(math.sin(t * 0.11) * 0.004, math.sin(t * 0.17) * 0.006, 0)
	end)
end

-- Idle animation for the soldier rigs in the lobby scene (client-side).
local animatedRigs = {}
local function animateRig(rig)
	if animatedRigs[rig] or not rig:IsA("Model") then
		return
	end
	animatedRigs[rig] = true
	table.insert(menuRigAnims, RigBuilder.StartIdle(rig, "calm"))
end
local function animateSceneRigs()
	for _, rig in ipairs(CollectionService:GetTagged("MRW_MenuRig")) do
		animateRig(rig)
	end
	CollectionService:GetInstanceAddedSignal("MRW_MenuRig"):Connect(animateRig)
end

local function persistenceStatus()
	local services = ClientState.Services
	if services and services.Persistent == false then
		return "PROGRESS NOT SAVED"
	end
	return "CONNECTED"
end

-- ------------------------------------------------------------- panels -----
local function closePanel(instant)
	if currentPanel then
		local panel = currentPanel
		currentPanel = nil
		currentPanelName = nil
		if instant then
			panel.Instance:Destroy()
		else
			local t = UIAnimator.SlideOut(panel.Instance, "Right", 0.3, Theme.Duration("Normal"))
			t.Completed:Once(function()
				panel.Instance:Destroy()
			end)
		end
		if panel.Stop then
			panel.Stop()
		end
	end
end

local function openPanel(name)
	if currentPanelName == name then
		closePanel()
		moveCamera("Home")
		return
	end
	closePanel()
	local builder = Panels.Builders[name]
	if not builder then
		return
	end
	moveCamera(name == "Play" and "Play" or name)
	local panel = Panels.Create(panelHost, name)
	local content = builder(panel.Body, panel)
	if content and type(content) == "table" and content.Stop then
		panel.Stop = content.Stop
	end
	currentPanel = panel
	currentPanelName = name
	panel.Instance.Position = panel.Instance.Position + UDim2.fromScale(0.08, 0)
	UIAnimator.SlideIn(panel.Instance, "Right", 0.08, Theme.Duration("Normal"))
end

MainMenu.OpenPanel = openPanel
MainMenu.ClosePanel = closePanel
function MainMenu.GoHome()
	closePanel()
	moveCamera("Home")
end

-- --------------------------------------------------------- player card ----
local function buildPlayerCard()
	playerCard = Widgets.Frame(root, {
		BackgroundColor3 = Theme.Colors.Panel,
		BackgroundTransparency = 0.25,
		Size = UDim2.fromOffset(300, 440),
		Position = UDim2.new(1, -324, 0, 110),
		Stroke = true,
		StrokeColor = Theme.Colors.Border,
	})
	Widgets.Padding(playerCard, 16, 16, 16, 16)
	avatarViewport = Instance.new("ViewportFrame")
	avatarViewport.BackgroundColor3 = Theme.Colors.BgSoft
	avatarViewport.BackgroundTransparency = 0.3
	avatarViewport.Size = UDim2.new(1, 0, 0, 240)
	avatarViewport.BorderSizePixel = 0
	local vc = Instance.new("UICorner")
	vc.CornerRadius = UDim.new(0, Theme.Radius)
	vc.Parent = avatarViewport
	avatarViewport.Parent = playerCard

	local nameLabel = Widgets.Label(playerCard, { Text = "", Font = Theme.Fonts.Heading, TextSize = Theme.Text.Xl, Size = UDim2.new(1, 0, 0, 26), Position = UDim2.fromOffset(16, 262) })
	local levelLabel = Widgets.Label(playerCard, { Text = "", Font = Theme.Fonts.Mono, TextSize = Theme.Text.Sm, TextColor3 = Theme.Colors.Accent, Size = UDim2.new(1, 0, 0, 14), Position = UDim2.fromOffset(16, 290) })
	local xpBar = Widgets.Bar(playerCard, { Height = 6, Size = UDim2.new(1, -32, 0, 6), Position = UDim2.fromOffset(16, 308), Color = Theme.Colors.Accent })
	local xpLabel = Widgets.Label(playerCard, { Text = "", Font = Theme.Fonts.Mono, TextSize = Theme.Text.Xs, TextColor3 = Theme.Colors.TextDim, Size = UDim2.new(1, 0, 0, 12), Position = UDim2.fromOffset(16, 318) })
	Widgets.Divider(playerCard, { Position = UDim2.fromOffset(16, 338) })
	local operatorLabel = Widgets.Label(playerCard, { Text = "", Font = Theme.Fonts.Body, TextSize = Theme.Text.Sm, TextColor3 = Theme.Colors.TextDim, Size = UDim2.new(1, 0, 0, 14), Position = UDim2.fromOffset(16, 348) })
	local equipLabel = Widgets.Label(playerCard, { Text = "", Font = Theme.Fonts.Body, TextSize = Theme.Text.Sm, TextColor3 = Theme.Colors.TextDim, TextWrapped = true, Size = UDim2.new(1, -32, 0, 60), Position = UDim2.fromOffset(16, 366), TextYAlignment = Enum.TextYAlignment.Top })
	local creditsLabel = Widgets.Label(playerCard, { Text = "", Font = Theme.Fonts.Mono, TextSize = Theme.Text.Md, TextColor3 = Theme.Colors.AccentBright, Size = UDim2.new(1, 0, 0, 16), Position = UDim2.fromOffset(16, 416) })

	local function refresh()
		local profile = ClientState.Profile
		if not profile then
			return
		end
		local player = Players.LocalPlayer
		nameLabel.Text = player.Name
		local level, into, needed = playerLevel()
		levelLabel.Text = string.format("LEVEL %d", level)
		xpBar:SetValue(into / math.max(1, needed))
		xpLabel.Text = string.format("%d / %d XP", into, needed)
		local op = Operators.Get(profile.operator) or Operators.Default()
		operatorLabel.Text = "OPERATOR: " .. op.Name .. "  •  " .. op.Role
		local primary = Items.GetWeapon(profile.loadout.Primary)
		local secondary = Items.GetWeapon(profile.loadout.Secondary)
		equipLabel.Text = (primary and primary.Name or "-") .. "\n" .. (secondary and secondary.Name or "-")
		creditsLabel.Text = tostring(profile.credits) .. " CREDITS"
		CharacterPreview.ShowPlayerAvatar(avatarViewport)
	end
	ClientState.ProfileChanged:Connect(refresh)
	refresh()
end

-- ----------------------------------------------------------------- build --
local function build()
	local player = Players.LocalPlayer
	gui = Instance.new("ScreenGui")
	gui.Name = "MRW_MainMenu"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 10
	gui.Parent = player:WaitForChild("PlayerGui")

	root = Instance.new("Frame")
	root.Name = "Root"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundTransparency = 1
	root.Parent = gui
	local uiScale = Instance.new("UIScale")
	uiScale.Parent = root
	local camera = workspace.CurrentCamera :: Camera
	local function rescale()
		local viewport = camera and camera.ViewportSize or Vector2.new(1920, 1080)
		if viewport.Y > 0 then
			uiScale.Scale = math.clamp(viewport.Y / 1080, 0.6, 1.25)
		end
	end
	rescale()
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
	end

	-- Title
	local titleTop = Widgets.Label(root, { Text = Config.GameTitleTop, Font = Theme.Fonts.Title, TextSize = 52, TextColor3 = Theme.Colors.Text, Size = UDim2.fromOffset(520, 56), Position = UDim2.fromOffset(48, 32) })
	local titleBottom = Widgets.Label(root, { Text = Config.GameTitleBottom, Font = Theme.Fonts.Tech, TextSize = 14, TextColor3 = Theme.Colors.Accent, Size = UDim2.fromOffset(520, 18), Position = UDim2.fromOffset(52, 84) })
	local titleGradient = Instance.new("UIGradient")
	titleGradient.Color = ColorSequence.new(Color3.fromRGB(255, 255, 250), Color3.fromRGB(170, 172, 168))
	titleGradient.Parent = titleTop
	Widgets.Label(root, { Text = Config.StudioTagline, Font = Theme.Fonts.Tech, TextSize = 10, TextColor3 = Theme.Colors.TextFaint, Size = UDim2.fromOffset(400, 14), Position = UDim2.new(1, -448, 1, -40), TextXAlignment = Enum.TextXAlignment.Right })
	Widgets.Label(root, { Text = "v" .. Config.Version .. "  •  " .. Config.BuildName, Font = Theme.Fonts.Mono, TextSize = 10, TextColor3 = Theme.Colors.TextFaint, Size = UDim2.fromOffset(400, 14), Position = UDim2.new(1, -448, 1, -24), TextXAlignment = Enum.TextXAlignment.Right })

	-- Left navigation
	navColumn = Widgets.Frame(root, { BackgroundTransparency = 1, Size = UDim2.fromOffset(300, 520), Position = UDim2.fromOffset(48, 220) })
	Widgets.List(navColumn, true, 6)
	local navItems = {
		{ "Play", "PLAY", "Find a match" },
		{ "Operators", "OPERATORS", "Choose your specialist" },
		{ "Loadout", "LOADOUT", "Weapons and equipment" },
		{ "Inventory", "INVENTORY", "Gear and valuables" },
		{ "Missions", "MISSIONS", "Objectives and rewards" },
		{ "Progression", "PROGRESSION", "Level, stats and unlocks" },
		{ "Settings", "SETTINGS", "Audio, video, controls" },
		{ "Credits", "CREDITS", "" },
	}
	for index, item in ipairs(navItems) do
		local isPrimary = item[1] == "Play"
		Widgets.Button(navColumn, {
			Text = item[2],
			SubText = item[3] ~= "" and item[3] or nil,
			Size = UDim2.new(1, -40, 0, item[3] ~= "" and 56 or 44),
			Style = isPrimary and "primary" or "nav",
			TextSize = isPrimary and 24 or Theme.Text.Lg,
			LayoutOrder = index,
			OnClick = function()
				openPanel(item[1])
			end,
		})
	end

	buildPlayerCard()
	panelHost = Widgets.Frame(root, { BackgroundTransparency = 1, Size = UDim2.fromOffset(760, 760), Position = UDim2.new(0.5, -300, 0, 150) })

	statusLabel = Widgets.Label(root, { Text = "", Font = Theme.Fonts.Mono, TextSize = 10, TextColor3 = Theme.Colors.TextFaint, Size = UDim2.fromOffset(600, 14), Position = UDim2.fromOffset(48, 760) })
	local function refreshStatus()
		local ping = ClientState.GetPing()
		statusLabel.Text = string.format("LOBBY  •  %d ms  •  %s", ping, persistenceStatus())
	end
	statusLabel.Text = "LOBBY"
	task.spawn(function()
		while gui.Parent do
			refreshStatus()
			task.wait(2)
		end
	end)

	-- Entrance animation
	navColumn.Position = navColumn.Position - UDim2.fromOffset(40, 0)
	UIAnimator.SlideIn(navColumn, "Left", 0.1, Theme.Duration("Slow"))
	playerCard.Position = playerCard.Position + UDim2.fromOffset(40, 0)
	UIAnimator.SlideIn(playerCard, "Right", 0.1, Theme.Duration("Slow"))
	UIAnimator.FadeIn(titleTop, Theme.Duration("Slow"))
	UIAnimator.FadeIn(titleBottom, Theme.Duration("Slow"))
end

-- ---------------------------------------------------------------- start ---
function MainMenu.Start()
	if started then
		return
	end
	started = true
	build()
	startCamera()
	animateSceneRigs()
	MainMenu.Music = SoundManager.PlayLoop("MenuMusic")
	-- Requeue after PLAY AGAIN
	ClientState.AutoAction:Connect(function(payload)
		if payload and payload.Action == "Requeue" and payload.Mode then
			task.wait(1.5)
			openPanel("Play")
			MatchmakingUI.RequestQueue(payload.Mode)
		end
	end)
end

function MainMenu.Stop()
	if gui then
		gui:Destroy()
		gui = nil
	end
	for _, stop in ipairs(menuRigAnims) do
		stop()
	end
	table.clear(menuRigAnims)
	table.clear(animatedRigs)
	if MainMenu.Music then
		MainMenu.Music.Stop()
		MainMenu.Music = nil
	end
end

return MainMenu
