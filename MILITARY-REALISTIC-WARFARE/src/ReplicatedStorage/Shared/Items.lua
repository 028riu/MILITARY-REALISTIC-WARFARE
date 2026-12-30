--!nonstrict
-- ============================================================================
--  ITEM CATALOG — weapons, equipment, medical supplies, intel and loot.
--  All balance values are server-authoritative; clients only read names,
--  descriptions and icons for display.
-- ============================================================================

local Items = {}

-- Weapon `Model` selects a procedural weapon model (see WeaponModels).
Items.Weapons = {
	{
		Id = "m4_carbine",
		Name = "M4 CARBINE",
		Type = "ASSAULT RIFLE",
		Slot = "Primary",
		Damage = 24,
		FireRate = 10, -- shots per second
		MagSize = 30,
		Reserve = 120,
		Range = 380,
		Spread = 1.1, -- degrees of cone
		Automatic = true,
		FireModes = { "AUTO", "SEMI" },
		ReloadTime = 2.2,
		HeadshotMultiplier = 1.8,
		Model = "rifle",
		UnlockLevel = 1,
		Description = "Balanced automatic rifle. Reliable at every range.",
	},
	{
		Id = "ak_platform",
		Name = "AK PLATFORM",
		Type = "ASSAULT RIFLE",
		Slot = "Primary",
		Damage = 32,
		FireRate = 7.5,
		MagSize = 30,
		Reserve = 120,
		Range = 360,
		Spread = 1.6,
		Automatic = true,
		FireModes = { "AUTO", "SEMI" },
		ReloadTime = 2.6,
		HeadshotMultiplier = 1.8,
		Model = "rifle_heavy",
		UnlockLevel = 3,
		Description = "Hard hitting, harder to control. Wins close fights.",
	},
	{
		Id = "mp5_smg",
		Name = "MP5 SMG",
		Type = "SUBMACHINE GUN",
		Slot = "Primary",
		Damage = 18,
		FireRate = 13,
		MagSize = 30,
		Reserve = 150,
		Range = 220,
		Spread = 1.9,
		Automatic = true,
		FireModes = { "AUTO", "SEMI" },
		ReloadTime = 1.9,
		HeadshotMultiplier = 1.6,
		Model = "smg",
		UnlockLevel = 2,
		Description = "Fast and mobile. Built for compound clearing.",
	},
	{
		Id = "mk12_dmr",
		Name = "MK12 DMR",
		Type = "MARKSMAN RIFLE",
		Slot = "Primary",
		Damage = 58,
		FireRate = 3,
		MagSize = 15,
		Reserve = 60,
		Range = 520,
		Spread = 0.45,
		Automatic = false,
		FireModes = { "SEMI" },
		ReloadTime = 2.8,
		HeadshotMultiplier = 2.2,
		Model = "dmr",
		UnlockLevel = 6,
		Description = "Semi-automatic precision. Two body shots or one to the head.",
	},
	{
		Id = "m9_sidearm",
		Name = "M9 SIDEARM",
		Type = "PISTOL",
		Slot = "Secondary",
		Damage = 20,
		FireRate = 5,
		MagSize = 15,
		Reserve = 60,
		Range = 180,
		Spread = 1.4,
		Automatic = false,
		FireModes = { "SEMI" },
		ReloadTime = 1.5,
		HeadshotMultiplier = 1.7,
		Model = "pistol",
		UnlockLevel = 1,
		Description = "Standard issue sidearm. Always there when the mag runs dry.",
	},
	{
		Id = "r8_revolver",
		Name = "R8 REVOLVER",
		Type = "REVOLVER",
		Slot = "Secondary",
		Damage = 55,
		FireRate = 1.5,
		MagSize = 6,
		Reserve = 24,
		Range = 200,
		Spread = 0.9,
		Automatic = false,
		FireModes = { "SEMI" },
		ReloadTime = 2.6,
		HeadshotMultiplier = 2.0,
		Model = "revolver",
		UnlockLevel = 5,
		Description = "Six heavy rounds. Rewards a steady hand.",
	},
}

Items.Equipment = {
	{
		Id = "armor_plate",
		Name = "ARMOR PLATE",
		Type = "EQUIPMENT",
		DamageReduction = 0.25,
		Stack = 1,
		UnlockLevel = 1,
		Description = "Body armor. Reduces incoming damage by 25%.",
	},
	{
		Id = "smoke_grenade",
		Name = "SMOKE GRENADE",
		Type = "EQUIPMENT",
		Stack = 2,
		UnlockLevel = 2,
		Description = "Deploys a smoke screen for repositioning.",
	},
	{
		Id = "frag_grenade",
		Name = "FRAG GRENADE",
		Type = "EQUIPMENT",
		Stack = 2,
		UnlockLevel = 4,
		Description = "Throwable explosive with a wide blast radius.",
	},
}

