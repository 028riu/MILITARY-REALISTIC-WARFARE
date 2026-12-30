--!nonstrict
-- ============================================================================
--  HUD — the complete in-game interface for the match place.
--    Top:      timer, mode, map, team scores, match status
--    Left:     minimap, mission/objective panel with distance
--    Bottom-L: health, stamina, status effects, medical availability
--    Center:   crosshair, hit/damage feedback, interaction prompt
--    Bottom-R: weapon silhouette, name, fire mode, magazine/reserve, reload
--    Top-R:    teammates, party, kill feed
-- ============================================================================

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Items = require(Shared:WaitForChild("Items"))
local Util = require(Shared:WaitForChild("Util"))
local Net = require(Shared:WaitForChild("Net"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local Widgets = require(script.Parent:WaitForChild("Widgets"))
local UIAnimator = require(script.Parent:WaitForChild("UIAnimator"))
local ClientState = require(script.Parent:WaitForChild("ClientState"))
local SettingsManager = require(script.Parent:WaitForChild("SettingsManager"))
local SoundManager = require(script.Parent:WaitForChild("SoundManager"))
local NotificationManager = require(script.Parent:WaitForChild("NotificationManager"))
local Input = require(script.Parent:WaitForChild("Input"))
local Crosshair = require(script:WaitForChild("Crosshair"))
local Minimap = require(script:WaitForChild("Minimap"))
local WeaponController = require(script:WaitForChild("WeaponController"))
local MatchLoading = require(script:WaitForChild("MatchLoading"))
local MatchResults = require(script:WaitForChild("MatchResults"))

local HUD = {}

local gui, root
local timerLabel, modeLabel, mapLabel, statusLabel, scoreAlpha, scoreBravo, scoreBar
local healthBar, healthLabel, staminaBar, statusChips, medicalLabel, medicalCount
local weaponViewport, weaponName, fireModeLabel, magLabel, reserveLabel, reloadBar
local teammatesList, killFeed, objectivePanel, objectiveList, extractionPanel, extractionBar, extractionLabel
local damageVignette, deathOverlay, deathLabel, deathSub, hitFlash
local started = false
local lastAmmoSignature = nil
local objectiveRows = {} -- [id] = { Frame, Bar, Progress, Status, Title }
local teammateRows = {}
local feedEntries = {}
local damageArcs = {}
local chips = {}

local function send(payload)
	local remote = Net.RE("RE_GameAction")
	if remote then
		remote:FireServer(payload)
	end
end

local function myCharacter()
	local character = Players.LocalPlayer.Character
	if not character then
		return nil, nil, nil
	end
	return character, character:FindFirstChildOfClass("Humanoid"), character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- ---------------------------------------------------------------- build --
local function buildTop()
	local top = Widgets.Frame(root, { BackgroundTransparency = 1, Size = UDim2.new(0, 520, 0, 92), Position = UDim2.new(0.5, -260, 0, 16) })
	local plate = Widgets.Frame(top, { BackgroundColor3 = Theme.Colors.Panel, BackgroundTransparency = 0.3, Size = UDim2.new(0, 260, 0, 50), Position = UDim2.new(0.5, -130, 0, 0), Corner = Theme.Radius, Stroke = true, StrokeColor = Theme.Colors.Border })
	timerLabel = Widgets.Label(plate, { Text = "00:00", Font = Theme.Fonts.Mono, TextSize = 30, TextColor3 = Theme.Colors.Text, Size = UDim2.new(1, 0, 1, 0), TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Center })
	modeLabel = Widgets.Label(top, { Text = "", Font = Theme.Fonts.Tech, TextSize = Theme.Text.Xs, TextColor3 = Theme.Colors.Accent, Size = UDim2.new(1, 0, 0, 14), Position = UDim2.new(0, 0, 0, 54), TextXAlignment = Enum.TextXAlignment.Center })
	mapLabel = Widgets.Label(top, { Text = "", Font = Theme.Fonts.Body, TextSize = Theme.Text.Xs, TextColor3 = Theme.Colors.TextDim, Size = UDim2.new(1, 0, 0, 12), Position = UDim2.new(0, 0, 0, 68), TextXAlignment = Enum.TextXAlignment.Center })
	statusLabel = Widgets.Label(top, { Text = "", Font = Theme.Fonts.Tech, TextSize = Theme.Text.Sm, TextColor3 = Theme.Colors.Warning, Size = UDim2.new(1, 0, 0, 14), Position = UDim2.new(0, 0, 0, 82), TextXAlignment = Enum.TextXAlignment.Center, TextTransparency = 1 })
	-- Team scores
	local scorePlate = Widgets.Frame(top, { BackgroundColor3 = Theme.Colors.Panel, BackgroundTransparency = 0.3, Size = UDim2.new(1, -280, 0, 50), Position = UDim2.new(0.5, 0, 0, 0), AnchorPoint = Vector2.new(0.5, 0), Visible = false, Corner = Theme.Radius, Stroke = true, StrokeColor = Theme.Colors.Border })
	scoreBar = scorePlate
	local left = Widgets.Frame(scorePlate, { BackgroundColor3 = Theme.Colors.TeamAlpha, Size = UDim2.new(0.5, -2, 1, 0), Corner = Theme.Radius })
	scoreAlpha = Widgets.Label(left, { Text = "0", Font = Theme.Fonts.Mono, TextSize = 26, TextColor3 = Theme.Colors.Text, Size = UDim2.new(1, -40, 1, 0), TextXAlignment = Enum.TextXAlignment.Right, TextYAlignment = Enum.TextYAlignment.Center })
	Widgets.Label(left, { Text = "ALPHA", Font = Theme.Fonts.Tech, TextSize = Theme.Text.Xs, TextColor3 = Theme.Colors.Text, Size = UDim2.new(0, 40, 1, 0), Position = UDim2.new(1, -36, 0, 0), TextYAlignment = Enum.TextYAlignment.Center })
	local right = Widgets.Frame(scorePlate, { BackgroundColor3 = Theme.Colors.TeamBravo, Size = UDim2.new(0.5, -2, 1, 0), Position = UDim2.new(0.5, 2, 0, 0), Corner = Theme.Radius })
	scoreBravo = Widgets.Label(right, { Text = "0", Font = Theme.Fonts.Mono, TextSize = 26, TextColor3 = Theme.Colors.Text, Size = UDim2.new(1, -40, 1, 0), TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center })
	Widgets.Label(right, { Text = "BRAVO", Font = Theme.Fonts.Tech, TextSize = Theme.Text.Xs, TextColor3 = Theme.Colors.Text, Size = UDim2.new(0, 40, 1, 0), Position = UDim2.new(1, -36, 0, 0), TextXAlignment = Enum.TextXAlignment.Right, TextYAlignment = Enum.TextYAlignment.Center })
end

local function buildBottomLeft()
	local panel = Widgets.Frame(root, { BackgroundTransparency = 1, Size = UDim2.new(0, 300, 0, 110), Position = UDim2.new(0, 24, 1, -134) })
	local hpPlate = Widgets.Frame(panel, { BackgroundColor3 = Theme.Colors.Panel, BackgroundTransparency = 0.3, Size = UDim2.new(1, 0, 0, 54), Corner = Theme.Radius, Stroke = true, StrokeColor = Theme.Colors.Border })
	Widgets.Padding(hpPlate, 12, 8, 12, 8)
	Widgets.Label(hpPlate, { Text = "HEALTH", Font = Theme.Fonts.Tech, TextSize = Theme.Text.Xs, TextColor3 = Theme.Colors.TextDim, Size = UDim2.new(0.5, 0, 0, 12) })
	healthLabel = Widgets.Label(hpPlate, { Text = "100", Font = Theme.Fonts.Mono, TextSize = Theme.Text.Md, TextColor3 = Theme.Colors.Text, Size = UDim2.new(0.5, 0, 0, 14), Position = UDim2.new(0.5, 0, 0, 0), TextXAlignment = Enum.TextXAlignment.Right })
	healthBar = Widgets.Bar(hpPlate, { Height = 8, Size = UDim2.new(1, -24, 0, 8), Position = UDim2.fromOffset(12, 20), Color = Theme.Colors.Health, Value = 1 })
	staminaBar = Widgets.Bar(hpPlate, { Height = 5, Size = UDim2.new(1, -24, 0, 5), Position = UDim2.fromOffset(12, 34), Color = Theme.Colors.Stamina, Value = 1 })
	Widgets.Label(hpPlate, { Text = "STAMINA", Font = Theme.Fonts.Tech, TextSize = 9, TextColor3 = Theme.Colors.TextFaint, Size = UDim2.new(1, 0, 0, 10), Position = UDim2.fromOffset(12, 41) })
	-- Status chips
	statusChips = Widgets.Frame(panel, { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 22), Position = UDim2.new(0, 0, 0, 60) })
	Widgets.List(statusChips, false, 4)
	-- Medical
	local medPlate = Widgets.Frame(panel, { BackgroundColor3 = Theme.Colors.Panel, BackgroundTransparency = 0.3, Size = UDim2.new(0, 180, 0, 24), Position = UDim2.new(0, 0, 0, 86), Corner = 3, Stroke = true, StrokeColor = Theme.Colors.Border })
	medicalLabel = Widgets.Label(medPlate, { Text = "BANDAGE", Font = Theme.Fonts.Tech, TextSize = Theme.Text.Xs, TextColor3 = Theme.Colors.Text, Size = UDim2.new(1, -60, 1, 0), Position = UDim2.fromOffset(8, 0) })
	medicalCount = Widgets.Label(medPlate, { Text = "×0", Font = Theme.Fonts.Mono, TextSize = Theme.Text.Sm, TextColor3 = Theme.Colors.Accent, Size = UDim2.new(0, 50, 1, 0), Position = UDim2.new(1, -54, 0, 0), TextXAlignment = Enum.TextXAlignment.Right })
	Widgets.Label(medPlate, { Text = "[Q]", Font = Theme.Fonts.Mono, TextSize = Theme.Text.Xs, TextColor3 = Theme.Colors.TextFaint, Size = UDim2.new(0, 24, 1, 0), Position = UDim2.new(1, -28, 0, 0) })
end

local function buildBottomRight()
	local panel = Widgets.Frame(root, { BackgroundTransparency = 1, Size = UDim2.new(0, 320, 0, 120), Position = UDim2.new(1, -344, 1, -144), AnchorPoint = Vector2.new(0, 0) })
	local plate = Widgets.Frame(panel, { BackgroundColor3 = Theme.Colors.Panel, BackgroundTransparency = 0.3, Size = UDim2.fromScale(1, 1), Corner = Theme.Radius, Stroke = true, StrokeColor = Theme.Colors.Border })
	weaponViewport = Instance.new("ViewportFrame")
	weaponViewport.BackgroundTransparency = 1
	weaponViewport.Size = UDim2.new(0.55, 0, 1, -24)
	weaponViewport.Position = UDim2.fromScale(0, 0)
	weaponViewport.Parent = plate
	weaponName = Widgets.Label(plate, { Text = "", Font = Theme.Fonts.Heading, TextSize = Theme.Text.Md, TextColor3 = Theme.Colors.Text, Size = UDim2.new(0.45, -12, 0, 18), Position = UDim2.new(0.55, 0, 0, 10), TextTruncate = Enum.TextTruncate.AtEnd })
	fireModeLabel = Widgets.Label(plate, { Text = "", Font = Theme.Fonts.Mono, TextSize = Theme.Text.Xs, TextColor3 = Theme.Colors.Accent, Size = UDim2.new(0.45, -12, 0, 12), Position = UDim2.new(0.55, 0, 0, 30) })
	magLabel = Widgets.Label(plate, { Text = "30", Font = Theme.Fonts.Mono, TextSize = 40, TextColor3 = Theme.Colors.Ammo, Size = UDim2.new(0.3, 0, 0, 44), Position = UDim2.new(0.55, 0, 0, 46) })
	reserveLabel = Widgets.Label(plate, { Text = "/ 120", Font = Theme.Fonts.Mono, TextSize = Theme.Text.Md, TextColor3 = Theme.Colors.TextDim, Size = UDim2.new(0.3, 0, 0, 20), Position = UDim2.new(0.85, 0, 0, 68) })
	reloadBar = Widgets.Bar(plate, { Height = 3, Size = UDim2.new(0.45, -12, 0, 3), Position = UDim2.new(0.55, 0, 1, -8), Color = Theme.Colors.Accent, Value = 0, Background = Theme.Colors.BgSoft })
	Widgets.Label(plate, { Text = "B  FIRE MODE   •   R  RELOAD   •   1/2  WEAPONS", Font = Theme.Fonts.Mono, TextSize = 9, TextColor3 = Theme.Colors.TextFaint, Size = UDim2.new(1, -16, 0, 12), Position = UDim2.new(0, 8, 1, -14) })
end

local function buildRight()
	local panel = Widgets.Frame(root, { BackgroundTransparency = 1, Size = UDim2.new(0, 240, 0, 300), Position = UDim2.new(1, -264, 0, 72) })
	Widgets.Label(panel, { Text = "SQUAD", Font = Theme.Fonts.Tech, TextSize = Theme.Text.Xs, TextColor3 = Theme.Colors.Accent, Size = UDim2.new(1, 0, 0, 14) })
	teammatesList = Widgets.Frame(panel, { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 160), Position = UDim2.new(0, 0, 0, 18) })
	Widgets.List(teammatesList, true, 4)
	Widgets.Label(panel, { Text = "FEED", Font = Theme.Fonts.Tech, TextSize = Theme.Text.Xs, TextColor3 = Theme.Colors.TextFaint, Size = UDim2.new(1, 0, 0, 12), Position = UDim2.new(0, 0, 0, 190) })
	killFeed = Widgets.Frame(panel, { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 100), Position = UDim2.new(0, 0, 0, 204) })
	Widgets.List(killFeed, true, 2)
