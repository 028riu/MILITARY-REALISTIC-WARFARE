--!nonstrict
-- ============================================================================
--  RIG BUILDER — builds full 3D soldier character models from parts, with
--  proper R6 Motor6D joints so they can be animated (menu previews) or given
--  a Humanoid (hostile AI). No mesh or catalog asset IDs are used.
-- ============================================================================

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Operators = require(Shared:WaitForChild("Operators"))
local WeaponModels = require(Shared:WaitForChild("WeaponModels"))

local RigBuilder = {}

local HALF_PI = math.pi / 2

local function newPart(name, size, color, material, parent, shape)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material
	if shape then
		p.Shape = shape
	end
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Anchored = false
	p.CanCollide = false
	p.Parent = parent
	return p
end

local function motor(name, part0, part1, c0, c1)
	local m = Instance.new("Motor6D")
	m.Name = name
	m.Part0 = part0
	m.Part1 = part1
	m.C0 = c0
	m.C1 = c1
	m.Parent = part0
	return m
end

local function weld(a, b)
	local w = Instance.new("WeldConstraint")
	w.Part0 = a
	w.Part1 = b
	w.Parent = a
	return w
end

-- Canonical R6 joint frames.
local NECK_ANGLE = CFrame.Angles(-HALF_PI, math.pi, 0)
local ROOT_ANGLE = CFrame.Angles(-HALF_PI, 0, math.pi)
local RIGHT_ANGLE = CFrame.Angles(0, HALF_PI, 0)
local LEFT_ANGLE = CFrame.Angles(0, -HALF_PI, 0)

local CLOTH = Enum.Material.Fabric
local METAL = Enum.Material.Metal
local PLASTIC = Enum.Material.SmoothPlastic

-- options: { Humanoid = bool, DisplayName = string, Weapon = weaponId?, NoGear = bool, Health = number }
function RigBuilder.Build(palette, options)
	palette = palette or Operators.Default().Palette
	options = options or {}
	local model = Instance.new("Model")
	model.Name = "Soldier"

	local root = newPart("HumanoidRootPart", Vector3.new(2, 2, 1), palette.Uniform, PLASTIC, model)
	root.Transparency = 1
	local torso = newPart("Torso", Vector3.new(2, 2, 1), palette.Uniform, CLOTH, model)
	local head = newPart("Head", Vector3.new(1.3, 1.3, 1.3), palette.Skin, PLASTIC, model, Enum.PartType.Ball)
	local leftArm = newPart("Left Arm", Vector3.new(1, 2, 1), palette.Uniform, CLOTH, model)
	local rightArm = newPart("Right Arm", Vector3.new(1, 2, 1), palette.Uniform, CLOTH, model)
	local leftLeg = newPart("Left Leg", Vector3.new(1, 2, 1), palette.Uniform, CLOTH, model)
	local rightLeg = newPart("Right Leg", Vector3.new(1, 2, 1), palette.Uniform, CLOTH, model)

	root.CFrame = CFrame.new(0, 3, 0)
	torso.CFrame = CFrame.new(0, 3, 0)
	head.CFrame = CFrame.new(0, 4.65, 0)
	leftArm.CFrame = CFrame.new(-1.5, 3, 0)
	rightArm.CFrame = CFrame.new(1.5, 3, 0)
	leftLeg.CFrame = CFrame.new(-0.5, 1, 0)
	rightLeg.CFrame = CFrame.new(0.5, 1, 0)

	motor("RootJoint", root, torso, ROOT_ANGLE, ROOT_ANGLE)
	motor("Neck", torso, head, CFrame.new(0, 1, 0) * NECK_ANGLE, CFrame.new(0, -0.65, 0) * NECK_ANGLE)
	motor("Right Shoulder", torso, rightArm, CFrame.new(1, 0.5, 0) * RIGHT_ANGLE, CFrame.new(-0.5, 0.5, 0) * RIGHT_ANGLE)
	motor("Left Shoulder", torso, leftArm, CFrame.new(-1, 0.5, 0) * LEFT_ANGLE, CFrame.new(0.5, 0.5, 0) * LEFT_ANGLE)
	motor("Right Hip", torso, rightLeg, CFrame.new(1, -1, 0) * RIGHT_ANGLE, CFrame.new(0.5, 1, 0) * RIGHT_ANGLE)
	motor("Left Hip", torso, leftLeg, CFrame.new(-1, -1, 0) * LEFT_ANGLE, CFrame.new(-0.5, 1, 0) * LEFT_ANGLE)

	for _, p in ipairs({ torso, head, leftArm, rightArm, leftLeg, rightLeg }) do
		p.CanCollide = true
	end

	if not options.NoGear then
		-- Vest
		local vest = newPart("Vest", Vector3.new(2.15, 1.35, 1.25), palette.Vest, CLOTH, model)
		vest.CFrame = torso.CFrame * CFrame.new(0, 0.05, 0)
		weld(torso, vest)
		local plate = newPart("Plate", Vector3.new(1.3, 0.7, 0.12), palette.Accent, METAL, model)
		plate.CFrame = torso.CFrame * CFrame.new(0, 0.2, -0.66)
		weld(torso, plate)
		local pouch = newPart("Pouch", Vector3.new(0.5, 0.4, 0.25), palette.Vest, CLOTH, model)
		pouch.CFrame = torso.CFrame * CFrame.new(-0.6, -0.45, -0.7)
		weld(torso, pouch)
		-- Backpack
		local pack = newPart("Backpack", Vector3.new(1.5, 1.5, 0.7), palette.Vest, CLOTH, model)
		pack.CFrame = torso.CFrame * CFrame.new(0, 0.1, 0.85)
		weld(torso, pack)
		-- Helmet + visor
		local helmet = newPart("Helmet", Vector3.new(1.55, 1.55, 1.55), palette.Helmet, PLASTIC, model, Enum.PartType.Ball)
		helmet.CFrame = head.CFrame * CFrame.new(0, 0.28, 0)
		weld(head, helmet)
		local brim = newPart("Brim", Vector3.new(1.7, 0.15, 0.5), palette.Helmet, PLASTIC, model)
		brim.CFrame = head.CFrame * CFrame.new(0, 0.05, -0.7)
		weld(head, brim)
		local visor = newPart("Visor", Vector3.new(0.95, 0.3, 0.12), palette.Visor, Enum.Material.Glass, model)
		visor.CFrame = head.CFrame * CFrame.new(0, 0.08, -0.6)
		weld(head, visor)
		-- Shoulder pads
		for _, side in ipairs({ -1, 1 }) do
			local pad = newPart("ShoulderPad", Vector3.new(0.9, 0.45, 1.05), palette.Vest, CLOTH, model)
			pad.CFrame = torso.CFrame * CFrame.new(side * 1.5, 0.85, 0)
			weld(torso, pad)
		end
		for _, part in ipairs(model:GetChildren()) do
			if part:IsA("BasePart") and part ~= root then
				part.Massless = true
			end
		end
	end

	if options.Weapon then
		local weapon = WeaponModels.Build(options.Weapon)
		local handle = weapon.PrimaryPart :: BasePart
		weapon.Parent = model
		handle.CFrame = rightArm.CFrame * CFrame.new(0, -0.55, -0.9) * CFrame.Angles(-HALF_PI, 0, 0)
		weld(rightArm, handle)
	end

	model.PrimaryPart = root

	if options.Humanoid then
		local humanoid = Instance.new("Humanoid")
		humanoid.RigType = Enum.HumanoidRigType.R6
		humanoid.MaxHealth = options.Health or 100
		humanoid.Health = humanoid.MaxHealth
		humanoid.WalkSpeed = options.WalkSpeed or 14
		humanoid.JumpPower = 0
		humanoid.DisplayName = options.DisplayName or "Hostile"
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		humanoid.NameDisplayDistance = 0
		humanoid.Parent = model
	end

	return model
