--!nonstrict
-- ============================================================================
--  MINIMAP — north-up tactical map: player arrow, teammates, mission
--  locations, extraction markers and map boundaries. Enemy positions are
--  only shown when the mode's rules permit it (e.g. TDM "OnFire").
-- ============================================================================

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameModes = require(Shared:WaitForChild("GameModes"))
local Theme = require(script.Parent.Parent:WaitForChild("Theme"))
local Widgets = require(script.Parent.Parent:WaitForChild("Widgets"))
local ClientState = require(script.Parent.Parent:WaitForChild("ClientState"))
local SettingsManager = require(script.Parent.Parent:WaitForChild("SettingsManager"))

local Minimap = {}

local SIZE = 220
local frame, canvas, playerArrow, mapLabel
local teammateDots = {} -- [userId] = frame
local zoneMarkers = {} -- [id] = frame
local enemyPings = {}
Minimap.MapHalf = 120 -- world half-size shown (studs); toggled by the map key

function Minimap.Init(parent)
	frame = Widgets.Frame(parent, {
		BackgroundColor3 = Theme.Colors.Panel,
		BackgroundTransparency = 0.25,
		Size = UDim2.fromOffset(SIZE, SIZE + 22),
		Stroke = true,
		StrokeColor = Theme.Colors.Border,
	})
	mapLabel = Widgets.Label(frame, { Text = "", Font = Theme.Fonts.Tech, TextSize = Theme.Text.Xs, TextColor3 = Theme.Colors.Accent, Size = UDim2.new(1, 0, 0, 18), Position = UDim2.fromOffset(8, 2) })
	canvas = Widgets.Frame(frame, { BackgroundColor3 = Color3.fromRGB(14, 18, 16), Size = UDim2.fromOffset(SIZE - 12, SIZE - 12), Position = UDim2.fromOffset(6, 20), Corner = 2, ClipsDescendants = true })
	canvas.ClipsDescendants = true
	-- Grid
	for i = 1, 3 do
		Widgets.Frame(canvas, { BackgroundColor3 = Theme.Colors.Border, BackgroundTransparency = 0.7, Size = UDim2.new(0, 1, 1, 0), Position = UDim2.fromScale(i / 4, 0) })
		Widgets.Frame(canvas, { BackgroundColor3 = Theme.Colors.Border, BackgroundTransparency = 0.7, Size = UDim2.new(1, 0, 0, 1), Position = UDim2.fromScale(0, i / 4) })
	end
	playerArrow = Widgets.Frame(canvas, { BackgroundColor3 = Theme.Colors.Text, Size = UDim2.fromOffset(10, 10), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Corner = 2 })
	Widgets.Label(playerArrow, { Text = "^", Font = Theme.Fonts.Black, TextSize = 12, TextColor3 = Theme.Colors.Bg, Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center })
	ClientState.MatchChanged:Connect(function(state)
		if state and state.Map then
			mapLabel.Text = state.Map.Name
		end
		Minimap.RefreshZones(state)
	end)
	-- Recent enemy fire pings (TDM rule: enemies appear briefly when firing)
	ClientState.FireFX:Connect(function(fx)
		local state = ClientState.Match
		if not state or state.Mode.ShowEnemiesOnMinimap ~= "OnFire" then
			return
		end
		local shooter = fx.ShooterUserId and fx.ShooterUserId > 0 and Players:GetPlayerByUserId(fx.ShooterUserId)
		local me = Players.LocalPlayer
		local myTeam = state.You and state.You.Team
		local shooterTeam
		for _, row in ipairs(state.Roster or {}) do
			if row.UserId == fx.ShooterUserId then
				shooterTeam = row.Team
			end
		end
		if shooter and shooter ~= me and shooterTeam ~= myTeam then
			Minimap.PingEnemy(fx.Origin)
		end
	end)
end

