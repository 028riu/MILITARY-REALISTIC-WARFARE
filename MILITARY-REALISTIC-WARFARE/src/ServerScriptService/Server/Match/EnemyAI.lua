--!nonstrict
-- ============================================================================
--  ENEMY AI — hostile patrols for co-op modes and team bots for TDM.
--  Units are part-built rigs with a Humanoid; all behaviour runs on the
--  server. Clients only receive FireFX events for tracers/sound.
-- ============================================================================

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local RigBuilder = require(Shared:WaitForChild("RigBuilder"))
local Net = require(Shared:WaitForChild("Net"))

local CombatService = require(script.Parent:WaitForChild("CombatService"))

local EnemyAI = {}

local HOSTILE_PALETTE = {
	Uniform = Color3.fromRGB(40, 44, 50),
	Vest = Color3.fromRGB(28, 30, 34),
	Helmet = Color3.fromRGB(50, 46, 40),
	Skin = Color3.fromRGB(176, 132, 104),
	Visor = Color3.fromRGB(120, 30, 30),
	Accent = Color3.fromRGB(190, 60, 50),
}
local BOT_PALETTES = {
	ALPHA = {
		Uniform = Color3.fromRGB(48, 70, 110),
		Vest = Color3.fromRGB(34, 48, 78),
		Helmet = Color3.fromRGB(52, 64, 92),
		Skin = Color3.fromRGB(190, 146, 114),
		Visor = Color3.fromRGB(30, 34, 40),
		Accent = Color3.fromRGB(90, 150, 230),
	},
	BRAVO = {
		Uniform = Color3.fromRGB(118, 56, 46),
		Vest = Color3.fromRGB(80, 40, 34),
		Helmet = Color3.fromRGB(96, 50, 42),
		Skin = Color3.fromRGB(150, 108, 84),
		Visor = Color3.fromRGB(30, 34, 40),
		Accent = Color3.fromRGB(230, 110, 90),
	},
}
local BOT_NAMES = { "RAVEN", "MACK", "OTTO", "DIESEL", "HALL", "JENSEN", "KOVAC", "REED", "SABLE", "TANNER", "VOSS", "WYATT" }
local WEAPONS = { "m4_carbine", "ak_platform", "mp5_smg" }

local function fireFX(payload)
	local remote = Net.RE("RE_FireFX")
	if remote then
		remote:FireAllClients(payload)
	end
end

local function findSpawns(prefix)
	local list = {}
	local map = workspace:FindFirstChild("Map")
	for _, part in ipairs(map and map:GetDescendants() or {}) do
		if part:IsA("BasePart") and part.Name:match("^" .. prefix) then
			table.insert(list, part)
		end
	end
	return list
end

local function newUnit(session, team, name, position, palette, weaponId, isBot)
	local model = RigBuilder.Build(palette, {
		Humanoid = true,
		DisplayName = name,
		Weapon = weaponId,
		Health = isBot and 100 or 80,
		WalkSpeed = isBot and 14 or 12,
	})
	model.Name = isBot and ("BOT_" .. name) or "HOSTILE"
	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	model.Parent = session.UnitFolder
	model:PivotTo(CFrame.new(position) * CFrame.Angles(0, math.rad(math.random(0, 360)), 0))
	local unit = {
		Model = model,
		Humanoid = humanoid,
		Team = team,
		Name = name,
		IsBot = isBot,
		Home = position,
		Target = nil,
		NextThink = 0,
		NextShot = 0,
		WanderTarget = nil,
		NextWander = 0,
		LastPosition = position,
		StuckTime = 0,
		Alive = true,
		WeaponId = weaponId,
	}
	session.Units[model] = unit
	humanoid.Died:Connect(function()
		unit.Alive = false
		unit.DiedAt = os.clock()
		task.delay(3, function()
			if model.Parent then
				model:Destroy()
			end
			session.Units[model] = nil
		end)
		-- Respawn budget handled by the maintenance loop
	end)
	return unit
end

local function hasLineOfSight(from, to, ignore)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.IgnoreWater = true
	local result = workspace:Raycast(from, to - from, params)
	return result == nil or result.Instance.CanCollide == false
