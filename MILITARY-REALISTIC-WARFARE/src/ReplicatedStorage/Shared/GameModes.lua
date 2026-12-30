--!nonstrict
-- ============================================================================
--  GAME MODES
--  Each mode owns its own rules, configuration and match lifecycle hooks.
--  `Implemented = false` hides a mode from every selection screen, so a mode
--  is never offered before its gameplay exists.
-- ============================================================================

local GameModes = {}

GameModes.Maps = {
	{
		Id = "ridgeback",
		Name = "RIDGEBACK OUTPOST",
		Description = "A fortified frontier outpost carved into dry ridgelines. Tight compounds, long sightlines, hostile patrols.",
		Implemented = true,
	},
}
GameModes.DefaultMapId = "ridgeback"

GameModes.TeamNames = { ALPHA = "ALPHA", BRAVO = "BRAVO", HOSTILE = "HOSTILE" }

-- Lifecycle phases shared by every mode.
GameModes.Phases = {
	Waiting = "waiting", -- match server is collecting and validating the roster
	Briefing = "briefing", -- characters deployed, mission briefing on screen, movement frozen
	Active = "active", -- gameplay running
	Ending = "ending", -- gameplay stopped, results being finalised
	Results = "results", -- results screen visible
	Closed = "closed",
}

local modes = {}

modes.tdm = {
	Id = "tdm",
	Name = "TEAM DEATHMATCH",
	ShortName = "TDM",
	Implemented = true,
	TeamBased = true,
	Teams = { "ALPHA", "BRAVO" },
	MinPlayers = 2,
	MaxPlayers = 12,
	Bots = true,
	BotsPerTeam = 3,
	Duration = 600,
	ScoreLimit = 60,
	Respawn = true,
	FriendlyFire = false,
	UsesMinimap = true,
	ShowEnemiesOnMinimap = "OnFire", -- enemies appear only for a moment after they fire
	HasExtraction = false,
	MapId = "ridgeback",
	Briefing = "Two fireteams, one outpost. Work with your team, hold the lanes and eliminate the opposition. First team to reach the score limit wins; otherwise the higher score when the clock expires takes it.",
	Rules = {
		"Eliminations score one point for your team",
		"Respawn is enabled with a short delay",
		"Friendly fire is disabled",
	},
	ObjectiveSchema = {
		{ Id = "score", Title = "TEAM SCORE", Description = "Eliminate hostiles", Target = 60 },
	},
}

modes.extraction = {
	Id = "extraction",
	Name = "EXTRACTION",
	ShortName = "EXTRACTION",
	Implemented = true,
	TeamBased = false,
	Teams = { "ALPHA" },
	MinPlayers = 1,
	MaxPlayers = 4,
	Bots = false,
	Enemies = 8,
	EnemyRespawnSec = 25,
	Duration = 900,
	Respawn = false,
	FriendlyFire = false,
	UsesMinimap = true,
	ShowEnemiesOnMinimap = "Never",
	HasExtraction = true,
	IntelRequired = 2,
	MapId = "ridgeback",
	Briefing = "Insert with your squad, recover two intel caches from the outpost and get to the extraction pad. Loot containers on the way: whatever you carry out is yours. If the whole squad goes down, the mission fails.",
	Rules = {
		"Recover 2 intel caches",
		"Reach the extraction pad and hold it",
		"Loot is kept only if you extract",
		"No respawns: a squad wipe ends the mission",
	},
	ObjectiveSchema = {
		{ Id = "intel", Title = "RECOVER INTEL", Description = "Collect intel caches in the outpost", Target = 2, Required = true },
		{ Id = "extract", Title = "EXTRACT", Description = "Reach the extraction pad and hold the zone", Target = 1, Required = true, LockedBy = "intel" },
		{ Id = "loot", Title = "LOOT", Description = "Optional: collect equipment to keep", Target = 1, Required = false },
	},
}

modes.survival = {
	Id = "survival",
	Name = "TACTICAL SURVIVAL",
	ShortName = "SURVIVAL",
	Implemented = true,
	TeamBased = false,
	Teams = { "ALPHA" },
	MinPlayers = 1,
	MaxPlayers = 4,
	Bots = false,
	Enemies = 6,
	EnemyRespawnSec = 20,
	EnemyEscalation = 2, -- extra hostiles every escalation interval
	EscalationSec = 120,
	Duration = 900,
	Respawn = false,
	FriendlyFire = false,
	UsesMinimap = true,
	ShowEnemiesOnMinimap = "Never",
	HasExtraction = true,
	MapId = "ridgeback",
	Briefing = "Hostile patrols sweep the outpost in waves. Move through the compound, collect equipment from containers and decide when to leave. The longer you stay, the more you can carry and the harder it gets. Extract to keep everything.",
	Rules = {
		"Collect equipment from containers",
		"Hostile pressure increases over time",
		"Extract to keep what you carry",
		"No respawns: a squad wipe ends the mission",
	},
	ObjectiveSchema = {
		{ Id = "loot", Title = "COLLECT EQUIPMENT", Description = "Open containers and collect gear", Target = 1, Required = false },
		{ Id = "extract", Title = "EXTRACT", Description = "Reach the extraction pad and hold the zone", Target = 1, Required = true },
	},
}

