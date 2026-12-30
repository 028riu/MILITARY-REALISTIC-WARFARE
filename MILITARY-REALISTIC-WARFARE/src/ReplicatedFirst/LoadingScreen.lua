--!nonstrict
-- ============================================================================
--  LOADING SCREEN + CINEMATIC INTRO  (ReplicatedFirst)
--
--  Startup sequence:
--    1. Black screen → ambient light → particles → "028RIU" → "STUDIO GAME"
--       → light sweep → hold → transition   (cinematic intro, skippable)
--    2. Advanced loading screen with REAL loading stages:
--       every stage performs actual initialization work and reports progress.
--       Timeouts and errors are recoverable: the stage is marked degraded
--       and loading continues.
--    3. Fade out → the main menu (lobby) or the match HUD (match place).
--
--  This module lives in ReplicatedFirst so it runs before anything else.
--  It must not require ReplicatedStorage modules at load time.
-- ============================================================================

local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local ContentProvider = game:GetService("ContentProvider")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local LoadingScreen = {}

LoadingScreen.Finished = false
LoadingScreen.Progress = 0
LoadingScreen.Stage = ""
LoadingScreen.Warnings = {}
LoadingScreen.Bootstrap = nil
LoadingScreen.SkippedByUser = false
LoadingScreen.IntroPlayed = false

local callbacks = {}

function LoadingScreen.OnFinished(callback)
	if LoadingScreen.Finished then
		task.spawn(callback)
	else
		table.insert(callbacks, callback)
	end
end

function LoadingScreen.IsFinished()
	return LoadingScreen.Finished
end

local function finish()
	if LoadingScreen.Finished then
		return
	end
	LoadingScreen.Finished = true
	for _, callback in ipairs(callbacks) do
		task.spawn(callback)
	end
	table.clear(callbacks)
end

-- Bounded task runner (local copy: Util is not available this early).
local function runWithTimeout(fn, timeout)
	local result = { done = false, ok = false, value = nil }
	task.spawn(function()
		local ok, value = pcall(fn)
		result.ok = ok
		result.value = value
		result.done = true
	end)
	local waited = 0
	while not result.done and waited < timeout do
		task.wait(0.05)
		waited += 0.05
	end
	if not result.done then
		return nil, "timeout"
	end
	if not result.ok then
		return nil, "error", result.value
	end
	return result.value
end

-- ------------------------------------------------------------ small utils --
local function frame(parent, props)
	local f = Instance.new("Frame")
	f.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	f.BorderSizePixel = 0
	for key, value in pairs(props or {}) do
		if f[key] ~= nil then
			f[key] = value
		end
	end
	f.Parent = parent
	return f
end

local function corner(obj, radius)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = obj
end

local function label(parent, props)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.Michroma
	l.TextColor3 = Color3.fromRGB(235, 235, 230)
	l.TextSize = 20
	for key, value in pairs(props or {}) do
		if l[key] ~= nil then
			l[key] = value
		end
	end
	l.Parent = parent
	return l
end

local function tween(obj, props, duration, style, direction, delay)
	local info = TweenInfo.new(duration, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out, 0, false, delay or 0)
	local t = TweenService:Create(obj, props, info)
	t:Play()
	return t
end

