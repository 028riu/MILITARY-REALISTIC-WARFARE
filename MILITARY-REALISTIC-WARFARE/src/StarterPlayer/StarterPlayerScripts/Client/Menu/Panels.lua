--!nonstrict
-- ============================================================================
--  PANELS — the main menu's section interfaces.
--  Every panel reads real player data from ClientState.Profile and sends
--  validated change requests to the server.
-- ============================================================================

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Progression = require(Shared:WaitForChild("Progression"))
local Items = require(Shared:WaitForChild("Items"))
local Operators = require(Shared:WaitForChild("Operators"))
local Missions = require(Shared:WaitForChild("Missions"))
local Net = require(Shared:WaitForChild("Net"))
local Util = require(Shared:WaitForChild("Util"))
local Theme = require(script.Parent.Parent:WaitForChild("Theme"))
local Widgets = require(script.Parent.Parent:WaitForChild("Widgets"))
local ClientState = require(script.Parent.Parent:WaitForChild("ClientState"))
local SettingsManager = require(script.Parent.Parent:WaitForChild("SettingsManager"))
local NotificationManager = require(script.Parent.Parent:WaitForChild("NotificationManager"))
local CharacterPreview = require(script.Parent.Parent:WaitForChild("CharacterPreview"))
local MatchmakingUI = require(script.Parent:WaitForChild("MatchmakingUI"))
local PartyUI = require(script.Parent:WaitForChild("PartyUI"))

local Panels = {}
Panels.Builders = {}

local TITLES = {
	Play = "PLAY",
	Operators = "OPERATORS",
	Loadout = "LOADOUT",
	Inventory = "INVENTORY",
	Missions = "MISSIONS",
	Progression = "PROGRESSION",
	Settings = "SETTINGS",
	Credits = "CREDITS",
	Party = "PARTY",
}

local function send(payload)
	local remote = Net.RE("RE_ProfileAction")
	if remote then
		remote:FireServer(payload)
	end
end

local function sectionLabel(parent, text, order)
	return Widgets.Label(parent, {
		Text = text,
		Font = Theme.Fonts.Tech,
		TextSize = Theme.Text.Xs,
		TextColor3 = Theme.Colors.Accent,
		Size = UDim2.new(1, 0, 0, 14),
		TextTruncate = Enum.TextTruncate.AtEnd,
		LayoutOrder = order or 1,
	})
end

local function card(parent, order, height)
	return Widgets.Frame(parent, {
		BackgroundColor3 = Theme.Colors.PanelLight,
		BackgroundTransparency = 0.15,
		Size = UDim2.new(1, -8, 0, height or 72),
		LayoutOrder = order or 1,
		Stroke = true,
		StrokeColor = Theme.Colors.Border,
		StrokeTransparency = 0.4,
	})
end

-- Creates the panel shell with a header, close button and scrollable body.
function Panels.Create(host, name)
	local panel = {}
	local frame = Widgets.Frame(host, {
		BackgroundColor3 = Theme.Colors.Panel,
		BackgroundTransparency = 0.12,
		Size = UDim2.fromOffset(760, 760),
		Position = UDim2.fromScale(0.5, 0),
		AnchorPoint = Vector2.new(0.5, 0),
		Stroke = true,
		StrokeColor = Theme.Colors.Border,
	})
	frame:SetAttribute("MRW_TargetSize", frame.Size)
	Widgets.Frame(frame, { BackgroundColor3 = Theme.Colors.Accent, Size = UDim2.new(1, 0, 0, 3), Corner = 0 })
	local header = Widgets.Frame(frame, { BackgroundTransparency = 1, Size = UDim2.new(1, -32, 0, 60), Position = UDim2.fromOffset(16, 3) })
	local title = Widgets.Label(header, { Text = TITLES[name] or string.upper(name), Font = Theme.Fonts.Title, TextSize = Theme.Text.Xxl, Size = UDim2.new(1, -120, 1, 0), Position = UDim2.fromOffset(0, 8) })
	Widgets.Button(header, {
		Text = "X",
		Font = Theme.Fonts.Black,
		Size = UDim2.fromOffset(44, 44),
		Position = UDim2.new(1, -44, 0, 8),
		Style = "quiet",
		TextSize = Theme.Text.Lg,
		TextXAlignment = Enum.TextXAlignment.Center,
		OnClick = function()
			require(script.Parent:WaitForChild("MainMenu")).GoHome()
		end,
	})
	Widgets.Divider(frame, { Size = UDim2.new(1, -32, 0, 1), Position = UDim2.fromOffset(16, 62) })
	local body = Widgets.ScrollFrame(frame, { Size = UDim2.new(1, -32, 1, -90), Position = UDim2.fromOffset(16, 74), BackgroundTransparency = 1 })
	Widgets.List(body, true, 10)
	panel.Instance = frame
	panel.Header = header
	panel.Title = title
	panel.Body = body
	return panel
