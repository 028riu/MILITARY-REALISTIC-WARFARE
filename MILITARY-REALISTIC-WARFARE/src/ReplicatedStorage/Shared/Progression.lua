--!nonstrict
-- ============================================================================
--  PROGRESSION — level curve, profile schema and reward processing.
--  The profile schema is the single source of truth for saved player data.
--  Reward processing runs on the SERVER only; clients receive results.
-- ============================================================================

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Items = require(Shared:WaitForChild("Items"))
local Operators = require(Shared:WaitForChild("Operators"))
local Missions = require(Shared:WaitForChild("Missions"))
local Util = require(Shared:WaitForChild("Util"))

local Progression = {}

Progression.SettingsSchema = {
	SkipIntro = false,
	Master = 1,
	Music = 0.6,
	Environment = 0.8,
	UI = 0.8,
	Sensitivity = 1,
	FOV = 80,
	FirstPerson = false,
	CameraShake = true,
	CrosshairColor = "accent",
	CrosshairStyle = "cross",
	CrosshairSize = 1,
	HudScale = 1,
	ShowMinimap = true,
	ShowTeammates = true,
	ShowNotifications = true,
	ShowFps = false,
	ReduceMotion = false,
	GraphicsQuality = "auto",
	LightingEffects = true,
	InterfaceEffects = true,
	Keybinds = {
		Interact = "E",
		Reload = "R",
		Sprint = "LeftShift",
		Crouch = "C",
		Medical = "Q",
		Primary = "One",
		Secondary = "Two",
		Map = "M",
	},
}

function Progression.DefaultProfile()
	return {
		version = 1,
		xp = 0,
		credits = 150,
		inventory = Items.StarterInventory(),
		loadout = Util.Copy(Items.StarterLoadout),
		operator = Items.StarterLoadout.Operator,
		stats = {
			Matches = 0,
			Wins = 0,
			Kills = 0,
			Deaths = 0,
			Assists = 0,
			DamageDealt = 0,
			Extractions = 0,
			Objectives = 0,
			LootValue = 0,
			PlayTime = 0,
		},
		missionProgress = {},
		missionsCompleted = 0,
		achievements = {},
		history = {},
		settings = Util.Copy(Progression.SettingsSchema),
		createdAt = os.time(),
		lastLogin = os.time(),
	}
end

-- XP required to go from `level` to `level + 1`.
function Progression.XpForLevel(level)
	local p = Config.Progression
	return math.floor(p.BaseXpForLevel2 * (p.XpGrowth ^ (level - 1)))
end

function Progression.LevelFromXp(xp)
	local p = Config.Progression
	local level = 1
	local remaining = math.max(0, xp or 0)
	while level < p.MaxLevel do
		local needed = Progression.XpForLevel(level)
		if remaining < needed then
			break
		end
		remaining -= needed
		level += 1
	end
	local needed = Progression.XpForLevel(level)
	return level, remaining, needed
end

-- Valid, sanitized profile from a DataStore response.
function Progression.SanitizeProfile(raw)
	local profile = Progression.DefaultProfile()
	if type(raw) ~= "table" then
		return profile
	end
	if type(raw.xp) == "number" and raw.xp >= 0 then
		profile.xp = math.floor(raw.xp)
	end
	if type(raw.credits) == "number" and raw.credits >= 0 then
		profile.credits = math.floor(raw.credits)
	end
	if type(raw.inventory) == "table" then
		for id, count in pairs(raw.inventory) do
			if Items.Get(id) and type(count) == "number" and count > 0 then
				profile.inventory[id] = math.floor(count)
			end
		end
	end
	local loadout = raw.loadout
	if type(loadout) == "table" then
		for _, slot in ipairs({ "Primary", "Secondary", "Medical" }) do
			local id = loadout[slot]
			if type(id) == "string" and profile.inventory[id] and Progression.ItemFitsSlot(id, slot) then
				profile.loadout[slot] = id
			end
		end
		if type(loadout.Equipment) == "table" then
			local equipment = {}
			for _, id in ipairs(loadout.Equipment) do
				if type(id) == "string" and profile.inventory[id] and Items.Get(id) and Items.Get(id).Category == "equipment" then
					table.insert(equipment, id)
				end
			end
			profile.loadout.Equipment = equipment
		end
	end
	if type(raw.operator) == "string" and Operators.Get(raw.operator) then
		local level = Progression.LevelFromXp(profile.xp)
		if Operators.Get(raw.operator).UnlockLevel <= level then
			profile.operator = raw.operator
		end
	end
	if type(raw.stats) == "table" then
		for key in pairs(profile.stats) do
			local v = raw.stats[key]
			if type(v) == "number" and v >= 0 then
				profile.stats[key] = v
			end
		end
	end
	if type(raw.missionProgress) == "table" then
		for id, v in pairs(raw.missionProgress) do
			if Missions.Get(id) and type(v) == "number" and v >= 0 then
				profile.missionProgress[id] = v
			end
		end
	end
	if type(raw.missionsCompleted) == "number" then
		profile.missionsCompleted = math.max(0, math.floor(raw.missionsCompleted))
	end
	if type(raw.achievements) == "table" then
		for _, a in ipairs(Missions.Achievements) do
			if raw.achievements[a.Id] == true then
				profile.achievements[a.Id] = true
			end
		end
	end
	if type(raw.history) == "table" then
		for _, entry in ipairs(raw.history) do
			if type(entry) == "table" and type(entry.mode) == "string" then
				table.insert(profile.history, {
					mode = entry.mode,
					map = type(entry.map) == "string" and entry.map or "unknown",
					result = type(entry.result) == "string" and entry.result or "unknown",
					kills = type(entry.kills) == "number" and entry.kills or 0,
					deaths = type(entry.deaths) == "number" and entry.deaths or 0,
					xp = type(entry.xp) == "number" and entry.xp or 0,
					time = type(entry.time) == "number" and entry.time or 0,
				})
			end
		end
		while #profile.history > 10 do
			table.remove(profile.history, 1)
		end
	end
	profile.settings = Util.Sanitize(Progression.SettingsSchema, raw.settings)
	if type(raw.createdAt) == "number" then
		profile.createdAt = raw.createdAt
	end
	return profile