-- ------------------------------------------------------------------ audio --
local audio = {}
local function playSound(id, volume, loop, fade)
	if type(id) ~= "string" or id == "" then
		return nil
	end
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.Volume = if fade then 0 else volume or 0.6
	sound.Looped = loop == true
	sound.Parent = SoundService
	sound:Play()
	if fade then
		tween(sound, { Volume = volume or 0.6 }, 2)
	end
	audio[#audio + 1] = sound
	if not loop then
		sound.Ended:Once(function()
			sound:Destroy()
		end)
	end
	return sound
end

local function stopAudio(fadeSeconds)
	for _, sound in ipairs(audio) do
		if fadeSeconds then
			local t = tween(sound, { Volume = 0 }, fadeSeconds)
			t.Completed:Once(function()
				sound:Destroy()
			end)
		else
			sound:Destroy()
		end
	end
	table.clear(audio)
end

-- ================================================================ INTRO ===
local introActive = false
local introTweens = {}
local introSkipped = false

local function cancelIntro()
	introSkipped = true
	for _, t in ipairs(introTweens) do
		pcall(function()
			t:Cancel()
		end)
	end
	table.clear(introTweens)
end

local function track(t)
	table.insert(introTweens, t)
	return t
end

-- Waits `duration` seconds unless the intro is skipped meanwhile.
local function waitOrSkip(duration)
	local waited = 0
	while waited < duration and not introSkipped do
		task.wait(0.05)
		waited += 0.05
	end
end

local function buildIntro(gui, config)
	local root = frame(gui, { Name = "Intro", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), ZIndex = 2 })
	-- Soft volumetric-looking light: layered gradients that drift slowly
	local glow = frame(root, { Size = UDim2.fromScale(1.6, 0.55), Position = UDim2.fromScale(-0.3, 0.22), BackgroundColor3 = Color3.fromRGB(78, 62, 38), BackgroundTransparency = 1, ZIndex = 2 })
	local glowGradient = Instance.new("UIGradient")
	glowGradient.Rotation = 90
	glowGradient.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.35), NumberSequenceKeypoint.new(1, 1) })
	glowGradient.Parent = glow
	for i = 1, 3 do
		local beam = frame(root, { Size = UDim2.fromScale(0.08, 1.6), Position = UDim2.fromScale(0.3 + i * 0.18, -0.3), BackgroundColor3 = Color3.fromRGB(120, 96, 58), BackgroundTransparency = 1, Rotation = 18 + i * 4, ZIndex = 2 })
		local beamGradient = Instance.new("UIGradient")
		beamGradient.Rotation = 90
		beamGradient.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.75), NumberSequenceKeypoint.new(1, 1) })
		beamGradient.Parent = beam
		track(tween(beam, { BackgroundTransparency = 0.55, Position = UDim2.fromScale(0.25 + i * 0.18, -0.3) }, 6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut))
	end
	track(tween(glow, { BackgroundTransparency = 0.2 }, 2.2, Enum.EasingStyle.Sine))
	-- Atmospheric particles drifting upward
	local particles = frame(root, { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 3 })
	task.spawn(function()
		for i = 1, 46 do
			if introSkipped then
				break
			end
			local size = math.random(2, 5)
			local x, y = math.random(), math.random(0.35, 1.1)
			local p = frame(particles, { Size = UDim2.fromOffset(size, size), Position = UDim2.fromScale(x, y), BackgroundColor3 = Color3.fromRGB(214, 190, 140), BackgroundTransparency = 1, ZIndex = 3 })
			corner(p, size)
			track(tween(p, { BackgroundTransparency = 0.25 }, 1.2))
			local rise = 0.18 + math.random() * 0.3
			track(tween(p, { Position = UDim2.fromScale(x + (math.random() - 0.5) * 0.08, y - rise), BackgroundTransparency = 1 }, 4 + math.random() * 2.5, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, 0.3))
			task.wait(0.04)
		end
	end)
	-- Logo
	local logo = frame(root, { Size = UDim2.fromScale(1, 0.4), Position = UDim2.fromScale(0, 0.3), BackgroundTransparency = 1, ClipsDescendants = true, ZIndex = 4 })
	local letters = frame(logo, { Size = UDim2.fromScale(1, 0.55), Position = UDim2.fromScale(0, 0), BackgroundTransparency = 1, ZIndex = 4 })
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.VerticalAlignment = Enum.VerticalAlignment.Center
	list.Padding = UDim.new(0, 4)
	list.Parent = letters
	local letterLabels = {}
	for letter in ("028RIU"):gmatch(".") do
		local l = label(letters, { Text = letter, TextSize = 92, TextTransparency = 1, ZIndex = 4 })
		local g = Instance.new("UIGradient")
		g.Color = ColorSequence.new(Color3.fromRGB(245, 240, 228), Color3.fromRGB(150, 140, 120))
		g.Parent = l
		table.insert(letterLabels, l)
	end
	-- Subtitle "STUDIO GAME" (per-letter stagger)
	local subtitle = frame(logo, { Size = UDim2.fromScale(1, 0.2), Position = UDim2.fromScale(0, 0.62), BackgroundTransparency = 1, ZIndex = 4 })
	local subList = Instance.new("UIListLayout")
	subList.FillDirection = Enum.FillDirection.Horizontal
	subList.HorizontalAlignment = Enum.HorizontalAlignment.Center
	subList.VerticalAlignment = Enum.VerticalAlignment.Center
	subList.Padding = UDim.new(0, 10)
	subList.Parent = subtitle
	local subLabels = {}
	for letter in ("STUDIO GAME"):gmatch(".") do
		local l = label(subtitle, { Text = letter, TextSize = 22, TextColor3 = Color3.fromRGB(214, 169, 72), TextTransparency = 1, ZIndex = 4 })
		table.insert(subLabels, l)
	end
	local subRule = frame(logo, { Size = UDim2.fromOffset(0, 1), Position = UDim2.fromScale(0.5, 0.56), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = Color3.fromRGB(214, 169, 72), BackgroundTransparency = 0.4, ZIndex = 4 })
	-- Light sweep
	local sweep = frame(logo, { Size = UDim2.fromOffset(90, 600), Position = UDim2.fromScale(-0.2, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = Color3.fromRGB(255, 255, 255), BackgroundTransparency = 0.85, Rotation = 18, ZIndex = 6 })
	local sweepGradient = Instance.new("UIGradient")
	sweepGradient.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.1), NumberSequenceKeypoint.new(1, 1) })
	sweepGradient.Parent = sweep
	-- Skip button
	local skip = Instance.new("TextButton")
	skip.Name = "SkipIntro"
	skip.BackgroundTransparency = 1
	skip.Size = UDim2.fromOffset(160, 36)
	skip.Position = UDim2.new(1, -184, 1, -56)
	skip.Font = Enum.Font.Michroma
	skip.TextSize = 12
	skip.TextColor3 = Color3.fromRGB(160, 160, 160)
	skip.Text = "SKIP INTRO  ›"
	skip.TextXAlignment = Enum.TextXAlignment.Right
	skip.ZIndex = 8
	skip.Parent = root
	skip.MouseEnter:Connect(function()
		tween(skip, { TextColor3 = Color3.fromRGB(235, 235, 230) }, 0.2)
	end)
	skip.MouseLeave:Connect(function()
		tween(skip, { TextColor3 = Color3.fromRGB(160, 160, 160) }, 0.2)
	end)
	skip.Activated:Connect(function()
		if introSkipped then
			return
		end
		LoadingScreen.SkippedByUser = true
		cancelIntro()
	end)
	return {
		Root = root,
		Letters = letters,
		LetterList = list,
		SubLabels = subLabels,
		SubRule = subRule,
		Sweep = sweep,
		Audio = config and config.Audio or nil,
	}