end

-- ------------------------------------------------------------ OPERATORS ---
Panels.Builders.Operators = function(body, panel)
	local profile = ClientState.Profile
	local level = profile and Progression.LevelFromXp(profile.xp) or 1
	local selected = profile and profile.operator or "vanguard"
	local list = Widgets.Frame(body, { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 120) })
	Widgets.List(list, false, 8)
	local preview = Instance.new("ViewportFrame")
	preview.BackgroundColor3 = Theme.Colors.BgSoft
	preview.Size = UDim2.new(1, -8, 0, 360)
	preview.BorderSizePixel = 0
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, Theme.Radius)
	corner.Parent = preview
	preview.Parent = body
	local info = card(body, 99, 190)
	Widgets.Padding(info, 16, 12, 16, 12)
	local opName = Widgets.Label(info, { Text = "", Font = Theme.Fonts.Heading, TextSize = Theme.Text.Xl, Size = UDim2.new(1, 0, 0, 26) })
	local opRole = Widgets.Label(info, { Text = "", Font = Theme.Fonts.Tech, TextSize = Theme.Text.Xs, TextColor3 = Theme.Colors.Accent, Size = UDim2.new(1, 0, 0, 14), Position = UDim2.fromOffset(0, 28) })
	local opDesc = Widgets.Label(info, { Text = "", TextWrapped = true, TextSize = Theme.Text.Sm, TextColor3 = Theme.Colors.TextDim, Size = UDim2.new(1, 0, 0, 60), Position = UDim2.fromOffset(0, 48), TextYAlignment = Enum.TextYAlignment.Top })
	local opBonus = Widgets.Label(info, { Text = "", Font = Theme.Fonts.Mono, TextSize = Theme.Text.Xs, TextColor3 = Theme.Colors.Success, Size = UDim2.new(1, 0, 0, 14), Position = UDim2.fromOffset(0, 110) })
	local selectButton = Widgets.Button(info, { Text = "SELECT", Size = UDim2.new(0, 180, 0, 38), Position = UDim2.new(1, -180, 1, -50), Style = "primary", TextXAlignment = Enum.TextXAlignment.Center })

	local function show(id)
		local op = Operators.Get(id)
		if not op then
			return
		end
		CharacterPreview.ShowOperator(preview, id)
		if level >= op.UnlockLevel then
			selected = id
		end
		opName.Text = op.Name
		opRole.Text = op.Role .. (level < op.UnlockLevel and ("  •  UNLOCKS AT LEVEL " .. op.UnlockLevel) or "")
		opDesc.Text = op.Description
		opBonus.Text = op.BonusText
		if profile and profile.operator == id then
			selectButton:SetText("SELECTED")
			selectButton:SetEnabled(false)
		elseif level < op.UnlockLevel then
			selectButton:SetText("LOCKED")
			selectButton:SetEnabled(false)
		else
			selectButton:SetText("SELECT OPERATOR")
			selectButton:SetEnabled(true)
		end
	end
	for index, op in ipairs(Operators.List) do
		local locked = level < op.UnlockLevel
		Widgets.Button(list, {
			Text = op.Name,
			SubText = locked and ("LEVEL " .. op.UnlockLevel) or op.Role,
			Size = UDim2.new(0.25, -8, 1, -4),
			Style = selected == op.Id and "primary" or "ghost",
			TextSize = Theme.Text.Md,
			LayoutOrder = index,
			OnClick = function()
				show(op.Id)
			end,
		})
	end
	local current = selected
	selectButton.Instance.Activated:Connect(function()
		if profile and profile.operator == selected then
			return
		end
		if level < (Operators.Get(selected) and Operators.Get(selected).UnlockLevel or 1) then
			return
		end
		send({ Action = "Operator", OperatorId = selected })
		NotificationManager.Notify("SUCCESS", "OPERATOR", "Selection sent")
	end)
	show(current)
	local connection = ClientState.ProfileChanged:Connect(function()
		show(selected)
	end)
	return {
		Stop = function()
			connection:Disconnect()
		end,
	}
