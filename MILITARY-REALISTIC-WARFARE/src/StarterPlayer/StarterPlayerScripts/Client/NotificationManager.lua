--!nonstrict
-- ============================================================================
--  NOTIFICATION MANAGER — stacked, animated notifications.
--  Categories: INFO, SUCCESS, WARNING, ERROR, MATCHMAKING, PARTY, MISSION,
--  EXTRACTION. Enters smoothly, stays for a duration, exits smoothly, never
--  stacks beyond MaxVisible (the rest wait in a queue).
-- ============================================================================

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local Widgets = require(script.Parent:WaitForChild("Widgets"))
local UIAnimator = require(script.Parent:WaitForChild("UIAnimator"))
local ClientState = require(script.Parent:WaitForChild("ClientState"))

local NotificationManager = {}

local WIDTH, HEIGHT, GAP = 340, 62, 8
local container = nil :: Frame?
local active: { any } = {}
local queue: { any } = {}
local showNotifications = true

local function layout()
	for index, item in ipairs(active) do
		UIAnimator.To(item.Frame, { Position = UDim2.new(1, -WIDTH - 24, 0, (index - 1) * (HEIGHT + GAP)) }, Theme.Duration("Normal"), Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
	end
end

local function dismiss(item)
	for i, candidate in ipairs(active) do
		if candidate == item then
			table.remove(active, i)
			break
		end
	end
	layout()
	local duration = Theme.Duration("Normal")
	UIAnimator.To(item.Frame, { Position = item.Frame.Position + UDim2.fromOffset(40, 0), BackgroundTransparency = 1 }, duration, Enum.EasingStyle.Quint, Enum.EasingDirection.In)
	UIAnimator.To(item.Title, { TextTransparency = 1 }, duration)
	UIAnimator.To(item.Body, { TextTransparency = 1 }, duration)
	UIAnimator.To(item.Stripe, { BackgroundTransparency = 1 }, duration)
	UIAnimator.To(item.Timer, { BackgroundTransparency = 1 }, duration)
	task.delay(duration, function()
		item.Frame:Destroy()
	end)
	NotificationManager.Pop()
end

local function spawn(category, title, text, duration)
	local color = Theme.CategoryColors[category] or Theme.Colors.Info
	local index = #active
	local frame = Widgets.Frame(container :: Frame, {
		BackgroundColor3 = Theme.Colors.Panel,
		Size = UDim2.fromOffset(WIDTH, HEIGHT),
		Position = UDim2.new(1, 24, 0, index * (HEIGHT + GAP)),
		BackgroundTransparency = 0.08,
		Stroke = true,
		StrokeColor = Theme.Colors.Border,
	})
	local stripe = Widgets.Frame(frame, { BackgroundColor3 = color, Size = UDim2.new(0, 4, 1, 0), Corner = 0, BackgroundTransparency = 1 })
	local titleText = Widgets.Label(frame, {
		Text = title or category,
		Font = Theme.Fonts.Heading,
		TextSize = Theme.Text.Sm,
		TextColor3 = color,
		Size = UDim2.new(1, -24, 0, 16),
		Position = UDim2.fromOffset(16, 8),
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextTransparency = 1,
	})
	local bodyText = Widgets.Label(frame, {
		Text = text or "",
		Font = Theme.Fonts.Body,
		TextSize = Theme.Text.Sm,
		TextColor3 = Theme.Colors.Text,
		TextWrapped = true,
		Size = UDim2.new(1, -24, 0, 34),
		Position = UDim2.fromOffset(16, 26),
		TextYAlignment = Enum.TextYAlignment.Top,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextTransparency = 1,
	})
	local timer = Widgets.Bar(frame, {
		Height = 2,
		Size = UDim2.new(1, -8, 0, 2),
		Position = UDim2.fromOffset(4, HEIGHT - 3),
		Color = color,
		Value = 1,
		Background = Theme.Colors.Panel,
	})
	local item = {
		Frame = frame,
		Title = titleText,
		Body = bodyText,
		Stripe = stripe,
		Timer = timer.Fill,
		ExpiresAt = os.clock() + (duration or Config.Notifications.DefaultDuration),
	}
	table.insert(active, item)
	-- Enter animation: slide in from the right while fading in.
	local enter = Theme.Duration("Normal")
	UIAnimator.To(frame, { Position = UDim2.new(1, -WIDTH - 24, 0, index * (HEIGHT + GAP)) }, enter, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
	UIAnimator.To(stripe, { BackgroundTransparency = 0 }, enter)
	UIAnimator.To(titleText, { TextTransparency = 0 }, enter)
	UIAnimator.To(bodyText, { TextTransparency = 0 }, enter)
	task.spawn(function()
		local total = item.ExpiresAt - os.clock()
		while os.clock() < item.ExpiresAt and frame.Parent do
			timer:SetValue(math.clamp((item.ExpiresAt - os.clock()) / math.max(0.1, total), 0, 1), true)
			task.wait(0.1)
		end
		if frame.Parent then
			dismiss(item)
		end
	end)
end

function NotificationManager.Pop()
	if #active >= Config.Notifications.MaxVisible then
		return
	end
	local next = table.remove(queue, 1)
	if next then
		spawn(next.Category, next.Title, next.Text, next.Duration)
	end
end

function NotificationManager.Notify(category, title, text, duration)
	if not container then
		return
	end
	if not showNotifications and category ~= "ERROR" then
		return
	end
	if #active >= Config.Notifications.MaxVisible then
		table.insert(queue, { Category = category, Title = title, Text = text, Duration = duration })
		return
	end
	spawn(category, title, text, duration)
end

function NotificationManager.SetVisible(visible)
	showNotifications = visible
	if not visible then
		NotificationManager.Clear()
	end
end

function NotificationManager.Clear()
	for _, item in ipairs(active) do
		item.Frame:Destroy()
	end
	table.clear(active)
	table.clear(queue)
end

function NotificationManager.Init()
	local gui = Instance.new("ScreenGui")
	gui.Name = "MRW_Notifications"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.DisplayOrder = 50
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	container = Instance.new("Frame")
	container.Name = "Stack"
	container.BackgroundTransparency = 1
	container.Size = UDim2.new(0, WIDTH + 48, 1, -120)
	container.Position = UDim2.new(1, -(WIDTH + 48), 0, 72)
	container.Parent = gui
	-- Server notices (RE_Notice) flow into the same stack.
	ClientState.Notice:Connect(function(payload)
		if type(payload) == "table" and payload.Category then
			NotificationManager.Notify(payload.Category, payload.Title, payload.Text)
		end
	end)
end

return NotificationManager
