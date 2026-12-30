# MILITARY: REALISTIC WARFARE — Setup & Publishing Guide

**028RIU STUDIO — Multiplayer Expansion, v2.0.0**

This guide takes the two project files in `dist/` from "downloaded" to "playable with cross-server matchmaking on Roblox".

---

## 1. What is in the package

| File | Purpose |
|---|---|
| `dist/MILITARY-REALISTIC-WARFARE-LOBBY.rbxlx` | **Main Lobby place** — cinematic intro, loading screen, 3D main menu, matchmaking, parties, loadout/operators/missions/progression/settings |
| `dist/MILITARY-REALISTIC-WARFARE-MATCH.rbxlx` | **Match place** — deployed gameplay: HUD, combat, AI, objectives, extraction, results |
| `src/` | Every Luau module as plain text (the `.rbxlx` files are generated from this) |
| `tools/` | Build, validation and static-analysis scripts |
| `tests/` | Logic tests that run the server rules inside a mocked Roblox runtime |
| `README.md` | Architecture, security model and verification report |

Both places are **one Roblox Universe (experience)**. The Lobby is the start place; the Match place is reached only through matchmaking (reserved servers) — exactly as the design requires.

> No Place IDs, asset IDs or audio IDs have been invented anywhere in the project. Everything that needs a real ID is marked `-- REQUIRED` or left empty, and the game explains what is missing instead of failing silently.

---

## 2. Prerequisites

- Roblox Studio (current version) and an account that can create experiences.
- Python 3.9+ **only if** you want to rebuild the places from `src/` (not required to play).
- To test matchmaking inside Studio: **Game Settings → Security → Enable Studio Access to API Services** (DataStore + MemoryStore).

---

## 3. Publish the two Places into one Universe

### 3.1 Create the Universe with the Lobby as the start place

1. In Studio: **File → Open from File…** → `MILITARY-REALISTIC-WARFARE-LOBBY.rbxlx`.
2. **File → Publish to Roblox As…** → fill in name/creator → **Create**.
   You now have an experience whose **Place 1 is the Lobby**.