end

local function buildMissionPanel()
	objectivePanel = Widgets.Frame(root, { BackgroundColor3 = Theme.Colors.Panel, BackgroundTransparency = 0.3, Size = UDim2.new(0, 260, 0, 40), Position = UDim2.new(0, 24, 0, 262), Corner = Theme.Radius, Stroke = true, StrokeColor = Theme.Colors.Border })
	Widgets.Label(objectivePanel, { Text = "MISSION", Font = Theme.Fonts.Tech, TextSize = Theme.Text.Xs, TextColor3 = Theme.Colors.Accent, Size = UDim2.new(1, 0, 0, 14), Position = UDim2.fromOffset(10, 8) })
	objectiveList = Widgets.Frame(objectivePanel, { BackgroundTransparency = 1, Size = UDim2.new(1, -20, 0, 0), Position = UDim2.fromOffset(10, 26) })
	Widgets.List(objectiveList, true, 6)
	-- Extraction progress
	extractionPanel = Widgets.Frame(root, { BackgroundColor3 = Theme.Colors.Panel, BackgroundTransparency = 0.2, Size = UDim2.new(0, 320, 0, 60), Position = UDim2.new(0.5, -160, 0.72, 0), Visible = false, Corner = Theme.Radius, Stroke = true, StrokeColor = Theme.Colors.Extraction })
	extractionLabel = Widgets.Label(extractionPanel, { Text = "EXTRACTING", Font = Theme.Fonts.Tech, TextSize = Theme.Text.Md, TextColor3 = Theme.Colors.Extraction, Size = UDim2.new(1, -20, 0, 18), Position = UDim2.fromOffset(10, 8), TextXAlignment = Enum.TextXAlignment.Center })
	extractionBar = Widgets.Bar(extractionPanel, { Height = 6, Size = UDim2.new(1, -20, 0, 6), Position = UDim2.fromOffset(10, 34), Color = Theme.Colors.Extraction, Value = 0 })
