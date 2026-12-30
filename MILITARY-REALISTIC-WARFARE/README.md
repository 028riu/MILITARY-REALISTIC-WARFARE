# MILITARY: REALISTIC WARFARE — 028RIU STUDIO

Multiplayer expansion, **v2.0.0**. A complete, branded military FPS experience for Roblox:
cinematic studio intro, real loading screen, 3D main menu, cross-server matchmaking with
parties, five game modes, a full HUD, operators/loadout/inventory/missions/progression,
match results with server-validated rewards, and a server-authoritative security model.

> **Important — what this package is.** The original "MILITARY: REALISTIC WARFARE" project
> was **not present** in the workspace this was built in, so everything — including the
> foundational gameplay — was built from scratch and is contained in this package. Nothing
> from a previous version was removed, because no previous version was available to
> preserve. If you have an existing place, the setup below explains how to merge.

---

## 1. Package contents

| Path | Contents |
|---|---|
| `dist/MILITARY-REALISTIC-WARFARE-LOBBY.rbxlx` | **Lobby place** (start place): intro, loading screen, 3D menu, matchmaking, parties, progression UI |
| `dist/MILITARY-REALISTIC-WARFARE-MATCH.rbxlx` | **Match place**: deployed gameplay — HUD, combat, AI, objectives, extraction, results |
| `src/` | 47 Luau source files (every script in the places, as plain text) |
| `tools/` | Build / validation / static-analysis tooling (Python + Bash) |
| `tests/` | Logic tests that run the real server modules in a mocked Roblox runtime |
| `SETUP.md` | Publishing guide: Universe setup, Place IDs, settings, testing, troubleshooting |
| `tools/BUILDING_TOOLS.md` | How to rebuild the optional verification pipeline |

Both places are generated from `src/` by `tools/build_places.py`; every property the
build writes is checked against Roblox's public API dump, so a misspelled property
fails the build instead of silently disappearing in Studio.

---

## 2. Quick start

1. **Open** `dist/MILITARY-REALISTIC-WARFARE-LOBBY.rbxlx` in Roblox Studio and press
   **Play** — the intro, loading screen and main menu run immediately. No configuration
   is needed for the menu, parties (Test → Clients and Servers), loadout, operators,
   missions, progression and settings.
2. **Open** `dist/MILITARY-REALISTIC-WARFARE-MATCH.rbxlx` and press **Play** — a local
   **Studio debug match** (team deathmatch against bots) starts with the full HUD,
   combat, loot, objectives and a results screen.
3. For **online matchmaking**, follow `SETUP.md` §3: publish both places into one
   Universe and paste the two real Place IDs into `Config.Places`. Nothing is
   hard-coded — no Place ID, asset ID or audio ID has been invented.

---

## 3. Architecture

```
Roblox Universe (one experience)
├── Place 1  LOBBY  (start place)                  ├── Place 2  MATCH (reserved servers only)
│   ReplicatedFirst/  Intro + loading screen       │   ReplicatedFirst/  Loading screen
│   StarterPlayerScripts/Client/                   │   StarterPlayerScripts/Client/HUD/
│     Menu: main menu, panels, matchmaking, party  │     HUD, crosshair, minimap, weapon
│     HUD: match loading, results                  │     controller, match loading, results
│   ServerScriptService/Server/                    │   ServerScriptService/Server/
│     PlayerData, PartyService,                    │     MatchServer, CombatService,
│     MatchmakingService, MatchTransport,          │     EnemyAI, ObjectiveService,
│     LobbyServer, SceneAnimator                   │     ResultsService
│   Workspace: FOB Dawn (3D menu scene)            │   Workspace: Ridgeback Outpost (map)
└── ReplicatedStorage/Shared/ (both places, identical)
    Config, GameModes, Items, Operators, Missions, Progression, Net, Util, Signal,
    WeaponModels, RigBuilder, Theme, Widgets, UIAnimator, SoundManager, …
```

### Match flow

```
LOBBY                                              MATCH (reserved server)
PLAY → mode → FIND MATCH                           arrival with TeleportData{MatchId}
  └ MatchmakingService.Queue                       └ roster validated against MemoryStore
      MemoryStoreSortedMap "MRW_Matchmaking_v1"        record "match:<id>"
      every lobby server ticks (quota-aware):            waiting → briefing → active
      claims entries atomically, ReserveServer,          → ending → results
      writes "MRW_Matches_v1" record                    rewards computed & persisted
  └ MATCH FOUND overlay → TeleportAsync               RETURN TO LOBBY / PLAY AGAIN
      (TeleportOptions.ReservedServerAccessCode)          (re-queues in the lobby)
```

* **Matchmaking** uses `MemoryStoreService` sorted maps (never DataStore). Entries are
  keyed `q:party:<id>` / `q:user:<id>` and move `searching → claimed → assigned | failed`
  through `UpdateAsync`, so two servers can never claim the same party. Each tick reads
  the queue once (`GetRangeAsync`) and paces itself against MemoryStore quotas.
