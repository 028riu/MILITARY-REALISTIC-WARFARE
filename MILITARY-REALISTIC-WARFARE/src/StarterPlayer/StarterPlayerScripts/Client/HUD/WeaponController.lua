--!nonstrict
-- ============================================================================
--  WEAPON CONTROLLER — client side of combat: sends fire/reload/switch and
--  medical requests to the server (which validates everything), manages
--  stamina, sprint, crouch and aiming locally, and draws tracers.
-- ============================================================================

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Operators = require(Shared:WaitForChild("Operators"))
local Items = require(Shared:WaitForChild("Items"))
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))
local TweenService = game:GetService("TweenService")
local Theme = require(script.Parent.Parent:WaitForChild("Theme"))
local ClientState = require(script.Parent.Parent:WaitForChild("ClientState"))
local Input = require(script.Parent.Parent:WaitForChild("Input"))
local SettingsManager = require(script.Parent.Parent:WaitForChild("SettingsManager"))
local SoundManager = require(script.Parent.Parent:WaitForChild("SoundManager"))

local WeaponController = {}

WeaponController.Stamina = 100
WeaponController.Sprinting = false
WeaponController.FiredThisPress = false
WeaponController.InteractTarget = nil
WeaponController.LastFire = 0
WeaponController.Crouching = false
WeaponController.Aiming = false

local lastShotSent = 0
local fireLoopRunning = false
local tracerFolder = nil

local function send(payload)
	local remote = Net.RE("RE_GameAction")
	if remote then
		remote:FireServer(payload)
	end
end

local function currentWeapon()
	local ammo = ClientState.Ammo
	if not ammo then
		return nil
	end
	return Items.GetWeapon(ammo.WeaponId)
end

local function characterRoot()
	local character = Players.LocalPlayer.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?, character
end

-- Direction from the muzzle toward the camera's aim point (reduces parallax
-- between what the player sees and the server's head-origin raycast).
local function aimDirection(): Vector3?
	local camera = workspace.CurrentCamera
	local root = characterRoot()
	if not camera or not root then
		return nil
	end
	local params = RaycastParams.new()
	local character = Players.LocalPlayer.Character
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character, tracerFolder }
	local origin = camera.CFrame.Position
	local result = workspace:Raycast(origin, camera.CFrame.LookVector * 600, params)
	local target = if result then result.Position else origin + camera.CFrame.LookVector * 600
	local muzzle = root.Position + Vector3.new(0, 1.5, 0)
	local dir = (target - muzzle).Unit
	if dir ~= dir then
		return nil
	end
	return dir
end

local function tryFire()
	local ammo = ClientState.Ammo
	local weapon = currentWeapon()
	local state = ClientState.Match
	if not ammo or not weapon or not state or state.Phase ~= "active" then
		return
	end
	if state.You and (state.You.Dead or state.You.Extracted) then
		return
	end
	if ammo.Reloading then
		return
	end
	local now = os.clock()
	local interval = 1 / weapon.FireRate
	if now - lastShotSent < interval then
		return
	end
	lastShotSent = now
	local dir = aimDirection()
	if dir then
		send({ Action = "Fire", WeaponId = weapon.Id, Direction = dir })
		WeaponController.LastFire = now
	end
end

local function startFireLoop()
	if fireLoopRunning then
		return
	end
	fireLoopRunning = true
	task.spawn(function()
		while fireLoopRunning do
			local weapon = currentWeapon()
			local automatic = weapon and weapon.Automatic and ClientState.Ammo and ClientState.Ammo.FireMode == "AUTO"
			if Input.FireHeld and (automatic or not WeaponController.FiredThisPress) then
				tryFire()
				WeaponController.FiredThisPress = true
			end
			if not Input.FireHeld then
				WeaponController.FiredThisPress = false
			end
			if automatic then
				task.wait()
			else
				task.wait(0.03)
			end
		end
	end)
end

local function ensureTracerFolder()
	if not tracerFolder or not tracerFolder.Parent then
		tracerFolder = Instance.new("Folder")
		tracerFolder.Name = "MRW_Tracers"
		tracerFolder.Parent = workspace
	end
end

local function drawTracer(origin, hit, enemy)
	ensureTracerFolder()
	local distance = (hit - origin).Magnitude
	if distance < 2 then
		return
	end
	local mid = (origin + hit) / 2
	local tracer = Instance.new("Part")
	tracer.Anchored = true
	tracer.CanCollide = false
	tracer.CanQuery = false
	tracer.Material = Enum.Material.Neon
	tracer.Color = if enemy then Color3.fromRGB(255, 120, 80) else Color3.fromRGB(255, 230, 170)
	tracer.Transparency = 0.3
	tracer.Size = Vector3.new(0.08, 0.08, distance)
	tracer.CFrame = CFrame.lookAt(mid, hit)
	tracer.Parent = tracerFolder
	TweenService:Create(tracer, TweenInfo.new(0.14), { Transparency = 1, Size = Vector3.new(0.02, 0.02, distance) }):Play()
	task.delay(0.15, function()
		tracer:Destroy()
	end)
end