end

local function buildOverlays()
	damageVignette = Widgets.Frame(root, { BackgroundColor3 = Theme.Colors.Danger, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 5 })
	-- Soft edge vignette (linear transparency gradient rotated for coverage)
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	gradient.Parent = damageVignette
	damageVignette.Visible = false
	-- Center damage flash
	hitFlash = Widgets.Frame(root, { BackgroundColor3 = Theme.Colors.Danger, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 4 })
	-- Death / spectate overlay
	deathOverlay = Widgets.Frame(root, { BackgroundColor3 = Color3.fromRGB(20, 4, 4), Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, ZIndex = 6 })
	deathLabel = Widgets.Label(deathOverlay, { Text = "ELIMINATED", Font = Theme.Fonts.Title, TextSize = 56, TextColor3 = Theme.Colors.Danger, Size = UDim2.new(1, 0, 0, 60), Position = UDim2.new(0, 0, 0.38, 0), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 7 })
	deathSub = Widgets.Label(deathOverlay, { Text = "", Font = Theme.Fonts.Mono, TextSize = Theme.Text.Md, TextColor3 = Theme.Colors.TextDim, Size = UDim2.new(1, 0, 0, 20), Position = UDim2.new(0, 0, 0.38, 66), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 7 })
end

local function buildChips()
	local function chip(text, color, key)
		local c = Widgets.Frame(statusChips, { BackgroundColor3 = color, Size = UDim2.fromOffset(0, 18), Visible = false, Corner = 3 })
		local l = Widgets.Label(c, { Text = text, Font = Theme.Fonts.Tech, TextSize = Theme.Text.Xs, TextColor3 = Theme.Colors.Bg, Size = UDim2.new(1, -12, 1, 0), Position = UDim2.fromOffset(6, 0), TextXAlignment = Enum.TextXAlignment.Center })
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 6)
		pad.PaddingRight = UDim.new(0, 6)
		pad.Parent = c
		c.AutomaticSize = Enum.AutomaticSize.X
		return { Frame = c, Label = l, Key = key }
	end
	chips = {
		chip("RELOADING", Theme.Colors.Accent, "reloading"),
		chip("LOW HEALTH", Theme.Colors.Danger, "lowhp"),
		chip("EXTRACTING", Theme.Colors.Extraction, "extracting"),
		chip("SPRINTING", Theme.Colors.Stamina, "sprinting"),
		chip("CROUCHED", Theme.Colors.TextDim, "crouched"),
	}
