--!nonstrict
-- ============================================================================
--  COMBAT SERVICE — server-authoritative weapons, damage and death.
--
--  The client only sends *requests*: { Action = "Fire", WeaponId, Direction }.
--  The server validates phase, rate, ammo, direction, performs its own
--  raycast from the character's head and applies damage. Damage numbers,
--  kills and rewards are never supplied by the client.
-- ============================================================================

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Items = require(Shared:WaitForChild("Items"))
local Operators = require(Shared:WaitForChild("Operators"))
local WeaponModels = require(Shared:WaitForChild("WeaponModels"))
local Net = require(Shared:WaitForChild("Net"))
local Config = require(Shared:WaitForChild("Config"))

local Server = script.Parent.Parent
local Validation = require(Server:WaitForChild("Validation"))

local CombatService = {}

local DEG = math.pi / 180

local function eventTo(player, payload)
	local remote = Net.RE("RE_MatchEvent")
	if remote and player.Parent then
		remote:FireClient(player, payload)
	end
end

local function eventAll(payload)
	local remote = Net.RE("RE_MatchEvent")
	if remote then
		remote:FireAllClients(payload)
	end
end

local function fireFX(payload)
	local remote = Net.RE("RE_FireFX")
	if remote then
		remote:FireAllClients(payload)
	end
end

local function armorReduction(session, player)
	local info = session.Players[player]
	if not info then
		return 0
	end
	return info.DamageReduction or 0
end

local function sendAmmo(player, ws)
	local slot = ws.Slots[ws.Equipped]
	eventTo(player, {
		Type = "Ammo",
		Slot = ws.Equipped,
		WeaponId = slot.Id,
		Mag = slot.Mag,
		Reserve = slot.Reserve,
		Reloading = ws.Reloading,
		ReloadEndsAt = ws.ReloadEndsAt,
		FireMode = ws.FireMode,
		ServerTime = os.clock(),
	})
end

local function newWeaponState(player, profile)
	local ws = { Slots = {}, Equipped = "Primary", Reloading = false, ReloadEndsAt = 0, LastShot = 0, FireMode = "AUTO" }
	-- A player whose profile could not be loaded still gets the starter loadout.
	local loadout = profile.loadout or Items.StarterLoadout
	for _, slot in ipairs({ "Primary", "Secondary" }) do
		local id = loadout[slot]
		local weapon = Items.GetWeapon(id)
		if weapon then
			ws.Slots[slot] = { Id = weapon.Id, Mag = weapon.MagSize, Reserve = weapon.Reserve }
		end
	end
	if not ws.Slots.Primary then
		ws.Slots.Primary = { Id = Items.Weapons[1].Id, Mag = Items.Weapons[1].MagSize, Reserve = Items.Weapons[1].Reserve }
	end
	if not ws.Slots.Secondary then
		ws.Slots.Secondary = nil
		ws.Equipped = "Primary"
	end
	local first = Items.GetWeapon(ws.Slots[ws.Equipped].Id)
	if first then
		ws.FireMode = first.FireModes[1] or "SEMI"
	end
	return ws
end