* **Reserved servers** are reserved with `TeleportService:ReserveServer` and entered
  with `TeleportAsync` + `TeleportOptions.ReservedServerAccessCode` (the modern API;
  the deprecated `TeleportToPrivateServer` path remains only as a fallback).
* **Match isolation**: a match server only accepts players whose user ID is on the
  roster stored with the match record; everyone else (direct visits, stale or forged
  teleport data) is returned to the lobby.
* **Parties** queue as one unit, are kept together in team assignment and are teleported
  in a single call so they arrive together.

### Data & persistence

* Player profiles live in DataStore `MRW_Profile_v1` (`PlayerData`), written only after
  a successful load, autosaved, saved on leave, before teleporting out and on
  `BindToClose`. If the DataStore cannot be read, the session runs with an in-memory
  profile and **nothing is saved**, which protects the real data; the player is told so.
* Settings, loadout, inventory quantities, missions, statistics and match history are all
  part of the profile. Statistics are only ever changed by the server from match results.

---

## 4. Where each requested part lives

| Part | Implementation |
|---|---|
| 1 Cinematic startup | `ReplicatedFirst/LoadingScreen.lua` (intro): black → light → particles → "028RIU" → "028RIU STUDIO GAME" → light sweep → hold → transition, all TweenService. Audio is optional and configured in `Config.Audio`; no audio IDs are invented. **SKIP INTRO** skips only the cinematic and saves the preference to the profile. |
| 2 Loading screen | Same file: artwork, gradients, logo, animated progress with percentage and stage, particles, version, "MILITARY: REALISTIC WARFARE / DEVELOPED BY 028RIU STUDIO". Progress reflects **real** work in 8 stages; assets are preloaded with `ContentProvider:PreloadAsync` only when listed in `Config.Loading.PreloadAssets`; every stage has a timeout and recoverable errors. |
| 3 Main menu | `Client/Menu/MainMenu.lua` + `Server/SceneAnimator.lua`: a real 3D scene (FOB Dawn) with an animated camera; PLAY / OPERATORS / LOADOUT / INVENTORY / MISSIONS / PROGRESSION / SETTINGS / CREDITS; player card; buttons with hover / press / focus / disabled / loading states, TweenService motion and click sounds. |
| 4 Multi-place universe | `Config.lua` (central config, Place IDs default to `0 = not configured`), `MatchmakingService.lua`, `MatchTransport.lua`, `PartyService.lua`, `ServerMain.lua` (role detection from the `PlaceSettings` module), `SETUP.md` (step-by-step guide). |
| 5 Game modes | `GameModes.lua` + `ObjectiveService.lua`: Tactical Survival, Team Deathmatch, Extraction, Reconnaissance, Private Match — each with its own rules, objectives and lifecycle; modes with `Implemented = false` are hidden from the menu automatically. |
| 6 HUD | `Client/HUD/HUD.lua`, `Crosshair.lua`, `Minimap.lua`, `WeaponController.lua`: timer / mode / map / scores, health / stamina / status / medical, weapon icon / name / ammo / reload / fire mode, dynamic crosshair, hit / damage feedback, interaction prompts, teammates / party / notifications, mission panel with distance, minimap. |
| 7 UI system | `Client/UIAnimator.lua`, `NotificationManager.lua` (8 categories: INFO, SUCCESS, WARNING, ERROR, MATCHMAKING, PARTY, MISSION, EXTRACTION), `SoundManager.lua`, `Widgets.lua`, `Theme.lua`. |
| 8 Meta systems | `Operators.lua`, `Items.lua`, `Missions.lua`, `Progression.lua`, `Client/Menu/Panels.lua`, `SettingsManager.lua`, `Validation.lua`. Inventory quantities are real and persistent; progression never fabricates statistics. |
| 9 Match found / loading | `Client/Menu/MatchmakingUI.lua` (MATCH FOUND overlay: map, mode, party, connection quality), `Client/HUD/MatchLoading.lua` (loading + briefing; the match starts only when the roster is in or the fill timer expires). |
| 10 Results | `Server/Match/ResultsService.lua` + `Client/HUD/MatchResults.lua`: leaderboard, personal outcome, team scores, stats, XP/credits/loot computed **on the server**; RETURN TO LOBBY and PLAY AGAIN are real teleports with `Action = "Requeue"`. |
| 11 Security | See §5. |
| 12 Deliverables | `dist/*.rbxlx`, `src/`, `tools/`, `tests/`, `SETUP.md`, this file. |
| 13 Quality control | See §6. |

---

## 5. Security model

* **Server-authoritative.** Damage, kills, ammo, reloads, loot, objectives, extraction,
  match state and rewards are decided on the server. Client remotes carry *intent*
  (`Fire` with a direction, `Interact` with a target, `PlayAgain`) and every payload is
  validated for shape, type and range before anything happens (`Validation.lua`).