end

-- --------------------------------------------------------------- update --
local function setChip(key, visible)
	for _, chip in ipairs(chips) do
		if chip.Key == key then
			if chip.Frame.Visible ~= visible then
				chip.Frame.Visible = visible
				if visible then
					UIAnimator.FadeIn(chip.Frame, Theme.Duration("Fast"))
				end
			end
		end
	end
end

local function updateObjectives(state)
	if not state or not state.Objectives then
		return
	end
	local _, _, rootPart = myCharacter()
	local totalHeight = 26
	for _, obj in ipairs(state.Objectives) do
		local row = objectiveRows[obj.Id]
		if not row then
			local frame = Widgets.Frame(objectiveList, { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 48) })
			local title = Widgets.Label(frame, { Text = obj.Title, Font = Theme.Fonts.Heading, TextSize = Theme.Text.Md, TextColor3 = Theme.Colors.Text, Size = UDim2.new(0.7, 0, 0, 16) })
			local status = Widgets.Label(frame, { Text = "", Font = Theme.Fonts.Mono, TextSize = Theme.Text.Xs, TextColor3 = Theme.Colors.TextDim, Size = UDim2.new(0.3, 0, 0, 14), Position = UDim2.new(0.7, 0, 0, 0), TextXAlignment = Enum.TextXAlignment.Right })
			local desc = Widgets.Label(frame, { Text = obj.Description, TextWrapped = true, Font = Theme.Fonts.Body, TextSize = Theme.Text.Xs, TextColor3 = Theme.Colors.TextDim, Size = UDim2.new(1, 0, 0, 26), Position = UDim2.fromOffset(0, 16), TextYAlignment = Enum.TextYAlignment.Top })
			local bar = Widgets.Bar(frame, { Height = 4, Size = UDim2.new(1, 0, 0, 4), Position = UDim2.new(1, 0, 1, -4), AnchorPoint = Vector2.new(1, 1), Color = Theme.Colors.Accent, Value = 0 })
			row = { Frame = frame, Title = title, Status = status, Desc = desc, Bar = bar, LastCompleted = nil, LastProgress = -1 }
			objectiveRows[obj.Id] = row
		end
		row.Title.Text = obj.Title .. (obj.Locked and "  [LOCKED]" or "")
		row.Title.TextColor3 = if obj.Locked then Theme.Colors.TextFaint elseif obj.Completed then Theme.Colors.Success else Theme.Colors.Text
		if row.LastProgress ~= obj.Progress then
			row.Bar:SetValue(obj.Progress / math.max(1, obj.Target))
			if row.LastProgress >= 0 and obj.Progress > row.LastProgress then
				UIAnimator.Shake(row.Frame, 2, 0.2)
			end
			row.LastProgress = obj.Progress
		end
		row.Status.Text = if obj.Completed then "DONE" else string.format("%d/%d", obj.Progress, obj.Target)
		-- Distance to the related zone when we have one
		local zonePosition = nil
		if obj.Id == "extract" and state.Extraction then
			zonePosition = state.Extraction.Position
		elseif obj.Id == "survey" then
			for _, zone in ipairs(state.SurveyZones or {}) do
				if not zone.Surveyed then
					zonePosition = zone.Position
					break
				end
			end
		end
		if zonePosition and rootPart then
			row.Status.Text = string.format("%d/%d  •  %dm", obj.Progress, obj.Target, math.floor((zonePosition - rootPart.Position).Magnitude))
		end
		totalHeight += 48
	end
	objectivePanel.Size = UDim2.new(0, 260, 0, totalHeight)
	-- Extraction panel
	local ext = state.Extraction
	local show = ext ~= nil
	extractionPanel.Visible = show
	if ext then
		if state.You and state.You.Extracted then
			extractionLabel.Text = "EXTRACTED"
			extractionBar:SetValue(1)
		elseif ext.Extracting then
			extractionLabel.Text = string.format("EXTRACTING  •  HOLD THE ZONE  %ds", math.ceil(ext.Hold - ext.Progress))
			extractionBar:SetValue(ext.Progress / math.max(0.1, ext.Hold))
		elseif not ext.Unlocked then
			extractionLabel.Text = "EXTRACTION LOCKED  •  COMPLETE OBJECTIVES"
			extractionBar:SetValue(0)
		else
			extractionLabel.Text = "EXTRACTION AVAILABLE  •  REACH THE PAD"
			extractionBar:SetValue(0)
		end
	end
