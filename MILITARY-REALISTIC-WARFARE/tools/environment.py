#!/usr/bin/env python3
"""
environment.py — procedurally constructs the two 3D environments:

  * Lobby scene ("FOB Dawn")          — cinematic menu backdrop
  * Match map   ("Ridgeback Outpost") — playable military outpost

Everything is built from Parts / WedgeParts with real materials, so it is
visible in Studio edit mode and needs no uploaded meshes. Gameplay markers
(spawns, loot crates, intel, survey zones, extraction pad) are plain parts
whose names the server modules look up at runtime. Purely decorative parts
are prefixed with "Detail_" so they can never be mistaken for interactables.
"""
from __future__ import annotations

import math
import random
from typing import List, Optional, Sequence, Tuple

from rbxlx import CFrame, E, Inst

Vec = Tuple[float, float, float]
RGB = Tuple[int, int, int]

SMOOTH = E("SurfaceType", "Smooth")
M = {
    "plastic": "Plastic", "smooth": "SmoothPlastic", "wood": "Wood", "planks": "WoodPlanks", "rock": "Rock",
    "concrete": "Concrete", "brick": "Brick", "metal": "Metal", "diamond": "DiamondPlate", "grass": "Grass",
    "sand": "Sand", "fabric": "Fabric", "slate": "Slate", "neon": "Neon", "glass": "Glass",
    "corroded": "CorrodedMetal", "pavement": "Pavement", "ground": "Ground",
}

C = {
    "grass": (62, 70, 48), "dirt": (84, 70, 52), "sand": (150, 134, 96), "tarmac": (58, 58, 60),
    "canvas": (96, 92, 78), "canvas_dark": (74, 72, 62), "wood": (120, 92, 58), "wood_dark": (88, 66, 40),
    "metal": (70, 74, 78), "metal_dark": (44, 46, 50), "rust": (132, 72, 46), "sandbag": (150, 136, 100),
    "concrete": (128, 126, 120), "concrete_dark": (92, 92, 90), "container_blue": (48, 86, 120),
    "container_red": (132, 52, 44), "container_grey": (110, 112, 114), "container_green": (54, 96, 66),
    "rock": (96, 92, 86), "rock_dark": (70, 68, 66), "hill": (52, 58, 54), "hill_far": (40, 46, 46),
    "accent": (214, 169, 72), "extraction": (85, 200, 125), "olive": (82, 88, 62), "black": (24, 24, 26),
    "lamp": (255, 214, 150), "marker": (80, 150, 220), "road": (66, 64, 62), "paper": (206, 196, 160),
}


def folder(name: str, *children: Inst) -> Inst:
    f = Inst("Folder", name)
    f.add(*children)
    return f


def _base_part(cls: str, name: str, size: Vec, cf: CFrame, color: RGB, material: str) -> Inst:
    return Inst(cls, name, {
        "Size": size, "CFrame": cf, "Color": color, "Material": E("Material", M[material]),
        "TopSurface": SMOOTH, "BottomSurface": SMOOTH, "Anchored": True, "CanCollide": True, "CastShadow": True,
    })


def P(name: str, size: Vec, cf: CFrame, color: RGB, material: str = "plastic", *, collide: bool = True,
      transparency: float = 0.0, reflectance: float = 0.0, shape: Optional[str] = None, shadow: bool = True,
      can_query: bool = True) -> Inst:
    p = _base_part("Part", name, size, cf, color, material)
    p.props.update({"CanCollide": collide, "Transparency": transparency, "Reflectance": reflectance,
                    "CastShadow": shadow, "CanQuery": can_query})
    if shape:
        p.props["Shape"] = E("PartType", shape)
    return p


def W(name: str, size: Vec, cf: CFrame, color: RGB, material: str = "plastic", *, collide: bool = True,
      transparency: float = 0.0) -> Inst:
    w = _base_part("WedgePart", name, size, cf, color, material)
    w.props.update({"CanCollide": collide, "Transparency": transparency})
    return w


