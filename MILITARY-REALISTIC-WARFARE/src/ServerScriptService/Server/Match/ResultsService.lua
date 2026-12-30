--!nonstrict
-- ============================================================================
--  RESULTS SERVICE — finalises a match: computes per-player statistics and
--  rewards ON THE SERVER, applies them to the persistent profile, saves,
--  and sends the results screen payload.
-- ============================================================================

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Util = require(Shared:WaitForChild("Util"))
local Progression = require(Shared:WaitForChild("Progression"))
local Net = require(Shared:WaitForChild("Net"))
local GameModes = require(Shared:WaitForChild("GameModes"))

local Server = script.Parent.Parent
local PlayerData = require(Server:WaitForChild("PlayerData"))

local ResultsService = {}

local function sortByScore(a, b)
	if a.Score ~= b.Score then
		return a.Score > b.Score
	end
	return a.Kills > b.Kills
end

-- Builds the leaderboard (visible to everyone).
local function leaderboard(session)
	local rows = {}
	for player, info in pairs(session.Players) do
		table.insert(rows, {
			UserId = player.UserId,
			Name = player.Name,
			Team = info.Team,
			Kills = info.Kills,
			Deaths = info.Deaths,
			Damage = math.floor(info.Damage),
			Objectives = info.Objectives,
			Extracted = info.Extracted,
			Score = info.Kills * 100 + info.Objectives * 50 + (info.Extracted and 150 or 0),
		})
	end
	table.sort(rows, sortByScore)
	return rows
end

function ResultsService.Finalize(session, outcome)
	local rewards = Config.Progression.Rewards
	local board = leaderboard(session)
	local duration = os.time() - session.StartedAt
	local durationCapped = math.min(duration, 3 * 3600)

	for player, info in pairs(session.Players) do
		local result = {
			Outcome = outcome.Outcome,
			OutcomeDetail = outcome.Detail,
			WinTeam = outcome.WinTeam,
			Mode = { Id = session.Mode.Id, Name = session.Mode.Name, ShortName = session.Mode.ShortName },
			Map = session.Map,
			Duration = duration,
			TeamScores = Util.Copy(session.Score),
			TeamNames = { ALPHA = GameModes.TeamNames.ALPHA, BRAVO = GameModes.TeamNames.BRAVO },
			Team = info.Team,
			MyTeam = info.Team,
			MyStats = {
				Kills = info.Kills,
				Deaths = info.Deaths,
				Damage = math.floor(info.Damage),
				Objectives = info.Objectives,
				LootItems = info.LootItems or 0,
				LootValue = info.ExtractedLootValue or 0,
				Extracted = info.Extracted,
				LostLoot = info.LostLoot or 0,
			},
			Rewards = { XP = 0, Credits = 0, LevelUps = {}, NewAchievements = {} },
			Leaderboard = board,
			Extraction = session.Mode.HasExtraction,
		}
		local win = outcome.WinTeam ~= nil and info.Team == outcome.WinTeam or outcome.Success == true and info.Extracted
		-- In team modes the headline is personal: the losing team sees DEFEAT.
		local personalOutcome = outcome.Outcome
		if outcome.WinTeam ~= nil then
			personalOutcome = if win then "VICTORY" else "DEFEAT"
		end
		result.PersonalOutcome = personalOutcome
		local xp = rewards.MatchComplete
		local credits = rewards.CreditsPerMatch
		xp += info.Kills * rewards.Kill
		credits += info.Kills * rewards.CreditsPerKill
		xp += info.Objectives * rewards.Objective
		if info.Extracted then
			xp += rewards.Extraction
		end
		if win then
			xp += rewards.WinBonus
		end
		local levelUps, newAchievements = {}, {}
		PlayerData.Commit(player, function(profile)
			-- Stats that missions/achievements track (kills, objectives, wins,
			-- matches, extractions, loot value) are applied below through
			-- Progression.ApplyStat so they are counted exactly once and can
			-- complete missions. Only the remaining stats are added here.
			profile.stats.Deaths += info.Deaths
			profile.stats.DamageDealt += math.floor(info.Damage)
			profile.stats.PlayTime += durationCapped
			if info.Extracted then
				for itemId, count in pairs(info.ExtractedLoot or {}) do
					profile.inventory[itemId] = (profile.inventory[itemId] or 0) + count
				end
			end
			-- Consumables used during the match
			for itemId, count in pairs(info.MedicalUsed or {}) do
				profile.inventory[itemId] = math.max(0, (profile.inventory[itemId] or 0) - count)
			end
			for itemId, count in pairs(info.EquipmentUsed or {}) do
				profile.inventory[itemId] = math.max(0, (profile.inventory[itemId] or 0) - count)
			end
			profile.credits += credits + (info.ExtractedLootValue or 0)
			table.insert(profile.history, {
				mode = session.Mode.Id,
				map = session.Map.Id,
				result = outcome.Outcome,
				kills = info.Kills,
				deaths = info.Deaths,
				xp = xp,
				time = duration,
			})
			while #profile.history > 10 do
				table.remove(profile.history, 1)
			end
			local notices = {}
			for _, stat in ipairs({ { "Kills", info.Kills }, { "Extractions", info.Extracted and 1 or 0 }, { "Objectives", info.Objectives }, { "Wins", win and 1 or 0 }, { "Matches", 1 }, { "LootValue", info.ExtractedLootValue or 0 } }) do
				if stat[2] > 0 then
					for _, n in ipairs(Progression.ApplyStat(profile, stat[1], stat[2])) do
						table.insert(notices, n)
					end
				end
			end
			levelUps = Progression.AddXp(profile, xp)
			Progression.ReportLevels(levelUps, notices)
			for _, n in ipairs(Progression.CheckMissions(profile, "Level")) do
				table.insert(notices, n)
			end
			for _, n in ipairs(notices) do
				if n.Category == "SUCCESS" and (n.Title or ""):find("ACHIEVEMENT") then
					table.insert(newAchievements, n.Text)
				end
			end
			result.Notices = notices
			profile.lastResult = nil
		end)
		PlayerData.PushNotices(player, result.Notices or {})
		result.Rewards = { XP = xp, Credits = credits + (info.ExtractedLootValue or 0), LevelUps = levelUps, NewAchievements = newAchievements }
		result.Level = PlayerData.Get(player) and Progression.LevelFromXp(PlayerData.Get(player).xp) or 1
		PlayerData.Save(player)
		local remote = Net.RE("RE_Results")
		if remote and player.Parent then
			remote:FireClient(player, result)
		end
		info.Result = result
	end
	session.Leaderboard = board
	return board
end

return ResultsService