function Minimap.PingEnemy(position)
	local ping = Widgets.Frame(canvas, { BackgroundColor3 = Theme.Colors.Hostile, Size = UDim2.fromOffset(8, 8), AnchorPoint = Vector2.new(0.5, 0.5), Corner = 4 })
	table.insert(enemyPings, { Frame = ping, Position = position, Expires = os.clock() + 2.5 })
	task.delay(2.5, function()
		ping:Destroy()
		for i, p in ipairs(enemyPings) do
			if p.Frame == ping then
				table.remove(enemyPings, i)
				break
			end
		end
	end)
end

function Minimap.RefreshZones(state)
	for _, marker in ipairs(zoneMarkers) do
		marker:Destroy()
	end
	table.clear(zoneMarkers)
	if not state then
		return
	end
	if state.Extraction then
		local marker = Widgets.Frame(canvas, { BackgroundColor3 = Theme.Colors.Extraction, Size = UDim2.fromOffset(10, 10), AnchorPoint = Vector2.new(0.5, 0.5), Corner = 5 })
		marker.Rotation = 45
		table.insert(zoneMarkers, { Frame = marker, Position = state.Extraction.Position, Kind = "extraction" })
	end
	for _, zone in ipairs(state.SurveyZones or {}) do
		local marker = Widgets.Frame(canvas, { BackgroundColor3 = Theme.Colors.Info, BackgroundTransparency = 0.3, Size = UDim2.fromOffset(9, 9), AnchorPoint = Vector2.new(0.5, 0.5), Corner = 5 })
		table.insert(zoneMarkers, { Frame = marker, Position = zone.Position, Kind = "survey", Id = zone.Id })
	end
end

local function toMap(world: Vector3, origin: Vector3, yaw: number)
	local dx, dz = world.X - origin.X, world.Z - origin.Z
	local scale = (SIZE - 12) / (Minimap.MapHalf * 2)
	local cos, sin = math.cos(yaw), math.sin(yaw)
	local rx = dx * cos - dz * sin
	local rz = dx * sin + dz * cos
	return UDim2.new(0.5, -rx * scale, 0.5, -rz * scale)
end

function Minimap.Update(dt)
	if not canvas or not canvas.Parent then
		return
	end
	local state = ClientState.Match
	if not state or not state.Mode.UsesMinimap then
		frame.Visible = false
		return
	end
	frame.Visible = SettingsManager.Get("ShowMinimap") ~= false
	local player = Players.LocalPlayer
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	local origin = root.Position
	local yaw = math.atan2(-root.CFrame.LookVector.X, -root.CFrame.LookVector.Z)
	-- Player arrow rotates with facing
	playerArrow.Position = UDim2.fromScale(0.5, 0.5)
	playerArrow.Rotation = math.deg(yaw)
	-- Teammates
	local seen = {}
	for _, row in ipairs(state.Roster or {}) do
		local other = Players:GetPlayerByUserId(row.UserId)
		if other and other ~= player and row.Team == (state.You and state.You.Team) and row.Alive then
			local otherRoot = other.Character and other.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if otherRoot then
				seen[row.UserId] = true
				local dot = teammateDots[row.UserId]
				if not dot then
					dot = Widgets.Frame(canvas, { BackgroundColor3 = row.Team == "BRAVO" and Theme.Colors.TeamBravo or Theme.Colors.TeamAlpha, Size = UDim2.fromOffset(7, 7), AnchorPoint = Vector2.new(0.5, 0.5), Corner = 4 })
					teammateDots[row.UserId] = dot
				end
				dot.Position = toMap(otherRoot.Position, origin, yaw)
				dot.Visible = true
			end
		end
	end
	for userId, dot in pairs(teammateDots) do
		if not seen[userId] then
			dot.Visible = false
		end
	end
	for _, marker in ipairs(zoneMarkers) do
		marker.Frame.Position = toMap(marker.Position, origin, yaw)
	end
	for _, ping in ipairs(enemyPings) do
		ping.Frame.Position = toMap(ping.Position, origin, yaw)
	end
end

function Minimap.SetMapHalfSize(half)
	Minimap.MapHalf = half or 120
end

return Minimap