* **Never trusted from the client**: rewards, XP, credits, statistics, inventory changes,
  match results, loadout contents (validated against owned items), settings (sanitised
  against a schema), private-match authorisation and roster membership.
* **Rate limiting** (`RateLimiter.lua`) on every remote, with separate buckets for
  firing and interaction.
* **No secrets in client scripts.** Nothing in `ReplicatedFirst`, `StarterPlayerScripts`
  or `ReplicatedStorage/Shared` contains credentials, keys or tokens; all service access
  happens in `ServerScriptService`.
* **Data safety**: `BindToClose` saves; failed loads never overwrite stored data;
  teleporting players are saved first so the destination server loads fresh data.
* **Abuse paths closed**: direct visits to the match place are returned to the lobby;
  players not on a match roster are kicked back; private matches can be restricted to
  authorised user IDs.

---

## 6. Verification report

Everything below was executed in the environment this package was built in. The
pipeline is reproducible — see `tools/BUILDING_TOOLS.md`.

| Check | Result |
|---|---|
| Syntax + full type check of all 47 Luau files against Roblox's API dump (`tools/verify_sources.sh`) | **0 syntax errors, 0 type errors** |
| Logic tests: real server modules in a mocked Roblox runtime (`python3 tests/run_tests.py`) | **18 / 18 passed** — covers rate limiting, validation, loot rolls, progression, player data (incl. outage handling), party lifecycle, matchmaking (queue / cancel / timeout, solo grouping, party-as-one-unit, private matches), combat (ammo bookkeeping, hit validation, friendly fire, kill credit), enemy AI setup, objectives (loot, intel, extraction, survey, squad wipe), results/rewards persistence and the full match lifecycle (direct visits, Studio debug match, production match from a record, PLAY AGAIN, stray arrivals) |
| Structural validation of both `.rbxlx` files (`tools/validate_rbxlx.py`) | **PASSED** — valid XML/structure, 311 / 469 instances, all 48 embedded scripts compile, every property name checked against the API dump, all remote names consistent, no hard-coded IDs |
| Layout renders of the lobby scene and the match map (top-down) | inspected; spawn points, cover, objective markers and menu rigs are placed sensibly |

Bugs the tests found and that are fixed in this build:

1. Loot rolls crashed (`Items.Roll` shadowed the `table` library) — every crate would have errored.
2. Team assignment read queue entries through the wrong field, erroring inside the matchmaker tick whenever a team mode filled.
3. Results applied kills, objectives, wins and match counts **twice** (directly and again through the mission system).
4. Assigned players on the same lobby server were teleported in separate calls and only on the next tick; they are now grouped per match and teleported immediately.
5. Combat setup crashed for a player whose profile had not loaded; such players now receive the starter loadout.
6. A failed match session stayed in the "waiting" phase while players were being returned; it is now marked closed immediately.

### What could **not** be verified here (honest limitations)

* **The places were not opened in Roblox Studio in this environment.** They are valid,
  API-checked RBXLX files, but the first real Studio session is still required to
  confirm the visual result, animations, audio and UI layout.
* **Cross-server matchmaking and teleports cannot run in Studio** (Roblox does not allow
  teleports from Studio). The code path is real and logic-tested with mocked services;
  it must be exercised once in the published experience with the real Place IDs.
* **Parties are lobby-server-local**: members must be on the same lobby server.
  Cross-server party invites are not implemented.
* **Studio debug match**: opening the Match place directly in Studio starts a local TDM
  against bots. In production the same place is reachable only through matchmaking.
* **Art**: characters and weapons are built from parts (no meshes), the map and menu
  scene are built from parts and effects; loading artwork and logos are procedural
  unless you add images to `Config.Assets`.
* **Audio**: only two built-in engine sounds are used by default (`rbxasset://`); music,
  ambience and gunfire are silent until you add your own audio IDs to `Config.Audio`.
  No audio asset IDs were invented.
* **"Blur" transitions** are emulated with a vignette overlay (Roblox has no UI blur).

---

## 7. Manual steps still required

1. Publish both places into one Universe and enter the two Place IDs (`SETUP.md` §3).
2. Enable *Studio Access to API Services* to test DataStore/MemoryStore in Studio.
3. (Optional) Add audio IDs to `Config.Audio` and images to `Config.Assets`.
4. (Optional) Restrict private-match creation in `Config.PrivateMatch`.
5. Verify matchmaking in the published experience once (not possible from Studio).

---

## 8. Rebuilding

```bash
cd MILITARY-REALISTIC-WARFARE
python3 tools/build_places.py          # regenerates dist/*.rbxlx from src/
python3 tools/validate_rbxlx.py        # validates them
tools/verify_sources.sh                # Luau syntax + type check (needs Luau tools)
python3 tests/run_tests.py             # logic tests (needs the Luau interpreter)
```

See `tools/BUILDING_TOOLS.md` for installing the Luau tools and generating the Roblox
type definitions.
