--!nonstrict
-- ============================================================================
--  OBJECTIVE SERVICE — loot containers, intel, survey zones and extraction.
--  Every interaction is validated server-side (range, state, phase) before
--  any item or progress is granted.
-- ============================================================================

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Items = require(Shared:WaitForChild("Items"))
local Net = require(Shared:WaitForChild("Net"))
local Config = require(Shared:WaitForChild("Config"))
local Util = require(Shared:WaitForChild("Util"))

local ObjectiveService = {}

local INTERACT_TAG = "MRW_Interactable"

local function eventTo(player, payload)
	local remote = Net.RE("RE_MatchEvent")
	if remote and player.Parent then
		remote:FireClient(player, payload)
	end
end

local function eventAll(payload)
	local remote = Net.RE("RE_MatchEvent")
	if remote then
		remote:FireAllClients(payload)
	end
end

local function mapFolder()
	return workspace:FindFirstChild("Map")
end

local function findPart(name)
	local map = mapFolder()
	if not map then
		return nil
	end
	for _, part in ipairs(map:GetDescendants()) do
		if part:IsA("BasePart") and part.Name == name then
			return part
		end
	end
	return nil
end

-- Builds the objective list from the mode schema.
function ObjectiveService.Init(session)
	session.Objectives = {}
	for _, def in ipairs(session.Mode.ObjectiveSchema or {}) do
		table.insert(session.Objectives, {
			Id = def.Id,
			Title = def.Title,
			Description = def.Description,
			Target = def.Target or 1,
			Required = def.Required == true,
			Progress = 0,
			Completed = false,
			Locked = def.LockedBy ~= nil,
			LockedBy = def.LockedBy,
		})
	end
	session.SurveyZones = {}
	session.Extraction = nil
	for player, info in pairs(session.Players) do
		info.Surveyed = {}
		info.SurveyHold = {}
	end

	-- Interactables
	for _, obj in ipairs(CollectionService:GetTagged(INTERACT_TAG)) do
		CollectionService:RemoveTag(obj, INTERACT_TAG)
	end
	local map = mapFolder()
	if map then
		for _, obj in ipairs(map:GetDescendants()) do
			if obj:IsA("BasePart") or obj:IsA("Model") then
				local name = obj.Name
				if name:match("^LootCrate_") or name:match("^SupplyCrate_") then
					obj:SetAttribute("Prompt", name:match("^SupplyCrate_") and "[E] OPEN SUPPLY CRATE" or "[E] OPEN CONTAINER")
					obj:SetAttribute("Kind", name:match("^SupplyCrate_") and "supply" or "loot")
					obj:SetAttribute("Opened", false)
					CollectionService:AddTag(obj, INTERACT_TAG)
				elseif name:match("^IntelCache_") then
					obj:SetAttribute("Prompt", "[E] RECOVER INTEL CACHE")
					obj:SetAttribute("Kind", "intel")
					obj:SetAttribute("Opened", false)
					CollectionService:AddTag(obj, INTERACT_TAG)
				elseif name:match("^IntelDrive_") then
					obj:SetAttribute("Prompt", "[E] RECOVER INTEL DRIVE")
					obj:SetAttribute("Kind", "drive")
					obj:SetAttribute("Opened", false)
					CollectionService:AddTag(obj, INTERACT_TAG)
				end
			end
		end
		for _, part in ipairs(map:GetDescendants()) do
			if part:IsA("BasePart") and part.Name:match("^SurveyZone_") then
				table.insert(session.SurveyZones, { Part = part, Radius = math.max(part.Size.X, part.Size.Z) / 2, Position = part.Position, Id = part.Name })
				part.CanCollide = false
				part.CanQuery = false
			end
		end
		local zone = findPart("ExtractionZone")
		if zone and session.Mode.HasExtraction then
			zone.CanCollide = false
			zone.CanQuery = false
			session.Extraction = { Part = zone, Position = zone.Position, Radius = math.max(zone.Size.X, zone.Size.Z) / 2, Progress = {} }
			-- Extraction beacon
			local beacon = Instance.new("Part")
			beacon.Name = "ExtractionBeacon"
			beacon.Shape = Enum.PartType.Cylinder
			beacon.Size = Vector3.new(60, 1.2, 1.2)
			beacon.Color = Color3.fromRGB(80, 200, 120)
			beacon.Material = Enum.Material.Neon
			beacon.Anchored = true
			beacon.CanCollide = false
			beacon.CanQuery = false
			beacon.CFrame = zone.CFrame * CFrame.Angles(0, 0, math.rad(90))
			beacon.Parent = map
			local light = Instance.new("PointLight")
			light.Color = beacon.Color
			light.Range = 40
			light.Brightness = 1.5
			light.Parent = zone
			session.Extraction.Beacon = beacon
			session.Extraction.Light = light
		end
	end
end