end

-- --------------------------------------------------------------- LOADOUT --
Panels.Builders.Loadout = function(body)
	local profile = ClientState.Profile
	if not profile then
		Widgets.Label(body, { Text = "Loading loadout...", TextColor3 = Theme.Colors.TextDim })
		return nil
	end
	local weaponViewport = Instance.new("ViewportFrame")
	weaponViewport.BackgroundColor3 = Theme.Colors.BgSoft
	weaponViewport.Size = UDim2.new(1, -8, 0, 180)
	weaponViewport.BorderSizePixel = 0
	local wc = Instance.new("UICorner")
	wc.CornerRadius = UDim.new(0, Theme.Radius)
	wc.Parent = weaponViewport
	weaponViewport.Parent = body
	CharacterPreview.ShowWeapon(weaponViewport, profile.loadout.Primary)

	local function slotSection(title, slot, candidates, current, allowRemove)
		sectionLabel(body, title)
		local container = card(body)
		Widgets.List(container, false, 6)
		Widgets.Padding(container, 8, 8, 8, 8)
		for _, item in ipairs(candidates) do
			local owned = (profile.inventory[item.Id] or 0) > 0
			local isCurrent = current == item.Id
			Widgets.Button(container, {
				Text = item.Name .. (owned and "" or ("  [LVL " .. item.UnlockLevel .. "]")),
				Size = UDim2.new(0, 170, 1, -16),
				Style = isCurrent and "primary" or (owned and "ghost" or "quiet"),
				TextSize = Theme.Text.Xs,
				Font = Theme.Fonts.Body,
				TextXAlignment = Enum.TextXAlignment.Center,
				OnClick = function()
					if not owned or isCurrent then
						return
					end
					if slot == "Equipment" then
						send({ Action = "Loadout", Slot = "Equipment", ItemId = item.Id })
					else
						send({ Action = "Loadout", Slot = slot, ItemId = item.Id })
						CharacterPreview.ShowWeapon(weaponViewport, item.Id)
					end
				end,
			})
		end
		if allowRemove then
			-- Equipment toggle is handled by clicking the equipped item again.
		end
	end
	slotSection("PRIMARY WEAPON", "Primary", Items.InSlot("Primary"), profile.loadout.Primary)
	slotSection("SECONDARY WEAPON", "Secondary", Items.InSlot("Secondary"), profile.loadout.Secondary)
	local equipmentSection = Widgets.Frame(body, { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 60) })
	sectionLabel(equipmentSection, "EQUIPMENT  (up to 2 — click to add or remove)")
	local eqContainer = card(equipmentSection, 2, 48)
	Widgets.List(eqContainer, false, 6)
	Widgets.Padding(eqContainer, 8, 8, 8, 8)
	for _, item in ipairs(Items.Equipment) do
		local owned = (profile.inventory[item.Id] or 0) > 0
		local equipped = table.find(profile.loadout.Equipment, item.Id) ~= nil
		Widgets.Button(eqContainer, {
			Text = item.Name,
			Size = UDim2.new(0, 170, 1, -16),
			Style = equipped and "primary" or (owned and "ghost" or "quiet"),
			TextSize = Theme.Text.Xs,
			Font = Theme.Fonts.Body,
			TextXAlignment = Enum.TextXAlignment.Center,
			OnClick = function()
				if not owned then
					return
				end
				send({ Action = "Loadout", Slot = "Equipment", ItemId = item.Id })
			end,
		})
	end
	slotSection("MEDICAL ITEM", "Medical", Items.Medical, profile.loadout.Medical)
	return nil
end