end

local function updateTeammates(state)
	if not SettingsManager.Get("ShowTeammates") or not state or not state.Roster then
		teammatesList.Visible = false
		return
	end
	teammatesList.Visible = true
	local myTeam = state.You and state.You.Team
	local shown = {}
	for _, row in ipairs(state.Roster) do
		if row.UserId ~= Players.LocalPlayer.UserId and (not state.Mode.TeamBased or row.Team == myTeam) then
			shown[row.UserId] = true
			local ui = teammateRows[row.UserId]
			if not ui then
				local frame = Widgets.Frame(teammatesList, { BackgroundColor3 = Theme.Colors.Panel, BackgroundTransparency = 0.3, Size = UDim2.new(1, -8, 0, 36), Corner = 3, Stroke = true, StrokeColor = Theme.Colors.Border })
				local name = Widgets.Label(frame, { Text = "", Font = Theme.Fonts.Body, TextSize = Theme.Text.Sm, TextColor3 = Theme.Colors.Text, Size = UDim2.new(0.6, 0, 0, 16), Position = UDim2.fromOffset(8, 4) })
				local bar = Widgets.Bar(frame, { Height = 5, Size = UDim2.new(1, -16, 0, 5), Position = UDim2.new(0, 8, 1, -8), Color = Theme.Colors.TeamAlpha, Value = 1 })
				local status = Widgets.Label(frame, { Text = "", Font = Theme.Fonts.Mono, TextSize = Theme.Text.Xs, TextColor3 = Theme.Colors.TextDim, Size = UDim2.new(0.35, 0, 0, 14), Position = UDim2.new(1, -8, 0, 4), AnchorPoint = Vector2.new(1, 0), TextXAlignment = Enum.TextXAlignment.Right })
				ui = { Frame = frame, Name = name, Bar = bar, Status = status }
				teammateRows[row.UserId] = ui
			end
			ui.Name.Text = row.Name
			local other = Players:GetPlayerByUserId(row.UserId)
			local hum = other and other.Character and other.Character:FindFirstChildOfClass("Humanoid")
			local hp = hum and hum.Health / math.max(1, hum.MaxHealth) or (row.Alive and 1 or 0)
			ui.Bar:SetColor(row.Team == "BRAVO" and Theme.Colors.TeamBravo or Theme.Colors.TeamAlpha)
			ui.Bar:SetValue(hp)
			ui.Status.Text = if row.Extracted then "EXTRACTED" elseif not row.Connected then "OFFLINE" elseif not row.Alive then "DOWN" else string.format("%d", math.floor(hp * 100))
			ui.Status.TextColor3 = if row.Extracted then Theme.Colors.Extraction elseif not row.Alive or not row.Connected then Theme.Colors.Danger else Theme.Colors.TextDim
			ui.Frame.Visible = true
		end
	end
	for userId, ui in pairs(teammateRows) do
		if not shown[userId] then
			ui.Frame.Visible = false
		end
	end
end

