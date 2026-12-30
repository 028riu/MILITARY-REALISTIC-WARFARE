--!nonstrict
-- ============================================================================
--  WIDGETS — animated UI components built in code (no default Roblox styling).
--  Buttons implement: hover, press, focus (gamepad), disabled, loading,
--  smooth TweenService transitions and sound feedback.
-- ============================================================================

local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Theme = require(script.Parent:WaitForChild("Theme"))
local UIAnimator = require(script.Parent:WaitForChild("UIAnimator"))
local SoundManager = require(script.Parent:WaitForChild("SoundManager"))

local Widgets = {}
Widgets.InterfaceEffects = true -- scaled by settings ("Interface quality")

local function corner(obj, radius)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius or Theme.Radius)
	c.Parent = obj
	return c
end

local function stroke(obj, color, thickness, transparency)
	local s = Instance.new("UIStroke")
	s.Color = color or Theme.Colors.Border
	s.Thickness = thickness or 1
	s.Transparency = transparency or 0.2
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = obj
	return s
end

local function applyProps(obj, props)
	for key, value in pairs(props) do
		if key ~= "Parent" and key ~= "Corner" and key ~= "Stroke" and obj[key] ~= nil then
			obj[key] = value
		end
	end
end

-- ------------------------------------------------------------ primitives --
function Widgets.Frame(parent, props)
	local frame = Instance.new("Frame")
	frame.BackgroundColor3 = Theme.Colors.Panel
	frame.BorderSizePixel = 0
	applyProps(frame, props)
	corner(frame, props and props.Corner)
	if props and props.Stroke then
		stroke(frame, props.StrokeColor, props.StrokeThickness, props.StrokeTransparency)
	end
	frame.Parent = parent
	return frame
end

function Widgets.Label(parent, props)
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Font = Theme.Fonts.Body
	label.TextSize = Theme.Text.Md
	label.TextColor3 = Theme.Colors.Text
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.RichText = props and props.RichText or false
	applyProps(label, props)
	label.Parent = parent
	return label
end

function Widgets.Divider(parent, props)
	local bar = Widgets.Frame(parent, {
		BackgroundColor3 = Theme.Colors.Border,
		Size = UDim2.new(1, 0, 0, 1),
		BackgroundTransparency = 0.3,
	})
	applyProps(bar, props)
	return bar
end

function Widgets.Tag(parent, text, color)
	local tag = Widgets.Frame(parent, {
		BackgroundColor3 = color or Theme.Colors.Accent,
		AutomaticSize = Enum.AutomaticSize.XY,
		Size = UDim2.fromOffset(0, 0),
	})
	local label = Widgets.Label(tag, {
		Text = text,
		Font = Theme.Fonts.Bold,
		TextSize = Theme.Text.Xs,
		TextColor3 = Theme.Colors.Bg,
		Size = UDim2.fromOffset(0, 0),
		AutomaticSize = Enum.AutomaticSize.XY,
	})
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 6)
	pad.PaddingRight = UDim.new(0, 6)
	pad.PaddingTop = UDim.new(0, 2)
	pad.PaddingBottom = UDim.new(0, 2)
	pad.Parent = tag
	return tag, label
end

function Widgets.Padding(obj, left, top, right, bottom)
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, left or Theme.Padding)
	pad.PaddingTop = UDim.new(0, top or Theme.Padding)
	pad.PaddingRight = UDim.new(0, right or left or Theme.Padding)
	pad.PaddingBottom = UDim.new(0, bottom or top or Theme.Padding)
	pad.Parent = obj
	return pad
end

function Widgets.List(obj, vertical, gap)
	local list = Instance.new("UIListLayout")
	list.FillDirection = vertical and Enum.FillDirection.Vertical or Enum.FillDirection.Horizontal
	list.Padding = UDim.new(0, gap or 8)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.HorizontalAlignment = Enum.HorizontalAlignment.Left
	list.VerticalAlignment = Enum.VerticalAlignment.Top
	list.Parent = obj
	return list
end

