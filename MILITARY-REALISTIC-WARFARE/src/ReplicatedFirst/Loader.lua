--!nonstrict
-- ============================================================================
--  LOADER (LocalScript, ReplicatedFirst) — runs before anything else and
--  starts the cinematic intro followed by the loading screen.
-- ============================================================================

local LoadingScreen = require(script.Parent:WaitForChild("LoadingScreen"))

task.spawn(LoadingScreen.Run)
