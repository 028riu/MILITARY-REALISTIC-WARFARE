# MRW Island — Map Blockout v0.1

## Goal
An original large-island survival map with a central navigation hub and six distinct districts. This uses broad genre conventions only; it does not copy another game's map, assets, names, or layout.

## Prototype dimensions
- Island footprint: approximately 1,900 × 1,900 studs.
- Main roads: 34–42 studs wide.
- Central Town connects to five outlying districts.
- The initial landmarks and spawn pads are visual test markers only. They do not implement a lobby, deployment, loot, or match system.

## Districts
| District | Approximate center | Visual role |
|---|---:|---|
| Central Town | (0, 0) | Low-rise and mid-rise blocks |
| North Airfield | (0, -690) | Runway, terminal, hangars |
| East Port | (690, 80) | Dock, warehouses, containers |
| South Industrial | (0, 690) | Factory and storage |
| West Forest | (-690, 0) | Trees, ranger station, hills |
| South-East Campus | (650, 650) | Research and office buildings |

## Build phases
1. Greybox: validate scale, navigation, travel distances and sightlines.
2. Terrain pass: replace the flat platform and placeholder hills with sculpted Terrain.
3. Architecture pass: replace solid blockout buildings with modular buildings and interiors.
4. Navigation pass: add readable paths, signs and landmarks.
5. Optimization pass: test low graphics and mobile; consider instance streaming for the large world.
6. Gameplay pass: add non-combat survival loops such as exploration, resource collection, shelter and safe-zone timing.

## Technical notes
- tools/MapBuilder.command.lua is a Studio Command Bar script, not a Rojo-synced runtime Script.
- It creates only Workspace.MRW_Island and stops if that folder already exists.
- It does not clear Workspace or Terrain.
- It has not been executed in Roblox Studio in this environment. Run it in Edit mode and inspect Output before iterating.
