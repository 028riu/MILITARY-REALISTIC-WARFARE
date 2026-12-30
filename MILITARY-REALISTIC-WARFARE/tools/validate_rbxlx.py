#!/usr/bin/env python3
"""
validate_rbxlx.py — independent structural validation of the generated places.

Checks (per place file):
  * well-formed XML, <roblox version="4"> root, unique referents
  * every class exists in the API dump (when supplied)
  * every Script/LocalScript/ModuleScript has non-empty, compilable Source
  * required DataModel structure is present
  * every gameplay marker the Lua code looks up by name exists
  * no invented Place IDs / asset IDs in the sources

Exit code 0 when everything passes.
"""
from __future__ import annotations

import argparse
import os
import re
import subprocess
import sys
import xml.etree.ElementTree as ET
from typing import Dict, List, Optional

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)
from rbxlx import ApiDump  # noqa: E402

REQUIRED = {
    "ReplicatedFirst/Loader": "LocalScript",
    "ReplicatedFirst/LoadingScreen": "ModuleScript",
    "ReplicatedStorage/Shared/Config": "ModuleScript",
    "ReplicatedStorage/Shared/PlaceSettings": "ModuleScript",
    "ReplicatedStorage/Remotes/RE_MatchState": "RemoteEvent",
    "ReplicatedStorage/Remotes/RF_GetBootstrap": "RemoteFunction",
    "ServerScriptService/ServerMain": "Script",
    "ServerScriptService/Server/MatchmakingService": "ModuleScript",
    "ServerScriptService/Server/PartyService": "ModuleScript",
    "ServerScriptService/Server/MatchTransport": "ModuleScript",
    "ServerScriptService/Server/Match/CombatService": "ModuleScript",
    "StarterPlayer/StarterPlayerScripts/ClientMain": "LocalScript",
    "StarterPlayer/StarterPlayerScripts/Client/HUD/HUD": "ModuleScript",
    "StarterPlayer/StarterPlayerScripts/Client/Menu/MainMenu": "ModuleScript",
}

MARKERS = {
    "Lobby": ["Workspace/Scene/Structures/SearchlightPivot", "Workspace/Scene/Structures/FlagPivot",
              "Workspace/Scene/Structures/Tower_Platform", "Workspace/Scene/Props/Campfire", "Workspace/Scene/Props/Crate_0",
              "Workspace/Scene/Markers/MenuRigMarker_vanguard", "Workspace/Scene/Markers/MenuRigMarker_ghost",
              "Workspace/Scene/Markers/MenuRigMarker_bulwark", "Workspace/Scene/Markers/MenuRigMarker_ember"],
    "Match": ["Workspace/Map/Zones/ExtractionZone", "Workspace/Map/Spawns/SpawnLocation",
              "Workspace/Map/Structures/Barracks_WallBack", "Workspace/Map/Structures/Container_0",
              "Workspace/Map/Loot/LootCrate_1", "Workspace/Map/Loot/LootCrate_8", "Workspace/Map/Loot/SupplyCrate_1",
              "Workspace/Map/Objectives/IntelCache_1", "Workspace/Map/Objectives/IntelCache_3",
              "Workspace/Map/Objectives/IntelDrive_1", "Workspace/Map/Objectives/IntelDrive_3",
              "Workspace/Map/Zones/SurveyZone_1", "Workspace/Map/Zones/SurveyZone_4"],
}
NAME_PATTERNS = {
    "Match": {"SpawnAlpha_": 3, "SpawnBravo_": 3, "SpawnSquad_": 4, "EnemySpawn_": 7, "LootCrate_": 8,
              "SupplyCrate_": 3, "IntelCache_": 3, "IntelDrive_": 3, "SurveyZone_": 4},
}


def prop(item: ET.Element, name: str) -> Optional[str]:
    properties = item.find("Properties")
    for p in (properties if properties is not None else []):
        if p.get("name") == name:
            return (p.text or "")
    return None


def index_tree(item: ET.Element, prefix: str, paths: Dict[str, ET.Element], names: List[str], classes: List[str]) -> None:
    name = prop(item, "Name") or ""
    path = f"{prefix}/{name}"
    paths[path] = item
    names.append(name)
    classes.append(item.get("class", ""))
    for child in item.findall("Item"):
        index_tree(child, path, paths, names, classes)