function WeaponController.Init()
	Input.SetBindings(SettingsManager.Get("Keybinds"))
	ClientState.ProfileChanged:Connect(function()
		Input.SetBindings(SettingsManager.Get("Keybinds"))
	end)
	SettingsManager.Changed:Connect(function(s)
		Input.SetBindings(s.Keybinds)
	end)
	Input.FireChanged:Connect(function(held)
		if held then
			startFireLoop()
		end
	end)
	Input.AimChanged:Connect(function(held)
		WeaponController.Aiming = held
	end)
	Input.Action:Connect(function(action)
		local ammo = ClientState.Ammo
		if action == "Reload" then
			send({ Action = "Reload" })
		elseif action == "Primary" then
			send({ Action = "SwitchWeapon", Slot = "Primary" })
		elseif action == "Secondary" then
			send({ Action = "SwitchWeapon", Slot = "Secondary" })
		elseif action == "Medical" then
			local profile = ClientState.Profile
			local medId = profile and profile.loadout.Medical
			if medId then
				send({ Action = "UseMedical", ItemId = medId })
			end
		elseif action == "Interact" then
			local target = WeaponController.InteractTarget
			if target then
				send({ Action = "Interact", Target = target })
			end
		end
	end)
	-- Fire mode toggle (B)
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or input.KeyCode ~= Enum.KeyCode.B or not Input.Enabled then
			return
		end
		local ammo = ClientState.Ammo
		local weapon = currentWeapon()
		if ammo and weapon and #weapon.FireModes > 1 then
			local index = table.find(weapon.FireModes, ammo.FireMode) or 1
			send({ Action = "SetFireMode", FireMode = weapon.FireModes[index % #weapon.FireModes + 1] })
		end
	end)
	-- Tracers and shot sounds
	ClientState.FireFX:Connect(function(fx)
		if type(fx) ~= "table" then
			return
		end
		local mine = fx.ShooterUserId == Players.LocalPlayer.UserId
		local myRoot = characterRoot()
		local origin: Vector3? = if mine and myRoot then myRoot.Position + Vector3.new(0, 1.5, 0) else fx.Origin
		if origin then
			drawTracer(origin, fx.Hit, fx.Enemy)
		end
		SoundManager.Play(if fx.Enemy then "EnemyShot" else "Shot", if mine then 1 else 0.7)
	end)
end

-- Called every frame by the HUD while a match is active.
function WeaponController.Update(dt)
	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local state = ClientState.Match
	local active = state and state.Phase == "active" and humanoid and humanoid.Health > 0 and not (state.You and (state.You.Dead or state.You.Extracted))
	if not humanoid or not root then
		return
	end
	if not active then
		return
	end
	-- Movement state
	local wantSprint = Input.IsHeld("Sprint") and WeaponController.Stamina > 2 and not WeaponController.Crouching
	local moveDirection = humanoid.MoveDirection.Magnitude > 0.1
	WeaponController.Sprinting = wantSprint and moveDirection and not WeaponController.Aiming
	local baseSpeed = Config.Match.MaxWalkSpeed
	local speed = if WeaponController.Sprinting then Config.Match.SprintSpeed elseif WeaponController.Crouching then Config.Match.CrouchSpeed else baseSpeed
	if WeaponController.Aiming then
		speed *= 0.6
	end
	-- Operator speed bonus (server applies the same multiplier)
	local profile = ClientState.Profile
	local opBonus = 1
	if profile and profile.operator then
		local op = Operators.Get(profile.operator)
		opBonus = op and op.Bonus.WalkSpeedMultiplier or 1
	end
	humanoid.WalkSpeed = speed * opBonus
	humanoid.CameraOffset = if WeaponController.Crouching then Vector3.new(0, -1.2, 0) else Vector3.zero
	-- Stamina
	if WeaponController.Sprinting then
		WeaponController.Stamina = math.max(0, WeaponController.Stamina - dt * 22)
	else
		WeaponController.Stamina = math.min(100, WeaponController.Stamina + dt * 14)
	end
	-- Aim zoom
	local camera = workspace.CurrentCamera
	if camera then
		local targetFov = if WeaponController.Aiming then SettingsManager.Get("FOV") * 0.72 else SettingsManager.Get("FOV")
		camera.FieldOfView += (targetFov - camera.FieldOfView) * math.min(1, dt * 12)
	end
end

function WeaponController.ToggleCrouch()
	WeaponController.Crouching = not WeaponController.Crouching
end

-- Finds the nearest interactable under the crosshair for the prompt.
function WeaponController.ScanInteractables()
	local state = ClientState.Match
	local root = characterRoot()
	if not state or state.Phase ~= "active" or not root then
		WeaponController.InteractTarget = nil
		return nil
	end
	local camera = workspace.CurrentCamera
	local best, bestDist = nil, Config.Match.InteractRange + 6
	for _, obj in ipairs(CollectionService:GetTagged("MRW_Interactable")) do
		local part: any = if obj:IsA("BasePart") then obj else obj:FindFirstChildWhichIsA("BasePart")
		if part and obj:GetAttribute("Opened") ~= true then
			local pos = part.Position
			local dist = (pos - root.Position).Magnitude
			local toTarget = (pos - camera.CFrame.Position).Unit
			local facing = camera.CFrame.LookVector
			if dist <= bestDist and toTarget:Dot(facing) > 0.75 then
				best = obj
				bestDist = dist
			end
		end
	end
	WeaponController.InteractTarget = best
	if best then
		return best:GetAttribute("Prompt") or "[E] INTERACT"
	end
	return nil
end

return WeaponController