def CYL(name: str, diameter: float, length: float, cf: CFrame, color: RGB, material: str = "metal", *,
        collide: bool = True, transparency: float = 0.0) -> Inst:
    """Cylinder part (axis along X). Use cf * CFrame.deg(0,0,0,0,0,90) to stand it upright."""
    p = _base_part("Part", name, (length, diameter, diameter), cf, color, material)
    p.props["Shape"] = E("PartType", "Cylinder")
    p.props["CanCollide"] = collide
    p.props["Transparency"] = transparency
    return p


def LIGHT(parent: Inst, kind: str, brightness: float, range_: float, color: RGB, *, name: Optional[str] = None,
          angle: float = 60.0, face: str = "Front", shadows: bool = False) -> Inst:
    cls = "PointLight" if kind == "Point" else "SpotLight"
    light = Inst(cls, name or ("MRW_PointLight" if kind == "Point" else "MRW_SpotLight"))
    light.props.update({"Brightness": brightness, "Range": range_, "Color": color, "Shadows": shadows, "Enabled": True})
    if kind == "Spot":
        light.props["Angle"] = angle
        light.props["Face"] = E("NormalId", face)
    parent.add(light)
    return light


def SPAWN(name: str, cf: CFrame, size: Vec = (10, 1, 10), color: RGB = C["accent"]) -> Inst:
    return Inst("SpawnLocation", name, {
        "Size": size, "CFrame": cf, "Color": color, "Material": E("Material", "Neon"),
        "TopSurface": SMOOTH, "BottomSurface": SMOOTH, "Anchored": True, "CanCollide": False,
        "Transparency": 0.55, "Neutral": True, "Duration": 0, "Enabled": True,
    })


def MARKER(name: str, size: Vec, cf: CFrame, color: RGB = C["marker"]) -> Inst:
    """Invisible, non-collidable marker used by scripts."""
    return P(name, size, cf, color, "smooth", collide=False, transparency=1.0, shadow=False, can_query=False)


UPRIGHT = CFrame.deg(0, 0, 0, 0, 0, 90)


