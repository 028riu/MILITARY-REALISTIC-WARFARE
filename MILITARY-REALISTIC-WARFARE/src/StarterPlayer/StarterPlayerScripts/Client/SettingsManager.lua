--!nonstrict
-- ============================================================================
--  SETTINGS MANAGER — video, audio, controls and gameplay preferences.
--  Settings are applied locally immediately and saved to the player's
--  DataStore profile (debounced, validated on the server).
-- ============================================================================

local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Progression = require(Shared:WaitForChild("Progression"))
local Util = require(Shared:WaitForChild("Util"))
local Signal = require(Shared:WaitForChild("Signal"))
local Net = require(Shared:WaitForChild("Net"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local Widgets = require(script.Parent:WaitForChild("Widgets"))
local SoundManager = require(script.Parent:WaitForChild("SoundManager"))
local ClientState = require(script.Parent:WaitForChild("ClientState"))

local SettingsManager = {}
SettingsManager.Changed = Signal.new() -- (settings)
SettingsManager.Current = Util.Copy(Progression.SettingsSchema)

local savePending = false
local lightingEffects = {}

local function findLightingEffects()
	local lighting = game:GetService("Lighting")
	for _, name in ipairs({ "MRW_Bloom", "MRW_DOF", "MRW_SunRays", "MRW_ColorCorrection" }) do
		local inst = lighting:FindFirstChild(name)
		if inst then
			lightingEffects[name] = inst
		end
	end
end

function SettingsManager.Init()
	findLightingEffects()
	ClientState.ProfileChanged:Connect(function(profile)
		if profile and profile.settings then
			SettingsManager.Current = Util.Sanitize(Progression.SettingsSchema, profile.settings)
			SettingsManager.Apply()
		end
	end)
	SettingsManager.Apply()
end

function SettingsManager.Apply()
	local s = SettingsManager.Current
	-- Audio
	SoundManager.SetVolumes(s)
	-- Controls
	pcall(function()
		UserInputService.MouseIconSensitivity = math.clamp(s.Sensitivity, 0.1, 10)
	end)
	local player = Players.LocalPlayer
	local camera = workspace.CurrentCamera
	if camera then
		camera.FieldOfView = s.FOV
	end
	pcall(function()
		player.CameraMode = if s.FirstPerson then Enum.CameraMode.LockFirstPerson else Enum.CameraMode.Classic
		player.CameraMinZoomDistance = 0.5
		player.CameraMaxZoomDistance = 14
	end)
	-- Interface quality
	Widgets.InterfaceEffects = s.InterfaceEffects
	Theme.MotionScale = if s.ReduceMotion then 0.05 else 1
	-- Lighting preferences (local overrides of the scene's effects)
	for name, inst in pairs(lightingEffects) do
		if inst:IsA("PostEffect") then
			inst.Enabled = s.LightingEffects
		end
	end
	-- Video quality
	pcall(function()
		local gameSettings = UserSettings():GetService("UserGameSettings")
		if s.GraphicsQuality == "auto" then
			gameSettings.SavedQualityLevel = Enum.SavedQualitySetting.Automatic
		elseif s.GraphicsQuality == "low" then
			gameSettings.SavedQualityLevel = Enum.SavedQualitySetting.QualityLevel1
		elseif s.GraphicsQuality == "medium" then
			gameSettings.SavedQualityLevel = Enum.SavedQualitySetting.QualityLevel5
		else
			gameSettings.SavedQualityLevel = Enum.SavedQualitySetting.QualityLevel8
		end
	end)
	SettingsManager.Changed:Fire(s)
end

function SettingsManager.Get(key)
	return SettingsManager.Current[key]
end

function SettingsManager.Set(key, value)
	if SettingsManager.Current[key] == nil then
		return
	end
	SettingsManager.Current[key] = value
	SettingsManager.Apply()
	SettingsManager.Save()
end

function SettingsManager.SetKeybind(action, key)
	if SettingsManager.Current.Keybinds[action] == nil then
		return
	end
	SettingsManager.Current.Keybinds[action] = key
	SettingsManager.Changed:Fire(SettingsManager.Current)
	SettingsManager.Save()
end

function SettingsManager.Save()
	if savePending then
		return
	end
	savePending = true
	task.delay(1, function()
		savePending = false
		local remote = Net.RE("RE_Settings")
		if remote then
			remote:FireServer(SettingsManager.Current)
		end
	end)
end

return SettingsManager