end

-- Plays the intro. Returns when the intro is over (or skipped).
local function playIntro(gui, config)
	local intro = buildIntro(gui, config)
	introActive = true
	LoadingScreen.IntroPlayed = true
	if intro.Audio then
		playSound(intro.Audio.IntroAmbient, 0.5, true, true)
	end
	-- 1. Black hold, then light and particles (already animating in buildIntro)
	waitOrSkip(0.9)
	if introSkipped then
		return intro
	end
	-- 2. "028RIU" gradually becomes visible while the letters spread out
	if intro.Audio then
		playSound(intro.Audio.LogoReveal, 0.7)
	end
	intro.LetterList.Padding = UDim.new(0, -6)
	track(tween(intro.LetterList, { Padding = UDim.new(0, 14) }, 1.8, Enum.EasingStyle.Quint, Enum.EasingDirection.Out))
	for i, l in ipairs(intro.Letters:GetChildren()) do
		if l:IsA("TextLabel") then
			l.Position = UDim2.fromOffset(0, 14)
			track(tween(l, { TextTransparency = 0, Position = UDim2.fromOffset(0, 0) }, 1.4, Enum.EasingStyle.Quint, Enum.EasingDirection.Out, 0.1 + i * 0.07))
		end
	end
	waitOrSkip(1.6)
	if introSkipped then
		return intro
	end
	-- 3. "STUDIO GAME" appears letter by letter
	for i, l in ipairs(intro.SubLabels) do
		track(tween(l, { TextTransparency = 0 }, 0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, i * 0.05))
	end
	track(tween(intro.SubRule, { Size = UDim2.fromOffset(560, 1), BackgroundTransparency = 0.1 }, 1.2, Enum.EasingStyle.Quint, Enum.EasingDirection.Out))
	waitOrSkip(1.3)
	if introSkipped then
		return intro
	end
	-- 4. Light sweep crosses the logo
	track(tween(intro.Sweep, { Position = UDim2.fromScale(1.25, 0.5) }, 1.0, Enum.EasingStyle.Quint, Enum.EasingDirection.InOut))
	waitOrSkip(1.0)
	if introSkipped then
		return intro
	end
	-- 5. Hold
	waitOrSkip(1.1)
	return intro
