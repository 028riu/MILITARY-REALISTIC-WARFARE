local Config = {}

Config.Teams = {
    Alpha = { Name = "Task Force Alpha", BrickColor = BrickColor.new("Bright blue") },
    Bravo = { Name = "Task Force Bravo", BrickColor = BrickColor.new("Really red") },
}

Config.Round = {
    MinimumPlayers = 1, -- Set to 2 for normal two-team testing.
    IntermissionSeconds = 12,
    DurationSeconds = 300,
    ScoreLimit = 100,
    ObjectivePointsPerTick = 2,
    ObjectiveTickSeconds = 5,
}

Config.Objective = {
    PartName = "CaptureZone",
    Radius = 28,
}

return Config