end

local function candidates(session, unit)
	local list = {}
	for player, info in pairs(session.Players) do
		if player.Parent and not info.Dead and not info.Extracted and info.Team ~= unit.Team then
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if root and humanoid and humanoid.Health > 0 then
				table.insert(list, { Player = player, Root = root, Humanoid = humanoid, Info = info })
			end
		end
	end
	for model, other in pairs(session.Units) do
		if other ~= unit and other.Alive and other.Team ~= unit.Team and model.Parent then
			local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root and other.Humanoid.Health > 0 then
				table.insert(list, { Player = nil, Root = root, Humanoid = other.Humanoid, Info = nil, Model = model })
			end
		end
	end
	return list
end

local function pickTarget(session, unit, detectionRange)
	local root = unit.Model:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return nil
	end
	local best, bestDist = nil, detectionRange
	local ignore = { unit.Model }
	for _, cand in ipairs(candidates(session, unit)) do
		local dist = (cand.Root.Position - root.Position).Magnitude
		if dist < bestDist then
			local head = unit.Model:FindFirstChild("Head") :: BasePart?
			if head and hasLineOfSight(head.Position, cand.Root.Position, { ignore, cand.Root.Parent }) then
				best = cand
				bestDist = dist
			end
		end
	end
	return best, bestDist
end

local function shoot(session, unit, target, dist)
	local root = unit.Model:FindFirstChild("HumanoidRootPart") :: BasePart?
	local head = unit.Model:FindFirstChild("Head") :: BasePart?
	if not root or not head then
		return
	end
	local origin = head.Position
	local aim = target.Root.Position
	fireFX({ ShooterUserId = 0, Origin = origin, Hit = aim, WeaponId = unit.WeaponId, Enemy = true, Team = unit.Team })
	-- Accuracy falls with distance.
	local chance = math.clamp(0.75 - dist / 70, 0.12, 0.75)
	if math.random() > chance then
		return
	end
	local damage = math.random(7, 13)
	if target.Player then
		CombatService.ApplyDamageToPlayer(session, target.Player, damage, 0, unit.Model)
	else
		target.Humanoid:TakeDamage(damage)
		if target.Humanoid.Health <= 0 and session.OnUnitKilled then
			session.OnUnitKilled(target.Model, nil)
		end
	end
end

local function thinkUnit(session, unit, now)
	local humanoid = unit.Humanoid
	local root = unit.Model:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not unit.Alive or not root or not root.Parent or humanoid.Health <= 0 then
		return
	end
	local detection = 70
	if unit.Target == nil or (unit.Target.Player and (not unit.Target.Player.Parent or unit.Target.Info.Dead)) or (unit.Target.Model and not unit.Target.Model.Parent) then
		unit.Target = nil
	end
	if not unit.Target and now >= unit.NextThink then
		unit.NextThink = now + 0.4
		local target, dist = pickTarget(session, unit, detection)
		if target then
			unit.Target = target
			unit.TargetDist = dist
		end
	end
	if unit.Target then
		local targetRoot = unit.Target.Root
		local dist = (targetRoot.Position - root.Position).Magnitude
		local shootRange = unit.IsBot and 38 or 32
		if dist > shootRange then
			humanoid:MoveTo(targetRoot.Position)
		else
			humanoid:MoveTo(root.Position)
			-- face the target
			local look = Vector3.new(targetRoot.Position.X - root.Position.X, 0, targetRoot.Position.Z - root.Position.Z)
			if look.Magnitude > 0.01 then
				root.CFrame = CFrame.new(root.Position, root.Position + look.Unit)
			end
			if now >= unit.NextShot then
				unit.NextShot = now + math.random(70, 160) / 100
				shoot(session, unit, unit.Target, dist)
			end
		end
		return
	end
	-- Wander around home
	if now >= unit.NextWander then
		unit.NextWander = now + math.random(4, 9)
		local angle = math.random() * math.pi * 2
		local radius = math.random(6, 22)
		unit.WanderTarget = unit.Home + Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
		humanoid:MoveTo(unit.WanderTarget)
	end
	-- Stuck detection
	if (root.Position - unit.LastPosition).Magnitude < 0.3 then
		unit.StuckTime += 0.3
		if unit.StuckTime > 1.5 then
			unit.StuckTime = 0
			unit.NextWander = 0
		end
	else
		unit.StuckTime = 0
	end
	unit.LastPosition = root.Position
