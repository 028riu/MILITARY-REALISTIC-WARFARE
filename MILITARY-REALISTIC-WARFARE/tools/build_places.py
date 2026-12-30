#!/usr/bin/env python3
"""
build_places.py — assembles the two Roblox Studio project files from the
Luau sources in ../src and the procedural environments:

    dist/MILITARY-REALISTIC-WARFARE-LOBBY.rbxlx   (Main Lobby place)
    dist/MILITARY-REALISTIC-WARFARE-MATCH.rbxlx   (Match place)

Both files share the same source tree; a tiny PlaceSettings module tells
the code which role each place plays. Every property written is validated
against Roblox's API dump when one is available (see --api-dump).

Usage:
    python3 tools/build_places.py [--api-dump PATH] [--out dist]
"""
from __future__ import annotations

import argparse
import os
import re
import sys
from typing import Dict, List

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)

from rbxlx import ApiDump, E, Inst, Serializer  # noqa: E402
from environment import build_lobby_scene, build_match_map  # noqa: E402

# Files that are executable scripts rather than modules.
SCRIPT_KINDS = {
    os.path.join("ReplicatedFirst", "Loader.lua"): "LocalScript",
    os.path.join("StarterPlayer", "StarterPlayerScripts", "ClientMain.lua"): "LocalScript",
    os.path.join("ServerScriptService", "ServerMain.lua"): "Script",
}

REMOTE_EVENTS = [
    "RE_Profile", "RE_Notice", "RE_PartyUpdate", "RE_MatchmakingState", "RE_MatchState", "RE_MatchEvent",
    "RE_FireFX", "RE_Results", "RE_AutoAction", "RE_Boot", "RE_ProfileAction", "RE_PartyAction",
    "RE_MatchmakingAction", "RE_GameAction", "RE_Settings",
]
REMOTE_FUNCTIONS = ["RF_GetBootstrap", "RF_Ping"]


def load_sources() -> Dict[str, str]:
    src = os.path.join(ROOT, "src")
    sources: Dict[str, str] = {}
    for dirpath, _, files in os.walk(src):
        for file in files:
            if not file.endswith(".lua"):
                continue
            full = os.path.join(dirpath, file)
            rel = os.path.relpath(full, src)
            sources[rel] = open(full, encoding="utf-8").read()
    return sources


def remotes_from_net(sources: Dict[str, str]) -> None:
    """Cross-check the hard-coded remote lists against Shared/Net.lua."""
    net = sources[os.path.join("ReplicatedStorage", "Shared", "Net.lua")]
    events = set(re.findall(r"^\s*(RE_\w+)\s*=\s*\"S2C\"|^\s*(RE_\w+)\s*=\s*\"C2S\"", net, re.M))
    names = {a or b for a, b in events}
    missing = names - set(REMOTE_EVENTS)
    if missing:
        raise SystemExit(f"Net.lua declares events missing from the build: {sorted(missing)}")
    funcs = set(re.findall(r"^\s*(RF_\w+)\s*=\s*\"C2S\"", net, re.M))
    if funcs - set(REMOTE_FUNCTIONS):
        raise SystemExit(f"Net.lua declares functions missing from the build: {sorted(funcs - set(REMOTE_FUNCTIONS))}")


def script_instance(kind: str, name: str, source: str) -> Inst:
    inst = Inst(kind, name)
    inst.props["Source"] = source
    return inst


def build_tree(prefix: str, sources: Dict[str, str]) -> List[Inst]:
    """Turn the source files under `prefix` into top-level Folders/Scripts."""
    folders: Dict[str, Inst] = {}
    top: List[Inst] = []

    def folder_for(path: str) -> Inst:
        if path in folders:
            return folders[path]
        f = Inst("Folder", os.path.basename(path))
        folders[path] = f
        parent = os.path.dirname(path)
        if parent:
            folder_for(parent).add(f)
        else:
            top.append(f)
        return f

    for rel in sorted(sources):
        if not rel.startswith(prefix + os.sep):
            continue
        text = sources[rel]
        sub = rel[len(prefix) + 1:]
        parent = os.path.dirname(sub)
        name = os.path.basename(sub)[:-4]
        inst = script_instance(SCRIPT_KINDS.get(rel, "ModuleScript"), name, text)
        if parent:
            folder_for(parent).add(inst)
        else:
            top.append(inst)
    return top