-- Called when a player's character is (re)spawned during a match.
function CombatService.SetupPlayer(session, player, profile)
	local info = session.Players[player]
	if not info then
		return
	end
	local ws = info.Weapons
	if not ws then
		ws = newWeaponState(player, profile or {})
		info.Weapons = ws
		-- Restore ammo from the previous life where it makes sense (TDM respawn)
		if info.SavedAmmo then
			ws.Slots = info.SavedAmmo
			ws.Equipped = info.SavedEquipped or "Primary"
		end
	end
	local character = player.Character
	if not character then
		return
	end
	-- Operator bonuses (server-side only)
	local op = Operators.Get(info.OperatorId) or Operators.Default()
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local level = info.Level or 1
	if humanoid then
		humanoid.MaxHealth = Config.Match.StartingHealth + ((op.Bonus.MaxHealthBonus or 0) + (level - 1) * 0.5)
		humanoid.Health = humanoid.MaxHealth
		humanoid.WalkSpeed = Config.Match.MaxWalkSpeed * (op.Bonus.WalkSpeedMultiplier or 1)
		humanoid.AutoRotate = true
		humanoid.BreakJointsOnDeath = false
	end
	info.DamageReduction = (op.Bonus.DamageReduction or 0) + armorReduction(session, player)
	for _, eq in ipairs(info.Equipment or {}) do
		local item = Items.Get(eq)
		if item and item.DamageReduction then
			info.DamageReduction += item.DamageReduction
		end
	end
	if root then
		root:SetAttribute("MRW_Team", info.Team or "ALPHA")
	end
	-- Cosmetic gear from the operator palette + weapon prop
	task.defer(function()
		pcall(function()
			local palette = op.Palette
			local torso = character:FindFirstChild("Torso") or character:FindFirstChild("UpperTorso")
			local head = character:FindFirstChild("Head")
			if torso and torso:IsA("BasePart") then
				local vest = Instance.new("Part")
				vest.Name = "MRW_Vest"
				vest.Size = torso.Size + Vector3.new(0.15, 0.1, 0.3)
				vest.Color = palette.Vest
				vest.Material = Enum.Material.Fabric
				vest.CanCollide = false
				vest.Massless = true
				vest.CFrame = torso.CFrame
				local weld = Instance.new("WeldConstraint")
				weld.Part0 = torso
				weld.Part1 = vest
				weld.Parent = torso
				vest.Parent = character
			end
			if head and head:IsA("BasePart") then
				local helmet = Instance.new("Part")
				helmet.Name = "MRW_Helmet"
				helmet.Shape = Enum.PartType.Ball
				helmet.Size = Vector3.new(1.7, 1.7, 1.7)
				helmet.Color = palette.Helmet
				helmet.Material = Enum.Material.SmoothPlastic
				helmet.CanCollide = false
				helmet.Massless = true
				helmet.CFrame = head.CFrame * CFrame.new(0, 0.25, 0)
				local weld = Instance.new("WeldConstraint")
				weld.Part0 = head
				weld.Part1 = helmet
				weld.Parent = head
				helmet.Parent = character
			end
			local slot = ws.Slots[ws.Equipped]
			if slot then
				WeaponModels.Equip(character, slot.Id)
			end
		end)
	end)
	info.Dead = false
	info.RespawnAt = nil
	info.UsingMedical = nil
	ws.Reloading = false
	sendAmmo(player, ws)
end

local function isTeammate(session, a, b)
	local ia, ib = session.Players[a], session.Players[b]
	return ia and ib and ia.Team ~= nil and ia.Team == ib.Team
end

-- Applies damage to a PLAYER (from another player or AI). Handles death.
function CombatService.ApplyDamageToPlayer(session, victimPlayer, amount, attackerUserId, sourceModel)
	local info = session.Players[victimPlayer]
	local character = victimPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not info or not humanoid or info.Dead or humanoid.Health <= 0 then
		return false
	end
	if session.Phase ~= "active" then
		return false
	end
	amount = amount * (1 - math.clamp(info.DamageReduction or 0, 0, 0.8))
	humanoid:TakeDamage(amount)
	eventTo(victimPlayer, { Type = "Damaged", Amount = amount, From = attackerUserId or 0, Health = humanoid.Health, MaxHealth = humanoid.MaxHealth })
	if humanoid.Health <= 0 then
		info.Dead = true
		info.Deaths += 1
		info.DiedAt = os.clock()
		if info.LootValue > 0 then
			-- Unsecured loot is lost on death.
			info.LostLoot = info.LootValue
			info.Loot = {}
			info.LootValue = 0
			eventTo(victimPlayer, { Type = "LootLost", Value = info.LostLoot })
		end
		if attackerUserId and attackerUserId > 0 then
			local killer = Players:GetPlayerByUserId(attackerUserId)
			if killer then
				local ki = session.Players[killer]
				if ki and killer ~= victimPlayer then
					ki.Kills += 1
					if session.Mode.TeamBased and ki.Team then
						session.Score[ki.Team] = (session.Score[ki.Team] or 0) + 1
					end
				end
			end
		else
			info.KilledByAI = true
		end
		eventAll({ Type = "Kill", VictimName = victimPlayer.Name, VictimUserId = victimPlayer.UserId, AttackerUserId = attackerUserId or 0, AttackerName = attackerUserId and attackerUserId > 0 and (Players:GetPlayerByUserId(attackerUserId) and Players:GetPlayerByUserId(attackerUserId).Name or "") or "HOSTILE" })
		if session.Mode.Respawn then
			info.RespawnAt = os.clock() + Config.Match.RespawnSec
		end
		if session.OnPlayerDeath then
			session.OnPlayerDeath(victimPlayer)
		end
		return true
	end
	return false
end