end

function EnemyAI.Start(session)
	session.Units = session.Units or {}
	session.UnitFolder = session.UnitFolder or Instance.new("Folder")
	session.UnitFolder.Name = "MRW_Units"
	session.UnitFolder.Parent = workspace
	local mode = session.Mode
	local hostileSpawns = findSpawns("EnemySpawn_")
	local teamSpawns = { ALPHA = findSpawns("SpawnAlpha"), BRAVO = findSpawns("SpawnBravo") }
	session.HostileSpawns = hostileSpawns
	session.BotSpawns = teamSpawns

	local function spawnHostile()
		if #hostileSpawns == 0 then
			return
		end
		local spawn = hostileSpawns[math.random(1, #hostileSpawns)]
		newUnit(session, "HOSTILE", "HOSTILE", spawn.Position + Vector3.new(math.random(-4, 4), 0, math.random(-4, 4)), HOSTILE_PALETTE, WEAPONS[math.random(#WEAPONS)], false)
	end
	local function spawnBot(team)
		local spawns = teamSpawns[team]
		local pos = spawns[1] and spawns[1].Position or Vector3.new(0, 5, 0)
		local palette = BOT_PALETTES[team]
		local name = BOT_NAMES[math.random(#BOT_NAMES)]
		newUnit(session, team, name, pos + Vector3.new(math.random(-6, 6), 0, math.random(-6, 6)), palette, WEAPONS[math.random(#WEAPONS)], true)
	end

	local targetHostiles = mode.Enemies or 0
	session.BotTarget = 0
	if mode.Bots and mode.TeamBased then
		session.BotTarget = (mode.BotsPerTeam or 0) * 2
		for _ = 1, mode.BotsPerTeam or 0 do
			spawnBot("ALPHA")
			spawnBot("BRAVO")
		end
	end
	for _ = 1, targetHostiles do
		spawnHostile()
	end
	session.HostileTarget = targetHostiles

	local running = true
	session.StopAI = function()
		running = false
	end
	local accumulator = 0
	local conn = game:GetService("RunService").Heartbeat:Connect(function(dt)
		if not running or session.Phase ~= "active" then
			return
		end
		accumulator += dt
		if accumulator < 0.3 then
			return
		end
		accumulator = 0
		local now = os.clock()
		local hostiles, bots = 0, { ALPHA = 0, BRAVO = 0 }
		for _, unit in pairs(session.Units) do
			if unit.Alive then
				thinkUnit(session, unit, now)
				if unit.IsBot then
					bots[unit.Team] = (bots[unit.Team] or 0) + 1
				else
					hostiles += 1
				end
			end
		end
		-- Respawn budget
		local respawnSec = mode.EnemyRespawnSec or 20
		if session.Phase == "active" and hostiles < (session.HostileTarget or 0) and (not session.NextHostileSpawn or now >= session.NextHostileSpawn) then
			session.NextHostileSpawn = now + respawnSec
			spawnHostile()
		end
		if mode.Bots then
			for _, team in ipairs({ "ALPHA", "BRAVO" }) do
				if (bots[team] or 0) < (mode.BotsPerTeam or 0) and (not session.NextBotSpawn or now >= session.NextBotSpawn) then
					session.NextBotSpawn = now + (mode.RespawnSec or 5)
					spawnBot(team)
				end
			end
		end
		-- Survival escalation
		if mode.EnemyEscalation and session.Escalate then
			session.Escalate()
		end
	end)
	session.Cleanups = session.Cleanups or {}
	table.insert(session.Cleanups, function()
		conn:Disconnect()
	end)
	return {
		SpawnHostile = spawnHostile,
		SpawnBot = spawnBot,
	}
end

return EnemyAI
