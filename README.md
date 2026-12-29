# MILITARY-REALISTIC-WARFARE

A Roblox military-themed team objective experience built with Luau.

## Project status
**Foundation / Phase 1.** This repository contains the first playable systems scaffold: team setup, round state, objective capture, and a minimal HUD. It is not a finished game yet.

## Studio setup (no Rojo required)
1. Open Roblox Studio and create a new **Baseplate** experience.
2. In Explorer, create the folders and scripts shown in the repository tree.
3. Paste each Luau file into a Script, LocalScript, or ModuleScript matching its path.
4. Keep server code in ServerScriptService, shared modules/remotes in ReplicatedStorage, and the HUD LocalScript in StarterPlayerScripts.
5. Press **Play** to test with one player. Use **Test > Start** with 2+ players to test team objectives.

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