end

-- Freezes a rig so it stands still as scenery (menu scene).
function RigBuilder.Freeze(model)
	local root = model.PrimaryPart :: BasePart
	root.Anchored = true
end

-- Gentle idle animation for display rigs. Returns a stop function.
-- Works on client-rendered rigs (menu scene, viewport previews).
function RigBuilder.StartIdle(model, style)
	local root = model:FindFirstChild("HumanoidRootPart")
	if not root then
		return function() end
	end
	local rootJoint = root:FindFirstChild("RootJoint") :: Motor6D?
	local torso = model:FindFirstChild("Torso")
	local neck = torso and torso:FindFirstChild("Neck") :: Motor6D?
	local rightShoulder = torso and torso:FindFirstChild("Right Shoulder") :: Motor6D?
	local leftShoulder = torso and torso:FindFirstChild("Left Shoulder") :: Motor6D?
	local rightHip = torso and torso:FindFirstChild("Right Hip") :: Motor6D?
	local leftHip = torso and torso:FindFirstChild("Left Hip") :: Motor6D?
	local runService = game:GetService("RunService")
	local seed = math.random() * 10
	local speed = style == "alert" and 1.6 or 1.0
	local conn = runService.RenderStepped:Connect(function()
		if not model.Parent then
			return
		end
		local t = os.clock() * speed + seed
		local breathe = math.sin(t * 1.1) * 0.025
		if rootJoint then
			rootJoint.Transform = CFrame.Angles(breathe * 0.6, math.sin(t * 0.37) * 0.04, 0)
		end
		if neck then
			neck.Transform = CFrame.Angles(breathe, math.sin(t * 0.5) * 0.08, 0)
		end
		if rightShoulder then
			rightShoulder.Transform = CFrame.Angles(0, 0, 0.08 + breathe + math.sin(t * 1.1) * 0.03)
		end
		if leftShoulder then
			leftShoulder.Transform = CFrame.Angles(0, 0, -0.08 - breathe - math.sin(t * 1.1) * 0.03)
		end
		if rightHip and leftHip then
			rightHip.Transform = CFrame.Angles(0, 0, 0.02)
			leftHip.Transform = CFrame.Angles(0, 0, -0.02)
		end
	end)
	return function()
		conn:Disconnect()
	end
end

return RigBuilder