def validate(path: str, role: str, api: Optional[ApiDump], luau_compile: Optional[str]) -> List[str]:
    errors: List[str] = []
    tree = ET.parse(path)
    root = tree.getroot()
    if root.tag != "roblox" or root.get("version") != "4":
        errors.append("root element is not <roblox version=4>")

    referents = [item.get("referent") for item in root.iter("Item")]
    if len(referents) != len(set(referents)):
        errors.append("duplicate referents")
    if any(not r for r in referents):
        errors.append("missing referent")

    paths: Dict[str, ET.Element] = {}
    names: List[str] = []
    classes: List[str] = []
    for service in root.findall("Item"):
        index_tree(service, "", paths, names, classes)

    if api and api.available:
        for cls in sorted(set(classes)):
            if cls not in api.classes and cls != "DataModel":
                errors.append(f"unknown class {cls}")

    for req, kind in REQUIRED.items():
        item = paths.get("/" + req)
        if item is None:
            errors.append(f"missing {req}")
        elif item.get("class") != kind:
            errors.append(f"{req} is {item.get('class')}, expected {kind}")
    for marker in MARKERS[role]:
        if "/" + marker not in paths:
            errors.append(f"missing marker {marker}")
    for pattern, count in NAME_PATTERNS.get(role, {}).items():
        found = sum(1 for n in names if n.startswith(pattern))
        if found < count:
            errors.append(f"expected {count} parts named {pattern}*, found {found}")

    # Scripts
    scripts = 0
    for path_, item in paths.items():
        if item.get("class") in ("Script", "LocalScript", "ModuleScript"):
            scripts += 1
            source = prop(item, "Source")
            if not source or not source.strip():
                errors.append(f"empty source in {path_}")
                continue
            if luau_compile:
                tmp = f"/tmp/validate_{abs(hash(path_))}.lua"
                open(tmp, "w", encoding="utf-8").write(source)
                result = subprocess.run([luau_compile, tmp], capture_output=True)
                if result.returncode != 0:
                    errors.append(f"source does not compile: {path_}: {result.stderr.decode('utf-8', 'replace').strip()[:200]}")
                os.remove(tmp)
            # No invented IDs anywhere in the shipped code.
            for m in re.finditer(r"rbxassetid://(\d+)", source):
                errors.append(f"hard-coded asset id in {path_}: {m.group(0)}")
            if "PlaceId" in source and re.search(r"(Lobby|Match)PlaceId\s*=\s*[1-9]\d*", source):
                errors.append(f"hard-coded non-zero PlaceId in {path_} (developer must configure real IDs)")
    role_setting = paths.get("/ReplicatedStorage/Shared/PlaceSettings")
    if role_setting is not None and f'Role = "{role}"' not in (prop(role_setting, "Source") or ""):
        errors.append(f"PlaceSettings does not declare Role = {role}")

    print(f"{os.path.basename(path)}: {len(referents)} instances, {scripts} scripts, {len(classes) and len(set(classes))} classes -> {'OK' if not errors else 'FAILED'}")
    for e in errors:
        print("   -", e)
    return errors


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--dist", default=os.path.join(ROOT, "dist"))
    parser.add_argument("--api-dump", default=os.environ.get("ROBLOX_API_DUMP"))
    parser.add_argument("--luau-compile", default=os.environ.get("LUAU_COMPILE"))
    args = parser.parse_args()
    api = ApiDump(args.api_dump)
    failures = 0
    for role, name in (("Lobby", "MILITARY-REALISTIC-WARFARE-LOBBY.rbxlx"), ("Match", "MILITARY-REALISTIC-WARFARE-MATCH.rbxlx")):
        path = os.path.join(args.dist, name)
        if not os.path.exists(path):
            print(f"missing file {path}")
            failures += 1
            continue
        failures += len(validate(path, role, api, args.luau_compile))
    print("VALIDATION", "PASSED" if failures == 0 else f"FAILED ({failures})")
    return 0 if failures == 0 else 1


if __name__ == "__main__":
    raise SystemExit(main())