# --------------------------------------------------------------------------- #
#  Shared props
# --------------------------------------------------------------------------- #
def sandbag_wall(parent: Inst, prefix: str, x: float, y: float, z: float, length: float, yaw: float, rows: int = 3) -> None:
    bag_len, bag_d = 2.2, 1.1
    count = max(1, int(length // bag_len))
    base = CFrame.deg(x, y, z, 0, yaw, 0)
    for row in range(rows):
        offset = bag_len / 2 if row % 2 else 0.0
        for i in range(count):
            dx = i * bag_len + offset - (count * bag_len) / 2 + bag_len / 2
            cf = base * CFrame.deg(dx, bag_d / 2 + row * (bag_d * 0.8), 0, 0, 0, 90)
            parent.add(CYL(f"Detail_{prefix}_Bag_{row}_{i}", bag_d, bag_len, cf, C["sandbag"], "fabric",
                           collide=(row == rows - 1)))


def crate(parent: Inst, name: str, x: float, y: float, z: float, size: float = 2.2, color: RGB = C["wood"], yaw: float = 0.0) -> Inst:
    c = P(name, (size, size, size), CFrame.deg(x, y + size / 2, z, 0, yaw, 0), color, "planks")
    parent.add(c)
    parent.add(P("Detail_" + name + "_Band", (size + 0.12, 0.2, size + 0.12), CFrame.deg(x, y + size * 0.55, z, 0, yaw, 0),
                 C["wood_dark"], "wood", collide=False))
    return c


def barrel(parent: Inst, name: str, x: float, y: float, z: float, color: RGB = C["olive"]) -> Inst:
    b = CYL(name, 1.6, 2.2, CFrame.deg(x, y + 1.1, z) * UPRIGHT, color, "metal")
    parent.add(b)
    return b


def watchtower(parent: Inst, prefix: str, x: float, y: float, z: float, *, height: float = 24.0,
               with_searchlight: bool = False) -> None:
    leg, half = 1.2, 4.5
    for dx in (-half, half):
        for dz in (-half, half):
            parent.add(P(f"{prefix}_Leg_{dx:+.0f}{dz:+.0f}", (leg, height, leg), CFrame.deg(x + dx, y + height / 2, z + dz), C["wood_dark"], "wood"))
    parent.add(P(f"{prefix}_Platform", (half * 2 + 2, 1, half * 2 + 2), CFrame.deg(x, y + height, z), C["wood"], "planks"))
    parent.add(P(f"{prefix}_Cabin", (half * 2, 5, half * 2), CFrame.deg(x, y + height + 3, z), C["canvas_dark"], "fabric"))
    # open front: cut-out look via darker panel
    parent.add(P(f"Detail_{prefix}_Opening", (half * 1.4, 3.2, 0.3), CFrame.deg(x, y + height + 2.6, z + half + 0.1), C["black"], "smooth", collide=False))
    parent.add(W(f"Detail_{prefix}_RoofA", (half * 2 + 2, 2.5, half + 1), CFrame.deg(x, y + height + 6.75, z + (half + 1) / 2), C["canvas"], "fabric"))
    parent.add(W(f"Detail_{prefix}_RoofB", (half * 2 + 2, 2.5, half + 1), CFrame.deg(x, y + height + 6.75, z - (half + 1) / 2, 0, 180, 0), C["canvas"], "fabric"))
    lamp = P(f"Detail_{prefix}_Lamp", (0.6, 0.6, 0.6), CFrame.deg(x, y + height + 5.3, z), C["lamp"], "neon", collide=False)
    LIGHT(lamp, "Point", 1.2, 20, C["lamp"])
    parent.add(lamp)
    parent.add(P(f"Detail_{prefix}_Ladder", (1.2, height, 0.3), CFrame.deg(x + half + 0.9, y + height / 2, z), C["metal_dark"], "metal", collide=False))
    if with_searchlight:
        pivot = P("SearchlightPivot", (1.6, 1.6, 1.6), CFrame.deg(x, y + height + 9.5, z), C["metal_dark"], "metal", collide=False)
        LIGHT(pivot, "Spot", 6.0, 120, (255, 240, 200), angle=22, face="Front", shadows=True)
        parent.add(pivot)


def truck(parent: Inst, prefix: str, x: float, y: float, z: float, yaw: float = 0.0, *, color: RGB = C["olive"]) -> None:
    base = CFrame.deg(x, y, z, 0, yaw, 0)

    def at(dx, dy, dz):
        return base * CFrame.deg(dx, dy, dz)

    parent.add(P(f"{prefix}_Chassis", (3.0, 1.0, 7.5), at(0, 1.3, 0), C["metal_dark"], "metal"))
    parent.add(P(f"{prefix}_Cabin", (2.8, 2.2, 2.4), at(0, 2.9, -2.4), color, "metal"))
    parent.add(P(f"Detail_{prefix}_Windshield", (2.5, 1.0, 0.2), at(0, 3.3, -3.6), (40, 60, 70), "glass", collide=False))
    parent.add(P(f"{prefix}_Cover", (3.0, 2.4, 4.4), at(0, 3.0, 1.5), C["canvas"], "fabric"))
    parent.add(P(f"{prefix}_Hood", (2.8, 0.9, 1.6), at(0, 2.0, -4.2), color, "metal"))
    for dz in (-2.6, 2.2):
        for dx in (-1.6, 1.6):
            parent.add(CYL(f"Detail_{prefix}_Wheel", 1.5, 0.9, at(dx, 0.75, dz), C["black"], "smooth", collide=False))
    head = P(f"Detail_{prefix}_Headlamp", (0.6, 0.4, 0.2), at(0.9, 1.9, -5.0), C["lamp"], "neon", collide=False)
    LIGHT(head, "Point", 0.8, 10, (255, 230, 180))
    parent.add(head)


def pole_light(parent: Inst, prefix: str, x: float, y: float, z: float, height: float = 14.0) -> None:
    parent.add(CYL(f"Detail_{prefix}_Pole", 0.5, height, CFrame.deg(x, y + height / 2, z) * UPRIGHT, C["metal_dark"], "metal", collide=False))
    head = P(f"{prefix}_Head", (1.2, 0.5, 1.2), CFrame.deg(x, y + height + 0.2, z), C["lamp"], "neon", collide=False)
    LIGHT(head, "Point", 1.4, 32, C["lamp"], shadows=True)
    parent.add(head)


# --------------------------------------------------------------------------- #
#  Lobby scene: "FOB Dawn"
# --------------------------------------------------------------------------- #
def build_lobby_scene() -> Inst:
    random.seed(28)
    scene = Inst("Folder", "Scene")
    ground, structures, props, markers, emitters, lights = (folder(n) for n in ("Ground", "Structures", "Props", "Markers", "Emitters", "Lights"))

    ground.add(P("Ground", (320, 2, 320), CFrame.deg(0, -1, 0), C["grass"], "grass"))
    ground.add(P("Tarmac", (70, 0.2, 46), CFrame.deg(-6, 0.11, 6), C["tarmac"], "pavement"))
    ground.add(P("Detail_DirtPatch", (40, 0.18, 30), CFrame.deg(30, 0.1, 20), C["dirt"], "ground"))
    ground.add(P("Detail_DirtPatch", (26, 0.18, 40), CFrame.deg(-50, 0.1, -20), C["dirt"], "ground"))
    ridges = [(-110, -125, 90, 38, 40), (-40, -135, 110, 48, 46), (40, -130, 100, 44, 44), (110, -120, 80, 34, 36),
              (-140, -70, 60, 30, 50), (140, -60, 70, 32, 50), (-150, 30, 60, 26, 60), (150, 40, 64, 28, 60)]
    for i, (x, z, w, h, d) in enumerate(ridges):
        ground.add(W(f"Ridge_{i}", (w, h, d), CFrame.deg(x, h / 2 - 1, z), C["hill_far"], "slate"))
        ground.add(W(f"RidgeBack_{i}", (w * 0.8, h * 0.9, d * 0.9), CFrame.deg(x + 12, h * 0.45 - 1, z - 10, 0, 180, 0), C["hill_far"], "slate"))
    ground.add(W("RidgeBackdrop", (420, 56, 40), CFrame.deg(0, 27, -150), C["hill_far"], "slate"))
    for i in range(26):
        x, z = random.uniform(-120, 120), random.uniform(-100, 80)
        if abs(x) < 40 and abs(z) < 40:
            continue
        s = random.uniform(1.5, 4.5)
        ground.add(P(f"Detail_Rock_{i}", (s, s * 0.7, s), CFrame.deg(x, s * 0.3 - 0.2, z, 0, random.uniform(0, 360), 0), C["rock"], "rock"))

    structures.add(P("Tent", (24, 7, 16), CFrame.deg(-20, 3.5, -10), C["canvas"], "fabric"))
    structures.add(W("Detail_TentRoofA", (25, 4, 8.5), CFrame.deg(-20, 9, -5.6), C["canvas_dark"], "fabric"))
    structures.add(W("Detail_TentRoofB", (25, 4, 8.5), CFrame.deg(-20, 9, -14.4, 0, 180, 0), C["canvas_dark"], "fabric"))
    structures.add(P("Detail_TentEntrance", (6, 5, 0.4), CFrame.deg(-20, 2.5, -2.1), C["black"], "smooth", collide=False))
    tent_lamp = P("Detail_TentLamp", (0.5, 0.5, 0.5), CFrame.deg(-20, 6.2, -10), C["lamp"], "neon", collide=False)
    LIGHT(tent_lamp, "Point", 1.2, 24, (255, 200, 140))
    structures.add(tent_lamp)
    structures.add(P("MapTable", (6, 0.3, 3.2), CFrame.deg(-16, 2.6, 3), C["wood"], "planks"))
    for dx in (-2.6, 2.6):
        for dz in (-1.2, 1.2):
            structures.add(P("Detail_MapTableLeg", (0.4, 2.5, 0.4), CFrame.deg(-16 + dx, 1.25, 3 + dz), C["metal_dark"], "metal"))
    structures.add(P("Detail_MapSheet", (4.5, 0.05, 2.4), CFrame.deg(-16, 2.78, 3), C["paper"], "smooth", collide=False))
    table_lamp = P("Detail_TableLamp", (0.4, 0.6, 0.4), CFrame.deg(-17.8, 3.2, 3), C["lamp"], "neon", collide=False)
    LIGHT(table_lamp, "Point", 0.9, 12, (255, 220, 170))
    structures.add(table_lamp)
    watchtower(structures, "Tower", 35, 0, -40, height=24, with_searchlight=True)
    structures.add(CYL("Flagpole", 0.5, 18, CFrame.deg(10, 9, -20) * UPRIGHT, C["metal"], "metal", collide=False))
    structures.add(P("FlagPivot", (0.4, 0.4, 0.4), CFrame.deg(10, 17.3, -20), C["metal_dark"], "metal", collide=False, shadow=False))
    structures.add(P("Detail_Flag", (5, 3, 0.25), CFrame.deg(12.6, 15.7, -20), C["accent"], "fabric", collide=False))

    truck(props, "TruckA", -45, 0, -25, yaw=20)
    truck(props, "TruckB", -52, 0, -10, yaw=-15, color=(70, 76, 60))
    sandbag_wall(props, "SandbagsFront", 8, 0, 22, 26, 0)
    sandbag_wall(props, "SandbagsSide", -6, 0, 14, 14, 90)
    sandbag_wall(props, "SandbagsTower", 26, 0, -30, 12, 45, rows=2)
    for i in range(8):
        a = i / 8 * math.tau
        props.add(P(f"Detail_FireStone_{i}", (1.1, 0.7, 1.1), CFrame.deg(12 + math.cos(a) * 2.2, 0.35, 8 + math.sin(a) * 2.2, 0, math.degrees(a), 0), C["rock_dark"], "rock"))
    props.add(CYL("Detail_FireLog", 0.7, 2.6, CFrame.deg(12, 0.5, 8, 0, 30, 0), C["wood_dark"], "wood"))
    fire = P("Campfire", (1.6, 0.8, 1.6), CFrame.deg(12, 0.6, 8), (255, 140, 50), "neon", collide=False)
    LIGHT(fire, "Point", 1.6, 16, (255, 150, 60), name="CampfireLight")
    props.add(fire)
    for i, (x, y, z, yaw) in enumerate([(2, 0, 6, 0), (2, 0, 8.6, 0), (4.5, 0, 7, 15), (2.2, 2.2, 7.2, 0), (14, 0, -6, 10), (16.4, 0, -6, 0), (15.2, 0, -3.6, 0), (-2, 0, -2, 25)]):
        crate(props, f"Crate_{i}", x, y, z, yaw=yaw)
    for i, (x, z) in enumerate([(18, 2), (19.6, 2.3), (18.8, 3.8), (-8, 8), (24, -12)]):
        barrel(props, f"Barrel_{i}", x, 0, z)
    for i, (x, z) in enumerate([(6, 4.5), (6, 6.2), (-14, 6)]):
        props.add(P(f"AmmoBox_{i}", (1.6, 0.9, 1.0), CFrame.deg(x, 0.45, z, 0, random.uniform(0, 60), 0), C["olive"], "metal"))
    for i, (x, z) in enumerate([(-34, 10), (20, 14), (48, -20), (-40, -40)]):
        pole_light(lights, f"Lamp_{i}", x, 0, z)

    emitters.add(MARKER("DustEmitter", (60, 2, 60), CFrame.deg(0, 1.5, 0)))
    emitters.add(MARKER("DustEmitter", (40, 2, 40), CFrame.deg(-50, 1.5, -30)))
    emitters.add(MARKER("EmberEmitter", (1, 1, 1), CFrame.deg(12, 1.6, 8)))
    emitters.add(MARKER("SmokeEmitter", (3, 1, 3), CFrame.deg(-62, 1, -52)))
    emitters.add(P("Detail_BurnPile", (4, 1.2, 4), CFrame.deg(-62, 0.6, -52), C["black"], "rock", collide=False))

    markers.add(MARKER("MenuRigMarker_vanguard", (1, 1, 1), CFrame.look(-12.5, 0, 5.5, -16, 0, 3)))
    markers.add(MARKER("MenuRigMarker_ghost", (1, 1, 1), CFrame.look(15.5, 0, 11.5, 12, 0, 8)))
    markers.add(MARKER("MenuRigMarker_bulwark", (1, 1, 1), CFrame.look(23, 0, -8, 35, 0, -40)))
    markers.add(MARKER("MenuRigMarker_ember", (1, 1, 1), CFrame.look(-9, 0, -3, -20, 0, -10)))

    scene.add(ground, structures, props, lights, emitters, markers)
    return scene


# --------------------------------------------------------------------------- #
#  Match map: "Ridgeback Outpost"
# --------------------------------------------------------------------------- #
def _building(parent: Inst, prefix: str, x: float, z: float, w: float, d: float, h: float = 8.0, color: RGB = C["concrete"]) -> None:
    t, door = 1.0, 5.0
    parent.add(P(f"{prefix}_WallBack", (w, h, t), CFrame.deg(x, h / 2, z - d / 2), color, "concrete"))
    parent.add(P(f"{prefix}_WallLeft", (t, h, d), CFrame.deg(x - w / 2, h / 2, z), color, "concrete"))
    parent.add(P(f"{prefix}_WallRight", (t, h, d), CFrame.deg(x + w / 2, h / 2, z), color, "concrete"))
    side = (w - door) / 2
    parent.add(P(f"{prefix}_WallFrontL", (side, h, t), CFrame.deg(x - door / 2 - side / 2, h / 2, z + d / 2), color, "concrete"))
    parent.add(P(f"{prefix}_WallFrontR", (side, h, t), CFrame.deg(x + door / 2 + side / 2, h / 2, z + d / 2), color, "concrete"))
    parent.add(P(f"{prefix}_Lintel", (door, h - 5.5, t), CFrame.deg(x, 5.5 + (h - 5.5) / 2, z + d / 2), color, "concrete"))
    parent.add(P(f"{prefix}_Roof", (w + 1, 0.8, d + 1), CFrame.deg(x, h + 0.4, z), C["concrete_dark"], "concrete"))
    lamp = P(f"Detail_{prefix}_Lamp", (0.5, 0.3, 0.5), CFrame.deg(x, h - 0.3, z), C["lamp"], "neon", collide=False)
    LIGHT(lamp, "Point", 0.9, 20, (255, 210, 160))
    parent.add(lamp)
    crate(parent, f"{prefix}_Crate", x - w / 2 + 2.5, 0, z - d / 2 + 2.5)
    crate(parent, f"{prefix}_CrateB", x + w / 2 - 2.5, 0, z - d / 2 + 2.0, color=C["olive"])


def build_match_map() -> Inst:
    random.seed(7)
    m = Inst("Folder", "Map")
    terrain, structures, cover, loot, zones, spawns, objectives, emitters = (folder(n) for n in ("Terrain", "Structures", "Cover", "Loot", "Zones", "Spawns", "Objectives", "Emitters"))

    terrain.add(P("Ground", (320, 2, 320), CFrame.deg(0, -1, 0), C["sand"], "sand"))
    terrain.add(P("Detail_Compound", (110, 0.16, 90), CFrame.deg(0, 0.08, -15), C["tarmac"], "pavement"))
    terrain.add(P("Detail_Road", (14, 0.14, 200), CFrame.deg(0, 0.07, 0), C["road"], "pavement"))
    terrain.add(P("Detail_RoadCross", (220, 0.14, 14), CFrame.deg(0, 0.07, 20), C["road"], "pavement"))
    for i in range(14):
        a = i / 14 * math.tau
        x, z = math.cos(a) * 142, math.sin(a) * 142
        terrain.add(W(f"Perimeter_{i}", (60, 42, 50), CFrame.deg(x, 20, z, 0, -math.degrees(a) + 90, 0), C["hill"], "rock"))
        terrain.add(W(f"PerimeterBack_{i}", (78, 55, 50), CFrame.deg(x * 1.12, 27, z * 1.12, 0, -math.degrees(a) - 90, 0), C["hill_far"], "rock"))
    for i in range(30):
        a, r, s = random.uniform(0, math.tau), random.uniform(105, 130), random.uniform(3, 7)
        terrain.add(P(f"Detail_OuterRock_{i}", (s, s * 0.8, s), CFrame.deg(math.cos(a) * r, s * 0.35 - 0.2, math.sin(a) * r, 0, random.uniform(0, 360), 0), C["rock"], "rock"))

    _building(structures, "Barracks", -22, -30, 28, 14)
    _building(structures, "OpsCenter", 24, -36, 22, 14, h=9, color=C["concrete_dark"])
    watchtower(structures, "TowerWest", -62, 0, -66, height=22)
    watchtower(structures, "TowerEast", 62, 0, -66, height=22)
    containers = [(-40, -5, 0, "container_blue"), (-40, 4, 0, "container_blue"), (-40, -0.5, 0, "container_blue"),
                  (44, -8, 90, "container_red"), (44, 2, 90, "container_grey"), (10, -62, 0, "container_green"),
                  (-12, -66, 0, "container_red"), (60, 40, 30, "container_blue"), (-60, 46, -30, "container_grey")]
    for i, (x, z, yaw, col) in enumerate(containers):
        y = 8.2 if i == 2 else 0.0
        base = CFrame.deg(x, y + 4, z, 0, yaw, 0)
        structures.add(P(f"Container_{i}", (8, 8, 20), base, C[col], "corroded"))
        structures.add(P(f"Detail_ContainerDoor_{i}", (7.4, 7.4, 0.3), base * CFrame.deg(0, 0, -10.1), C["metal_dark"], "diamond", collide=False))
    for i, (x, z, ln, yaw) in enumerate([(-6, 2, 18, 0), (12, 10, 16, 60), (-28, 12, 14, 90), (30, 14, 16, 120), (-10, -54, 20, 0), (20, -58, 12, 90)]):
        sandbag_wall(cover, f"Sandbags_{i}", x, 0, z, ln, yaw)
    for i, (x, z, yaw) in enumerate([(-48, 30, 0), (-20, 34, 20), (18, 40, -10), (50, 26, 40), (-70, 10, 80), (72, -20, 0), (0, 60, 0), (-34, -46, 45)]):
        cover.add(P(f"Barrier_{i}", (6, 2.2, 1.6), CFrame.deg(x, 1.1, z, 0, yaw, 0), C["concrete"], "concrete"))
    for i in range(24):
        x, z, s = random.uniform(-95, 95), random.uniform(-95, 95), random.uniform(1.2, 3.2)
        cover.add(P(f"Rubble_{i}", (s, s * 0.6, s), CFrame.deg(x, s * 0.25, z, 0, random.uniform(0, 360), 0), C["rock_dark"], "rock"))

    for i, (x, z) in enumerate([(-18, -8), (8, -12), (36, -14), (-44, 18), (48, 20), (-6, 30), (22, 34), (-30, -40)]):
        crate(loot, f"LootCrate_{i + 1}", x, 0, z, size=2.2, color=(118, 96, 60), yaw=random.uniform(0, 90))
    for i, (x, z) in enumerate([(2, 4), (-50, -20), (40, -40)]):
        crate(loot, f"SupplyCrate_{i + 1}", x, 0, z, size=2.6, color=C["olive"])
    for i, (x, z, y) in enumerate([(-22, -34, 0), (24, -40, 0), (62, -70, 23)]):
        objectives.add(P(f"IntelCache_{i + 1}", (1.6, 1.0, 1.2), CFrame.deg(x, y + 0.5, z), C["black"], "metal"))
        objectives.add(P(f"Detail_IntelCacheLight_{i + 1}", (1.0, 0.12, 0.8), CFrame.deg(x, y + 1.06, z), C["accent"], "neon", collide=False))
    for i, (x, z, y) in enumerate([(-62, -66, 23), (0, -15, 0), (62, -66, 23)]):
        objectives.add(P(f"IntelDrive_{i + 1}", (0.9, 0.5, 0.6), CFrame.deg(x, y + 0.6, z), (60, 70, 80), "diamond"))
        objectives.add(P(f"Detail_IntelDriveLight_{i + 1}", (0.5, 0.1, 0.3), CFrame.deg(x, y + 0.9, z), C["marker"], "neon", collide=False))

    for i, (x, z) in enumerate([(-70, 60), (70, 60), (-80, -70), (85, -20)]):
        zones.add(CYL(f"SurveyZone_{i + 1}", 24, 0.3, CFrame.deg(x, 0.2, z) * UPRIGHT, C["marker"], "smooth", collide=False, transparency=0.75))
        zones.add(P(f"Detail_SurveyRingA_{i + 1}", (24, 0.6, 0.6), CFrame.deg(x, 0.5, z), C["marker"], "neon", collide=False, transparency=0.6))
        zones.add(P(f"Detail_SurveyRingB_{i + 1}", (0.6, 0.6, 24), CFrame.deg(x, 0.5, z), C["marker"], "neon", collide=False, transparency=0.6))
    zones.add(P("ExtractionZone", (30, 0.3, 30), CFrame.deg(0, 0.25, 95), C["extraction"], "smooth", collide=False, transparency=0.5))
    zones.add(P("Detail_ExtractionPad", (26, 0.4, 26), CFrame.deg(0, 0.1, 95), C["concrete_dark"], "concrete"))
    zones.add(P("Detail_ExtractionH_L", (2, 0.2, 14), CFrame.deg(-5, 0.5, 95), C["extraction"], "neon", collide=False))
    zones.add(P("Detail_ExtractionH_R", (2, 0.2, 14), CFrame.deg(5, 0.5, 95), C["extraction"], "neon", collide=False))
    zones.add(P("Detail_ExtractionH_M", (10, 0.2, 2), CFrame.deg(0, 0.5, 95), C["extraction"], "neon", collide=False))

    for i, (x, z) in enumerate([(-100, -6), (-100, 6), (-102, 0)]):
        spawns.add(SPAWN(f"SpawnAlpha_{i + 1}", CFrame.deg(x, 0.4, z), color=C["container_blue"]))
    for i, (x, z) in enumerate([(100, -6), (100, 6), (102, 0)]):
        spawns.add(SPAWN(f"SpawnBravo_{i + 1}", CFrame.deg(x, 0.4, z), color=C["container_red"]))
    for i, (x, z) in enumerate([(0, 104), (-8, 106), (8, 106), (16, 104)]):
        spawns.add(SPAWN(f"SpawnSquad_{i + 1}", CFrame.deg(x, 0.4, z)))
    for i, (x, z) in enumerate([(-90, -80), (90, -80), (-95, 40), (95, 45), (-40, -95), (40, -95), (0, -100)]):
        spawns.add(MARKER(f"EnemySpawn_{i + 1}", (1, 1, 1), CFrame.deg(x, 0.5, z), (200, 60, 50)))
    spawns.add(SPAWN("SpawnLocation", CFrame.deg(0, 0.3, 112), size=(12, 0.6, 12)))

    emitters.add(MARKER("DustEmitter", (120, 2, 120), CFrame.deg(0, 1.5, 0)))
    emitters.add(MARKER("DustEmitter", (60, 2, 60), CFrame.deg(60, 1.5, 60)))
    emitters.add(MARKER("SmokeEmitter", (3, 1, 3), CFrame.deg(-20, 1, 24)))
    emitters.add(MARKER("SmokeEmitter", (3, 1, 3), CFrame.deg(50, 1, -20)))
    for i, (x, z) in enumerate([(-20, 24), (50, -20)]):
        barrel = P(f"BurnBarrel_{i}", (1.6, 2.0, 1.6), CFrame.deg(x, 1, z), C["black"], "metal")
        LIGHT(barrel, "Point", 1.0, 14, (255, 150, 60))
        emitters.add(barrel)
    for i, (x, z) in enumerate([(-60, 50), (60, 50)]):
        pole_light(emitters, f"Lamp_{i}", x, 0, z)

    m.add(terrain, structures, cover, loot, zones, spawns, objectives, emitters)
    return m
