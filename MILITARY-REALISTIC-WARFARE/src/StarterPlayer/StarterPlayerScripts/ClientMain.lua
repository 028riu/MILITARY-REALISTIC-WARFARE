--!nonstrict
-- ============================================================================
--  CLIENT MAIN — bootstrap for both places. Binds remotes, initialises the
--  client systems and, once the ReplicatedFirst loading experience has
--  finished, starts either the main menu (Lobby) or the match HUD (Match).
-- ============================================================================

local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Client = script.Parent:WaitForChild("Client")

local ClientState = require(Client:WaitForChild("ClientState"))
local SoundManager = require(Client:WaitForChild("SoundManager"))
local SettingsManager = require(Client:WaitForChild("SettingsManager"))
local NotificationManager = require(Client:WaitForChild("NotificationManager"))
local Input = require(Client:WaitForChild("Input"))
local LoadingScreen = require(ReplicatedFirst:WaitForChild("LoadingScreen"))

-- Bind as early as possible so no server payload is missed (the server also
-- resends the profile on request).
ClientState.Bind()
SoundManager.Init()
NotificationManager.Init()
SettingsManager.Init()
NotificationManager.SetVisible(SettingsManager.Get("ShowNotifications") ~= false)
Input.Init()

LoadingScreen.OnFinished(function()
	if LoadingScreen.SkippedByUser then
		-- Skipping is treated as a preference; it can be re-enabled in Settings.
		SettingsManager.Set("SkipIntro", true)
		NotificationManager.Notify("INFO", "INTRO SKIPPED", "The intro will be skipped next time. Re-enable it in Settings › Gameplay.", 5)
	end
	if #LoadingScreen.Warnings > 0 then
		local names = {}
		for _, warning in ipairs(LoadingScreen.Warnings) do
			table.insert(names, warning.Stage)
		end
		NotificationManager.Notify("WARNING", "LOADED WITH WARNINGS", "Slow or incomplete: " .. table.concat(names, ", "), 6)
	end
	local boot = LoadingScreen.Bootstrap
	if boot then
		ClientState.Services = boot.Services
		if boot.ProfileFailed then
			NotificationManager.Notify("WARNING", "PROGRESS NOT LOADED", "Your saved progress could not be read. Nothing will be saved this session.", 7)
		end
	end
	if ClientState.Role == "Match" then
		require(Client:WaitForChild("HUD"):WaitForChild("HUD")).Start()
	else
		require(Client:WaitForChild("Menu"):WaitForChild("MainMenu")).Start()
	end
end)