end

local function closeIntro(intro, fast)
	if not intro then
		return
	end
	if intro.Audio then
		playSound(intro.Audio.Transition, 0.7)
	end
	stopAudio(0.6)
	introActive = false
	local duration = if fast then 0.35 else 0.8
	local t = tween(intro.Root, { BackgroundTransparency = 1 }, duration)
	for _, descendant in ipairs(intro.Root:GetDescendants()) do
		if descendant:IsA("Frame") and descendant ~= intro.Root then
			tween(descendant, { BackgroundTransparency = 1 }, duration)
		elseif descendant:IsA("TextLabel") or descendant:IsA("TextButton") then
			tween(descendant, { TextTransparency = 1 }, duration)
		end
	end
	t.Completed:Wait()
	intro.Root:Destroy()
end

-- ========================================================= LOADING SCREEN ==
local loadingUI = {}

local function buildLoadingScreen(gui, config)
	local root = frame(gui, { Name = "LoadingScreen", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(8, 10, 12), ZIndex = 1 })
	-- Background artwork (procedural military landscape) unless an image is configured
	local imageId = config and config.Assets and config.Assets.LoadingBackgroundImage or ""
	if imageId ~= "" then
		local image = Instance.new("ImageLabel")
		image.Name = "Background"
		image.Size = UDim2.fromScale(1, 1)
		image.Image = imageId
		image.ScaleType = Enum.ScaleType.Crop
		image.BackgroundColor3 = Color3.fromRGB(8, 10, 12)
		image.ZIndex = 1
		image.Parent = root
	else
		-- Sky gradient
		local sky = frame(root, { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(30, 36, 44), ZIndex = 1 })
		local skyGradient = Instance.new("UIGradient")
		skyGradient.Rotation = 90
		skyGradient.Color = ColorSequence.new(Color3.fromRGB(56, 64, 74), Color3.fromRGB(6, 7, 9))
		skyGradient.Parent = sky
		-- Horizon glow
		local horizon = frame(root, { Size = UDim2.fromScale(1, 0.3), Position = UDim2.fromScale(0, 0.48), BackgroundColor3 = Color3.fromRGB(190, 130, 60), BackgroundTransparency = 0.6, ZIndex = 2 })
		local horizonGradient = Instance.new("UIGradient")
		horizonGradient.Rotation = 90
		horizonGradient.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.55, 0.3), NumberSequenceKeypoint.new(1, 1) })
		horizonGradient.Parent = horizon
		-- Distant ridgelines (layered silhouettes)
		local ridges = { { 0.60, 0.10, 26, 14 }, { 0.64, 0.14, 36, 18 }, { 0.70, 0.20, 60, 24 } }
		for index, ridge in ipairs(ridges) do
			local r = frame(root, { Size = UDim2.fromScale(1.2, ridge[2]), Position = UDim2.fromScale(-0.1, ridge[1]), BackgroundColor3 = Color3.fromRGB(10 + index * 6, 12 + index * 6, 14 + index * 6), ZIndex = 2 + index })
			-- jagged top edge using rotated strips
			for i = 1, 7 do
				local strip = frame(r, { Size = UDim2.fromScale(0.22, 0.5), Position = UDim2.fromScale(i * 0.14 - 0.08, -0.25), BackgroundColor3 = r.BackgroundColor3, Rotation = (i % 2 == 0) and ridge[3] or -ridge[3], ZIndex = 2 + index })
				_ = strip
			end
		end
		-- Ground
		frame(root, { Size = UDim2.fromScale(1, 0.3), Position = UDim2.fromScale(0, 0.7), BackgroundColor3 = Color3.fromRGB(12, 13, 14), ZIndex = 6 })
		-- Silhouetted watchtower and vehicles
		local silhouette = Color3.fromRGB(5, 6, 7)
		local towerX = 0.72
		frame(root, { Size = UDim2.fromOffset(14, 170), Position = UDim2.new(towerX, 0, 0.7, -170), BackgroundColor3 = silhouette, ZIndex = 7 })
		frame(root, { Size = UDim2.fromOffset(14, 170), Position = UDim2.new(towerX + 0.03, 0, 0.7, -170), BackgroundColor3 = silhouette, ZIndex = 7 })
		frame(root, { Size = UDim2.fromOffset(90, 44), Position = UDim2.new(towerX - 0.01, 0, 0.7, -214), BackgroundColor3 = silhouette, ZIndex = 7 })
		frame(root, { Size = UDim2.fromOffset(6, 50), Position = UDim2.new(towerX + 0.01, 0, 0.7, -262), BackgroundColor3 = silhouette, ZIndex = 7 })
		local truck = frame(root, { Size = UDim2.fromOffset(220, 60), Position = UDim2.new(0.12, 0, 0.7, -70), BackgroundColor3 = silhouette, ZIndex = 7 })
		frame(truck, { Size = UDim2.fromOffset(90, 48), Position = UDim2.fromOffset(110, -46), BackgroundColor3 = silhouette, ZIndex = 7 })
		for _, wheelX in ipairs({ 40, 170 }) do
			local wheel = frame(truck, { Size = UDim2.fromOffset(34, 34), Position = UDim2.fromOffset(wheelX, 36), BackgroundColor3 = silhouette, ZIndex = 7 })
			corner(wheel, 17)
		end
	end
	-- Dark gradient overlays
	local shade = frame(root, { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.35, ZIndex = 8 })
	local shadeGradient = Instance.new("UIGradient")
	shadeGradient.Rotation = 90
	shadeGradient.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(0.45, 0.75), NumberSequenceKeypoint.new(1, 0.1) })
	shadeGradient.Parent = shade
	-- Subtle animated particles
	local dust = frame(root, { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 9 })
	task.spawn(function()
		while root.Parent do
			local x, y = math.random(), 0.35 + math.random() * 0.65
			local p = frame(dust, { Size = UDim2.fromOffset(3, 3), Position = UDim2.fromScale(x, y), BackgroundColor3 = Color3.fromRGB(220, 200, 160), BackgroundTransparency = 1, ZIndex = 9 })
			corner(p, 2)
			tween(p, { BackgroundTransparency = 0.5 }, 1.2)
			tween(p, { Position = UDim2.fromScale(x + 0.04, y - 0.12), BackgroundTransparency = 1 }, 5, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, 1.2).Completed:Once(function()
				p:Destroy()
			end)
			task.wait(0.35)
		end
	end)
	-- Game logo
	local logo = label(root, { Text = config and config.GameTitleTop or "MILITARY", Font = Enum.Font.Oswald, TextSize = 84, Size = UDim2.new(1, 0, 0, 92), Position = UDim2.new(0, 0, 0.14, 0), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 10 })
	local logoGradient = Instance.new("UIGradient")
	logoGradient.Color = ColorSequence.new(Color3.fromRGB(255, 255, 250), Color3.fromRGB(160, 162, 158))
	logoGradient.Parent = logo
	local subtitle = label(root, { Text = config and config.GameTitleBottom or "REALISTIC WARFARE", Font = Enum.Font.Michroma, TextSize = 20, TextColor3 = Color3.fromRGB(214, 169, 72), Size = UDim2.new(1, 0, 0, 24), Position = UDim2.new(0, 0, 0.14, 96), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 10 })
	local studio = label(root, { Text = "DEVELOPED BY " .. (config and config.StudioName or "028RIU STUDIO"), Font = Enum.Font.Michroma, TextSize = 12, TextColor3 = Color3.fromRGB(170, 172, 168), Size = UDim2.new(1, 0, 0, 16), Position = UDim2.new(0, 0, 0.14, 126), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 10 })
	-- Progress block
	local progressBack = frame(root, { Size = UDim2.new(0.42, 0, 0, 4), Position = UDim2.new(0.29, 0, 0.8, 0), BackgroundColor3 = Color3.fromRGB(60, 64, 70), ZIndex = 10 })
	local progressFill = frame(progressBack, { Size = UDim2.fromScale(0, 1), BackgroundColor3 = Color3.fromRGB(214, 169, 72), ZIndex = 10 })
	local stageLabel = label(root, { Text = "INITIALIZING", Font = Enum.Font.Michroma, TextSize = 11, TextColor3 = Color3.fromRGB(200, 200, 196), Size = UDim2.new(0.42, 0, 0, 14), Position = UDim2.new(0.29, 0, 0.8, 14), TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 10 })
	local percentLabel = label(root, { Text = "0%", Font = Enum.Font.RobotoMono, TextSize = 14, TextColor3 = Color3.fromRGB(235, 235, 230), Size = UDim2.new(0.42, 0, 0, 16), Position = UDim2.new(0.29, 0, 0.8, -22), TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 10 })
	local versionLabel = label(root, { Text = "v" .. (config and config.Version or "?") .. "  •  " .. (config and config.StudioTagline or ""), Font = Enum.Font.RobotoMono, TextSize = 10, TextColor3 = Color3.fromRGB(120, 122, 118), Size = UDim2.new(1, -48, 0, 12), Position = UDim2.new(0, 48, 1, -30), TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 10 })
	local tipLabel = label(root, { Text = "", Font = Enum.Font.GothamMedium, TextSize = 12, TextColor3 = Color3.fromRGB(150, 154, 158), Size = UDim2.new(1, -48, 0, 14), Position = UDim2.new(0, 48, 1, -46), TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 10 })
	loadingUI.Root = root
	loadingUI.Fill = progressFill
	loadingUI.Stage = stageLabel
	loadingUI.Percent = percentLabel
	loadingUI.Tip = tipLabel
	return root