-- ------------------------------------------------------------- INVENTORY --
Panels.Builders.Inventory = function(body)
	local profile = ClientState.Profile
	if not profile then
		return nil
	end
	local grid = Widgets.Frame(body, { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y })
	local layout = Instance.new("UIGridLayout")
	layout.CellSize = UDim2.new(0.33, -8, 0, 92)
	layout.CellPadding = UDim2.fromOffset(8, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = grid
	local order = 0
	for _, list in ipairs({ Items.Weapons, Items.Equipment, Items.Medical, Items.Loot }) do
		for _, item in ipairs(list) do
			local count = profile.inventory[item.Id] or 0
			order += 1
			local cell = card(grid, order, 92)
			Widgets.Padding(cell, 10, 8, 10, 8)
			Widgets.Label(cell, { Text = item.Name, Font = Theme.Fonts.Bold, TextSize = Theme.Text.Sm, TextColor3 = count > 0 and Theme.Colors.Text or Theme.Colors.TextFaint, Size = UDim2.new(1, 0, 0, 16), TextTruncate = Enum.TextTruncate.AtEnd })
			Widgets.Label(cell, { Text = item.Description or item.Type or "", Font = Theme.Fonts.Body, TextSize = Theme.Text.Xs, TextColor3 = Theme.Colors.TextDim, TextWrapped = true, Size = UDim2.new(1, 0, 0, 40), Position = UDim2.fromOffset(0, 18), TextYAlignment = Enum.TextYAlignment.Top, TextTruncate = Enum.TextTruncate.AtEnd })
			Widgets.Label(cell, { Text = count > 0 and ("×" .. count) or "NOT OWNED", Font = Theme.Fonts.Mono, TextSize = Theme.Text.Xs, TextColor3 = count > 0 and Theme.Colors.Accent or Theme.Colors.TextFaint, Size = UDim2.new(1, 0, 0, 14), Position = UDim2.new(1, -90, 1, -22), TextXAlignment = Enum.TextXAlignment.Right })
			if item.Category == "loot" and count > 0 then
				Widgets.Tag(cell, item.Rarity or "COMMON", item.Rarity == "EPIC" and Theme.CategoryColors.PARTY or item.Rarity == "RARE" and Theme.Colors.Info or Theme.Colors.TextDim)
			end
		end
	end
	Widgets.Label(body, { Text = "Weapons and gear unlock with your level. Valuables are recovered on extraction and sold for credits automatically.", TextWrapped = true, TextSize = Theme.Text.Xs, TextColor3 = Theme.Colors.TextFaint, Size = UDim2.new(1, 0, 0, 30) })
	return nil
end

-- -------------------------------------------------------------- MISSIONS --
Panels.Builders.Missions = function(body)
	local profile = ClientState.Profile
	sectionLabel(body, "ACTIVE MISSIONS  —  progress is tracked by the server across matches")
	for index, mission in ipairs(Missions.List) do
		local progress = profile and (profile.missionProgress[mission.Id] or 0) or 0
		local complete = progress >= mission.Target
		local frame = card(body, index, 96)
		Widgets.Padding(frame, 14, 10, 14, 10)
		Widgets.Label(frame, { Text = mission.Title, Font = Theme.Fonts.Heading, TextSize = Theme.Text.Lg, Size = UDim2.new(0.6, 0, 0, 22) })
		local diffColor = mission.Difficulty == "HARD" and Theme.Colors.Danger or mission.Difficulty == "EASY" and Theme.Colors.Success or Theme.Colors.Warning
		local difficultyTag = Widgets.Tag(frame, mission.Difficulty, diffColor)
		difficultyTag.Position = UDim2.new(0.62, 0, 0, 4)
		Widgets.Label(frame, { Text = mission.Description, Font = Theme.Fonts.Body, TextSize = Theme.Text.Sm, TextColor3 = Theme.Colors.TextDim, Size = UDim2.new(1, 0, 0, 16), Position = UDim2.fromOffset(0, 28) })
		Widgets.Bar(frame, { Height = 6, Size = UDim2.new(0.6, 0, 0, 6), Position = UDim2.fromOffset(0, 56), Color = complete and Theme.Colors.Success or Theme.Colors.Accent, Value = progress / mission.Target })
		Widgets.Label(frame, { Text = string.format("%d / %d", progress, mission.Target), Font = Theme.Fonts.Mono, TextSize = Theme.Text.Xs, TextColor3 = Theme.Colors.TextDim, Size = UDim2.new(0.3, 0, 0, 14), Position = UDim2.fromOffset(0, 66) })
		Widgets.Label(frame, { Text = string.format("+%d XP   +%d CREDITS", mission.Reward.XP, mission.Reward.Credits), Font = Theme.Fonts.Mono, TextSize = Theme.Text.Xs, TextColor3 = Theme.Colors.AccentBright, Size = UDim2.new(0.38, 0, 0, 14), Position = UDim2.new(0.62, 0, 0.6, 0), TextXAlignment = Enum.TextXAlignment.Right })
		Widgets.Label(frame, { Text = complete and "COMPLETE" or "IN PROGRESS", Font = Theme.Fonts.Tech, TextSize = Theme.Text.Xs, TextColor3 = complete and Theme.Colors.Success or Theme.Colors.TextDim, Size = UDim2.new(0.38, 0, 0, 14), Position = UDim2.new(0.62, 0, 0, 34), TextXAlignment = Enum.TextXAlignment.Right })
	end
	return nil
end

-- ----------------------------------------------------------- PROGRESSION --
Panels.Builders.Progression = function(body)
	local profile = ClientState.Profile
	if not profile then
		return nil
	end
	local level, into, needed = Progression.LevelFromXp(profile.xp)
	local header = card(body, 1, 110)
	Widgets.Padding(header, 16, 12, 16, 12)
	Widgets.Label(header, { Text = "LEVEL " .. level, Font = Theme.Fonts.Title, TextSize = Theme.Text.Xxl, Size = UDim2.new(0.5, 0, 0, 40) })
	Widgets.Label(header, { Text = string.format("%d / %d XP   •   %d TOTAL XP", into, needed, profile.xp), Font = Theme.Fonts.Mono, TextSize = Theme.Text.Sm, TextColor3 = Theme.Colors.TextDim, Size = UDim2.new(0.5, 0, 0, 16), Position = UDim2.new(0.5, 0, 0, 14), TextXAlignment = Enum.TextXAlignment.Right })
	Widgets.Bar(header, { Height = 8, Size = UDim2.new(1, -32, 0, 8), Position = UDim2.fromOffset(16, 66), Value = into / math.max(1, needed), Color = Theme.Colors.Accent })
	Widgets.Label(header, { Text = string.format("%d MISSIONS COMPLETED   •   %d CREDITS", profile.missionsCompleted or 0, profile.credits or 0), Font = Theme.Fonts.Mono, TextSize = Theme.Text.Xs, TextColor3 = Theme.Colors.TextFaint, Size = UDim2.new(1, -32, 0, 14), Position = UDim2.fromOffset(16, 84) })

	sectionLabel(body, "STATISTICS  —  recorded from your matches", 2)
	local stats = profile.stats or {}
	local statGrid = Widgets.Frame(body, { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 150), LayoutOrder = 3 })
	local statLayout = Instance.new("UIGridLayout")
	statLayout.CellSize = UDim2.new(0.25, -8, 0, 68)
	statLayout.CellPadding = UDim2.fromOffset(8, 8)
	statLayout.Parent = statGrid
	local statOrder = { "Matches", "Wins", "Kills", "Deaths", "Extractions", "Objectives", "LootValue", "PlayTime" }
	for index, key in ipairs(statOrder) do
		local cell = card(statGrid, index, 68)
		Widgets.Padding(cell, 10, 8, 10, 8)
		Widgets.Label(cell, { Text = Util.Pascal(key):upper(), Font = Theme.Fonts.Tech, TextSize = Theme.Text.Xs, TextColor3 = Theme.Colors.TextDim, Size = UDim2.new(1, 0, 0, 12) })
		local value = stats[key] or 0
		local text = if key == "PlayTime" then Util.FormatTime(value) else Util.FormatNumber(value)
		Widgets.Label(cell, { Text = text, Font = Theme.Fonts.Mono, TextSize = Theme.Text.Xl, TextColor3 = Theme.Colors.Text, Size = UDim2.new(1, 0, 0, 30), Position = UDim2.fromOffset(0, 20) })
	end

	sectionLabel(body, "UNLOCKS", 4)
	local unlocks = Widgets.Frame(body, { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 5 })
	Widgets.List(unlocks, false, 8)
	local count = 0
	for lvl = 1, Config.Progression.MaxLevel do
		for _, unlock in ipairs(Progression.UnlocksAtLevel(lvl)) do
			count += 1
			if count > 12 then
				break
			end
			local unlocked = level >= lvl
			local cell = Widgets.Frame(unlocks, { BackgroundColor3 = unlocked and Theme.Colors.PanelLight or Theme.Colors.Panel, Size = UDim2.new(0, 150, 0, 60), BackgroundTransparency = 0.1, Stroke = true, StrokeColor = unlocked and Theme.Colors.AccentDim or Theme.Colors.Border })
			Widgets.Padding(cell, 8, 6, 8, 6)
			Widgets.Label(cell, { Text = unlock.Name, Font = Theme.Fonts.Bold, TextSize = Theme.Text.Xs, TextColor3 = unlocked and Theme.Colors.Text or Theme.Colors.TextFaint, Size = UDim2.new(1, 0, 0, 14), TextTruncate = Enum.TextTruncate.AtEnd })
			Widgets.Label(cell, { Text = "LVL " .. lvl .. "  •  " .. unlock.Kind, Font = Theme.Fonts.Mono, TextSize = 10, TextColor3 = unlocked and Theme.Colors.Accent or Theme.Colors.TextFaint, Size = UDim2.new(1, 0, 0, 12), Position = UDim2.fromOffset(0, 30) })
		end
		if count > 12 then
			break
		end
	end

	sectionLabel(body, "ACHIEVEMENTS", 6)
	local achievements = Widgets.Frame(body, { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 7 })
	local achLayout = Instance.new("UIGridLayout")
	achLayout.CellSize = UDim2.new(0.5, -8, 0, 60)
	achLayout.CellPadding = UDim2.fromOffset(8, 8)
	achLayout.Parent = achievements
	for index, achievement in ipairs(Missions.Achievements) do
		local unlocked = profile.achievements[achievement.Id] == true
		local cell = Widgets.Frame(achievements, { BackgroundColor3 = Theme.Colors.PanelLight, Size = UDim2.new(0, 150, 0, 60), BackgroundTransparency = if unlocked then 0 else 0.3, Stroke = true, StrokeColor = unlocked and Theme.Colors.Success or Theme.Colors.Border, LayoutOrder = index })
		Widgets.Padding(cell, 8, 6, 8, 6)
		Widgets.Label(cell, { Text = achievement.Title, Font = Theme.Fonts.Bold, TextSize = Theme.Text.Xs, TextColor3 = unlocked and Theme.Colors.Text or Theme.Colors.TextFaint, Size = UDim2.new(1, 0, 0, 14), TextTruncate = Enum.TextTruncate.AtEnd })
		Widgets.Label(cell, { Text = achievement.Description, Font = Theme.Fonts.Body, TextSize = 10, TextColor3 = Theme.Colors.TextDim, Size = UDim2.new(1, 0, 0, 14), Position = UDim2.fromOffset(0, 30), TextTruncate = Enum.TextTruncate.AtEnd })
	end
	sectionLabel(body, "RECENT MATCHES", 8)
	local history = profile.history or {}
	if #history == 0 then
		Widgets.Label(body, { Text = "No matches yet. Play to build your record.", TextColor3 = Theme.Colors.TextDim, TextSize = Theme.Text.Sm, LayoutOrder = 9 })
	end
	for index = #history, math.max(1, #history - 5), -1 do
		local entry = history[index]
		local row = card(body, 9 + index, 44)
		Widgets.Padding(row, 12, 6, 12, 6)
		Widgets.Label(row, { Text = string.upper(entry.mode) .. "  •  " .. entry.result, Font = Theme.Fonts.Bold, TextSize = Theme.Text.Sm, TextColor3 = Theme.Colors.Text, Size = UDim2.new(0.5, 0, 0, 16) })
		Widgets.Label(row, { Text = string.format("%d K  /  %d D  •  +%d XP", entry.kills, entry.deaths, entry.xp), Font = Theme.Fonts.Mono, TextSize = Theme.Text.Xs, TextColor3 = Theme.Colors.TextDim, Size = UDim2.new(0.5, 0, 0, 14), Position = UDim2.new(0.5, 0, 0, 0), TextXAlignment = Enum.TextXAlignment.Right })
	end
	return nil
