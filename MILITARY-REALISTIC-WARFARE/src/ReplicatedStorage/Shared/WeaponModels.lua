--!nonstrict
-- ============================================================================
--  WEAPON MODELS — procedural, part-built weapon props and icons.
--  No external mesh IDs are used, so nothing here depends on uploaded assets.
-- ============================================================================

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Items = require(Shared:WaitForChild("Items"))

local WeaponModels = {}

local GUNMETAL = Color3.fromRGB(38, 40, 44)
local DARK = Color3.fromRGB(24, 25, 28)
local POLYMER = Color3.fromRGB(54, 56, 52)
local WOOD = Color3.fromRGB(96, 62, 36)
local ACCENT = Color3.fromRGB(214, 169, 72)

local function part(parent, name, size, color, cframe, shape)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.Metal
	if shape then
		p.Shape = shape
	end
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Anchored = false
	p.CanCollide = false
	p.Massless = true
	p.CFrame = cframe
	p.Parent = parent
	return p
end

local function cylinder(parent, name, diameter, length, color, cframe)
	-- Cylinder parts lie along the X axis; rotate so the barrel points along -Z (forward).
	local rotated = cframe * CFrame.Angles(0, math.rad(90), 0)
	return part(parent, name, Vector3.new(length, diameter, diameter), color, rotated, Enum.PartType.Cylinder)
end

local builders = {}

function builders.rifle(parent)
	part(parent, "Receiver", Vector3.new(0.28, 0.36, 1.5), GUNMETAL, CFrame.new(0, 0, -0.1))
	part(parent, "Handguard", Vector3.new(0.24, 0.26, 0.9), POLYMER, CFrame.new(0, 0.02, -1.2))
	cylinder(parent, "Barrel", 0.1, 0.8, DARK, CFrame.new(0, 0.04, -2.0))
	cylinder(parent, "Muzzle", 0.14, 0.2, DARK, CFrame.new(0, 0.04, -2.4))
	part(parent, "Stock", Vector3.new(0.22, 0.3, 0.7), POLYMER, CFrame.new(0, -0.02, 0.95))
	part(parent, "Grip", Vector3.new(0.18, 0.4, 0.2), DARK, CFrame.new(0, -0.34, 0.35) * CFrame.Angles(math.rad(15), 0, 0))
	part(parent, "Magazine", Vector3.new(0.2, 0.6, 0.26), GUNMETAL, CFrame.new(0, -0.42, -0.35) * CFrame.Angles(math.rad(-10), 0, 0))
	part(parent, "Sight", Vector3.new(0.08, 0.14, 0.3), DARK, CFrame.new(0, 0.26, -0.4))
	part(parent, "Accent", Vector3.new(0.3, 0.06, 0.2), ACCENT, CFrame.new(0, 0.1, 0.2))
end

function builders.rifle_heavy(parent)
	part(parent, "Receiver", Vector3.new(0.28, 0.36, 1.4), GUNMETAL, CFrame.new(0, 0, -0.05))
	part(parent, "Handguard", Vector3.new(0.26, 0.28, 0.8), WOOD, CFrame.new(0, 0.02, -1.1))
	cylinder(parent, "Barrel", 0.11, 0.9, DARK, CFrame.new(0, 0.04, -1.9))
	part(parent, "GasTube", Vector3.new(0.08, 0.08, 0.6), DARK, CFrame.new(0, 0.18, -1.4))
	part(parent, "Stock", Vector3.new(0.24, 0.32, 0.75), WOOD, CFrame.new(0, -0.04, 0.9))
	part(parent, "Grip", Vector3.new(0.18, 0.4, 0.2), DARK, CFrame.new(0, -0.34, 0.3) * CFrame.Angles(math.rad(15), 0, 0))
	part(parent, "Magazine", Vector3.new(0.2, 0.7, 0.28), GUNMETAL, CFrame.new(0, -0.45, -0.3) * CFrame.Angles(math.rad(-20), 0, 0))
	part(parent, "Sight", Vector3.new(0.08, 0.12, 0.25), DARK, CFrame.new(0, 0.25, -0.4))
end

function builders.smg(parent)
	part(parent, "Receiver", Vector3.new(0.26, 0.32, 1.1), GUNMETAL, CFrame.new(0, 0, -0.1))
	cylinder(parent, "Suppressor", 0.18, 0.9, DARK, CFrame.new(0, 0.04, -1.3))
	part(parent, "Stock", Vector3.new(0.14, 0.14, 0.6), DARK, CFrame.new(0, 0.08, 0.75))
	part(parent, "StockPlate", Vector3.new(0.16, 0.34, 0.1), DARK, CFrame.new(0, 0.0, 1.05))
	part(parent, "Grip", Vector3.new(0.18, 0.38, 0.2), DARK, CFrame.new(0, -0.32, 0.3) * CFrame.Angles(math.rad(12), 0, 0))
	part(parent, "Magazine", Vector3.new(0.18, 0.5, 0.24), DARK, CFrame.new(0, -0.38, -0.35))
	part(parent, "Sight", Vector3.new(0.08, 0.14, 0.25), DARK, CFrame.new(0, 0.24, -0.2))
end