-- Applies damage to any humanoid (enemy or bot) and credits the killer.
local function damageHumanoid(session, attackerPlayer, model, humanoid, amount, isHeadshot)
	local victimPlayer = Players:GetPlayerFromCharacter(model)
	if victimPlayer then
		-- Friendly fire is disabled in team modes
		if session.Mode.TeamBased and isTeammate(session, attackerPlayer, victimPlayer) and attackerPlayer ~= victimPlayer then
			return false
		end
		return CombatService.ApplyDamageToPlayer(session, victimPlayer, amount, attackerPlayer.UserId, model), false
	end
	humanoid:TakeDamage(amount)
	local killed = humanoid.Health <= 0
	local attackerInfo = session.Players[attackerPlayer]
	if attackerInfo then
		attackerInfo.Damage += amount
		if killed then
			attackerInfo.Kills += 1
			if session.Mode.TeamBased and attackerInfo.Team then
				session.Score[attackerInfo.Team] = (session.Score[attackerInfo.Team] or 0) + 1
			end
			local unit = session.Units[model]
			local victimName = unit and unit.Name or model.Name
			local team = unit and unit.Team or nil
			eventAll({ Type = "Kill", VictimName = victimName, VictimUserId = 0, AttackerUserId = attackerPlayer.UserId, AttackerName = attackerPlayer.Name, VictimTeam = team })
			if session.OnUnitKilled then
				session.OnUnitKilled(model, attackerPlayer)
			end
		end
	end
	return killed
end

local function performShot(session, player, weapon, direction)
	local character = player.Character
	local head = character and (character:FindFirstChild("Head") :: BasePart?)
	if not head then
		return
	end
	local origin = head.Position
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	params.IgnoreWater = true
	local spread = weapon.Spread * DEG
	local spreadDir = CFrame.new(Vector3.zero, direction) * CFrame.Angles((math.random() - 0.5) * 2 * spread, (math.random() - 0.5) * 2 * spread, 0)
	local finalDir = (spreadDir.LookVector :: Vector3).Unit
	local result = workspace:Raycast(origin, finalDir * weapon.Range, params)
	local hitPos = result and result.Position or (origin + finalDir * weapon.Range)
	if result then
		local model = result.Instance:FindFirstAncestorOfClass("Model")
		local humanoid = model and model:FindFirstChildOfClass("Humanoid")
		if humanoid and model ~= character and humanoid.Health > 0 then
			local isHeadshot = result.Instance.Name == "Head"
			local amount = weapon.Damage * (isHeadshot and (weapon.HeadshotMultiplier or 1.5) or 1)
			local killed = damageHumanoid(session, player, model, humanoid, amount, isHeadshot)
			if killed ~= false then
				eventTo(player, { Type = "Hit", Killed = killed == true, Headshot = isHeadshot, Damage = amount })
			end
		end
	end
	fireFX({ ShooterUserId = player.UserId, Origin = origin, Hit = hitPos, WeaponId = weapon.Id, Enemy = false })
end

local function finishReload(session, player, ws)
	local slot = ws.Slots[ws.Equipped]
	local weapon = Items.GetWeapon(slot.Id)
	if not weapon then
		ws.Reloading = false
		return
	end
	local needed = weapon.MagSize - slot.Mag
	local taken = math.min(needed, slot.Reserve)
	slot.Mag += taken
	slot.Reserve -= taken
	ws.Reloading = false
	ws.ReloadEndsAt = 0
	sendAmmo(player, ws)
end

local function startReload(session, player, ws)
	local slot = ws.Slots[ws.Equipped]
	local weapon = Items.GetWeapon(slot.Id)
	if not weapon or ws.Reloading or slot.Mag >= weapon.MagSize or slot.Reserve <= 0 then
		return
	end
	ws.Reloading = true
	ws.ReloadEndsAt = os.clock() + weapon.ReloadTime
	sendAmmo(player, ws)
	task.delay(weapon.ReloadTime, function()
		if player.Parent and session.Players[player] and session.Players[player].Weapons == ws and ws.Reloading then
			finishReload(session, player, ws)
		end
	end)
end

local function useMedical(session, player, info, itemId)
	local item = Items.Get(itemId)
	if not item or item.Category ~= "medical" then
		return
	end
	if info.UsingMedical then
		return
	end
	local count = info.Medical[itemId] or 0
	if count <= 0 then
		eventTo(player, { Type = "Medical", Done = false, Reason = "None left" })
		return
	end
	local op = Operators.Get(info.OperatorId) or Operators.Default()
	local heal = item.Heal * ((op.Bonus and op.Bonus.HealingMultiplier) or 1)
	info.UsingMedical = { ItemId = itemId, EndsAt = os.clock() + item.UseTime, Heal = heal, Stamina = item.Stamina or 0 }
	eventTo(player, { Type = "Medical", Done = false, ItemId = itemId, EndsAt = info.UsingMedical.EndsAt, Duration = item.UseTime })
	task.delay(item.UseTime, function()
		local current = session.Players[player]
		if not player.Parent or not current or current.UsingMedical ~= info.UsingMedical or current.Dead then
			return
		end
		current.UsingMedical = nil
		if (current.Medical[itemId] or 0) <= 0 then
			return
		end
		current.Medical[itemId] -= 1
		current.MedicalUsed[itemId] = (current.MedicalUsed[itemId] or 0) + 1
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + heal)
		end
		eventTo(player, { Type = "Medical", Done = true, ItemId = itemId, Heal = heal, Stamina = item.Stamina or 0 })
		eventTo(player, { Type = "Inventory", Medical = current.Medical })
	end)
