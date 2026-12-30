--!nonstrict
-- ============================================================================
--  INPUT — gameplay input with configurable key bindings.
--  Gameplay input is only enabled while a match is active and no GUI text
--  box is focused.
-- ============================================================================

local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local Signal = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Signal"))

local Input = {}

Input.Action = Signal.new() -- (actionName)
Input.FireChanged = Signal.new() -- (held: boolean)
Input.AimChanged = Signal.new() -- (held: boolean)
Input.Enabled = false
Input.FireHeld = false
Input.AimHeld = false
Input.Bindings = {}

local mouseButtonsDown = 0

local function typing()
	local focused = UserInputService:GetFocusedTextBox()
	if focused then
		return true
	end
	local selected = GuiService.SelectedObject
	return selected ~= nil and selected:IsA("TextBox")
end

local function actionFor(input)
	if input.UserInputType ~= Enum.UserInputType.Keyboard then
		return nil
	end
	local name = input.KeyCode.Name
	for action, key in pairs(Input.Bindings) do
		if key == name then
			return action
		end
	end
	return nil
end

local function setFire(held)
	if Input.FireHeld ~= held then
		Input.FireHeld = held
		Input.FireChanged:Fire(held)
	end
end

local function setAim(held)
	if Input.AimHeld ~= held then
		Input.AimHeld = held
		Input.AimChanged:Fire(held)
	end
end

function Input.SetBindings(bindings)
	Input.Bindings = bindings or {}
end

function Input.SetEnabled(enabled)
	Input.Enabled = enabled
	if not enabled then
		setFire(false)
		setAim(false)
	end
end

function Input.Init()
	UserInputService.InputBegan:Connect(function(input, processed)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			mouseButtonsDown += 1
		end
		if not Input.Enabled or typing() then
			return
		end
		if processed then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			setFire(true)
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
			setAim(true)
		else
			local action = actionFor(input)
			if action then
				Input.Action:Fire(action)
			end
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			mouseButtonsDown = math.max(0, mouseButtonsDown - 1)
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			setFire(false)
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
			setAim(false)
		end
	end)
	UserInputService.WindowFocusReleased:Connect(function()
		setFire(false)
		setAim(false)
	end)
	-- Sprint and crouch are held states exposed as booleans.
	UserInputService.InputChanged:Connect(function()
	end)
end

-- True while the bound key for `action` is physically held.
function Input.IsHeld(action)
	local key = Input.Bindings[action]
	if not key then
		return false
	end
	local code = Enum.KeyCode[key :: string]
	if not code then
		return false
	end
	return UserInputService:IsKeyDown(code)
end

function Input.SetMouseIcon(visible)
	UserInputService.MouseIconEnabled = visible
end

return Input