local function objectiveById(session, id)
	for _, obj in ipairs(session.Objectives) do
		if obj.Id == id then
			return obj
		end
	end
	return nil
end

local function addObjectiveProgress(session, id, amount, player)
	local obj = objectiveById(session, id)
	if not obj or obj.Completed then
		return
	end
	obj.Progress += amount
	if player and session.Players[player] then
		session.Players[player].Objectives += 1
	end
	local completed = obj.Progress >= obj.Target
	if completed then
		obj.Completed = true
		-- Unlock dependents
		for _, other in ipairs(session.Objectives) do
			if other.Locked and other.LockedBy == id then
				other.Locked = false
			end
		end
		eventAll({ Type = "ObjectiveComplete", Id = id, Title = obj.Title, By = player and player.Name or nil })
		if session.Extraction and id ~= "extract" and not session.Extraction.Unlocked then
			local extract = objectiveById(session, "extract")
			if not extract or not extract.Locked then
				session.Extraction.Unlocked = true
				eventAll({ Type = "ExtractionUnlocked", Position = session.Extraction.Position })
			end
		end
	else
		eventAll({ Type = "ObjectiveProgress", Id = id, Progress = obj.Progress, Target = obj.Target, By = player and player.Name or nil })
	end
end

local function openLoot(session, player, target)
	local info = session.Players[player]
	if not info or info.Dead or info.Extracted then
		return
	end
	if target:GetAttribute("Opened") == true then
		return
	end
	target:SetAttribute("Opened", true)
	local kind = target:GetAttribute("Kind") == "supply" and "supply" or "crate"
	local rolls = Items.Roll(kind)
	local summary = {}
	local totalValue = 0
	for _, roll in ipairs(rolls) do
		local item = Items.Get(roll.Id)
		if item then
			if item.Category == "medical" then
				info.Medical[roll.Id] = (info.Medical[roll.Id] or 0) + roll.Count
			else
				info.Loot[roll.Id] = (info.Loot[roll.Id] or 0) + roll.Count
				totalValue += (item.Value or 0) * roll.Count
			end
			table.insert(summary, { Id = roll.Id, Name = item.Name, Count = roll.Count, Rarity = item.Rarity or "COMMON" })
		end
	end
	info.LootValue += totalValue
	info.LootItems = (info.LootItems or 0) + #summary
	eventTo(player, { Type = "Loot", Items = summary, TotalValue = totalValue, Carried = info.LootValue, Medical = info.Medical })
	addObjectiveProgress(session, "loot", 1, player)
	-- Visual: the container goes dark / opens
	if target:IsA("BasePart") then
		target.Color = Color3.fromRGB(40, 40, 40)
		target.Material = Enum.Material.Metal
	elseif target:IsA("Model") then
		for _, part in ipairs(target:GetDescendants()) do
			if part:IsA("BasePart") then
				part.Color = Color3.fromRGB(40, 40, 40)
			end
		end
	end
	CollectionService:RemoveTag(target, INTERACT_TAG)
end

local function pickupIntel(session, player, target, kind)
	local info = session.Players[player]
	if not info or info.Dead or info.Extracted or target:GetAttribute("Opened") == true then
		return
	end
	target:SetAttribute("Opened", true)
	CollectionService:RemoveTag(target, INTERACT_TAG)
	if target:IsA("BasePart") then
		target.Transparency = 1
	elseif target:IsA("Model") then
		for _, part in ipairs(target:GetDescendants()) do
			if part:IsA("BasePart") then
				part.Transparency = 1
			end
		end
	end
	local objId = kind == "drive" and "drives" or "intel"
	local obj = objectiveById(session, objId)
	eventTo(player, { Type = "Pickup", Kind = kind, Title = obj and obj.Title or "INTEL" })
	if obj then
		addObjectiveProgress(session, objId, 1, player)
	end
end

-- Called from the remote handler after the generic rate limit.
function ObjectiveService.HandleInteract(session, player, payload)
	if session.Phase ~= "active" then
		return
	end
	local info = session.Players[player]
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not info or not root or info.Dead or info.Extracted then
		return
	end
	local target: Instance = payload.Target
	if typeof(payload.Target) ~= "Instance" or not target:IsDescendantOf(workspace) or not CollectionService:HasTag(target, INTERACT_TAG) then
		return
	end
	local targetPart: any = nil
	if target:IsA("BasePart") then
		targetPart = target
	elseif target:IsA("Model") then
		targetPart = (target :: Model).PrimaryPart or target:FindFirstChildWhichIsA("BasePart")
	end
	if not targetPart then
		return
	end
	if (targetPart.Position - root.Position).Magnitude > Config.Match.InteractRange then
		return
	end
	local kind = target:GetAttribute("Kind")
	if kind == "loot" or kind == "supply" then
		openLoot(session, player, target)
	elseif kind == "intel" then
		pickupIntel(session, player, target, "intel")
	elseif kind == "drive" then
		pickupIntel(session, player, target, "drive")
	end