local function updateAmmo()
	local ammo = ClientState.Ammo
	if not ammo then
		return
	end
	local weapon = Items.GetWeapon(ammo.WeaponId)
	if not weapon then
		return
	end
	local signature = ammo.WeaponId .. ":" .. ammo.Slot
	if lastAmmoSignature ~= signature then
		lastAmmoSignature = signature
		weaponName.Text = weapon.Name
		local WeaponModels = require(Shared:WaitForChild("WeaponModels"))
		weaponViewport:ClearAllChildren()
		local world = Instance.new("WorldModel")
		world.Parent = weaponViewport
		WeaponModels.Render(weaponViewport, weapon.Id)
	end
	magLabel.Text = tostring(ammo.Mag)
	reserveLabel.Text = "/ " .. tostring(ammo.Reserve)
	magLabel.TextColor3 = if ammo.Mag == 0 then Theme.Colors.Danger elseif ammo.Mag <= math.max(3, math.floor(weapon.MagSize * 0.2)) then Theme.Colors.Warning else Theme.Colors.Ammo
	fireModeLabel.Text = ammo.FireMode .. "  •  " .. weapon.Type
	Crosshair.SetAmmoHints(ammo.Mag, weapon.MagSize, ammo.Reserve, ammo.Reloading)
	setChip("reloading", ammo.Reloading)
	if ammo.Reloading then
		local remaining = math.max(0, ammo.ReloadEndsAt - ammo.ServerTime)
		reloadBar:SetValue(1 - remaining / math.max(0.1, weapon.ReloadTime), true)
	else
		reloadBar:SetValue(0, true)
	end
end

local function addFeed(text, color)
	local row = Widgets.Frame(killFeed, { BackgroundColor3 = Theme.Colors.Panel, BackgroundTransparency = 0.4, Size = UDim2.new(1, -8, 0, 18), Corner = 2 })
	local label = Widgets.Label(row, { Text = text, Font = Theme.Fonts.Mono, TextSize = Theme.Text.Xs, TextColor3 = color or Theme.Colors.Text, Size = UDim2.new(1, -8, 1, 0), Position = UDim2.fromOffset(4, 0), TextTruncate = Enum.TextTruncate.AtEnd })
	table.insert(feedEntries, 1, { Frame = row, Label = label })
	while #feedEntries > 4 do
		local old = table.remove(feedEntries)
		old.Frame:Destroy()
	end
	for i, entry in ipairs(feedEntries) do
		entry.Frame.LayoutOrder = i
	end
	task.delay(6, function()
		UIAnimator.FadeOut(row, Theme.Duration("Normal"))
		task.delay(Theme.Duration("Normal"), function()
			row:Destroy()
		end)
		for i, entry in ipairs(feedEntries) do
			if entry.Frame == row then
				table.remove(feedEntries, i)
				break
			end
		end
	end)
end

local function damageArc(fromUserId)
	local camera = workspace.CurrentCamera
	local _, _, rootPart = myCharacter()
	local attacker = fromUserId and fromUserId > 0 and Players:GetPlayerByUserId(fromUserId)
	local attackerRoot = attacker and attacker.Character and attacker.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not camera or not rootPart or not attackerRoot then
		return
	end
	local toAttacker = (attackerRoot.Position - rootPart.Position)
	local angle = math.atan2(toAttacker.X, toAttacker.Z) - math.atan2(camera.CFrame.LookVector.X, camera.CFrame.LookVector.Z)
	local arc = Widgets.Frame(root, { BackgroundColor3 = Theme.Colors.Danger, Size = UDim2.fromOffset(120, 6), AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 0.5), Corner = 3, Rotation = math.deg(angle), BackgroundTransparency = 0.1, ZIndex = 5 })
	table.insert(damageArcs, arc)
	task.delay(1.2, function()
		UIAnimator.FadeOut(arc, 0.4)
		task.delay(0.4, function()
			arc:Destroy()
		end)
	end)
end