end

-- -------------------------------------------------------------- SETTINGS --
local SETTINGS_TABS = { "VIDEO", "AUDIO", "CONTROLS", "GAMEPLAY" }
Panels.Builders.Settings = function(body)
	local tabs = Widgets.Frame(body, { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 44) })
	Widgets.List(tabs, false, 4)
	local content = Widgets.Frame(body, { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 560) })
	Widgets.Padding(content, 4, 12, 4, 4)
	local current = "VIDEO"
	local function render()
		for _, child in ipairs(content:GetChildren()) do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		local list = Instance.new("UIListLayout")
		list.Padding = UDim.new(0, 10)
		list.SortOrder = Enum.SortOrder.LayoutOrder
		list.Parent = content
		local order = 0
		local function add(widget)
			order += 1
			widget.Instance.LayoutOrder = order
		end
		local s = SettingsManager.Current
		if current == "VIDEO" then
			sectionLabel(content, "GRAPHICS QUALITY", 0)
			local dd = Widgets.Dropdown(content, { Label = "Graphics preference (applies where supported)", Options = { "auto", "low", "medium", "high" }, Value = s.GraphicsQuality, OnChange = function(v)
				SettingsManager.Set("GraphicsQuality", v)
			end })
			dd.Instance.LayoutOrder = 1
			add(Widgets.Toggle(content, { Label = "Lighting effects (bloom, depth of field, sun rays)", Value = s.LightingEffects, OnChange = function(v)
				SettingsManager.Set("LightingEffects", v)
			end }))
			add(Widgets.Toggle(content, { Label = "Interface animations (hover, transitions)", Value = s.InterfaceEffects, OnChange = function(v)
				SettingsManager.Set("InterfaceEffects", v)
			end }))
			add(Widgets.Toggle(content, { Label = "Reduce motion", Value = s.ReduceMotion, OnChange = function(v)
				SettingsManager.Set("ReduceMotion", v)
			end }))
			add(Widgets.Toggle(content, { Label = "Show FPS", Value = s.ShowFps, OnChange = function(v)
				SettingsManager.Set("ShowFps", v)
			end }))
		elseif current == "AUDIO" then
			add(Widgets.Slider(content, { Label = "MASTER VOLUME", Min = 0, Max = 1, Step = 0.01, Value = s.Master, OnChange = function(v)
				SettingsManager.Set("Master", v)
			end }))
			add(Widgets.Slider(content, { Label = "MUSIC VOLUME", Min = 0, Max = 1, Step = 0.01, Value = s.Music, OnChange = function(v)
				SettingsManager.Set("Music", v)
			end }))
			add(Widgets.Slider(content, { Label = "ENVIRONMENT VOLUME", Min = 0, Max = 1, Step = 0.01, Value = s.Environment, OnChange = function(v)
				SettingsManager.Set("Environment", v)
			end }))
			add(Widgets.Slider(content, { Label = "INTERFACE VOLUME", Min = 0, Max = 1, Step = 0.01, Value = s.UI, OnChange = function(v)
				SettingsManager.Set("UI", v)
			end }))
			Widgets.Label(content, { Text = "Audio is optional: set asset IDs in Shared.Config.Audio to enable ambience, music and effects.", TextColor3 = Theme.Colors.TextFaint, TextSize = Theme.Text.Xs, TextWrapped = true, Size = UDim2.new(1, 0, 0, 28), LayoutOrder = 99 })
		elseif current == "CONTROLS" then
			add(Widgets.Slider(content, { Label = "MOUSE SENSITIVITY", Min = 0.1, Max = 10, Step = 0.1, Value = s.Sensitivity, OnChange = function(v)
				SettingsManager.Set("Sensitivity", v)
			end }))
			add(Widgets.Slider(content, { Label = "FIELD OF VIEW", Min = 50, Max = 120, Step = 1, Value = s.FOV, OnChange = function(v)
				SettingsManager.Set("FOV", v)
			end }))
			add(Widgets.Toggle(content, { Label = "First-person camera", Value = s.FirstPerson, OnChange = function(v)
				SettingsManager.Set("FirstPerson", v)
			end }))
			add(Widgets.Toggle(content, { Label = "Camera shake on damage", Value = s.CameraShake, OnChange = function(v)
				SettingsManager.Set("CameraShake", v)
			end }))
			sectionLabel(content, "KEY BINDINGS", 90)
			local keys = Widgets.Frame(content, { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y })
			keys.LayoutOrder = 91
			local keyLayout = Instance.new("UIGridLayout")
			keyLayout.CellSize = UDim2.new(0.5, -8, 0, 40)
			keyLayout.CellPadding = UDim2.fromOffset(8, 4)
			keyLayout.Parent = keys
			for _, action in ipairs({ "Interact", "Reload", "Sprint", "Crouch", "Medical", "Primary", "Secondary", "Map" }) do
				local cell = Widgets.Frame(keys, { BackgroundTransparency = 1 })
				Widgets.Label(cell, { Text = Util.Pascal(action):upper(), Font = Theme.Fonts.Tech, TextSize = Theme.Text.Xs, TextColor3 = Theme.Colors.TextDim, Size = UDim2.new(1, -130, 1, 0) })
				local kb = Widgets.KeybindButton(cell, { Value = s.Keybinds[action], Size = UDim2.fromOffset(120, 30), OnChange = function(key)
					SettingsManager.SetKeybind(action, key)
				end })
				kb.Instance.Position = UDim2.new(1, -124, 0, 2)
			end
		else
			add(Widgets.Toggle(content, { Label = "Show minimap", Value = s.ShowMinimap, OnChange = function(v)
				SettingsManager.Set("ShowMinimap", v)
			end }))
			add(Widgets.Toggle(content, { Label = "Show teammate status", Value = s.ShowTeammates, OnChange = function(v)
				SettingsManager.Set("ShowTeammates", v)
			end }))
			add(Widgets.Toggle(content, { Label = "Show notifications", Value = s.ShowNotifications, OnChange = function(v)
				SettingsManager.Set("ShowNotifications", v)
				NotificationManager.SetVisible(v)
			end }))
			add(Widgets.Toggle(content, { Label = "Play cinematic intro on startup", Value = not s.SkipIntro, OnChange = function(v)
				SettingsManager.Set("SkipIntro", not v)
			end }))
			local color = Widgets.Dropdown(content, { Label = "Crosshair color", Options = { "accent", "white", "green", "red", "cyan" }, Value = s.CrosshairColor, OnChange = function(v)
				SettingsManager.Set("CrosshairColor", v)
			end })
			color.Instance.LayoutOrder = 90
			local style = Widgets.Dropdown(content, { Label = "Crosshair style", Options = { "cross", "dot", "dynamic", "none" }, Value = s.CrosshairStyle, OnChange = function(v)
				SettingsManager.Set("CrosshairStyle", v)
			end })
			style.Instance.LayoutOrder = 91
			local size = Widgets.Slider(content, { Label = "Crosshair size", Min = 0.5, Max = 2, Step = 0.05, Value = s.CrosshairSize, OnChange = function(v)
				SettingsManager.Set("CrosshairSize", v)
			end })
			size.Instance.LayoutOrder = 92
			local hudScale = Widgets.Slider(content, { Label = "HUD scale", Min = 0.8, Max = 1.3, Step = 0.05, Value = s.HudScale, OnChange = function(v)
				SettingsManager.Set("HudScale", v)
			end })
			hudScale.Instance.LayoutOrder = 93
		end
	end
	for index, tabName in ipairs(SETTINGS_TABS) do
		Widgets.Button(tabs, {
			Text = tabName,
			Size = UDim2.new(0.25, -6, 1, 0),
			Style = "quiet",
			TextSize = Theme.Text.Sm,
			TextXAlignment = Enum.TextXAlignment.Center,
			LayoutOrder = index,
			OnClick = function()
				current = tabName
				render()
			end,
		})
	end
	render()
	return nil
