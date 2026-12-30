--!nonstrict
-- ============================================================================
--  VALIDATION — server-side argument validation. Nothing received from a
--  client is trusted: every remote handler validates shape, type and range
--  before acting on it.
-- ============================================================================

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Progression = require(Shared:WaitForChild("Progression"))
local GameModes = require(Shared:WaitForChild("GameModes"))
local Util = require(Shared:WaitForChild("Util"))

local Validation = {}

function Validation.IsTable(value)
	return type(value) == "table"
end

function Validation.IsFiniteNumber(value, min, max)
	if type(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then
		return false
	end
	if min and value < min then
		return false
	end
	if max and value > max then
		return false
	end
	return true
end

function Validation.IsInteger(value, min, max)
	return Validation.IsFiniteNumber(value, min, max) and value == math.floor(value)
end

function Validation.IsVector3(value)
	if typeof(value) ~= "Vector3" then
		return false
	end
	return Validation.IsFiniteNumber(value.X) and Validation.IsFiniteNumber(value.Y) and Validation.IsFiniteNumber(value.Z)
end

function Validation.IsUnitDirection(value, tolerance)
	if not Validation.IsVector3(value) then
		return false
	end
	local magnitude = value.Magnitude
	return math.abs(magnitude - 1) <= (tolerance or 0.05)
end

function Validation.IsString(value, maxLength)
	return type(value) == "string" and #value <= (maxLength or 100)
end

function Validation.IsEnum(value, allowed)
	return Validation.IsString(value, 40) and table.find(allowed, value) ~= nil
end

function Validation.IsUserId(value)
	return Validation.IsInteger(value, 1, 1e10)
end

-- Settings payload from a client: returns a sanitized table or nil.
function Validation.SanitizeSettings(payload)
	if type(payload) ~= "table" then
		return nil
	end
	local settings = Util.Sanitize(Progression.SettingsSchema, payload)
	-- Range clamps for numeric sliders
	settings.Master = math.clamp(settings.Master, 0, 1)
	settings.Music = math.clamp(settings.Music, 0, 1)
	settings.Environment = math.clamp(settings.Environment, 0, 1)
	settings.UI = math.clamp(settings.UI, 0, 1)
	settings.Sensitivity = math.clamp(settings.Sensitivity, 0.1, 10)
	settings.FOV = math.clamp(settings.FOV, 50, 120)
	settings.CrosshairSize = math.clamp(settings.CrosshairSize, 0.5, 2)
	settings.HudScale = math.clamp(settings.HudScale, 0.8, 1.3)
	if not Validation.IsEnum(settings.CrosshairStyle, { "cross", "dot", "dynamic", "none" }) then
		settings.CrosshairStyle = "cross"
	end
	if not Validation.IsEnum(settings.CrosshairColor, { "accent", "white", "green", "red", "cyan" }) then
		settings.CrosshairColor = "accent"
	end
	if not Validation.IsEnum(settings.GraphicsQuality, { "auto", "low", "medium", "high" }) then
		settings.GraphicsQuality = "auto"
	end
	for action, key in pairs(settings.Keybinds) do
		if not Validation.IsString(key, 30) then
			settings.Keybinds[action] = Progression.SettingsSchema.Keybinds[action]
		end
	end
	return settings
end

function Validation.IsModeId(value)
	local mode = GameModes.Get(value)
	return mode ~= nil and mode.Implemented
end

return Validation