local function onMatchEvent(payload)
	if type(payload) ~= "table" then
		return
	end
	local kind = payload.Type
	if kind == "Hit" then
		Crosshair.HitMarker(payload.Killed == true, payload.Headshot == true)
	elseif kind == "Damaged" then
		hitFlash.BackgroundTransparency = 0.75
		UIAnimator.To(hitFlash, { BackgroundTransparency = 1 }, 0.35)
		damageArc(payload.From)
		SoundManager.Play("DamageTaken", 0.9)
		if SettingsManager.Get("CameraShake") then
			local camera = workspace.CurrentCamera
			if camera then
				local hum = myCharacter() and (myCharacter() :: Model):FindFirstChildOfClass("Humanoid")
				if hum then
					hum.CameraOffset = Vector3.new(math.random(-10, 10) / 40, math.random(-10, 10) / 40, 0)
					task.delay(0.15, function()
						if hum.Parent then
							hum.CameraOffset = Vector3.zero
						end
					end)
				end
			end
		end
	elseif kind == "Kill" then
		local me = Players.LocalPlayer
		if payload.AttackerUserId == me.UserId then
			addFeed("YOU eliminated " .. tostring(payload.VictimName), Theme.Colors.Accent)
		elseif payload.VictimUserId == me.UserId then
			addFeed("Eliminated by " .. tostring(payload.AttackerName), Theme.Colors.Danger)
		else
			addFeed(tostring(payload.AttackerName) .. " eliminated " .. tostring(payload.VictimName), Theme.Colors.TextDim)
		end
	elseif kind == "DryFire" then
		Crosshair.SetAmmoHints(0, 30, 1, false)
	elseif kind == "Loot" then
		local names = {}
		for _, item in ipairs(payload.Items or {}) do
			table.insert(names, item.Name .. " ×" .. item.Count)
		end
		if #names > 0 then
			NotificationManager.Notify("SUCCESS", "SUPPLIES RECOVERED", table.concat(names, ", ") .. string.format("  (+%d value)", payload.TotalValue or 0), 5)
			SoundManager.Play("Pickup", 0.9)
		else
			NotificationManager.Notify("INFO", "CONTAINER EMPTY", "Nothing usable inside.", 3)
		end
	elseif kind == "LootLost" then
		NotificationManager.Notify("ERROR", "LOOT LOST", string.format("Unsecured gear worth %d was lost.", payload.Value or 0), 5)
	elseif kind == "ObjectiveComplete" then
		NotificationManager.Notify("MISSION", "OBJECTIVE COMPLETE", tostring(payload.Title), 4)
		SoundManager.Play("ObjectiveComplete", 1)
	elseif kind == "ExtractionUnlocked" then
		NotificationManager.Notify("EXTRACTION", "EXTRACTION AVAILABLE", "Head to the extraction pad and hold the zone.", 5)
		statusLabel.Text = "EXTRACTION AVAILABLE"
		statusLabel.TextTransparency = 0
		task.delay(6, function()
			UIAnimator.To(statusLabel, { TextTransparency = 1 }, 0.6)
		end)
	elseif kind == "ExtractionStart" then
		SoundManager.Play("ExtractionStart", 1)
	elseif kind == "Extracted" then
		NotificationManager.Notify("EXTRACTION", "EXTRACTED", string.format("Gear secured. Carried value: %d", payload.LootValue or 0), 6)
	elseif kind == "Medical" then
		if payload.Done then
			Crosshair.StopHeal()
			NotificationManager.Notify("SUCCESS", "MEDICAL", "Applied " .. tostring(Items.Get(payload.ItemId) and Items.Get(payload.ItemId).Name or "item"), 2.5)
		elseif payload.Cancelled then
			Crosshair.StopHeal()
		elseif payload.EndsAt then
			Crosshair.StartHeal(payload.Duration or 1)
		elseif payload.Reason then
			NotificationManager.Notify("WARNING", "MEDICAL", tostring(payload.Reason), 2.5)
		end
	elseif kind == "Inventory" then
		if payload.Medical then
			local profile = ClientState.Profile
			local medId = profile and profile.loadout.Medical
			medicalCount.Text = "×" .. tostring(medId and payload.Medical[medId] or 0)
		end
	elseif kind == "Pickup" then
		NotificationManager.Notify("MISSION", "RECOVERED", tostring(payload.Title or "Intel"), 3)
		SoundManager.Play("Pickup", 1)
	elseif kind == "Surveyed" then
		NotificationManager.Notify("MISSION", "POINT SURVEYED", "Location mapped.", 3)
		SoundManager.Play("ObjectiveComplete", 0.8)
	elseif kind == "Explosion" then
		if SettingsManager.Get("CameraShake") and myCharacter() then
			local character = myCharacter() :: Model
			local hum = character:FindFirstChildOfClass("Humanoid")
			local rootPart = character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if hum and rootPart and (rootPart.Position - payload.Position).Magnitude < 40 then
				for i = 1, 6 do
					task.delay(i * 0.05, function()
						if hum.Parent then
							hum.CameraOffset = Vector3.new(math.random(-30, 30) / 40, math.random(-30, 30) / 40, 0)
						end
					end)
				end
				task.delay(0.35, function()
					if hum.Parent then
						hum.CameraOffset = Vector3.zero
					end
				end)
			end
		end
	end
end

local function updateFromState(state)
	if not state then
		return
	end
	timerLabel.Text = Util.FormatTime(state.TimeLeft)
	timerLabel.TextColor3 = if state.TimeLeft < 60 and state.Phase == "active" then Theme.Colors.Danger else Theme.Colors.Text
	modeLabel.Text = state.Mode.Name
	mapLabel.Text = state.Map.Name
	scoreBar.Visible = state.Mode.TeamBased
	if state.Mode.TeamBased then
		scoreAlpha.Text = tostring(state.Scores.ALPHA or 0)
		scoreBravo.Text = tostring(state.Scores.BRAVO or 0)
	end
	updateObjectives(state)
	updateTeammates(state)
	-- Medical availability (from profile loadout + server inventory events)
	local profile = ClientState.Profile
	if profile and profile.loadout.Medical then
		local item = Items.Get(profile.loadout.Medical)
		medicalLabel.Text = item and item.Name or "MEDICAL"
	end
	-- Death / spectate
	local you = state.You
	local showDeath = you and you.Dead and not you.Extracted and state.Phase == "active"
	if showDeath and not deathOverlay.Visible then
		deathOverlay.Visible = true
		UIAnimator.To(deathOverlay, { BackgroundTransparency = 0.35 }, 0.4)
		UIAnimator.ScaleIn(deathLabel, 0.9, 0.4)
	elseif not showDeath and deathOverlay.Visible then
		UIAnimator.FadeOut(deathOverlay, 0.5)
		deathOverlay.Visible = false
	end
	if showDeath then
		if state.Mode.Respawn then
			deathSub.Text = string.format("REDEPLOY IN %d", math.ceil(you.RespawnIn or 0))
		else
			deathSub.Text = "SPECTATING  •  Your unsecured loot was lost"
			-- Follow a living teammate
			local camera = workspace.CurrentCamera
			local followed = nil
			for _, row in ipairs(state.Roster) do
				local other = Players:GetPlayerByUserId(row.UserId)
				if other and other ~= Players.LocalPlayer and row.Alive and not row.Extracted and other.Character then
					local hum = other.Character:FindFirstChildOfClass("Humanoid")
					if hum then
						followed = hum
						break
					end
				end
			end
			if camera and followed then
				camera.CameraSubject = followed
				camera.CameraType = Enum.CameraType.Custom
			end
		end
	elseif deathOverlay.Visible == false and you and not you.Dead then
		local character = Players.LocalPlayer.Character
		local hum = character and character:FindFirstChildOfClass("Humanoid")
		local camera = workspace.CurrentCamera
		if hum and camera and camera.CameraSubject ~= hum then
			camera.CameraSubject = hum
		end
	end
	-- Phase transitions
	if state.Phase == "results" then
		HUD.SetVisible(false)
	end
