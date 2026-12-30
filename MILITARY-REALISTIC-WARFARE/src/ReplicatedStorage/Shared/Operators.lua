--!nonstrict
-- ============================================================================
--  OPERATORS — selectable characters with a real 3D model (built from parts
--  by RigBuilder), a palette, a role and a small gameplay bonus that is
--  applied by the server only.
-- ============================================================================

local Operators = {}

Operators.List = {
	{
		Id = "vanguard",
		Name = "VANGUARD",
		Role = "ASSAULT",
		Description = "Front-line rifleman. Trained to close distance under fire and hold ground once taken.",
		Bonus = { WalkSpeedMultiplier = 1.06 },
		BonusText = "+6% movement speed",
		Palette = {
			Uniform = Color3.fromRGB(72, 78, 58),
			Vest = Color3.fromRGB(46, 50, 40),
			Helmet = Color3.fromRGB(58, 62, 48),
			Skin = Color3.fromRGB(196, 150, 118),
			Visor = Color3.fromRGB(30, 34, 40),
			Accent = Color3.fromRGB(214, 169, 72),
		},
		EquipmentPreview = { "m4_carbine", "armor_plate", "bandage" },
		UnlockLevel = 1,
	},
	{
		Id = "ghost",
		Name = "GHOST",
		Role = "RECON",
		Description = "Pathfinder and observer. Moves quietly, spots first, and is gone before the patrol turns around.",
		Bonus = { StaminaMultiplier = 1.25, EnemyDetectionMultiplier = 0.8 },
		BonusText = "+25% stamina, harder to spot",
		Palette = {
			Uniform = Color3.fromRGB(52, 56, 62),
			Vest = Color3.fromRGB(34, 36, 40),
			Helmet = Color3.fromRGB(40, 44, 50),
			Skin = Color3.fromRGB(170, 128, 100),
			Visor = Color3.fromRGB(20, 90, 110),
			Accent = Color3.fromRGB(80, 150, 220),
		},
		EquipmentPreview = { "mk12_dmr", "smoke_grenade", "stim_shot" },
		UnlockLevel = 2,
	},
	{
		Id = "bulwark",
		Name = "BULWARK",
		Role = "SUPPORT",
		Description = "Heavy weapons specialist. Carries the line so the squad can move behind it.",
		Bonus = { MaxHealthBonus = 20, DamageReduction = 0.08 },
		BonusText = "+20 health, -8% damage taken",
		Palette = {
			Uniform = Color3.fromRGB(84, 70, 56),
			Vest = Color3.fromRGB(60, 48, 38),
			Helmet = Color3.fromRGB(66, 54, 42),
			Skin = Color3.fromRGB(150, 108, 84),
			Visor = Color3.fromRGB(40, 36, 30),
			Accent = Color3.fromRGB(200, 90, 70),
		},
		EquipmentPreview = { "ak_platform", "armor_plate", "frag_grenade" },
		UnlockLevel = 4,
	},
	{
		Id = "ember",
		Name = "EMBER",
		Role = "MEDIC",
		Description = "Combat medic. Keeps the squad on its feet when the odds turn.",
		Bonus = { HealingMultiplier = 1.3, MedicalCarryBonus = 1 },
		BonusText = "+30% healing, +1 medical carry",
		Palette = {
			Uniform = Color3.fromRGB(76, 80, 84),
			Vest = Color3.fromRGB(52, 56, 60),
			Helmet = Color3.fromRGB(220, 220, 214),
			Skin = Color3.fromRGB(206, 160, 126),
			Visor = Color3.fromRGB(40, 44, 48),
			Accent = Color3.fromRGB(90, 180, 110),
		},
		EquipmentPreview = { "mp5_smg", "armor_plate", "medkit" },
		UnlockLevel = 7,
	},
}

local byId = {}
for _, op in ipairs(Operators.List) do
	byId[op.Id] = op
end

function Operators.Get(id)
	return byId[id]
end

function Operators.Default()
	return Operators.List[1]
end

return Operators