end

function Progression.ItemFitsSlot(itemId, slot)
	local item = Items.Get(itemId)
	if not item then
		return false
	end
	if slot == "Primary" or slot == "Secondary" then
		return item.Category == "weapon" and item.Slot == slot
	end
	if slot == "Medical" then
		return item.Category == "medical"
	end
	return false
end

-- Does the account own the item, or would it unlock at its level?
function Progression.Owns(profile, itemId)
	return (profile.inventory[itemId] or 0) > 0
end

-- Everything that unlocks at `level` (weapons, equipment, medical, operators).
function Progression.UnlocksAtLevel(level)
	local unlocks = {}
	for _, list in ipairs({ Items.Weapons, Items.Equipment, Items.Medical }) do
		for _, item in ipairs(list) do
			if item.UnlockLevel == level then
				table.insert(unlocks, { Id = item.Id, Name = item.Name, Kind = string.upper(item.Category), Level = level })
			end
		end
	end
	for _, op in ipairs(Operators.List) do
		if op.UnlockLevel == level then
			table.insert(unlocks, { Id = op.Id, Name = op.Name, Kind = "OPERATOR", Level = level })
		end
	end
	return unlocks
end

function Progression.UnlockLevelOf(itemId)
	local item = Items.Get(itemId)
	if item then
		return item.UnlockLevel
	end
	local op = Operators.Get(itemId)
	if op then
		return op.UnlockLevel
	end
	return 1
end

-- Applies XP and returns the list of level-ups that occurred.
function Progression.AddXp(profile, amount)
	amount = math.floor(math.max(0, amount))
	if amount == 0 then
		return {}
	end
	local before = Progression.LevelFromXp(profile.xp)
	profile.xp += amount
	local after = Progression.LevelFromXp(profile.xp)
	local levels = {}
	for level = before + 1, after do
		table.insert(levels, { Level = level, Unlocks = Progression.UnlocksAtLevel(level) })
		-- Unlock weapons and gear at their level, and operators.
		for _, list in ipairs({ Items.Weapons, Items.Equipment, Items.Medical }) do
			for _, item in ipairs(list) do
				if item.UnlockLevel == level then
					profile.inventory[item.Id] = math.max(profile.inventory[item.Id] or 0, item.Category == "weapon" and 1 or item.Stack)
				end
			end
		end
	end
	return levels
end

-- Increments a stat, then advances missions/achievements that use it and
-- returns the notifications the player should see.
function Progression.ApplyStat(profile, stat, amount)
	-- "Level" is derived from XP and is not a stored counter.
	if stat ~= "Level" then
		profile.stats[stat] = (profile.stats[stat] or 0) + amount
	end
	return Progression.CheckMissions(profile, stat)
end

function Progression.CheckMissions(profile, metric)
	local notifications = {}
	for _, mission in ipairs(Missions.List) do
		if mission.Metric == metric then
			local progress = (profile.missionProgress[mission.Id] or 0) + 1
			if progress >= mission.Target then
				profile.missionProgress[mission.Id] = nil
				profile.missionsCompleted += 1
				profile.credits += mission.Reward.Credits
				local levels = Progression.AddXp(profile, mission.Reward.XP)
				table.insert(notifications, {
					Category = "MISSION",
					Title = "MISSION COMPLETE",
					Text = mission.Title .. " — +" .. mission.Reward.XP .. " XP, +" .. mission.Reward.Credits .. " credits",
				})
				Progression.ReportLevels(levels, notifications)
			else
				profile.missionProgress[mission.Id] = progress
			end
		end
	end
	for _, achievement in ipairs(Missions.Achievements) do
		if not profile.achievements[achievement.Id] and achievement.Metric == metric then
			local value = metric == "Level" and Progression.LevelFromXp(profile.xp) or profile.stats[metric]
			if value >= achievement.Target then
				profile.achievements[achievement.Id] = true
				table.insert(notifications, {
					Category = "SUCCESS",
					Title = "ACHIEVEMENT UNLOCKED",
					Text = achievement.Title .. " — " .. achievement.Description,
				})
			end
		end
	end
	return notifications
end

function Progression.ReportLevels(levels, notifications)
	for _, info in ipairs(levels) do
		local names = {}
		for _, unlock in ipairs(info.Unlocks) do
			table.insert(names, unlock.Name)
		end
		table.insert(notifications, {
			Category = "SUCCESS",
			Title = "LEVEL " .. info.Level .. " REACHED",
			Text = #names > 0 and ("Unlocked: " .. table.concat(names, ", ")) or "New rank achieved",
			Levels = levels,
		})
	end
end

return Progression