function Widgets.ScrollFrame(parent, props)
	local scroll = Instance.new("ScrollingFrame")
	scroll.BackgroundColor3 = Theme.Colors.Panel
	scroll.BackgroundTransparency = props and props.BackgroundTransparency or 0
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 4
	scroll.ScrollBarImageColor3 = Theme.Colors.BorderLight
	scroll.CanvasSize = UDim2.fromScale(0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.ElasticBehavior = Enum.ElasticBehavior.WhenScrollable
	applyProps(scroll, props)
	corner(scroll)
	scroll.Parent = parent
	return scroll
end

-- --------------------------------------------------------------- spinner --
function Widgets.Spinner(parent, size)
	local container = Instance.new("Frame")
	container.BackgroundTransparency = 1
	container.Size = UDim2.fromOffset(size or 16, size or 16)
	container.Parent = parent
	local arc = Instance.new("Frame")
	arc.Size = UDim2.fromScale(1, 1)
	arc.BackgroundColor3 = Theme.Colors.Accent
	arc.BorderSizePixel = 0
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(1, 0)
	c.Parent = arc
	local mask = Instance.new("Frame")
	mask.AnchorPoint = Vector2.new(0.5, 0.5)
	mask.Position = UDim2.fromScale(0.5, 0.5)
	mask.Size = UDim2.fromScale(0.6, 0.6)
	mask.BackgroundColor3 = Theme.Colors.Panel
	local mc = Instance.new("UICorner")
	mc.CornerRadius = UDim.new(1, 0)
	mc.Parent = mask
	mask.Parent = arc
	arc.Parent = container
	local running = true
	task.spawn(function()
		while running and container.Parent do
			local t = TweenService:Create(container, TweenInfo.new(0.9, Enum.EasingStyle.Linear), { Rotation = container.Rotation + 360 })
			t:Play()
			t.Completed:Wait()
		end
	end)
	return container, function()
		running = false
		container:Destroy()
	end
end

-- ---------------------------------------------------------------- buttons --
local BUTTON_STYLES = {
	primary = { Background = "Accent", Text = "Bg", Border = "Accent" },
	ghost = { Background = "Panel", Text = "Text", Border = "Border" },
	nav = { Background = "Panel", Text = "Text", Border = "Border" },
	danger = { Background = "Danger", Text = "Text", Border = "Danger" },
	quiet = { Background = "PanelLight", Text = "TextDim", Border = "Border" },
}

export type Button = {
	Instance: TextButton,
	SetEnabled: (self: Button, enabled: boolean) -> (),
	SetLoading: (self: Button, loading: boolean, text: string?) -> (),
	SetText: (self: Button, text: string) -> (),
	Destroy: (self: Button) -> (),
}

-- props: Text, SubText, Size, Position, AnchorPoint, Style, LayoutOrder, Font, TextSize, Accent, OnClick, OnHover, Icon (text glyph), Transparent
function Widgets.Button(parent, props)
	props = props or {}
	local style = BUTTON_STYLES[props.Style or "ghost"] or BUTTON_STYLES.ghost
	local colors = Theme.Colors
	local baseColor = colors[style.Background]
	local textColor = colors[style.Text]
	if props.Accent then
		baseColor = props.Accent
	end

	local button = Instance.new("TextButton")
	button.Name = "Button_" .. tostring(props.Text or "")
	button.BackgroundColor3 = baseColor
	button.BackgroundTransparency = props.Transparent and 1 or 0
	button.BorderSizePixel = 0
	button.AutoButtonColor = false
	button.Text = ""
	button.Font = Theme.Fonts.Heading
	button.Selectable = true
	button.Size = props.Size or UDim2.new(0, 240, 0, 42)
	button.Position = props.Position or UDim2.fromScale(0, 0)
	button.AnchorPoint = props.AnchorPoint or Vector2.new(0, 0)
	button.LayoutOrder = props.LayoutOrder or 1
	button.ClipsDescendants = false
	corner(button, props.Corner)
	local border = stroke(button, colors[style.Border], 1, 0.35)
	local scale = Instance.new("UIScale")
	scale.Parent = button

	-- Left accent bar (grows on hover for nav buttons)
	local accentBar = Instance.new("Frame")
	accentBar.Name = "AccentBar"
	accentBar.Size = UDim2.new(0, 3, 0, 0)
	accentBar.Position = UDim2.fromScale(0, 0.5)
	accentBar.AnchorPoint = Vector2.new(0, 0.5)
	accentBar.BackgroundColor3 = colors.Accent
	accentBar.BorderSizePixel = 0
	accentBar.ZIndex = 3
	accentBar.Parent = button

	-- Fill wash (hover)
	local wash = Instance.new("Frame")
	wash.Name = "Wash"
	wash.Size = UDim2.fromScale(1, 1)
	wash.BackgroundColor3 = colors.Text
	wash.BackgroundTransparency = 1
	wash.BorderSizePixel = 0
	wash.ZIndex = 2
	corner(wash)
	wash.Parent = button

	local textLabel = Instance.new("TextLabel")
	textLabel.Name = "Label"
	textLabel.BackgroundTransparency = 1
	textLabel.Font = props.Font or Theme.Fonts.Heading
	textLabel.TextSize = props.TextSize or Theme.Text.Lg
	textLabel.TextColor3 = textColor
	textLabel.Text = props.Text or ""
	textLabel.TextXAlignment = props.TextAlign or Enum.TextXAlignment.Left
	textLabel.Size = UDim2.new(1, -28, 0, props.SubText and 22 or 1)
	textLabel.Position = UDim2.fromOffset(14, props.SubText and 6 or 0)
	textLabel.ZIndex = 3
	textLabel.Parent = button

	local subLabel
	if props.SubText then
		subLabel = Instance.new("TextLabel")
		subLabel.Name = "SubLabel"
		subLabel.BackgroundTransparency = 1
		subLabel.Font = Theme.Fonts.Body
		subLabel.TextSize = Theme.Text.Xs
		subLabel.TextColor3 = colors.TextDim
		subLabel.Text = props.SubText
		subLabel.TextXAlignment = props.TextAlign or Enum.TextXAlignment.Left
		subLabel.Size = UDim2.new(1, -28, 0, 14)
		subLabel.Position = UDim2.fromOffset(14, 28)
		subLabel.ZIndex = 3
		subLabel.Parent = button
	end

	local spinner, stopSpinner
	local obj = { Instance = button }

	local enabled = true
	local loading = false

	local function setEnabled(state)
		enabled = state
		button.Selectable = state and not loading
		local textTarget = if state then 0 else 0.5
		if not props.Transparent then
			UIAnimator.To(button, { BackgroundTransparency = if state then 0 else 0.55 }, Theme.Duration("Fast"))
		end
		textLabel.TextTransparency = textTarget
		if subLabel then
			subLabel.TextTransparency = textTarget + 0.1
		end
	end

	local function setLoading(state, text)
		loading = state
		if state then
			textLabel.Text = text or props.Text or ""
			spinner, stopSpinner = Widgets.Spinner(button, 14)
			spinner.Position = UDim2.new(1, -22, 0.5, -7)
			spinner.ZIndex = 4
			textLabel.Size = UDim2.new(1, -44, textLabel.Size.Height.Scale, textLabel.Size.Height.Offset)
			button.Selectable = false
		else
			if stopSpinner then
				stopSpinner()
				spinner = nil
			end
			textLabel.Size = UDim2.new(1, -28, 0, props.SubText and 22 or 1)
		end
		setEnabled(enabled)
	end

	local function hoverVisuals(on)
		local fast = Theme.Duration("Fast")
		local hoverBg = if style.Background == "Accent" then colors.AccentBright else colors.PanelHover
		if on then
			UIAnimator.To(button, { BackgroundColor3 = hoverBg }, fast)
			UIAnimator.To(wash, { BackgroundTransparency = 0.92 }, fast)
			UIAnimator.To(border, { Transparency = 0 }, fast)
			UIAnimator.To(accentBar, { Size = UDim2.new(0, 3, 0, style.Background == "Accent" and 0 or 22) }, fast)
			if Widgets.InterfaceEffects then
				UIAnimator.To(scale, { Scale = 1.02 }, fast)
			end
		else
			UIAnimator.To(button, { BackgroundColor3 = baseColor }, fast)
			UIAnimator.To(wash, { BackgroundTransparency = 1 }, fast)
			UIAnimator.To(border, { Transparency = 0.35 }, fast)
			UIAnimator.To(accentBar, { Size = UDim2.new(0, 3, 0, 0) }, fast)
			UIAnimator.To(scale, { Scale = 1 }, fast)
		end
	end

	button.MouseEnter:Connect(function()
		if enabled and not loading then
			hoverVisuals(true)
			SoundManager.Play("UiHover", 0.6)
			if props.OnHover then
				props.OnHover(true)
			end
		end
	end)
	button.MouseLeave:Connect(function()
		hoverVisuals(false)
		if props.OnHover then
			props.OnHover(false)
		end
	end)
	button.SelectionGained:Connect(function()
		if enabled and not loading then
			hoverVisuals(true)
		end
	end)
	button.SelectionLost:Connect(function()
		hoverVisuals(false)
	end)
	button.MouseButton1Down:Connect(function()
		if enabled and not loading then
			UIAnimator.To(scale, { Scale = 0.97 }, Theme.Duration("Fast"), Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		end
	end)
	button.MouseButton1Up:Connect(function()
		if enabled and not loading then
			UIAnimator.To(scale, { Scale = 1 }, Theme.Duration("Fast"))
		end
	end)
	local function activate()
		if not enabled or loading then
			return
		end
		SoundManager.Play(props.Sound or "UiClick", 0.8)
		UIAnimator.To(scale, { Scale = 1.03 }, Theme.Duration("Fast"), Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		task.delay(Theme.Duration("Fast"), function()
			if button.Parent then
				UIAnimator.To(scale, { Scale = 1 }, Theme.Duration("Fast"))
			end
		end)
		if props.OnClick then
			props.OnClick()
		end
	end
	-- Activated covers mouse, touch, keyboard and gamepad activation.
	button.Activated:Connect(activate)

	obj.SetEnabled = function(self, state)
		setEnabled(state)
	end
	obj.SetLoading = function(self, state, text)
		setLoading(state, text)
	end
	obj.SetText = function(self, text)
		props.Text = text
		if not loading then
			textLabel.Text = text
		end
	end
	obj.Destroy = function(self)
		button:Destroy()
	end

	button.Parent = parent
	return obj
end

-- ------------------------------------------------------------------ bars --
-- Animated bar with a soft "lag" ghost (e.g. health draining slowly).
-- props: Size, Position, Color, Background, Height, AnchorPoint
function Widgets.Bar(parent, props)
	props = props or {}
	local height = props.Height or 10
	local container = Widgets.Frame(parent, {
		BackgroundColor3 = props.Background or Theme.Colors.BgSoft,
		Size = props.Size or UDim2.new(1, 0, 0, height),
		Position = props.Position,
		AnchorPoint = props.AnchorPoint,
		BackgroundTransparency = 0.2,
		Corner = height / 2,
	})
	local ghost = Widgets.Frame(container, {
		BackgroundColor3 = Theme.Colors.Text,
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 0.65,
		Corner = height / 2,
	})
	local fill = Widgets.Frame(container, {
		BackgroundColor3 = props.Color or Theme.Colors.Accent,
		Size = UDim2.fromScale(props.Value or 0, 1),
		Corner = height / 2,
	})
	local bar = { Instance = container, Fill = fill, Ghost = ghost }
	local value = props.Value or 0

	function bar.SetValue(self, fraction, instant)
		fraction = math.clamp(fraction, 0, 1)
		local previous = value
		value = fraction
		local duration = if instant then 0 else Theme.Duration("Normal")
		UIAnimator.To(fill, { Size = UDim2.fromScale(fraction, 1) }, duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		if fraction < previous then
			-- Damage: ghost trails behind
			UIAnimator.To(ghost, { Size = UDim2.fromScale(fraction, 1) }, duration + 0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		else
			ghost.Size = UDim2.fromScale(fraction, 1)
		end
	end
	function bar.SetColor(self, color)
		fill.BackgroundColor3 = color
	end
	function bar.SetGhostColor(self, color)
		ghost.BackgroundColor3 = color
	end
	return bar
end

-- --------------------------------------------------------------- sliders --
-- props: Min, Max, Step, Value, Label, OnChange, Width
function Widgets.Slider(parent, props)
	props = props or {}
	local container = Widgets.Frame(parent, { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 40) })
	Widgets.Label(container, {
		Text = props.Label or "",
		TextSize = Theme.Text.Sm,
		TextColor3 = Theme.Colors.TextDim,
		Size = UDim2.new(0.55, 0, 0, 16),
	})
	local valueLabel = Widgets.Label(container, {
		Text = tostring(props.Value or props.Min or 0),
		TextSize = Theme.Text.Sm,
		Font = Theme.Fonts.Mono,
		TextColor3 = Theme.Colors.Text,
		Size = UDim2.new(0.45, 0, 0, 16),
		Position = UDim2.new(0.55, 0, 0, 0),
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	local track = Widgets.Frame(container, {
		BackgroundColor3 = Theme.Colors.BgSoft,
		Size = UDim2.new(1, -16, 0, 4),
		Position = UDim2.fromOffset(8, 28),
		Corner = 2,
	})
	local fill = Widgets.Frame(track, { BackgroundColor3 = Theme.Colors.Accent, Size = UDim2.fromScale(0, 1), Corner = 2 })
	local knob = Widgets.Frame(track, {
		BackgroundColor3 = Theme.Colors.Text,
		Size = UDim2.fromOffset(10, 10),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Corner = 5,
	})
	local min, max = props.Min or 0, props.Max or 1
	local step = props.Step or 0.01
	local value = props.Value or min
	local dragging = false

	local function render()
		local fraction = (value - min) / math.max(1e-6, max - min)
		fill.Size = UDim2.fromScale(fraction, 1)
		knob.Position = UDim2.fromScale(fraction, 0.5)
		valueLabel.Text = string.format("%d", math.floor(value * 100 + 0.5))
		if step >= 1 then
			valueLabel.Text = tostring(math.floor(value + 0.5))
		end
	end
	local function setFromX(x)
		local relative = math.clamp((x - track.AbsolutePosition.X) / math.max(1, track.AbsoluteSize.X), 0, 1)
		local raw = min + relative * (max - min)
		value = math.floor(raw / step + 0.5) * step
		render()
		if props.OnChange then
			props.OnChange(value)
		end
	end
	track.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			setFromX(input.Position.X)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			setFromX(input.Position.X)
		end
	end)
	render()
	return {
		Instance = container,
		GetValue = function()
			return value
		end,
		SetValue = function(v)
			value = v
			render()
		end,
	}
end

-- --------------------------------------------------------------- toggles --
function Widgets.Toggle(parent, props)
	props = props or {}
	local container = Widgets.Frame(parent, { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 28) })
	Widgets.Label(container, { Text = props.Label or "", TextSize = Theme.Text.Sm, TextColor3 = Theme.Colors.Text, Size = UDim2.new(1, -60, 0, 20), Position = UDim2.fromOffset(0, 4) })
	local track = Widgets.Frame(container, { BackgroundColor3 = Theme.Colors.BgSoft, Size = UDim2.fromOffset(44, 22), Position = UDim2.new(1, -44, 0, 3), Corner = 11, Stroke = true })
	local knob = Widgets.Frame(track, { BackgroundColor3 = Theme.Colors.TextDim, Size = UDim2.fromOffset(16, 16), Position = UDim2.fromOffset(3, 3), Corner = 8 })
	local value = props.Value == true
	local function render(instant)
		if value then
			track.BackgroundColor3 = Theme.Colors.Accent
			knob.BackgroundColor3 = Theme.Colors.Bg
			UIAnimator.To(knob, { Position = UDim2.fromOffset(25, 3) }, if instant then 0 else Theme.Duration("Fast"), Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		else
			track.BackgroundColor3 = Theme.Colors.BgSoft
			knob.BackgroundColor3 = Theme.Colors.TextDim
			UIAnimator.To(knob, { Position = UDim2.fromOffset(3, 3) }, if instant then 0 else Theme.Duration("Fast"))
		end
	end
	local button = Instance.new("TextButton")
	button.BackgroundTransparency = 1
	button.Text = ""
	button.Size = UDim2.fromScale(1, 1)
	button.Parent = container
	button.MouseButton1Click:Connect(function()
		value = not value
		SoundManager.Play("UiClick", 0.6)
		render()
		if props.OnChange then
			props.OnChange(value)
		end
	end)
	render(true)
	return {
		Instance = container,
		GetValue = function()
			return value
		end,
		SetValue = function(v)
			value = v
			render(true)
		end,
	}
end

-- ------------------------------------------------------------- dropdowns --
-- props: Label, Options ({{Text, Value}} or strings), Value, OnChange, Width
function Widgets.Dropdown(parent, props)
	props = props or {}
	local container = Widgets.Frame(parent, { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 40) })
	Widgets.Label(container, { Text = props.Label or "", TextSize = Theme.Text.Sm, TextColor3 = Theme.Colors.TextDim, Size = UDim2.new(1, 0, 0, 16) })
	local options = {}
	for _, opt in ipairs(props.Options or {}) do
		if type(opt) == "table" then
			table.insert(options, opt)
		else
			table.insert(options, { Text = tostring(opt), Value = opt })
		end
	end
	local selected = props.Value
	local function selectedText()
		for _, opt in ipairs(options) do
			if opt.Value == selected then
				return opt.Text
			end
		end
		return options[1] and options[1].Text or ""
	end
	local trigger = Widgets.Button(container, { Text = selectedText(), Size = UDim2.new(1, 0, 0, 30), Position = UDim2.fromOffset(0, 18), Style = "quiet", TextSize = Theme.Text.Sm, Font = Theme.Fonts.Body, Corner = Theme.Radius })
	local menu = Widgets.Frame(container, { BackgroundColor3 = Theme.Colors.PanelLight, Size = UDim2.new(1, 0, 0, 0), Position = UDim2.new(0, 0, 0, 50), Visible = false, ZIndex = 20, Stroke = true })
	Widgets.List(menu, true, 2)
	local items = {}
	for i, opt in ipairs(options) do
		local item = Widgets.Button(menu, { Text = opt.Text, Size = UDim2.new(1, -8, 0, 28), Position = UDim2.fromOffset(4, 0), Style = "quiet", TextSize = Theme.Text.Sm, Font = Theme.Fonts.Body, LayoutOrder = i, Transparent = true, Corner = 2 })
		item.Instance.ZIndex = 21
		table.insert(items, { Button = item, Option = opt })
		item.Instance.MouseButton1Click:Connect(function()
			selected = opt.Value
			trigger:SetText(opt.Text)
			menu.Visible = false
			SoundManager.Play("UiConfirm", 0.7)
			if props.OnChange then
				props.OnChange(opt.Value)
			end
		end)
	end
	local open = false
	local function toggle()
		open = not open
		if open then
			menu.Visible = true
			menu.Size = UDim2.new(1, 0, 0, 0)
			UIAnimator.To(menu, { Size = UDim2.new(1, 0, 0, #options * 32 + 8) }, Theme.Duration("Fast"), Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
		else
			local t = UIAnimator.To(menu, { Size = UDim2.new(1, 0, 0, 0) }, Theme.Duration("Fast"), Enum.EasingStyle.Quint, Enum.EasingDirection.In)
			t.Completed:Once(function()
				menu.Visible = false
			end)
		end
	end
	local function onTrigger()
		toggle()
	end
	trigger.Instance.MouseButton1Click:Connect(onTrigger)
	-- The button's own OnClick already fires; hook via extra listener
	return {
		Instance = container,
		GetValue = function()
			return selected
		end,
		SetValue = function(v)
			selected = v
			trigger:SetText(selectedText())
		end,
	}
end

-- ---------------------------------------------------------- key capture ---
-- A button that captures the next key pressed and reports its name.
function Widgets.KeybindButton(parent, props)
	props = props or {}
	local button = Widgets.Button(parent, { Text = "[" .. tostring(props.Value or "?") .. "]", Size = props.Size or UDim2.fromOffset(120, 30), Style = "quiet", TextSize = Theme.Text.Sm, Font = Theme.Fonts.Mono, TextXAlignment = Enum.TextXAlignment.Center })
	local listening = false
	local conn
	button.Instance.MouseButton1Click:Connect(function()
		if listening then
			return
		end
		listening = true
		button:SetText("[PRESS A KEY]")
		conn = UserInputService.InputBegan:Connect(function(input, processed)
			if processed then
				return
			end
			if input.UserInputType == Enum.UserInputType.Keyboard then
				listening = false
				conn:Disconnect()
				local name = input.KeyCode.Name
				button:SetText("[" .. name .. "]")
				if props.OnChange then
					props.OnChange(name)
				end
			end
		end)
	end)
	return {
		Instance = button.Instance,
		SetValue = function(name)
			button:SetText("[" .. tostring(name) .. "]")
		end,
	}
end

return Widgets