3. Note the **Lobby PlaceId** (Creator Dashboard → your experience → the place's URL, or **Asset Manager → Places → right-click → Copy ID**).

### 3.2 Add the Match place to the same Universe

1. In the Lobby place window: **View → Asset Manager → Places** → right-click → **Add New Place**.
   This creates **Place 2** inside the same experience (Roblox universe).
2. Open `MILITARY-REALISTIC-WARFARE-MATCH.rbxlx` in Studio (**File → Open from File…**).
3. Push its contents into Place 2 — either:
   - **File → Publish to Roblox As… → Update existing experience** → select your experience → choose **Place 2** in the place selector → Publish, **or**
   - open Place 2 (double-click it in Asset Manager), in the Match file window select everything in the Explorer (**Ctrl+A**, **Ctrl+C**), switch to the Place 2 window, delete its default contents and paste (**Ctrl+V**), then publish.
4. Note the **Match PlaceId**.

### 3.3 Enter the real Place IDs

Open the Lobby place and edit **ReplicatedStorage → Shared → Config**:

```lua
Config.Places = {
    LobbyPlaceId = 0,   -- paste the Lobby PlaceId here
    MatchPlaceId = 0,   -- paste the Match PlaceId here
    AdditionalMatchPlaceIds = {},
}
```

Repeat the same two values in the **Match place** (both places share `Config`). Save both places.

*Preferred workflow:* edit `src/ReplicatedStorage/Shared/Config.lua`, run `python3 tools/build_places.py`, then republish both files — this keeps the source and the places identical.

Until the IDs are set, the matchmaking screen reports *"Lobby PlaceId is not configured"* rather than teleporting to a non-existent place.

---

## 4. Experience settings

| Setting | Where | Value |
|---|---|---|
| Enable Studio Access to API Services | Game Settings → Security | **On** (for Studio testing of DataStore/MemoryStore) |
| Place 1 visibility | Game Settings → Places | Public (start place) |
| Place 2 (Match) | Game Settings → Places | Public — it is protected by roster validation, not by visibility |
| Avatar type | Game Settings → Avatar | any; the HUD replaces the default health/backpack UI |
| Streaming | Workspace → StreamingEnabled | Off (the map is built for it) |

---

## 5. Optional audio and artwork

All audio is configurable in `Config.Audio`; only two built-in engine sounds are used by default (UI click, hit confirm). To add ambience, music and effects:

1. Upload your audio to Roblox (audio must be owned by the experience owner to play).
2. Put the `rbxassetid://…` IDs into `Config.Audio` (`IntroAmbient`, `LogoReveal`, `Transition`, `MenuMusic`, `MatchAmbient`, `Shot`, `EnemyShot`, `Reload`, `Pickup`, …). Leave a field as `""` to keep it silent.
3. Optional images (loading background, studio logo, game logo, crosshair, minimap) go into `Config.Assets`. When empty, the UI builds its artwork procedurally.

The loading screen only preloads `Config.Loading.PreloadAssets` (keep this list small) plus the two engine particle textures the scenes use.

---

## 6. Private matches

`Config.PrivateMatch`:

```lua
AllowAllPlayers = true,          -- false = only listed users may create private matches
AuthorizedUserIds = {},          -- list of Roblox user IDs
MaxPlayers = 12,
```

A private match picks a ruleset (TDM / Extraction / Survival / Recon), reserves its own server and only teleports the roster (the host and their party). Arriving players are validated against the roster stored in MemoryStore.

---

## 7. Testing

### 7.1 In Studio (no teleports possible)

| What | How | What to expect |
|---|---|---|
| Intro, loading screen, menu | Open the **Lobby** place → **Play** | Cinematic intro (skippable), loading stages with real progress, 3D menu with camera motion |
| Parties | **Test → Clients and Servers → 2 Players → Start** | Invites appear in the second client; ready up; leader starts matchmaking |
| Matchmaking | Same as above with API access enabled | Queue states appear; when a match is formed the game reports that teleports are unavailable **in Studio** (expected) |
| Gameplay & HUD | Open the **Match** place → **Play** | A local **Studio debug match** (TDM with bots): briefing, HUD, combat, loot, objectives, results |
| Multi-client HUD | Match place → Clients and Servers → 2 Players | All players join the same debug match |

### 7.2 In the published experience

1. Play the experience (Lobby). 2. **PLAY** → choose a mode → **FIND MATCH**. 3. *MATCH FOUND* overlay → teleport to a reserved match server. 4. Briefing → match → results. 5. **RETURN TO LOBBY** or **PLAY AGAIN** (re-queues automatically in the lobby).

Open **Server Script Context** (View → …) while testing: every stage logs through `warn()` with the `[MRW]` prefix.

---

## 8. Troubleshooting

| Symptom | Cause / fix |
|---|---|
| *"Matchmaking service unavailable (MemoryStore)"* | Studio: enable API access. Published: MemoryStore works automatically. |
| *"PROGRESS NOT LOADED"* | DataStore read failed; nothing is saved that session (by design, to protect data). Check API access / connection. |
| *"Lobby PlaceId is not configured"* | Set `Config.Places.LobbyPlaceId` (section 3.3). |
| *"This place can only be joined through matchmaking"* | You opened the Match place directly. In production this is blocked; use the Lobby. |
| Teleport fails | Both places must be in the same universe and published; check the Server logs. Players get a *TELEPORT FAILED* notice and can retry. |
| No sound | Audio IDs are optional and empty by default; upload audio and set `Config.Audio`. |
| Match found slowly | The matchmaker is quota-aware (MemoryStore); with few players it ticks every ~10 s. |

---

## 9. Adding more match places

Create more places in the same universe (Asset Manager → Places → Add New Place), paste the contents of the Match file into each, and list their IDs in `Config.Places.AdditionalMatchPlaceIds`. The matchmaker then spreads matches across them.

---

## 10. Rebuilding from source

```bash
cd MILITARY-REALISTIC-WARFARE
python3 tools/build_places.py                    # writes dist/*.rbxlx
python3 tools/validate_rbxlx.py                  # structural validation
tools/verify_sources.sh                          # Luau syntax + Roblox type check (needs Luau tools, see tools/BUILDING_TOOLS.md)
```

The build script validates every property it writes against Roblox's public API dump when `--api-dump` is provided, so a typo in a property name fails the build instead of silently disappearing in Studio.

---

## 11. Honest limitations

- **Cross-server matchmaking cannot be exercised in Studio** — Roblox does not allow teleports from Studio. The code path is real (`ReserveServer` → `TeleportAsync` with `TeleportOptions`), but it must be verified in the published experience.
- Parties are **lobby-server-local**: members must be in the same lobby server (invites list the players of that server). Cross-server party invites are not implemented.
- "Blur" transitions are emulated with a vignette overlay; Roblox has no UI blur.
- Character and weapon models are built from parts (no meshes), so they look stylised rather than photoreal.
