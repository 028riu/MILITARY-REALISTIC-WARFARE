--!nonstrict
-- ============================================================================
--  MILITARY: REALISTIC WARFARE  —  CENTRAL CONFIGURATION
--  028RIU STUDIO
--
--  Everything that the developer must tune lives here:
--    * Place IDs (REAL IDs only — configured after publishing, never invented)
--    * Service names, timings, limits
--    * Optional audio / image asset IDs
--
--  This single ModuleScript is shared by the Lobby place and the Match place.
--  The build script places a small `PlaceSettings` module next to it that
--  tells the code which role the current place plays.
-- ============================================================================

local Config = {}

-- ---------------------------------------------------------------- identity --
Config.GameTitle = "MILITARY: REALISTIC WARFARE"
Config.GameTitleTop = "MILITARY"
Config.GameTitleBottom = "REALISTIC WARFARE"
Config.StudioName = "028RIU STUDIO"
Config.StudioTagline = "028RIU STUDIO GAME"
Config.Version = "2.0.0"
Config.BuildName = "MULTIPLAYER EXPANSION"

-- ------------------------------------------------------------------ places --
-- Which role this place plays: "Lobby" or "Match".
local placeSettingsModule = script.Parent:FindFirstChild("PlaceSettings")
if placeSettingsModule then
	local ok, settings = pcall(require, placeSettingsModule)
	if ok and type(settings) == "table" and type(settings.Role) == "string" then
		Config.PlaceRole = settings.Role
	end
end
if Config.PlaceRole ~= "Match" then
	Config.PlaceRole = "Lobby"
end

Config.IsLobby = Config.PlaceRole == "Lobby"
Config.IsMatch = Config.PlaceRole == "Match"

-- Place IDs belong to the SAME Roblox Universe (experience).
-- 0 means "not configured yet". The game detects this and explains what to do
-- instead of attempting a teleport to a fake place.
Config.Places = {
	LobbyPlaceId = 0, -- REQUIRED: PlaceId of MILITARY-REALISTIC-WARFARE-LOBBY
	MatchPlaceId = 0, -- REQUIRED: PlaceId of MILITARY-REALISTIC-WARFARE-MATCH
	-- Optional extra match places in the same universe; the matchmaker picks
	-- the least recently used one. Leave empty to always use MatchPlaceId.
	AdditionalMatchPlaceIds = {},
}

-- ---------------------------------------------------------------- services --
Config.Services = {
	ProfileDataStore = "MRW_Profile_v1",
	MatchmakingSortedMap = "MRW_Matchmaking_v1",
	MatchesSortedMap = "MRW_Matches_v1",
	MemoryStoreRetries = 3,
}

-- ------------------------------------------------------------ matchmaking --
Config.Matchmaking = {
	QueueTimeoutSec = 180, -- a player waits at most this long before the search fails
	MatchmakerTickSec = 6, -- how often lobby servers try to form matches
	MatchmakerTickJitterSec = 3, -- random extra delay so servers do not tick in lock-step
	FillWaitSec = 30, -- wait this long for a full server before starting with fewer players
	MaxReservationAttempts = 3,
	MatchFoundDisplaySec = 3.5, -- "MATCH FOUND" overlay duration before teleporting
	TeleportRetryDelaySec = 2,
	MaxQueueEntriesPerRead = 200,
	MatchRecordTTL = 900, -- seconds a reserved match record stays valid
	PollIntervalSec = 1,
}

-- ------------------------------------------------------------------- party --
Config.Party = {
	MaxSize = 4,
	InviteExpireSec = 30,
	MaxPendingInvites = 5,
}

-- ----------------------------------------------------------------- profile --
Config.Profile = {
	AutosaveSec = 120,
	LoadTimeoutSec = 20,
	SaveRetries = 3,
}

-- ------------------------------------------------------------------ match --
Config.Match = {
	WaitingForPlayersSec = 90, -- the match server waits this long for the roster
	BriefingSec = 12,
	ResultsScreenSec = 90, -- auto-return to lobby after this long on the results screen
	RespawnSec = 6,
	InteractRange = 10,
	ExtractionHoldSec = 8,
	StateBroadcastSec = 1,
	MaxEnemies = 14,
	StartingHealth = 100,
	MaxWalkSpeed = 16,
	SprintSpeed = 24,
	CrouchSpeed = 8,
}

-- ------------------------------------------------------------- rate limits --
-- requests per player: { burst, sustained per second }
Config.RateLimits = {
	default = {8, 12},
	fire = {3, 16},
	interact = {3, 4},
	profile = {2, 0.7},
	party = {6, 2},
	matchmaking = {4, 1},
}

-- ------------------------------------------------------------------- audio --
-- Every entry is optional. Leave "" to stay silent. Do NOT type asset IDs
-- that you have not uploaded yourself; replace these values with your own
-- uploaded audio asset IDs ("rbxassetid://...") in Studio.
-- The two built-in engine sounds below ship with Roblox and need no upload.
Config.Audio = {
	IntroAmbient = "",
	LogoReveal = "",
	Transition = "",
	MenuMusic = "",
	MatchAmbient = "",
	UiHover = "",
	UiClick = "rbxasset://sounds/electronicpingshort.wav",
	UiConfirm = "rbxasset://sounds/electronicpingshort.wav",
	HitConfirm = "rbxasset://sounds/snap.mp3",
	DamageTaken = "",
	Shot = "",
	EnemyShot = "",
	Reload = "",
	Pickup = "",
	ObjectiveComplete = "",
	ExtractionStart = "",
	LevelUp = "",
}

-- ------------------------------------------------------------------ images --
-- Optional artwork uploaded by the developer. When empty, the interface
-- builds its artwork procedurally (gradients, shapes and 3D viewports).
Config.Assets = {
	LoadingBackgroundImage = "",
	StudioLogoImage = "",
	GameLogoImage = "",
	CrosshairImage = "",
	MinimapImage = "",
}

-- ---------------------------------------------------------------- loading --
Config.Loading = {
	StageTimeoutSec = 25, -- a stage that exceeds this is marked "degraded" and loading continues
	PreloadAssets = { -- keep small: only assets that are needed on the first screen
	},
}

-- ---------------------------------------------------------- private match --
Config.PrivateMatch = {
	-- When AllowAllPlayers is true every player may create a private match.
	-- Set it to false and list user IDs to restrict the feature.
	AllowAllPlayers = true,
	AuthorizedUserIds = {},
	MaxPlayers = 12,
}

-- ------------------------------------------------------------------ debug --
Config.Debug = {
	StudioDebugMatches = true, -- in Studio the Match place runs a local bot match
	VerboseLogging = false,
}

-- ------------------------------------------------------------- progression --
Config.Progression = {
	BaseXpForLevel2 = 300, -- xp needed for level 2; each level needs 18% more
	XpGrowth = 1.18,
	MaxLevel = 60,
	Rewards = {
		Kill = 40,
		Assist = 15,
		Objective = 60,
		Extraction = 120,
		WinBonus = 100,
		MatchComplete = 50,
		CreditsPerMatch = 40,
		CreditsPerKill = 6,
	},
}

-- ------------------------------------------------------------ notifications --
Config.Notifications = {
	MaxVisible = 5,
	DefaultDuration = 4,
}

return Config
