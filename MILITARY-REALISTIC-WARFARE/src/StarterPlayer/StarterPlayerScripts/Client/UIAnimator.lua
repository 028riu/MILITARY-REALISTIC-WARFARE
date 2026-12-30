--!nonstrict
-- ============================================================================
--  UI ANIMATOR — centralized screen/panel transitions (TweenService only).
--  Every transition respects Theme.MotionScale so "Reduce motion" works.
-- ============================================================================

local TweenService = game:GetService("TweenService")
local Theme = require(script.Parent:WaitForChild("Theme"))

local UIAnimator = {}

UIAnimator.BlurOverlay = nil

local function tween(obj, props, duration, style, direction)
	local info = TweenInfo.new(math.max(0.01, duration), style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out)
	local t = TweenService:Create(obj, info, props)
	t:Play()
	return t
end

-- Tweens an object (and its stroke) toward a transparency value.
local function applyFade(obj, value, duration)
	local props = { BackgroundTransparency = value }
	if obj:IsA("CanvasGroup") then
		props = { GroupTransparency = value }
	elseif obj:IsA("TextLabel") or obj:IsA("TextButton") or obj:IsA("TextBox") then
		props.TextTransparency = value
	elseif obj:IsA("ImageLabel") or obj:IsA("ImageButton") then
		props.ImageTransparency = value
	end
	for _, child in ipairs(obj:GetChildren()) do
		if child:IsA("UIStroke") then
			tween(child, { Transparency = value }, duration, Enum.EasingStyle.Linear)
		end
	end
	return tween(obj, props, duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
end

function UIAnimator.To(obj, props, duration, style, direction)
	return tween(obj, props, duration, style, direction)
end

-- ---------------------------------------------------------------- fading --
function UIAnimator.FadeIn(obj, duration)
	duration = duration or Theme.Duration("Normal")
	obj.Visible = true
	return applyFade(obj, 0, duration)
end

function UIAnimator.FadeOut(obj, duration)
	duration = duration or Theme.Duration("Normal")
	local t = applyFade(obj, 1, duration)
	t.Completed:Once(function()
		if obj.Parent then
			obj.Visible = false
		end
	end)
	return t
end

-- ---------------------------------------------------------------- sliding --
local DIRECTION_SIGNS = { Left = -1, Right = 1, Top = -1, Bottom = 1 }

function UIAnimator.SlideIn(obj, direction, distance, duration)
	duration = duration or Theme.Duration("Normal")
	local sign = DIRECTION_SIGNS[direction or "Right"] or 1
	local target = obj.Position
	local axis = (direction == "Top" or direction == "Bottom") and "Y" or "X"
	local offset = UDim2.fromScale(axis == "X" and sign * (distance or 1) or 0, axis == "Y" and sign * (distance or 1) or 0)
	obj.Position = target + offset
	obj.Visible = true
	UIAnimator.FadeIn(obj, duration)
	return tween(obj, { Position = target }, duration, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
end

function UIAnimator.SlideOut(obj, direction, distance, duration)
	duration = duration or Theme.Duration("Normal")
	local sign = DIRECTION_SIGNS[direction or "Right"] or 1
	local axis = (direction == "Top" or direction == "Bottom") and "Y" or "X"
	local offset = UDim2.fromScale(axis == "X" and sign * (distance or 1) or 0, axis == "Y" and sign * (distance or 1) or 0)
	UIAnimator.FadeOut(obj, duration)
	return tween(obj, { Position = obj.Position + offset }, duration, Enum.EasingStyle.Quint, Enum.EasingDirection.In)
end

-- ---------------------------------------------------------------- scaling --
local function ensureScale(obj)
	local scale = obj:FindFirstChildOfClass("UIScale")
	if not scale then
		scale = Instance.new("UIScale")
		scale.Parent = obj
	end
	return scale
end

function UIAnimator.ScaleIn(obj, from, duration)
	duration = duration or Theme.Duration("Normal")
	local scale = ensureScale(obj)
	scale.Scale = from or 0.92
	obj.Visible = true
	UIAnimator.FadeIn(obj, duration)
	return tween(scale, { Scale = 1 }, duration, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
end

function UIAnimator.ScaleOut(obj, to, duration)
	duration = duration or Theme.Duration("Normal")
	local scale = ensureScale(obj)
	UIAnimator.FadeOut(obj, duration)
	return tween(scale, { Scale = to or 0.92 }, duration, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
end

-- ---------------------------------------------------------- panel expand --
function UIAnimator.Expand(panel, duration)
	duration = duration or Theme.Duration("Normal")
	local target = panel:GetAttribute("MRW_TargetSize") or panel.Size
	panel:SetAttribute("MRW_TargetSize", target)
	panel.Size = UDim2.fromScale(target.Width.Scale, 0)
	panel.Visible = true
	UIAnimator.FadeIn(panel, duration)
	return tween(panel, { Size = target }, duration, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
end

function UIAnimator.Collapse(panel, duration)
	duration = duration or Theme.Duration("Normal")
	local target = panel:GetAttribute("MRW_TargetSize") or panel.Size
	UIAnimator.FadeOut(panel, duration)
	local t = tween(panel, { Size = UDim2.fromScale(target.Width.Scale, 0) }, duration, Enum.EasingStyle.Quint, Enum.EasingDirection.In)
	t.Completed:Once(function()
		panel.Size = target
	end)
	return t
end

-- ----------------------------------------------------- focus / blur layer --
-- True UI blur is not available in Roblox; the "blur" transition is a soft
-- dark vignette that pushes the background scene out of focus visually.
function UIAnimator.FocusTransition(on, parent)
	local overlay = UIAnimator.BlurOverlay
	if not overlay or not overlay.Parent then
		local gui = parent or Instance.new("ScreenGui")
		if not parent then
			gui.Name = "MRW_FocusOverlay"
			gui.ResetOnSpawn = false
			gui.IgnoreGuiInset = true
			gui.DisplayOrder = 4
			gui.Parent = playerGui()
		end
		overlay = Instance.new("Frame")
		overlay.Name = "FocusOverlay"
		overlay.Size = UDim2.fromScale(1, 1)
		overlay.BackgroundColor3 = Color3.fromRGB(4, 5, 6)
		overlay.BackgroundTransparency = 1
		overlay.BorderSizePixel = 0
		overlay.ZIndex = 0
		local gradient = Instance.new("UIGradient")
		gradient.Rotation = 90
		gradient.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.2),
			NumberSequenceKeypoint.new(0.5, 0.55),
			NumberSequenceKeypoint.new(1, 0.2),
		})
		gradient.Parent = overlay
		overlay.Parent = gui
		UIAnimator.BlurOverlay = overlay
	end
	if on then
		overlay.Visible = true
		return tween(overlay, { BackgroundTransparency = 0.45 }, Theme.Duration("Slow"), Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	end
	local t = tween(overlay, { BackgroundTransparency = 1 }, Theme.Duration("Normal"), Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	t.Completed:Once(function()
		overlay.Visible = false
	end)
	return t
end

function playerGui()
	local player = game:GetService("Players").LocalPlayer
	return player:WaitForChild("PlayerGui")
end

-- Shakes an object briefly (errors, impacts).
function UIAnimator.Shake(obj, magnitude, duration)
	magnitude = magnitude or 6
	duration = duration or 0.3
	local base = obj.Position
	local steps = 5
	for i = 1, steps do
		local angle = math.random() * math.pi * 2
		local decay = 1 - i / steps
		local offset = UDim2.fromOffset(math.cos(angle) * magnitude * decay, math.sin(angle) * magnitude * decay)
		task.delay((i - 1) * (duration / steps), function()
			if obj.Parent then
				tween(obj, { Position = base + offset }, duration / steps, Enum.EasingStyle.Linear)
			end
		end)
	end
	task.delay(duration, function()
		if obj.Parent then
			obj.Position = base
		end
	end)
end

return UIAnimator