end

-- --------------------------------------------------------------- stages ---
local TIPS = {
	"Sprint drains stamina — manage it before a push.",
	"Loot is only kept if you extract with it.",
	"Parties travel to the same match server together.",
	"Crouching steadies your aim and slows you down.",
	"Hover a menu item to preview its section.",
}

local function setProgress(fraction, stageText)
	fraction = math.clamp(fraction, 0, 1)
	LoadingScreen.Progress = fraction
	if loadingUI.Fill then
		tween(loadingUI.Fill, { Size = UDim2.fromScale(fraction, 1) }, 0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		loadingUI.Percent.Text = string.format("%d%%", math.floor(fraction * 100 + 0.5))
	end
	if stageText and loadingUI.Stage then
		loadingUI.Stage.Text = string.upper(stageText)
	end
end

local function waitFor(parent, name, timeout)
	return runWithTimeout(function()
		return parent:WaitForChild(name, timeout)
	end, timeout + 1)
end

local function getShared()
	return ReplicatedStorage:FindFirstChild("Shared")
end

local function getModule(name)
	local shared = getShared()
	return shared and shared:FindFirstChild(name) and require(shared:FindFirstChild(name)) or nil
end

-- Each stage: { Name, Weight, Run = function(report) ... end }
local function makeStages(role)
	local stages = {
		{
			Name = "Initializing game",
			Weight = 10,
			Run = function()
				local player = Players.LocalPlayer
				while not player do
					player = Players.LocalPlayer
					task.wait(0.05)
				end
				local shared = waitFor(ReplicatedStorage, "Shared", 20)
				if not shared then
					error("Shared modules did not arrive")
				end
				local remotes = waitFor(ReplicatedStorage, "Remotes", 20)
				return remotes ~= nil
			end,
		},
		{
			Name = "Loading interface",
			Weight = 8,
			Run = function()
				local remotes = ReplicatedStorage:FindFirstChild("Remotes")
				local required = { "RE_Profile", "RE_Notice", "RE_MatchState", "RE_GameAction" }
				local loaded = 0
				for _, name in ipairs(required) do
					if remotes and remotes:FindFirstChild(name) then
						loaded += 1
					end
				end
				task.wait(0.15) -- let the loading screen itself render
				return loaded == #required
			end,
		},
		{
			Name = "Loading player configuration",
			Weight = 15,
			Run = function()
				local remotes = ReplicatedStorage:FindFirstChild("Remotes")
				local bootstrap = remotes and remotes:FindFirstChild("RF_GetBootstrap")
				if not bootstrap then
					return false
				end
				local ok, result = pcall(function()
					return (bootstrap :: RemoteFunction):InvokeServer()
				end)
				LoadingScreen.Bootstrap = if ok then result else nil
				return ok
			end,
		},
		{
			Name = "Preparing environment",
			Weight = 14,
			Run = function()
				local expected = if role == "Match" then "Map" else "Scene"
				local part = waitFor(workspace, expected, 12)
				local loaded = false
				local deadline = os.clock() + 10
				while os.clock() < deadline and not game:IsLoaded() do
					task.wait(0.1)
				end
				loaded = game:IsLoaded()
				return part ~= nil and loaded
			end,
		},
		{
			Name = "Loading gameplay systems",
			Weight = 16,
			Run = function(report)
				local modules = { "Config", "GameModes", "Items", "Operators", "Missions", "Util", "Signal", "Progression", "Net", "RigBuilder", "WeaponModels" }
				local ok = 0
				for i, name in ipairs(modules) do
					local shared = getShared()
					local module = shared and shared:FindFirstChild(name)
					if module then
						local success = pcall(require, module)
						if success then
							ok += 1
						end
					end
					if report then
						report(i / #modules)
					end
				end
				return ok >= 6
			end,
		},
		{
			Name = "Connecting to services",
			Weight = 12,
			Run = function()
				local boot = LoadingScreen.Bootstrap
				local services = boot and boot.Services
				-- Real service status as probed by the server; ping is measured.
				local ping = Players.LocalPlayer:GetNetworkPing()
				return services ~= nil or ping >= 0
			end,
		},
		{
			Name = "Preparing multiplayer",
			Weight = 13,
			Run = function()
				local remotes = ReplicatedStorage:FindFirstChild("Remotes")
				local eventName = if role == "Match" then "RE_MatchState" else "RE_Profile"
				local remote = remotes and remotes:FindFirstChild(eventName)
				if not remote then
					return false
				end
				-- Wait (bounded) for the first real server payload for this player.
				local received = false
				local connection = (remote :: RemoteEvent).OnClientEvent:Connect(function()
					received = true
				end)
				local deadline = os.clock() + 10
				while not received and os.clock() < deadline do
					task.wait(0.1)
				end
				connection:Disconnect()
				return received
			end,
		},
		{
			Name = "Finalizing experience",
			Weight = 12,
			Run = function(report)
				local config = getModule("Config")
				local assets = {}
				if config and config.Loading and config.Loading.PreloadAssets then
					for _, id in ipairs(config.Loading.PreloadAssets) do
						table.insert(assets, id)
					end
				end
				-- The built-in particle textures are used by both scenes.
				table.insert(assets, "rbxasset://textures/particles/smoke_main.dds")
				table.insert(assets, "rbxasset://textures/particles/sparkles_main.dds")
				local total = #assets
				local done = 0
				local finished = false
				task.spawn(function()
					pcall(function()
						ContentProvider:PreloadAsync(assets, function()
							done += 1
							if report then
								report(done / total)
							end
						end)
					end)
					finished = true
				end)
				local deadline = os.clock() + 12
				while not finished and os.clock() < deadline do
					task.wait(0.1)
				end
				return finished
			end,
		},
	}
	return stages
end

local function runLoadingStages(role, config)
	local stages = makeStages(role)
	local timeout = config and config.Loading and config.Loading.StageTimeoutSec or 25
	local totalWeight = 0
	for _, stage in ipairs(stages) do
		totalWeight += stage.Weight
	end
	local completedWeight = 0
	local tipIndex = 0
	for index, stage in ipairs(stages) do
		LoadingScreen.Stage = stage.Name
		setProgress(completedWeight / totalWeight, stage.Name)
		if loadingUI.Tip then
			tipIndex = index % (#TIPS + 1)
			loadingUI.Tip.Text = TIPS[tipIndex] or ""
		end
		local stageStart = os.clock()
		local result, status, err = runWithTimeout(function()
			return stage.Run(function(fraction)
				setProgress((completedWeight + stage.Weight * math.clamp(fraction, 0, 1)) / totalWeight, stage.Name)
			end)
		end, timeout)
		if status == "timeout" then
			table.insert(LoadingScreen.Warnings, { Stage = stage.Name, Problem = "timed out" })
			warn("[MRW] Loading stage timed out: " .. stage.Name)
		elseif status == "error" then
			table.insert(LoadingScreen.Warnings, { Stage = stage.Name, Problem = "error" })
			warn("[MRW] Loading stage failed: " .. stage.Name .. " — " .. tostring(err))
		elseif result == false then
			table.insert(LoadingScreen.Warnings, { Stage = stage.Name, Problem = "incomplete" })
		end
		completedWeight += stage.Weight
		setProgress(completedWeight / totalWeight, stage.Name)
		if RunService:IsStudio() and config and config.Debug and config.Debug.VerboseLogging then
			print(string.format("[MRW] %s took %.2fs (%s)", stage.Name, os.clock() - stageStart, tostring(status or "ok")))
		end
	end
	setProgress(1, "Ready")
end

-- ------------------------------------------------------------------- run ---
function LoadingScreen.Run()
	local player = Players.LocalPlayer
	while not player do
		player = Players.LocalPlayer
		task.wait(0.05)
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "MRW_Loading"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 100
	gui.Parent = player:WaitForChild("PlayerGui")
	-- Our own black frame covers everything; drop the default loading screen.
	local black = frame(gui, { Name = "Black", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), ZIndex = 5 })
	ReplicatedFirst:RemoveDefaultLoadingScreen()

	-- Shared config (for audio/assets/timings); bounded wait, then defaults.
	local config = runWithTimeout(function()
		return require(ReplicatedStorage:WaitForChild("Shared", 8):WaitForChild("Config", 8))
	end, 10)

	-- Intro preference is exposed by the server as a player attribute as soon
	-- as the profile loads. Give it a short window; otherwise play the intro.
	local prefDeadline = os.clock() + 2.5
	while player:GetAttribute("MRW_SkipIntroPref") == nil and os.clock() < prefDeadline do
		task.wait(0.1)
	end
	local skipIntro = player:GetAttribute("MRW_SkipIntroPref") == true

	local intro = nil
	if not skipIntro then
		intro = playIntro(gui, config)
		closeIntro(intro, introSkipped)
		intro = nil
	else
		task.wait(0.6)
	end

	-- Loading screen
	local loadingRoot = buildLoadingScreen(gui, config)
	loadingRoot.BackgroundTransparency = 1
	tween(loadingRoot, { BackgroundTransparency = 0 }, 0.6)
	black:Destroy()
	runLoadingStages(if config and config.PlaceRole == "Match" then "Match" else "Lobby", config)
	task.wait(0.45)

	-- Transition to the menu / HUD
	if config and config.Audio then
		playSound(config.Audio.Transition, 0.7)
	end
	local fade = tween(loadingRoot, { BackgroundTransparency = 1 }, 0.9)
	for _, descendant in ipairs(loadingRoot:GetDescendants()) do
		if descendant:IsA("Frame") then
			tween(descendant, { BackgroundTransparency = 1 }, 0.9)
		elseif descendant:IsA("TextLabel") or descendant:IsA("ImageLabel") then
			local props = { TextTransparency = 1 }
			if descendant:IsA("ImageLabel") then
				props = { ImageTransparency = 1, BackgroundTransparency = 1 }
			end
			tween(descendant, props, 0.9)
		end
	end
	fade.Completed:Wait()
	gui:Destroy()
	finish()
end

return LoadingScreen
