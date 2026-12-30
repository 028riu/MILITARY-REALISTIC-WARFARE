--!nonstrict
-- ============================================================================
--  CROSSHAIR & CENTER FEEDBACK — dynamic crosshair, hit confirmation,
--  damage direction arcs and the interaction prompt.
-- ============================================================================

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Theme = require(script.Parent.Parent:WaitForChild("Theme"))
local Widgets = require(script.Parent.Parent:WaitForChild("Widgets"))
local UIAnimator = require(script.Parent.Parent:WaitForChild("UIAnimator"))
local SoundManager = require(script.Parent.Parent:WaitForChild("SoundManager"))
local SettingsManager = require(script.Parent.Parent:WaitForChild("SettingsManager"))

local Crosshair = {}

local container, hitMarker, promptFrame, promptKey, promptText, lowAmmo, reloadHint, healBar, healLabel
local lines = {}
local hitTicks = {}
local dot
local spread = 0 -- 0..1 extra spread from movement/fire

local function buildLine(rotation)
	local line = Widgets.Frame(container, { BackgroundColor3 = Theme.Colors.Text, Size = UDim2.fromOffset(2, 10), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.5), Corner = 1, BackgroundTransparency = 0.1 })
	line.Rotation = rotation
	return line
end

function Crosshair.Init(parent)
	container = Instance.new("Frame")
	container.Name = "Crosshair"
	container.Size = UDim2.fromScale(1, 1)
	container.BackgroundTransparency = 1
	container.Parent = parent
	-- Four lines pointing outward from center
	for i, rotation in ipairs({ 0, 90, 180, 270 }) do
		lines[i] = buildLine(rotation)
	end
	dot = Widgets.Frame(container, { BackgroundColor3 = Theme.Colors.Text, Size = UDim2.fromOffset(3, 3), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Corner = 2, BackgroundTransparency = 0.1 })
	-- Hit marker (four diagonal ticks)
	hitMarker = Instance.new("Frame")
	hitMarker.Size = UDim2.fromScale(1, 1)
	hitMarker.BackgroundTransparency = 1
	hitMarker.Visible = false
	hitMarker.Parent = container
	local ticks = {}
	for i, rotation in ipairs({ 45, 135, 225, 315 }) do
		local holder = Instance.new("Frame")
		holder.Size = UDim2.fromScale(1, 1)
		holder.BackgroundTransparency = 1
		holder.Rotation = rotation
		holder.Parent = hitMarker
		local tick = Widgets.Frame(holder, { BackgroundColor3 = Theme.Colors.Text, Size = UDim2.fromOffset(2, 8), AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 0.5), Corner = 1 })
		table.insert(ticks, tick)
	end
	hitTicks = ticks
	-- Interaction prompt
	promptFrame = Widgets.Frame(container, { BackgroundColor3 = Theme.Colors.Panel, BackgroundTransparency = 1, Size = UDim2.fromOffset(280, 40), Position = UDim2.fromScale(0.5, 0.62), AnchorPoint = Vector2.new(0.5, 0.5), Visible = false, Stroke = true, StrokeColor = Theme.Colors.Accent })
	promptKey = Widgets.Label(promptFrame, { Text = "E", Font = Theme.Fonts.Black, TextSize = Theme.Text.Md, TextColor3 = Theme.Colors.Bg, Size = UDim2.fromOffset(24, 24), Position = UDim2.fromOffset(8, 8), TextXAlignment = Enum.TextXAlignment.Center })
	local keyBg = Widgets.Frame(promptFrame, { BackgroundColor3 = Theme.Colors.Accent, Size = UDim2.fromOffset(24, 24), Position = UDim2.fromOffset(8, 8), Corner = 3 })
	keyBg.ZIndex = promptFrame.ZIndex
	promptKey.ZIndex = keyBg.ZIndex + 1
	promptText = Widgets.Label(promptFrame, { Text = "", Font = Theme.Fonts.Body, TextSize = Theme.Text.Sm, TextColor3 = Theme.Colors.Text, Size = UDim2.new(1, -44, 1, 0), Position = UDim2.fromOffset(40, 0) })
	-- Low ammo / reload hint
	lowAmmo = Widgets.Label(container, { Text = "", Font = Theme.Fonts.Tech, TextSize = Theme.Text.Sm, TextColor3 = Theme.Colors.Warning, Size = UDim2.fromOffset(300, 16), Position = UDim2.fromScale(0.5, 0.56), AnchorPoint = Vector2.new(0.5, 0), TextXAlignment = Enum.TextXAlignment.Center, TextTransparency = 1 })
	reloadHint = Widgets.Label(container, { Text = "RELOAD", Font = Theme.Fonts.Tech, TextSize = Theme.Text.Md, TextColor3 = Theme.Colors.Danger, Size = UDim2.fromOffset(300, 16), Position = UDim2.fromScale(0.5, 0.56), AnchorPoint = Vector2.new(0.5, 0), TextXAlignment = Enum.TextXAlignment.Center, TextTransparency = 1 })
	-- Healing channel bar
	healBar = Widgets.Frame(container, { BackgroundColor3 = Theme.Colors.Panel, BackgroundTransparency = 1, Size = UDim2.fromOffset(220, 8), Position = UDim2.fromScale(0.5, 0.58), AnchorPoint = Vector2.new(0.5, 0), Visible = false, Corner = 4 })
	local healFill = Widgets.Frame(healBar, { BackgroundColor3 = Theme.Colors.Success, Size = UDim2.fromScale(0, 1), Corner = 4 })
	healBar.Fill = healFill
	healLabel = Widgets.Label(container, { Text = "APPLYING", Font = Theme.Fonts.Tech, TextSize = Theme.Text.Xs, TextColor3 = Theme.Colors.Success, Size = UDim2.fromOffset(220, 12), Position = UDim2.fromScale(0.5, 0.565), AnchorPoint = Vector2.new(0.5, 0), TextXAlignment = Enum.TextXAlignment.Center, TextTransparency = 1 })
	Crosshair.HealBar = healBar
	Crosshair.HealLabel = healLabel
	Crosshair.ApplySettings()