end

-- --------------------------------------------------------------- public ---
function HUD.SetVisible(visible)
	if root then
		root.Visible = visible
	end
	Input.SetEnabled(visible and ClientState.Match ~= nil and ClientState.Match.Phase == "active")
	if not visible then
		Crosshair.SetPrompt(nil)
	end
end

function HUD.Start()
	if started then
		return
	end
	started = true
	local player = Players.LocalPlayer
	gui = Instance.new("ScreenGui")
	gui.Name = "MRW_HUD"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 20
	gui.Parent = player:WaitForChild("PlayerGui")
	root = Instance.new("Frame")
	root.Name = "Root"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundTransparency = 1
	root.Visible = false
	root.Parent = gui
	local uiScale = Instance.new("UIScale")
	uiScale.Scale = SettingsManager.Get("HudScale") or 1
	uiScale.Parent = root
	SettingsManager.Changed:Connect(function(s)
		uiScale.Scale = s.HudScale or 1
		Crosshair.ApplySettings()
	end)

	buildTop()
	buildBottomLeft()
	buildBottomRight()
	buildRight()
	buildMissionPanel()
	buildOverlays()
	buildChips()
	Minimap.Init(root)
	Crosshair.Init(root)
	WeaponController.Init()
	MatchLoading.Init(gui)
	MatchResults.Init(player:WaitForChild("PlayerGui"))

	-- Hide default Roblox elements that the HUD replaces.
	pcall(function()
		game:GetService("StarterGui"):SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
		game:GetService("StarterGui"):SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
	end)
	local connections = {}
	table.insert(connections, ClientState.MatchEvent:Connect(onMatchEvent))
	table.insert(connections, ClientState.MatchChanged:Connect(function(state)
		updateFromState(state)
		if state and (state.Phase == "briefing" or state.Phase == "active" or state.Phase == "ending") then
			HUD.SetVisible(true)
		end
	end))
	table.insert(connections, Input.Action:Connect(function(action)
		if action == "Crouch" then
			WeaponController.ToggleCrouch()
		elseif action == "Map" then
			Minimap.SetMapHalfSize(Minimap.MapHalf == 120 and 260 or 120)
		end
	end))
	-- Initial medical count from profile
	local function refreshMedical()
		local profile = ClientState.Profile
		if profile and profile.loadout.Medical then
			medicalCount.Text = "×" .. tostring(profile.inventory[profile.loadout.Medical] or 0)
		end
	end
	table.insert(connections, ClientState.ProfileChanged:Connect(refreshMedical))
	refreshMedical()

	-- Per-frame updates
	RunService.RenderStepped:Connect(function(dt)
		if not root.Visible then
			return
		end
		local _, humanoid, rootPart = myCharacter()
		local state = ClientState.Match
		if not humanoid or not rootPart or not state then
			return
		end
		WeaponController.Update(dt)
		-- Health / stamina
		local hp = math.clamp(humanoid.Health / math.max(1, humanoid.MaxHealth), 0, 1)
		healthBar:SetValue(hp)
		healthBar:SetColor(if hp < 0.3 then Theme.Colors.HealthLow else Theme.Colors.Health)
		healthLabel.Text = tostring(math.floor(humanoid.Health + 0.5))
		staminaBar:SetValue(WeaponController.Stamina / 100)
		setChip("lowhp", hp < 0.3)
		setChip("sprinting", WeaponController.Sprinting)
		setChip("crouched", WeaponController.Crouching)
		local ext = state.Extraction
		setChip("extracting", ext ~= nil and ext.Extracting == true)
		-- Crosshair: spread grows with movement and recent fire
		local moving = humanoid.MoveDirection.Magnitude
		local sinceFire = os.clock() - (WeaponController.LastFire or 0)
		local spread = math.clamp(moving * 0.5 + math.max(0, 0.6 - sinceFire) + (WeaponController.Crouching and -0.2 or 0), 0, 1)
		local dead = state.You and state.You.Dead
		Crosshair.Update(spread, not dead and state.Phase == "active")
		Crosshair.SetKeyLabel(SettingsManager.Get("Keybinds").Interact)
		Crosshair.SetPrompt(WeaponController.ScanInteractables())
		updateAmmo()
		Minimap.Update(dt)
		-- Low health vignette
		damageVignette.Visible = hp < 0.35 and not dead
		if damageVignette.Visible then
			local pulse = 0.55 + math.sin(os.clock() * 6) * 0.15
			damageVignette.BackgroundTransparency = pulse + hp
		end
	end)
end

return HUD