end

local function allAliveExtracted(session)
	local any = false
	for player, info in pairs(session.Players) do
		if player.Parent and not info.Dead and not info.Extracted then
			return false
		end
		if info.Extracted then
			any = true
		end
	end
	return any
end

-- True when nobody is left standing (everyone is dead, extracted or gone).
local function allPlayersDown(session)
	for player, info in pairs(session.Players) do
		if player.Parent and not info.Dead and not info.Extracted then
			return false
		end
	end
	return true
end

-- Per-frame objectives: survey holds, extraction holds, mission checks.
function ObjectiveService.Tick(session, dt)
	local mode = session.Mode
	for player, info in pairs(session.Players) do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root and not info.Dead and not info.Extracted and player.Parent then
			local pos = root.Position
			-- Survey zones
			for _, zone in ipairs(session.SurveyZones) do
				if not info.Surveyed[zone.Id] then
					local dx, dz = pos.X - zone.Position.X, pos.Z - zone.Position.Z
					if dx * dx + dz * dz <= zone.Radius * zone.Radius and math.abs(pos.Y - zone.Position.Y) < 14 then
						info.SurveyHold[zone.Id] = (info.SurveyHold[zone.Id] or 0) + dt
						if info.SurveyHold[zone.Id] >= (mode.SurveyHoldSec or 6) then
							info.Surveyed[zone.Id] = true
							eventTo(player, { Type = "Surveyed", Id = zone.Id })
							addObjectiveProgress(session, "survey", 1, player)
						end
					else
						info.SurveyHold[zone.Id] = 0
					end
				end
			end
			-- Extraction
			local ext = session.Extraction
			if ext and ext.Unlocked then
				local dx, dz = pos.X - ext.Position.X, pos.Z - ext.Position.Z
				if dx * dx + dz * dz <= ext.Radius * ext.Radius and math.abs(pos.Y - ext.Position.Y) < 14 then
					if not info.Extracting then
						info.Extracting = true
						eventTo(player, { Type = "ExtractionStart" })
					end
					ext.Progress[player.UserId] = (ext.Progress[player.UserId] or 0) + dt
					if ext.Progress[player.UserId] >= Config.Match.ExtractionHoldSec then
						info.Extracted = true
						info.Extracting = false
						info.ExtractedLoot = Util.Copy(info.Loot)
						info.ExtractedLootValue = info.LootValue
						-- Move the character to a holding position and freeze it
						local hrp = character:FindFirstChild("HumanoidRootPart") :: BasePart?
						local hum = character:FindFirstChildOfClass("Humanoid")
						if hum then
							hum.WalkSpeed = 0
							hum.JumpPower = 0
						end
						if hrp then
							hrp.Anchored = true
						end
						eventTo(player, { Type = "Extracted", LootValue = info.LootValue, Items = info.Loot })
						eventAll({ Type = "PlayerExtracted", Name = player.Name })
						addObjectiveProgress(session, "extract", 1, player)
					end
				elseif info.Extracting then
					info.Extracting = false
					ext.Progress[player.UserId] = 0
					eventTo(player, { Type = "ExtractionCancelled" })
				end
			end
		end
	end
	-- Mission outcome checks
	if mode.HasExtraction and allAliveExtracted(session) then
		return "Extracted"
	end
	if allPlayersDown(session) then
		return "SquadWipe"
	end
	return nil
end

-- Snapshot for the HUD mission panel.
function ObjectiveService.Snapshot(session, player)
	local list = {}
	for _, obj in ipairs(session.Objectives) do
		table.insert(list, {
			Id = obj.Id,
			Title = obj.Title,
			Description = obj.Description,
			Progress = obj.Progress,
			Target = obj.Target,
			Completed = obj.Completed,
			Required = obj.Required,
			Locked = obj.Locked,
		})
	end
	local ext = nil
	if session.Extraction then
		local info = session.Players[player]
		ext = {
			Position = session.Extraction.Position,
			Radius = session.Extraction.Radius,
			Unlocked = session.Extraction.Unlocked == true,
			Progress = info and (session.Extraction.Progress[player.UserId] or 0) or 0,
			Hold = Config.Match.ExtractionHoldSec,
			Extracting = info and info.Extracting == true or false,
		}
	end
	return list, ext
end

function ObjectiveService.Stop(session)
	for _, obj in ipairs(CollectionService:GetTagged(INTERACT_TAG)) do
		CollectionService:RemoveTag(obj, INTERACT_TAG)
	end
	if session.Extraction then
		if session.Extraction.Beacon then
			session.Extraction.Beacon:Destroy()
		end
		if session.Extraction.Light then
			session.Extraction.Light:Destroy()
		end
	end
end

return ObjectiveService