end

function Crosshair.ApplySettings()
	if not container then
		return
	end
	local color = Theme.CrosshairColor(SettingsManager.Get("CrosshairColor"))
	local style = SettingsManager.Get("CrosshairStyle")
	local size = SettingsManager.Get("CrosshairSize")
	local showLines = style == "cross" or style == "dynamic"
	local showDot = style == "dot" or style == "dynamic"
	for _, line in ipairs(lines) do
		line.Visible = showLines
		line.BackgroundColor3 = color
		line.Size = UDim2.fromOffset(2 * size, 10 * size)
	end
	dot.Visible = showDot
	dot.BackgroundColor3 = color
	dot.Size = UDim2.fromOffset(3 * size, 3 * size)
	Crosshair.Dynamic = style == "dynamic"
	Crosshair.Hidden = style == "none"
end

-- Per-frame: spread (0..1) widens the crosshair when moving or firing.
function Crosshair.Update(frameSpread, visible)
	if not container then
		return
	end
	container.Visible = visible and not Crosshair.Hidden
	spread = frameSpread
	local size = SettingsManager.Get("CrosshairSize")
	local gap = (6 + spread * 18) * size
	for _, line in ipairs(lines) do
		local angle = math.rad(line.Rotation)
		local offset = Vector2.new(math.sin(angle) * gap, -math.cos(angle) * gap)
		line.Position = UDim2.new(0.5, offset.X, 0.5, offset.Y)
	end
end

-- Hit confirmation: a brief marker; red and larger on elimination.
function Crosshair.HitMarker(killed, headshot)
	if not hitMarker then
		return
	end
	local color = if killed then Theme.Colors.Danger elseif headshot then Theme.Colors.AccentBright else Theme.Colors.Text
	for _, tick in ipairs(hitTicks) do
		tick.BackgroundColor3 = color
		tick.Size = UDim2.fromOffset(2, killed and 12 or 8)
	end
	hitMarker.Visible = true
	hitMarker.BackgroundTransparency = 0
	UIAnimator.To(hitMarker, { BackgroundTransparency = 1 }, 0.25)
	for _, tick in ipairs(hitTicks) do
		tick.BackgroundTransparency = 0
		UIAnimator.To(tick, { BackgroundTransparency = 1 }, 0.25)
	end
	task.delay(0.25, function()
		hitMarker.Visible = false
	end)
	SoundManager.Play("HitConfirm", if killed then 1 else 0.6)
end

function Crosshair.SetPrompt(text)
	if not promptFrame then
		return
	end
	if text then
		promptText.Text = text
		promptFrame.Visible = true
		UIAnimator.To(promptFrame, { BackgroundTransparency = 0.15 }, Theme.Duration("Fast"))
	else
		local t = UIAnimator.To(promptFrame, { BackgroundTransparency = 1 }, Theme.Duration("Fast"))
		t.Completed:Once(function()
			promptFrame.Visible = false
		end)
	end
end

function Crosshair.SetKeyLabel(key)
	if promptKey then
		promptKey.Text = key
	end
end

function Crosshair.SetAmmoHints(mag, magSize, reserve, reloading)
	if not lowAmmo then
		return
	end
	if reloading then
		reloadHint.Text = "RELOADING"
		reloadHint.TextColor3 = Theme.Colors.Accent
		reloadHint.TextTransparency = 0
		lowAmmo.TextTransparency = 1
	elseif mag == 0 and reserve == 0 then
		reloadHint.Text = "NO AMMO"
		reloadHint.TextColor3 = Theme.Colors.Danger
		reloadHint.TextTransparency = 0
		lowAmmo.TextTransparency = 1
	elseif mag <= math.max(3, math.floor(magSize * 0.2)) then
		reloadHint.TextTransparency = 1
		lowAmmo.Text = mag == 0 and "RELOAD  [R]" or "LOW AMMO"
		lowAmmo.TextTransparency = 0
	else
		lowAmmo.TextTransparency = 1
		reloadHint.TextTransparency = 1
	end
end

function Crosshair.StartHeal(duration)
	if not healBar then
		return
	end
	healBar.Visible = true
	healBar.Fill.Size = UDim2.fromScale(0, 1)
	healLabel.TextTransparency = 0
	UIAnimator.To(healBar, { BackgroundTransparency = 0.2 }, Theme.Duration("Fast"))
	UIAnimator.To(healBar.Fill, { Size = UDim2.fromScale(1, 1) }, duration, Enum.EasingStyle.Linear)
end

function Crosshair.StopHeal()
	if not healBar then
		return
	end
	UIAnimator.To(healBar, { BackgroundTransparency = 1 }, Theme.Duration("Fast"))
	UIAnimator.To(healLabel, { TextTransparency = 1 }, Theme.Duration("Fast"))
	task.delay(Theme.Duration("Fast"), function()
		healBar.Visible = false
	end)
end

return Crosshair