modes.recon = {
	Id = "recon",
	Name = "RECONNAISSANCE",
	ShortName = "RECON",
	Implemented = true,
	TeamBased = false,
	Teams = { "ALPHA" },
	MinPlayers = 1,
	MaxPlayers = 6,
	Bots = false,
	Enemies = 7,
	EnemyRespawnSec = 30,
	Duration = 720,
	Respawn = true,
	FriendlyFire = false,
	UsesMinimap = true,
	ShowEnemiesOnMinimap = "Never",
	HasExtraction = true,
	SurveyPoints = 4,
	SurveyHoldSec = 6,
	MapId = "ridgeback",
	Briefing = "Survey four points of interest across the outpost and recover the intelligence drives hidden there. Hold each survey zone long enough to map it. Extraction is optional but pays a bonus.",
	Rules = {
		"Hold 4 survey zones to map them",
		"Recover intel drives for bonus rewards",
		"Respawn is enabled",
	},
	ObjectiveSchema = {
		{ Id = "survey", Title = "SURVEY POINTS", Description = "Hold each survey zone to map it", Target = 4, Required = true },
		{ Id = "drives", Title = "INTEL DRIVES", Description = "Recover intel drives for a bonus", Target = 3, Required = false },
		{ Id = "extract", Title = "EXTRACT", Description = "Optional: extract for a bonus", Target = 1, Required = false },
	},
}

modes.private = {
	Id = "private",
	Name = "PRIVATE MATCH",
	ShortName = "PRIVATE",
	Implemented = true,
	TeamBased = false, -- inherits from the chosen base mode
	Teams = { "ALPHA" },
	MinPlayers = 1,
	MaxPlayers = 12,
	UsesMinimap = true,
	ShowEnemiesOnMinimap = "Never",
	HasExtraction = false,
	MapId = "ridgeback",
	Briefing = "Private session. The host chooses the ruleset.",
	Rules = {
		"Only players on the roster can join",
		"The host selects the base ruleset",
	},
	ObjectiveSchema = {},
	-- Rulesets a private host may pick from:
	BaseModes = { "tdm", "extraction", "survival", "recon" },
}

GameModes.Modes = modes

function GameModes.Get(id)
	if type(id) ~= "string" then
		return nil
	end
	return modes[id]
end

-- Modes that may be selected in the matchmaking interface.
function GameModes.Selectable()
	local list = {}
	for _, id in ipairs({ "tdm", "extraction", "survival", "recon", "private" }) do
		local m = modes[id]
		if m and m.Implemented then
			table.insert(list, m)
		end
	end
	return list
end

function GameModes.GetMap(id)
	for _, map in ipairs(GameModes.Maps) do
		if map.Id == id and map.Implemented then
			return map
		end
	end
	return GameModes.Maps[1]
end

-- Resolve the effective rules for a queue request. Private matches inherit
-- everything from their base mode except the identity fields.
function GameModes.Resolve(modeId, privateBaseId)
	local mode = GameModes.Get(modeId)
	if not mode then
		return nil, "Unknown game mode"
	end
	if mode.Id == "private" then
		local base = GameModes.Get(privateBaseId)
		if not base or base.Id == "private" or not base.Implemented then
			return nil, "Invalid private match ruleset"
		end
		local resolved = {}
		for k, v in pairs(base) do
			resolved[k] = v
		end
		resolved.Id = "private"
		resolved.Name = "PRIVATE MATCH"
		resolved.ShortName = "PRIVATE"
		resolved.BaseMode = base.Id
		resolved.MaxPlayers = math.min(base.MaxPlayers, mode.MaxPlayers)
		resolved.IsPrivate = true
		resolved.UsesMinimap = base.UsesMinimap
		resolved.HasExtraction = base.HasExtraction
		resolved.TeamBased = base.TeamBased
		resolved.Teams = base.Teams
		return resolved
	end
	local copy = {}
	for k, v in pairs(mode) do
		copy[k] = v
	end
	return copy
end

return GameModes
