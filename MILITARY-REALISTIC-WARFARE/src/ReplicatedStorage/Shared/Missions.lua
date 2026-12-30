--!nonstrict
-- ============================================================================
--  MISSIONS & ACHIEVEMENTS
--  Missions repeat: progress counts toward a target, the reward is granted
--  by the server when the target is reached, then progress resets.
--  Achievements are permanent and unlocked once.
--  Metrics are names of stat counters the server increments (never clients).
-- ============================================================================

local Missions = {}

Missions.List = {
	{ Id = "m_kills_10", Title = "CLEAR THE SECTOR", Description = "Eliminate 10 hostiles", Metric = "Kills", Target = 10, Difficulty = "STANDARD", Reward = { XP = 250, Credits = 100 } },
	{ Id = "m_extract_3", Title = "GET IN, GET OUT", Description = "Complete 3 extractions", Metric = "Extractions", Target = 3, Difficulty = "STANDARD", Reward = { XP = 300, Credits = 120 } },
	{ Id = "m_win_2", Title = "VICTORY FORMATION", Description = "Win 2 matches", Metric = "Wins", Target = 2, Difficulty = "HARD", Reward = { XP = 350, Credits = 150 } },
	{ Id = "m_objectives_5", Title = "OBJECTIVE DRIVEN", Description = "Complete 5 objectives", Metric = "Objectives", Target = 5, Difficulty = "STANDARD", Reward = { XP = 200, Credits = 90 } },
	{ Id = "m_matches_5", Title = "DEPLOYMENT CYCLE", Description = "Finish 5 matches", Metric = "Matches", Target = 5, Difficulty = "EASY", Reward = { XP = 150, Credits = 80 } },
	{ Id = "m_loot_1000", Title = "SALVAGE OPERATION", Description = "Extract 1,000 credits of loot", Metric = "LootValue", Target = 1000, Difficulty = "HARD", Reward = { XP = 400, Credits = 200 } },
}

Missions.Achievements = {
	{ Id = "a_first_blood", Title = "FIRST BLOOD", Description = "Eliminate your first hostile", Metric = "Kills", Target = 1 },
	{ Id = "a_survivor", Title = "SURVIVOR", Description = "Complete an extraction", Metric = "Extractions", Target = 1 },
	{ Id = "a_victory", Title = "DECISIVE", Description = "Win a match", Metric = "Wins", Target = 1 },
	{ Id = "a_veteran", Title = "VETERAN", Description = "Finish 10 matches", Metric = "Matches", Target = 10 },
	{ Id = "a_marksman", Title = "MARKSMAN", Description = "Eliminate 50 hostiles", Metric = "Kills", Target = 50 },
	{ Id = "a_salvager", Title = "SALVAGER", Description = "Extract 2,500 credits of loot", Metric = "LootValue", Target = 2500 },
	{ Id = "a_operator", Title = "OPERATOR", Description = "Reach level 10", Metric = "Level", Target = 10 },
	{ Id = "a_objective", Title = "MISSION FOCUSED", Description = "Complete 25 objectives", Metric = "Objectives", Target = 25 },
}

function Missions.Get(id)
	for _, m in ipairs(Missions.List) do
		if m.Id == id then
			return m
		end
	end
	return nil
end

return Missions