end

-- --------------------------------------------------------------- CREDITS --
Panels.Builders.Credits = function(body)
	local level = function(text, size, color, font)
		return Widgets.Label(body, { Text = text, Font = font or Theme.Fonts.Body, TextSize = size, TextColor3 = color or Theme.Colors.Text, TextWrapped = true, Size = UDim2.new(1, 0, 0, size * 2) })
	end
	level(Config.GameTitle, Theme.Text.Xxl, Theme.Colors.Text, Theme.Fonts.Title)
	level("DEVELOPED BY " .. Config.StudioName, Theme.Text.Lg, Theme.Colors.Accent, Theme.Fonts.Tech)
	level("A 028RIU STUDIO GAME", Theme.Text.Md, Theme.Colors.TextDim, Theme.Fonts.Tech)
	Widgets.Divider(body)
	level("Multiplayer military FPS built on the Roblox platform.", Theme.Text.Md)
	level("Cinematic introduction, loading experience, main menu, cross-server matchmaking, party system, match places, HUD, mission systems and results by 028RIU STUDIO.", Theme.Text.Sm, Theme.Colors.TextDim)
	level("Character, weapon and environment models are generated procedurally in-engine.", Theme.Text.Sm, Theme.Colors.TextDim)
	level("Audio and artwork are configurable: set your own uploaded asset IDs in Shared.Config to personalise the experience.", Theme.Text.Sm, Theme.Colors.TextDim)
	Widgets.Divider(body)
	level("Thank you for playing.", Theme.Text.Lg, Theme.Colors.Accent, Theme.Fonts.Heading)
	return nil
end

-- ------------------------------------------------------------------ PLAY --
Panels.Builders.Play = function(body, panel)
	return MatchmakingUI.Build(body, panel)
end

-- ----------------------------------------------------------------- PARTY --
Panels.Builders.Party = function(body)
	PartyUI.Build(body)
	-- Rebuild on every party change; disconnected when the panel closes.
	local connection = ClientState.PartyChanged:Connect(function()
		if body.Parent then
			PartyUI.Build(body)
		end
	end)
	return {
		Stop = function()
			connection:Disconnect()
		end,
	}
end

return Panels
