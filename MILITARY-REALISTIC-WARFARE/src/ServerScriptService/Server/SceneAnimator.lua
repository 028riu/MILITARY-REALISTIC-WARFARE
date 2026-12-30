--!nonstrict
-- ============================================================================
--  SCENE ANIMATOR — brings the baked 3D environments to life on the server:
--  sweeping searchlights, flickering camp lights, drifting dust/smoke/embers,
--  a waving flag and posed soldier rigs in the lobby scene.
--  Every step is optional: a missing marker simply does nothing.
-- ============================================================================

local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Operators = require(Shared:WaitForChild("Operators"))
local RigBuilder = require(Shared:WaitForChild("RigBuilder"))
local CollectionService = game:GetService("CollectionService")

local SceneAnimator = {}

local function find(scene, name)
	return scene and scene:FindFirstChild(name, true)
end

local PARTICLES = {
	DustEmitter = {
		texture = "rbxasset://textures/particles/sparkles_main.dds",
		color = Color3.fromRGB(210, 190, 150),
		size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 0.05) }),
		transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 1) }),
		rate = 6,
		lifetime = NumberRange.new(6, 10),
		speed = NumberRange.new(0.4, 1.2),
		acceleration = Vector3.new(0.3, 0.15, 0.1),
		lightInfluence = 1,
	},
	SmokeEmitter = {
		texture = "rbxasset://textures/particles/smoke_main.dds",
		color = ColorSequence.new(Color3.fromRGB(120, 120, 120), Color3.fromRGB(80, 80, 80)),
		size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.5), NumberSequenceKeypoint.new(1, 5) }),
		transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 1) }),
		rate = 2.5,
		lifetime = NumberRange.new(8, 14),
		speed = NumberRange.new(0.6, 1.4),
		acceleration = Vector3.new(0.2, 0.5, 0),
		lightInfluence = 1,
		rotation = NumberRange.new(-180, 180),
		rotSpeed = NumberRange.new(-20, 20),
	},
	EmberEmitter = {
		texture = "rbxasset://textures/particles/fire_main.dds",
		color = ColorSequence.new(Color3.fromRGB(255, 160, 60), Color3.fromRGB(255, 90, 20)),
		size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 0) }),
		transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) }),
		rate = 12,
		lifetime = NumberRange.new(1.2, 2.4),
		speed = NumberRange.new(1.5, 3),
		acceleration = Vector3.new(0, 2.5, 0),
		lightEmission = 0.9,
	},
}

local function attachParticle(part, config)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "MRW_Ambient"
	emitter.Texture = config.texture
	emitter.Color = config.color
	emitter.Size = config.size
	emitter.Transparency = config.transparency
	emitter.Rate = config.rate
	emitter.Lifetime = config.lifetime
	emitter.Speed = config.speed
	emitter.Acceleration = config.acceleration
	emitter.LightInfluence = config.lightInfluence or 0
	emitter.LightEmission = config.lightEmission or 0
	emitter.EmissionDirection = Enum.NormalId.Top
	if config.rotation then
		emitter.Rotation = config.rotation
	end
	if config.rotSpeed then
		emitter.RotSpeed = config.rotSpeed
	end
	emitter.Parent = part
end

function SceneAnimator.Start(scene)
	if not scene then
		warn("[MRW] SceneAnimator: no scene folder found")
		return
	end
	-- Searchlight sweep: rotate the pivot part back and forth forever.
	for _, pivot in ipairs(scene:GetDescendants()) do
		if pivot:IsA("BasePart") and pivot.Name == "SearchlightPivot" then
			pivot.Anchored = true
			local start = pivot.CFrame
			local sweep = CFrame.Angles(0, math.rad(55), 0)
			local forward = TweenService:Create(pivot, TweenInfo.new(7, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), { CFrame = start * sweep })
			local back = TweenService:Create(pivot, TweenInfo.new(7, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), { CFrame = start })
			forward:Play()
			forward.Completed:Connect(function()
				back:Play()
			end)
			back.Completed:Connect(function()
				forward:Play()
			end)
		end
	end
	-- Campfire flicker.
	for _, light in ipairs(scene:GetDescendants()) do
		if light:IsA("PointLight") and light.Name == "CampfireLight" then
			task.spawn(function()
				while light.Parent do
					local target = 0.7 + math.random() * 0.6
					local tween = TweenService:Create(light, TweenInfo.new(0.08 + math.random() * 0.12), { Brightness = target, Range = 14 + math.random() * 4 })
					tween:Play()
					tween.Completed:Wait()
				end
			end)
		end
	end
	-- Ambient particles.
	for name, config in pairs(PARTICLES) do
		for _, part in ipairs(scene:GetDescendants()) do
			if part:IsA("BasePart") and part.Name == name then
				attachParticle(part, config)
			end
		end
	end
	-- Flag wave.
	local flag = find(scene, "FlagPivot")
	if flag and flag:IsA("BasePart") then
		flag.Anchored = true
		local base = flag.CFrame
		local wave = TweenService:Create(flag, TweenInfo.new(1.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), { CFrame = base * CFrame.Angles(math.rad(6), 0, math.rad(-4)) })
		local rest = TweenService:Create(flag, TweenInfo.new(1.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), { CFrame = base * CFrame.Angles(math.rad(-3), 0, math.rad(5)) })
		wave:Play()
		wave.Completed:Connect(function()
			rest:Play()
		end)
		rest.Completed:Connect(function()
			wave:Play()
		end)
	end
	-- Soldier rigs at MenuRigMarker_<operator> positions.
	for _, marker in ipairs(scene:GetDescendants()) do
		if marker:IsA("BasePart") and marker.Name:match("^MenuRigMarker_") then
			local opId = marker.Name:gsub("^MenuRigMarker_", "")
			local op = Operators.Get(opId) or Operators.Default()
			local weapon = op.EquipmentPreview and op.EquipmentPreview[1] or nil
			local rig = RigBuilder.Build(op.Palette, { DisplayName = op.Name, Weapon = weapon })
			rig.Name = "MenuRig_" .. op.Id
			rig:PivotTo(marker.CFrame * CFrame.Angles(0, math.rad(180), 0))
			RigBuilder.Freeze(rig)
			rig.Parent = scene
			marker.Transparency = 1
			marker.CanCollide = false
			CollectionService:AddTag(rig, "MRW_MenuRig")
		end
	end
end

return SceneAnimator