end

local function throwGrenade(session, player, info, itemId)
	local item = Items.Get(itemId)
	if not item or item.Category ~= "equipment" or (itemId ~= "frag_grenade" and itemId ~= "smoke_grenade") then
		return
	end
	local count = info.EquipmentCounts[itemId] or 0
	if count <= 0 then
		eventTo(player, { Type = "Notice", Text = "No " .. item.Name:lower() .. " left" })
		return
	end
	if info.GrenadeCooldown and os.clock() < info.GrenadeCooldown then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local head = character and character:FindFirstChild("Head") :: BasePart?
	if not root or not head then
		return
	end
	info.GrenadeCooldown = os.clock() + 1.5
	info.EquipmentCounts[itemId] -= 1
	info.EquipmentUsed[itemId] = (info.EquipmentUsed[itemId] or 0) + 1
	local look = root.CFrame.LookVector
	local grenade = Instance.new("Part")
	grenade.Name = "MRW_Grenade_" .. player.UserId
	grenade.Size = Vector3.new(0.45, 0.45, 0.45)
	grenade.Color = itemId == "frag_grenade" and Color3.fromRGB(50, 60, 40) or Color3.fromRGB(190, 190, 190)
	grenade.Material = Enum.Material.Metal
	grenade.CanCollide = true
	grenade.CanQuery = false
	grenade.CFrame = head.CFrame * CFrame.new(0, 0, -1.5)
	grenade.Parent = workspace
	grenade:ApplyImpulse((look * 55 + Vector3.new(0, 22, 0)) * grenade.AssemblyMass)
	eventTo(player, { Type = "Inventory", Equipment = info.EquipmentCounts })
	if itemId == "frag_grenade" then
		task.delay(2.4, function()
			if not grenade.Parent then
				return
			end
			local pos = grenade.Position
			grenade:Destroy()
			local explosion = Instance.new("Explosion")
			explosion.Position = pos
			explosion.BlastPressure = 0
			explosion.BlastRadius = 12
			explosion.DestroyJointRadiusPercent = 0
			explosion.ExplosionType = Enum.ExplosionType.NoCraters
			explosion.Parent = workspace
			eventAll({ Type = "Explosion", Position = pos, Radius = 12 })
			for _, model in ipairs(workspace:GetDescendants()) do
				if model:IsA("Model") and model:FindFirstChildOfClass("Humanoid") and (model.PrimaryPart or model:FindFirstChild("HumanoidRootPart")) then
					local hrp = (model.PrimaryPart or model:FindFirstChild("HumanoidRootPart")) :: BasePart
					local dist = (hrp.Position - pos).Magnitude
					if dist <= 12 then
						local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
						if humanoid.Health > 0 then
							local dmg = 95 * (1 - dist / 14)
							local victimPlayer = Players:GetPlayerFromCharacter(model)
							if victimPlayer then
								if victimPlayer ~= player and not (session.Mode.TeamBased and isTeammate(session, player, victimPlayer)) then
									CombatService.ApplyDamageToPlayer(session, victimPlayer, dmg, player.UserId, model)
								end
							else
								damageHumanoid(session, player, model, humanoid, dmg, false)
							end
						end
					end
				end
			end
		end)
	end
	if itemId == "smoke_grenade" then
		task.delay(2, function()
			if not grenade.Parent then
				return
			end
			grenade.Anchored = true
			grenade.CanCollide = false
			local emitter = Instance.new("ParticleEmitter")
			emitter.Texture = "rbxasset://textures/particles/smoke_main.dds"
			emitter.Color = ColorSequence.new(Color3.fromRGB(200, 200, 200))
			emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 4), NumberSequenceKeypoint.new(1, 12) })
			emitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) })
			emitter.Lifetime = NumberRange.new(3, 5)
			emitter.Rate = 25
			emitter.Speed = NumberRange.new(1, 3)
			emitter.LightInfluence = 1
			emitter.Parent = grenade
			task.delay(15, function()
				emitter.Enabled = false
				task.wait(5)
				grenade:Destroy()
			end)
		end)
	end
