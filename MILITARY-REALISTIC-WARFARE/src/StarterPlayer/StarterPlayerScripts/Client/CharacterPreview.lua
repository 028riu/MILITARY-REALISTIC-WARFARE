--!nonstrict
-- ============================================================================
--  CHARACTER PREVIEW — renders real 3D characters inside ViewportFrames:
--    * operator rigs built by RigBuilder (with idle animation)
--    * the local player's own avatar via HumanoidDescription
--    * weapon models
-- ============================================================================

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Operators = require(Shared:WaitForChild("Operators"))
local RigBuilder = require(Shared:WaitForChild("RigBuilder"))
local WeaponModels = require(Shared:WaitForChild("WeaponModels"))

local CharacterPreview = {}

local function worldModel(viewport)
	local world = viewport:FindFirstChildOfClass("WorldModel")
	if not world then
		world = Instance.new("WorldModel")
		world.Parent = viewport
	end
	world:ClearAllChildren()
	return world
end

local function camera(viewport, cframe, fov)
	local cam = viewport:FindFirstChildOfClass("Camera")
	if not cam then
		cam = Instance.new("Camera")
		cam.Parent = viewport
	end
	cam.FieldOfView = fov or 30
	cam.CFrame = cframe
	viewport.CurrentCamera = cam
	return cam
end

local active = {} -- [viewport] = { Stop = function }

function CharacterPreview.Clear(viewport)
	local entry = active[viewport]
	if entry then
		entry.Stop()
		active[viewport] = nil
	end
	local world = viewport:FindFirstChildOfClass("WorldModel")
	if world then
		world:ClearAllChildren()
	end
end

-- Shows an operator with its signature weapon, idling and slowly turning.
function CharacterPreview.ShowOperator(viewport, operatorId, options)
	CharacterPreview.Clear(viewport)
	options = options or {}
	local op = Operators.Get(operatorId) or Operators.Default()
	local world = worldModel(viewport)
	local weapon = options.Weapon or (op.EquipmentPreview and op.EquipmentPreview[1]) or nil
	local rig = RigBuilder.Build(op.Palette, { DisplayName = op.Name, Weapon = weapon })
	rig.Parent = world
	rig:PivotTo(CFrame.new(0, -3, 0))
	for _, part in ipairs(rig:GetDescendants()) do
		if part:IsA("BasePart") then
			part.CanCollide = false
		end
	end
	local stopIdle = RigBuilder.StartIdle(rig, "calm")
	local cam = camera(viewport, CFrame.new(Vector3.new(0, 1.2, 8.5), Vector3.new(0, 0.6, 0)), 32)
	local running = true
	local angle = 0
	local conn = RunService.RenderStepped:Connect(function(dt)
		if not running then
			return
		end
		angle += dt * 0.25
		local radius = 8.5
		cam.CFrame = CFrame.new(Vector3.new(math.sin(angle) * radius * 0.35, 1.2 + math.sin(angle * 0.7) * 0.15, radius), Vector3.new(0, 0.6, 0))
	end)
	active[viewport] = {
		Stop = function()
			running = false
			conn:Disconnect()
			stopIdle()
		end,
	}
	return rig
end

-- Shows a weapon as a 3D icon.
function CharacterPreview.ShowWeapon(viewport, weaponId)
	CharacterPreview.Clear(viewport)
	WeaponModels.Render(viewport, weaponId)
end

-- Shows the local player's actual avatar (falls back to a rig if the
-- description cannot be loaded, e.g. offline).
function CharacterPreview.ShowPlayerAvatar(viewport)
	CharacterPreview.Clear(viewport)
	local world = worldModel(viewport)
	local player = Players.LocalPlayer
	local finished = false
	task.spawn(function()
		local ok, description = pcall(function()
			return Players:GetHumanoidDescriptionFromUserId(player.UserId)
		end)
		if finished then
			return
		end
		if ok and description then
			local okBuild, model = pcall(function()
				local temp = Instance.new("Model")
				local humanoid = Instance.new("Humanoid")
				humanoid.RigType = Enum.HumanoidRigType.R6
				humanoid.Parent = temp
				local built = humanoid:BuildRigFromDescription(description)
				built.Parent = temp
				return built
			end)
			if okBuild and model then
				for _, descendant in ipairs(model:GetDescendants()) do
					if descendant:IsA("BaseScript") or descendant:IsA("Sound") then
						descendant:Destroy()
					elseif descendant:IsA("BasePart") then
						descendant.CanCollide = false
					end
				end
				local humanoid = model:FindFirstChildOfClass("Humanoid")
				if humanoid then
					humanoid:Destroy() -- static preview: no simulation needed
				end
				local rootPart = model.PrimaryPart or model:FindFirstChild("HumanoidRootPart")
				if rootPart then
					rootPart.Anchored = true
				end
				model.Parent = world
				model:PivotTo(CFrame.new(0, -3, 0) * CFrame.Angles(0, math.rad(180), 0))
				camera(viewport, CFrame.new(Vector3.new(0, 1.4, 9), Vector3.new(0, 0.6, 0)), 32)
				active[viewport] = { Stop = function() end }
				return
			end
		end
		-- Fallback: a neutral rig
		if not finished then
			CharacterPreview.ShowOperator(viewport, "vanguard")
		end
	end)
	return function()
		finished = true
	end
end

return CharacterPreview