def lighting(role: str) -> Inst:
    light = Inst("Lighting", "Lighting")
    if role == "Lobby":
        light.props.update({
            "ClockTime": 17.4, "GeographicLatitude": 38.0, "Brightness": 2.4,
            "Ambient": (72, 72, 84), "OutdoorAmbient": (128, 112, 100),
            "EnvironmentDiffuseScale": 0.6, "EnvironmentSpecularScale": 0.6, "ShadowSoftness": 0.3,
            "ExposureCompensation": 0.15, "Technology": E("Technology", "ShadowMap"),
        })
        atmosphere = ("Atmosphere", 0.32, (168, 150, 136), (92, 80, 70), 0.35, 1.8)
        bloom = (0.5, 24.0, 1.1)
        cc = (0.02, 0.12, -0.08, (255, 236, 216))
        dof = (0.2, 0.55, 30.0, 18.0)
        rays = (0.1, 0.6)
    else:
        light.props.update({
            "ClockTime": 13.5, "GeographicLatitude": 35.0, "Brightness": 2.0,
            "Ambient": (90, 94, 100), "OutdoorAmbient": (140, 144, 150),
            "EnvironmentDiffuseScale": 0.5, "EnvironmentSpecularScale": 0.5, "ShadowSoftness": 0.5,
            "ExposureCompensation": 0.05, "Technology": E("Technology", "ShadowMap"),
        })
        atmosphere = ("Atmosphere", 0.3, (170, 170, 165), (100, 100, 100), 0.1, 2.0)
        bloom = (0.2, 20.0, 1.5)
        cc = (0.0, 0.05, -0.15, (230, 232, 235))
        dof = (1.0, 1.0, 30.0, 18.0)
        rays = (0.0, 0.5)
    atm = Inst("Atmosphere", "Atmosphere", {"Density": atmosphere[1], "Color": atmosphere[2], "Decay": atmosphere[3], "Glare": atmosphere[4], "Haze": atmosphere[5]})
    bl = Inst("BloomEffect", "MRW_Bloom", {"Intensity": bloom[0], "Size": bloom[1], "Threshold": bloom[2]})
    corr = Inst("ColorCorrectionEffect", "MRW_ColorCorrection", {"Brightness": cc[0], "Contrast": cc[1], "Saturation": cc[2], "TintColor": cc[3]})
    depth = Inst("DepthOfFieldEffect", "MRW_DOF", {"NearIntensity": dof[0], "FarIntensity": dof[1], "FocusDistance": dof[2], "InFocusRadius": dof[3]})
    sun = Inst("SunRaysEffect", "MRW_SunRays", {"Intensity": rays[0], "Spread": rays[1]})
    light.add(atm, bl, corr, depth, sun)
    return light


def build_place(role: str, sources: Dict[str, str]) -> Inst:
    root = Inst("DataModel", "ROOT")

    workspace = Inst("Workspace", "Workspace", {"Gravity": 196.2, "StreamingEnabled": False})
    workspace.add(build_lobby_scene() if role == "Lobby" else build_match_map())

    replicated_first = Inst("ReplicatedFirst", "ReplicatedFirst")
    replicated_first.add(*build_tree("ReplicatedFirst", sources))

    replicated_storage = Inst("ReplicatedStorage", "ReplicatedStorage")
    shared = Inst("Folder", "Shared")
    for inst in build_tree(os.path.join("ReplicatedStorage", "Shared"), sources):
        shared.add(inst)
    place_settings = script_instance("ModuleScript", "PlaceSettings", f"--!nonstrict\n-- Written by tools/build_places.py for the {role} place.\nreturn {{ Role = \"{role}\" }}\n")
    shared.add(place_settings)
    remotes = Inst("Folder", "Remotes")
    for name in REMOTE_EVENTS:
        remotes.add(Inst("RemoteEvent", name))
    for name in REMOTE_FUNCTIONS:
        remotes.add(Inst("RemoteFunction", name))
    replicated_storage.add(shared, remotes)

    server_scripts = Inst("ServerScriptService", "ServerScriptService")
    server_scripts.add(*build_tree("ServerScriptService", sources))

    starter_player = Inst("StarterPlayer", "StarterPlayer", {
        "CameraMode": E("CameraMode", "Classic"),
        "CameraMinZoomDistance": 0.5, "CameraMaxZoomDistance": 14.0,
    })
    player_scripts = Inst("StarterPlayerScripts", "StarterPlayerScripts")
    player_scripts.add(*build_tree(os.path.join("StarterPlayer", "StarterPlayerScripts"), sources))
    starter_player.add(player_scripts)

    root.add(
        workspace,
        lighting(role),
        Inst("Players", "Players", {"CharacterAutoLoads": False, "RespawnTime": 3.0}),
        replicated_first,
        replicated_storage,
        server_scripts,
        starter_player,
        Inst("StarterGui", "StarterGui"),
        Inst("Teams", "Teams"),
        Inst("SoundService", "SoundService"),
        Inst("ServerStorage", "ServerStorage"),
    )
    return root


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--api-dump", default=os.environ.get("ROBLOX_API_DUMP"), help="path to Roblox API-Dump.json (enables property validation)")
    parser.add_argument("--out", default=os.path.join(ROOT, "dist"))
    args = parser.parse_args()

    os.makedirs(args.out, exist_ok=True)
    sources = load_sources()
    remotes_from_net(sources)
    api = ApiDump(args.api_dump)
    if not api.available:
        print("NOTE: no API dump supplied; property names will not be validated (pass --api-dump)")

    outputs = []
    for role, filename in (("Lobby", "MILITARY-REALISTIC-WARFARE-LOBBY.rbxlx"), ("Match", "MILITARY-REALISTIC-WARFARE-MATCH.rbxlx")):
        tree = build_place(role, sources)
        xml = Serializer(api).serialize(tree)
        path = os.path.join(args.out, filename)
        with open(path, "w", encoding="utf-8") as handle:
            handle.write(xml)
        outputs.append(path)
        instances = xml.count("<Item class=")
        print(f"wrote {path}  ({instances} instances, {len(xml) / 1024:.0f} KiB)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