end

-- Entry point for every in-match client request.
function CombatService.HandleAction(session, player, payload)
	local info = session.Players[player]
	if not info or not Validation.IsTable(payload) or not Validation.IsString(payload.Action, 30) then
		return
	end
	local action = payload.Action
	if action == "Fire" then
		if session.Phase ~= "active" or info.Dead or info.Extracted then
			return
		end
		local ws = info.Weapons
		if not ws then
			return
		end
		local slot = ws.Slots[ws.Equipped]
		local weapon = slot and Items.GetWeapon(slot.Id)
		if not weapon or payload.WeaponId ~= weapon.Id then
			return
		end
		local now = os.clock()
		local interval = 1 / weapon.FireRate
		if ws.Reloading then
			if now >= ws.ReloadEndsAt then
				finishReload(session, player, ws)
			end
			if ws.Reloading then
				return
			end
		end
		if now - ws.LastShot < interval * 0.9 then
			return
		end
		if slot.Mag <= 0 then
			ws.LastShot = now
			eventTo(player, { Type = "DryFire" })
			startReload(session, player, ws)
			return
		end
		if not Validation.IsUnitDirection(payload.Direction, 0.1) then
			return
		end
		if info.UsingMedical then
			info.UsingMedical = nil
			eventTo(player, { Type = "Medical", Cancelled = true })
		end
		ws.LastShot = now
		slot.Mag -= 1
		performShot(session, player, weapon, payload.Direction)
		sendAmmo(player, ws)
	elseif action == "Reload" then
		local ws = info.Weapons
		if ws and not info.Dead then
			startReload(session, player, ws)
		end
	elseif action == "SwitchWeapon" then
		local ws = info.Weapons
		if ws and not info.Dead and (payload.Slot == "Primary" or payload.Slot == "Secondary") and ws.Slots[payload.Slot] then
			ws.Equipped = payload.Slot
			ws.Reloading = false
			ws.LastShot = 0
			local weapon = Items.GetWeapon(ws.Slots[payload.Slot].Id)
			if weapon then
				ws.FireMode = weapon.FireModes[1] or "SEMI"
			end
			if player.Character then
				WeaponModels.Equip(player.Character, ws.Slots[payload.Slot].Id)
			end
			sendAmmo(player, ws)
		end
	elseif action == "SetFireMode" then
		local ws = info.Weapons
		local slot = ws and ws.Slots[ws.Equipped]
		local weapon = slot and Items.GetWeapon(slot.Id)
		if weapon and Validation.IsString(payload.FireMode, 10) and table.find(weapon.FireModes, payload.FireMode) then
			ws.FireMode = payload.FireMode
			sendAmmo(player, ws)
		end
	elseif action == "UseMedical" then
		if session.Phase == "active" and not info.Dead and not info.Extracted and Validation.IsString(payload.ItemId, 40) then
			useMedical(session, player, info, payload.ItemId)
		end
	elseif action == "UseEquipment" then
		if session.Phase == "active" and not info.Dead and not info.Extracted and Validation.IsString(payload.ItemId, 40) then
			throwGrenade(session, player, info, payload.ItemId)
		end
	end
end

-- Per-frame upkeep: reloads that ended while the player did not fire, respawns.
function CombatService.Tick(session, dt)
	for player, info in pairs(session.Players) do
		local ws = info.Weapons
		if ws and ws.Reloading and os.clock() >= ws.ReloadEndsAt then
			finishReload(session, player, ws)
		end
		if info.RespawnAt and os.clock() >= info.RespawnAt and session.Phase == "active" and player.Parent then
			info.RespawnAt = nil
			info.SavedAmmo = ws and ws.Slots
			info.SavedEquipped = ws and ws.Equipped
			if session.RespawnPlayer then
				session.RespawnPlayer(player)
			end
		end
	end
end

-- Prepares per-player session info when the player joins the match.
function CombatService.InitSessionInfo(info, profile)
	info.Weapons = nil
	info.Medical = {}
	info.MedicalUsed = {}
	info.EquipmentCounts = {}
	info.EquipmentUsed = {}
	if profile then
		local loadout = profile.loadout
		for _, id in ipairs(loadout.Equipment or {}) do
			local item = Items.Get(id)
			if item then
				info.EquipmentCounts[id] = math.min(profile.inventory[id] or 1, item.Stack or 1)
			end
		end
		local medId = loadout.Medical
		local med = Items.Get(medId)
		if med then
			info.Medical[medId] = math.min(profile.inventory[medId] or 0, med.Stack or 1)
		end
	end
end

return CombatService