function builders.dmr(parent)
	part(parent, "Receiver", Vector3.new(0.28, 0.36, 1.6), GUNMETAL, CFrame.new(0, 0, -0.1))
	part(parent, "Handguard", Vector3.new(0.24, 0.26, 1.1), DARK, CFrame.new(0, 0.02, -1.35))
	cylinder(parent, "Barrel", 0.1, 1.1, DARK, CFrame.new(0, 0.04, -2.4))
	cylinder(parent, "Muzzle", 0.16, 0.25, DARK, CFrame.new(0, 0.04, -2.95))
	cylinder(parent, "Scope", 0.2, 0.6, DARK, CFrame.new(0, 0.34, -0.35))
	cylinder(parent, "ScopeLens", 0.22, 0.06, Color3.fromRGB(60, 120, 140), CFrame.new(0, 0.34, -0.66))
	part(parent, "Stock", Vector3.new(0.22, 0.34, 0.85), POLYMER, CFrame.new(0, -0.02, 1.0))
	part(parent, "Grip", Vector3.new(0.18, 0.4, 0.2), DARK, CFrame.new(0, -0.34, 0.4) * CFrame.Angles(math.rad(15), 0, 0))
	part(parent, "Magazine", Vector3.new(0.2, 0.5, 0.26), GUNMETAL, CFrame.new(0, -0.38, -0.3))
end

function builders.pistol(parent)
	part(parent, "Slide", Vector3.new(0.22, 0.2, 0.7), GUNMETAL, CFrame.new(0, 0.08, -0.2))
	part(parent, "Frame", Vector3.new(0.2, 0.14, 0.6), POLYMER, CFrame.new(0, -0.05, -0.15))
	part(parent, "Grip", Vector3.new(0.18, 0.42, 0.22), POLYMER, CFrame.new(0, -0.28, 0.1) * CFrame.Angles(math.rad(-12), 0, 0))
	part(parent, "Trigger", Vector3.new(0.06, 0.12, 0.06), DARK, CFrame.new(0, -0.12, -0.12))
	part(parent, "Sight", Vector3.new(0.06, 0.06, 0.06), DARK, CFrame.new(0, 0.21, -0.5))
end

function builders.revolver(parent)
	part(parent, "Frame", Vector3.new(0.22, 0.22, 0.6), GUNMETAL, CFrame.new(0, 0.04, -0.2))
	cylinder(parent, "Barrel", 0.12, 0.7, DARK, CFrame.new(0, 0.1, -0.75))
	cylinder(parent, "Drum", 0.3, 0.3, DARK, CFrame.new(0, 0.0, -0.05))
	part(parent, "Grip", Vector3.new(0.18, 0.46, 0.24), WOOD, CFrame.new(0, -0.26, 0.18) * CFrame.Angles(math.rad(-18), 0, 0))
	part(parent, "Hammer", Vector3.new(0.08, 0.12, 0.12), DARK, CFrame.new(0, 0.14, 0.12))
end

-- Builds a weapon model. PrimaryPart "Handle" sits at the grip.
function WeaponModels.Build(weaponId)
	local weapon = Items.GetWeapon(weaponId) or Items.Weapons[1]
	local model = Instance.new("Model")
	model.Name = "Weapon_" .. weapon.Id
	local builder = builders[weapon.Model] or builders.rifle
	builder(model)
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.1, 0.1, 0.1)
	handle.Transparency = 1
	handle.CanCollide = false
	handle.Massless = true
	handle.CFrame = CFrame.new(0, -0.3, 0.3)
	handle.Parent = model
	-- Weld every piece to the handle so the model moves as one unit.
	for _, child in ipairs(model:GetChildren()) do
		if child ~= handle and child:IsA("BasePart") then
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = handle
			weld.Part1 = child
			weld.Parent = handle
		end
	end
	model.PrimaryPart = handle
	return model, weapon
end

-- Finds the hand to hold a weapon on R6 and R15 avatars.
local function findHand(character)
	local rightHand = character:FindFirstChild("RightHand")
	if rightHand then
		return rightHand, CFrame.new(0, -0.4, -0.9) * CFrame.Angles(math.rad(-90), 0, 0)
	end
	local rightArm = character:FindFirstChild("Right Arm")
	if rightArm then
		return rightArm, CFrame.new(0, -0.55, -0.9) * CFrame.Angles(math.rad(-90), 0, 0)
	end
	return nil
end

-- Welds a weapon prop into the character's right hand. Returns the model.
function WeaponModels.Equip(character, weaponId)
	WeaponModels.Unequip(character)
	local hand, offset = findHand(character)
	if not hand then
		return nil
	end
	local model = WeaponModels.Build(weaponId)
	local handle = model.PrimaryPart :: BasePart
	model.Parent = character
	handle.CFrame = hand.CFrame * offset
	local weld = Instance.new("WeldConstraint")
	weld.Name = "MRW_WeaponWeld"
	weld.Part0 = hand
	weld.Part1 = handle
	weld.Parent = handle
	CollectionService:AddTag(model, "MRW_Weapon")
	return model
end

function WeaponModels.Unequip(character)
	for _, child in ipairs(character:GetChildren()) do
		if child:IsA("Model") and CollectionService:HasTag(child, "MRW_Weapon") then
			child:Destroy()
		end
	end
end

-- Renders a weapon into a ViewportFrame as a true 3D icon/silhouette.
function WeaponModels.Render(viewport, weaponId)
	local worldModel = viewport:FindFirstChildOfClass("WorldModel")
	if not worldModel then
		worldModel = Instance.new("WorldModel")
		worldModel.Parent = viewport
	end
	worldModel:ClearAllChildren()
	local model = WeaponModels.Build(weaponId)
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") then
			p.Anchored = true
		end
	end
	model.Parent = worldModel
	model:PivotTo(CFrame.new(0, 0, 0) * CFrame.Angles(0, math.rad(-28), 0))
	local camera = Instance.new("Camera")
	camera.CFrame = CFrame.new(Vector3.new(0.9, 0.9, 4.6), Vector3.new(0, -0.05, -0.3))
	camera.Parent = viewport
	viewport.CurrentCamera = camera
	return model
end

return WeaponModels