Items.Medical = {
	{
		Id = "bandage",
		Name = "BANDAGE",
		Type = "MEDICAL",
		Heal = 30,
		UseTime = 2.0,
		Stack = 5,
		UnlockLevel = 1,
		Description = "Stops bleeding and restores 30 health.",
	},
	{
		Id = "medkit",
		Name = "FIELD MEDKIT",
		Type = "MEDICAL",
		Heal = 100,
		UseTime = 4.5,
		Stack = 2,
		UnlockLevel = 1,
		Description = "Restores full health. Slow to apply.",
	},
	{
		Id = "stim_shot",
		Name = "STIM SHOT",
		Type = "MEDICAL",
		Heal = 10,
		Stamina = 100,
		UseTime = 1.0,
		Stack = 3,
		UnlockLevel = 3,
		Description = "Instantly restores stamina and a little health.",
	},
}

-- Loot items: carried in a match, kept only if extracted.
Items.Loot = {
	{ Id = "intel_documents", Name = "INTEL DOCUMENTS", Rarity = "RARE", Value = 180, Description = "Encoded orders recovered from the outpost." },
	{ Id = "encrypted_drive", Name = "ENCRYPTED DRIVE", Rarity = "EPIC", Value = 320, Description = "A sealed drive with patrol routes." },
	{ Id = "weapon_parts", Name = "WEAPON PARTS", Rarity = "COMMON", Value = 60, Description = "Serviceable parts for small arms." },
	{ Id = "medical_supplies", Name = "MEDICAL SUPPLIES", Rarity = "COMMON", Value = 70, Description = "Field dressings and injectors." },
	{ Id = "comms_module", Name = "COMMS MODULE", Rarity = "RARE", Value = 150, Description = "Long range radio hardware." },
	{ Id = "recon_drone", Name = "RECON DRONE", Rarity = "LEGENDARY", Value = 600, Description = "Intact reconnaissance drone." },
}

-- Objective items used by specific modes.
Items.Objectives = {
	{ Id = "intel_cache", Name = "INTEL CACHE", Description = "Recovered intelligence" },
	{ Id = "intel_drive", Name = "INTEL DRIVE", Description = "Survey data drive" },
}

-- Roll tables for loot containers: { item, chance (0-1), min, max }
Items.LootTables = {
	crate = {
		{ Id = "weapon_parts", Chance = 0.55, Min = 1, Max = 2 },
		{ Id = "medical_supplies", Chance = 0.45, Min = 1, Max = 2 },
		{ Id = "intel_documents", Chance = 0.25, Min = 1, Max = 1 },
		{ Id = "comms_module", Chance = 0.15, Min = 1, Max = 1 },
		{ Id = "encrypted_drive", Chance = 0.08, Min = 1, Max = 1 },
		{ Id = "recon_drone", Chance = 0.02, Min = 1, Max = 1 },
	},
	supply = {
		{ Id = "bandage", Chance = 0.5, Min = 1, Max = 2, Medical = true },
		{ Id = "medkit", Chance = 0.2, Min = 1, Max = 1, Medical = true },
		{ Id = "stim_shot", Chance = 0.25, Min = 1, Max = 1, Medical = true },
		{ Id = "weapon_parts", Chance = 0.4, Min = 1, Max = 2 },
	},
}

Items.StarterLoadout = {
	Primary = "m4_carbine",
	Secondary = "m9_sidearm",
	Equipment = { "armor_plate" },
	Medical = "bandage",
	Operator = "vanguard",
}

local byId = {}
local function index(list, category)
	for _, item in ipairs(list) do
		item.Category = category
		byId[item.Id] = item
	end
end
index(Items.Weapons, "weapon")
index(Items.Equipment, "equipment")
index(Items.Medical, "medical")
index(Items.Loot, "loot")
index(Items.Objectives, "objective")

function Items.Get(id)
	return byId[id]
end

function Items.GetWeapon(id)
	local item = byId[id]
	if item and item.Category == "weapon" then
		return item
	end
	return nil
end

function Items.InSlot(slot)
	local list = {}
	for _, w in ipairs(Items.Weapons) do
		if w.Slot == slot then
			table.insert(list, w)
		end
	end
	return list
end

function Items.Roll(tableId, rng)
	local lootTable = Items.LootTables[tableId]
	if not lootTable then
		return {}
	end
	local results = {}
	local random = rng or math.random
	for _, entry in ipairs(lootTable) do
		if random() <= entry.Chance then
			local count = math.random(entry.Min, entry.Max)
			if count > 0 then
				table.insert(results, { Id = entry.Id, Count = count })
			end
		end
	end
	return results
end

-- The inventory a brand new account owns.
function Items.StarterInventory()
	local inv = {}
	for _, w in ipairs(Items.Weapons) do
		if w.UnlockLevel <= 1 then
			inv[w.Id] = 1
		end
	end
	for _, e in ipairs(Items.Equipment) do
		if e.UnlockLevel <= 1 then
			inv[e.Id] = 1
		end
	end
	for _, m in ipairs(Items.Medical) do
		if m.UnlockLevel <= 1 then
			inv[m.Id] = m.Stack
		end
	end
	return inv
end

return Items
