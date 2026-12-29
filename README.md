# MILITARY-REALISTIC-WARFARE

A Roblox military-themed team objective experience built with Luau.

## Project status
**Foundation / Phase 1.** This repository contains the first playable systems scaffold: team setup, round state, objective capture, and a minimal HUD. It is not a finished game yet.

## Studio setup with Rojo
1. Install the Rojo command-line tool on Windows using the [official installation guide](https://rojo.space/docs/installation/).
2. Install the matching Rojo 7 plugin in Roblox Studio (Plugins tab / Creator Store), or run `rojo plugin install` after the CLI is installed.
3. Clone this repository to your PC with `git clone https://github.com/028riu/MILITARY-REALISTIC-WARFARE.git`.
4. Open a terminal in the cloned folder and run `rojo serve`.
5. In Roblox Studio, open a Baseplate, open the Rojo plugin, and connect to the local server.
6. Press **Play** to test with one player. Use **Test > Start** with 2+ players to test team objectives.

The `default.project.json` file maps the repository's `src` folders into the matching Roblox services. Rojo syncs source files from your PC into Studio; Git is used separately to pull/push repository changes. Studio does not automatically sync directly with GitHub.

## Repository layout
```
src/
  ReplicatedStorage/
    Shared/
      Config.lua
  ServerScriptService/
    Bootstrap.server.lua
    Services/
      TeamService.lua
      RoundService.lua
      ObjectiveService.lua
  StarterPlayer/
    StarterPlayerScripts/
      HUD.client.lua
```

## Current gameplay loop
- Players are assigned to two fictional teams.
- A round starts after the minimum player count is reached.
- Players contest a central capture zone.
- The team holding the zone earns objective points.
- The round ends at the score limit or time limit.

## Development notes
- All gameplay authority and scoring are server-side.
- The HUD is informational; it does not decide outcomes.
- Replace the generated baseplate with an original map and add spawn locations named `TeamA_Spawn` and `TeamB_Spawn` under Workspace.
- This project uses fictional game mechanics and does not model real-world combat procedures.

## Testing
The source has not been executed in Roblox Studio in this environment. Test in Studio before publishing.
