--!nonstrict
-- ============================================================================
--  SOUND MANAGER — configurable audio. Every sound is optional: when the
--  developer has not set an asset ID in Config.Audio, nothing plays.
--  SoundGroups: Music / Environment / UI. Volumes come from player settings.
-- ============================================================================

local SoundService = game:GetService("SoundService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))

local SoundManager = {}

local groups: { [string]: SoundGroup } = {}
local volumes = { Master = 1, Music = 0.6, Environment = 0.8, UI = 0.8 }

local GROUP_OF = {
	UiHover = "UI",
	UiClick = "UI",
	UiConfirm = "UI",
	HitConfirm = "UI",
	DamageTaken = "UI",
	Reload = "UI",
	Pickup = "UI",
	ObjectiveComplete = "UI",
	ExtractionStart = "UI",
	LevelUp = "UI",
	MenuMusic = "Music",
	IntroAmbient = "Environment",
	LogoReveal = "Environment",
	Transition = "Environment",
	MatchAmbient = "Environment",
	Shot = "Environment",
	EnemyShot = "Environment",
}

function SoundManager.Init()
	for _, name in ipairs({ "Music", "Environment", "UI" }) do
		local group = SoundService:FindFirstChild("MRW_" .. name)
		if not group then
			group = Instance.new("SoundGroup")
			group.Name = "MRW_" .. name
			group.Parent = SoundService
		end
		groups[name] = group
	end
	SoundManager.ApplyVolumes()
end

function SoundManager.SetVolumes(settings)
	for _, key in ipairs({ "Master", "Music", "Environment", "UI" }) do
		local v = settings and settings[key]
		if type(v) == "number" then
			volumes[key] = math.clamp(v, 0, 1)
		end
	end
	SoundManager.ApplyVolumes()
end

function SoundManager.ApplyVolumes()
	for name, group in pairs(groups) do
		group.Volume = volumes.Master * (volumes[name] or 1)
	end
end

local function validId(id)
	return type(id) == "string" and (id:match("^rbxassetid://%d+$") ~= nil or id:match("^rbxasset://") ~= nil)
end

-- Plays a one-shot sound from Config.Audio[name]. Returns the Sound or nil.
function SoundManager.Play(name: string, volumeScale: number?): Sound?
	local id = Config.Audio[name]
	if not validId(id) then
		return nil
	end
	local group = groups[GROUP_OF[name] or "UI"]
	local sound = Instance.new("Sound")
	sound.Name = "MRW_" .. name
	sound.SoundId = id
	sound.Volume = volumeScale or 1
	sound.SoundGroup = group
	sound.Parent = SoundService
	local cleaned = false
	local function cleanup()
		if not cleaned then
			cleaned = true
			sound:Destroy()
		end
	end
	sound.Ended:Connect(cleanup)
	sound.Looped = false
	sound:Play()
	-- A sound that never loads (bad ID) is removed quietly.
	task.delay(6, function()
		if not sound.IsLoaded then
			cleanup()
		end
	end)
	return sound
end

-- Starts a looping ambient/music sound. Returns a handle with :Stop().
function SoundManager.PlayLoop(name: string, fadeSeconds: number?)
	local id = Config.Audio[name]
	if not validId(id) then
		return nil
	end
	local group = groups[GROUP_OF[name] or "Music"]
	local sound = Instance.new("Sound")
	sound.Name = "MRW_Loop_" .. name
	sound.SoundId = id
	sound.Looped = true
	sound.Volume = 0
	sound.SoundGroup = group
	sound.Parent = SoundService
	sound:Play()
	local target = 1
	local info = TweenInfo.new(fadeSeconds or 1.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local TweenService = game:GetService("TweenService")
	TweenService:Create(sound, info, { Volume = target }):Play()
	return {
		Sound = sound,
		Stop = function()
			local fade = TweenService:Create(sound, TweenInfo.new(0.8), { Volume = 0 })
			fade:Play()
			fade.Completed:Once(function()
				sound:Destroy()
			end)
		end,
	}
end

return SoundManager
