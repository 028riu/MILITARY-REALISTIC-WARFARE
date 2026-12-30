#!/usr/bin/env python3
"""
rbxlx.py — minimal Roblox RBXLX (XML) writer with API-dump validation.

Instance model:
    Inst("Part", "Name", props={...}, children=[...])

Property values are plain Python values and are converted to the XML element
the Roblox reader expects for the property's declared type:
    bool           -> <bool>
    int            -> <int64>
    float          -> <float>
    str            -> <string>  (or <ProtectedString> for "Source")
    (r, g, b)      -> Color3   -> <Color3uint8 name="Color3uint8"> + <Color3 name="Color">
                      (for non-Part Color3 properties only <Color3 name="...">)
    (x, y, z)      -> Vector3
    CFrame         -> <CoordinateFrame name="CFrame">
    Enum member    -> <token> (looked up in the API dump by enum name)

When an API dump is supplied, every property is checked: the class (or one of
its superclasses) must declare a member with that name, and the value kind
must match the declared type. Unknown properties raise instead of being
silently dropped by Studio.
"""
from __future__ import annotations

import json
import math
from dataclasses import dataclass, field
from typing import Any, Dict, List, Optional, Sequence, Tuple
from xml.sax.saxutils import escape

try:
    import numpy as np
except ImportError:  # pragma: no cover
    np = None


# --------------------------------------------------------------------------- #
# API dump
# --------------------------------------------------------------------------- #
class ApiDump:
    def __init__(self, path: Optional[str]):
        self.classes: Dict[str, dict] = {}
        self.enums: Dict[str, Dict[str, int]] = {}
        self.by_value: Dict[str, Dict[int, str]] = {}
        if path:
            data = json.load(open(path, encoding="utf-8"))
            for c in data["Classes"]:
                self.classes[c["Name"]] = c
            for e in data.get("Enums", []):
                items = {i["Name"]: i["Value"] for i in e["Items"]}
                self.enums[e["Name"]] = items
                self.by_value[e["Name"]] = {v: k for k, v in items.items()}

    @property
    def available(self) -> bool:
        return bool(self.classes)

    def member(self, class_name: str, member: str):
        cls = self.classes.get(class_name)
        seen = set()
        while cls and cls["Name"] not in seen:
            seen.add(cls["Name"])
            for m in cls.get("Members", []):
                if m["Name"] == member:
                    return m
            cls = self.classes.get(cls.get("Superclass") or "")
        return None

    def enum_value(self, enum: str, name: str) -> int:
        if self.enums:
            return self.enums[enum][name]
        raise KeyError("no API dump loaded; enums need one")


# --------------------------------------------------------------------------- #
# Value wrappers
# --------------------------------------------------------------------------- #
@dataclass
class EnumValue:
    enum: str
    name: str


def E(enum: str, name: str) -> EnumValue:
    return EnumValue(enum, name)


@dataclass
class CFrame:
    """Rotation (3x3 row-major nested list) + position."""

    x: float = 0.0
    y: float = 0.0
    z: float = 0.0
    r: Sequence[Sequence[float]] = field(default_factory=lambda: [[1, 0, 0], [0, 1, 0], [0, 0, 1]])

    @staticmethod
    def at(x, y, z, rx=0.0, ry=0.0, rz=0.0) -> "CFrame":
        """CFrame.Angles(rx, ry, rz) in radians (degrees conversion is caller's job)."""
        cx, sx = math.cos(rx), math.sin(rx)
        cy, sy = math.cos(ry), math.sin(ry)
        cz, sz = math.cos(rz), math.sin(rz)
        Rx = [[1, 0, 0], [0, cx, -sx], [0, sx, cx]]
        Ry = [[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]]
        Rz = [[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]]
        if np is not None:
            r = np.asarray(Rx) @ np.asarray(Ry) @ np.asarray(Rz)
            return CFrame(x, y, z, r.tolist())
        # manual multiply fallback
        def mul(a, b):
            return [[sum(a[i][k] * b[k][j] for k in range(3)) for j in range(3)] for i in range(3)]
        return CFrame(x, y, z, mul(mul(Rx, Ry), Rz))

    @staticmethod
    def deg(x, y, z, rx=0.0, ry=0.0, rz=0.0) -> "CFrame":
        return CFrame.at(x, y, z, math.radians(rx), math.radians(ry), math.radians(rz))

    def __mul__(self, other: "CFrame") -> "CFrame":
        """CFrame composition: (self * other) applies `other` in self's local space."""
        if np is not None:
            ra = np.asarray(self.r)
            rb = np.asarray(other.r)
            pa = np.asarray([self.x, self.y, self.z])
            pb = np.asarray([other.x, other.y, other.z])
            pos = pa + ra @ pb
            return CFrame(*pos.tolist(), (ra @ rb).tolist())
        def mul(a, b):
            return [[sum(a[i][k] * b[k][j] for k in range(3)) for j in range(3)] for i in range(3)]
        r = mul(self.r, other.r)
        p = [self.x + sum(self.r[i][k] * [other.x, other.y, other.z][k] for k in range(3)) for i in range(3)]
        return CFrame(p[0], p[1], p[2], r)

    def point(self, dx: float, dy: float, dz: float) -> "CFrame":
        return self * CFrame(dx, dy, dz)

    @staticmethod
    def look(x, y, z, lx, ly, lz) -> "CFrame":
        """lookAt without roll."""
        if np is None:
            return CFrame(x, y, z)
        pos = np.array([x, y, z], dtype=float)
        look = np.array([lx, ly, lz], dtype=float) - pos
        look /= np.linalg.norm(look)
        up = np.array([0.0, 1.0, 0.0])
        if abs(np.dot(look, up)) > 0.999:
            up = np.array([0.0, 0.0, 1.0])
        right = np.cross(look, up)
        right /= np.linalg.norm(right)
        up2 = np.cross(right, look)
        # Roblox CFrame columns: right (-Z look), up, -look
        r = np.stack([right, up2, -look], axis=1)
        return CFrame(x, y, z, r.tolist())


# --------------------------------------------------------------------------- #
# Instance
# --------------------------------------------------------------------------- #
@dataclass
class Inst:
    cls: str
    name: str
    props: Dict[str, Any] = field(default_factory=dict)
    children: List["Inst"] = field(default_factory=list)

    def add(self, *children: "Inst") -> "Inst":
        for c in children:
            self.children.append(c)
        return self

    def __repr__(self) -> str:  # pragma: no cover
        return f"Inst({self.cls}, {self.name!r}, children={len(self.children)})"


# --------------------------------------------------------------------------- #
# Serializer
# --------------------------------------------------------------------------- #
class Serializer:
    def __init__(self, api: Optional[ApiDump] = None):
        self.api = api
        self.referents: Dict[int, str] = {}
        self.counter = 0
        self.errors: List[str] = []

    def _ref(self, inst: Inst) -> str:
        key = id(inst)
        if key not in self.referents:
            self.counter += 1
            self.referents[key] = "RBX" + format(self.counter, "016X") + format(hash(inst.name) & 0xFFFFFFFF, "08X")
        return self.referents[key]

    def fmt(self, v: float) -> str:
        if abs(v) < 1e-9:
            return "0"
        return repr(float(v)) if not float(v).is_integer() else str(int(v))

    def _color3(self, name: str, rgb: Tuple[int, int, int], out: List[str]) -> None:
        r, g, b = rgb
        out.append(f'<Color3 name="{name}"><R>{self.fmt(r / 255)}</R><G>{self.fmt(g / 255)}</G><B>{self.fmt(b / 255)}</B></Color3>')

    def _color3uint8(self, rgb: Tuple[int, int, int], out: List[str]) -> None:
        r, g, b = rgb
        packed = (255 << 24) | (int(r) << 16) | (int(g) << 8) | int(b)
        out.append(f'<Color3uint8 name="Color3uint8">{packed}</Color3uint8>')

    def _vector3(self, name: str, v: Tuple[float, float, float], out: List[str]) -> None:
        out.append(f'<Vector3 name="{name}"><X>{self.fmt(v[0])}</X><Y>{self.fmt(v[1])}</Y><Z>{self.fmt(v[2])}</Z></Vector3>')

    def _cframe(self, cf: CFrame, out: List[str]) -> None:
        r = cf.r
        out.append(
            f'<CoordinateFrame name="CFrame"><X>{self.fmt(cf.x)}</X><Y>{self.fmt(cf.y)}</Y><Z>{self.fmt(cf.z)}</Z>'
            + "".join(f"<R{i}{j}>{self.fmt(r[i][j])}</R{i}{j}>" for i in range(3) for j in range(3))
            + "</CoordinateFrame>"
        )

    def property_xml(self, inst: Inst, name: str, value: Any, out: List[str]) -> None:
        api = self.api
        member = api.member(inst.cls, name) if api and api.available else None
        if api and api.available:
            if member is None and name not in ("Color3uint8",):
                # Source/ProtectedString etc. all exist; anything else is a typo.
                self.errors.append(f"{inst.cls}.{name}: unknown property")
                return
        ctype = None
        if member is not None:
            ctype = (member.get("ValueType") or {}).get("Name")
            ccat = (member.get("ValueType") or {}).get("Category")
        if isinstance(value, bool):
            out.append(f'<bool name="{name}">{"true" if value else "false"}</bool>')
        elif isinstance(value, EnumValue):
            if api and api.available and ctype and ctype != value.enum:
                self.errors.append(f"{inst.cls}.{name}: enum {value.enum} but property is {ctype}")
            out.append(f'<token name="{name}">{api.enum_value(value.enum, value.name) if api else 0}</token>')
        elif isinstance(value, int):
            out.append(f'<int64 name="{name}">{value}</int64>')
        elif isinstance(value, float):
            out.append(f'<float name="{name}">{self.fmt(value)}</float>')
        elif isinstance(value, str):
            if name == "Source":
                if "]]>" in value:
                    raise ValueError("Source contains ']]>' which cannot be stored in CDATA")
                out.append(f'<ProtectedString name="Source"><![CDATA[{value}]]></ProtectedString>')
            else:
                out.append(f'<string name="{name}">{escape(value)}</string>')
        elif isinstance(value, tuple) and len(value) == 3 and all(isinstance(v, int) and 0 <= v <= 255 for v in value) and ctype == "Color3":
            if inst.cls in ("Part", "WedgePart", "SpawnLocation") and name == "Color":
                # Roblox stores BasePart.Color as Color3uint8 under the name "Color3uint8".
                self._color3uint8(value, out)
            self._color3(name, value, out)
        elif isinstance(value, tuple) and len(value) == 3:
            self._vector3(name, value, out)
        elif isinstance(value, CFrame):
            self._cframe(value, out)
        elif value is None:
            out.append(f'<string name="{name}"></string>')
        else:
            self.errors.append(f"{inst.cls}.{name}: unsupported value {value!r}")

    def serialize(self, root: Inst) -> str:
        self.referents = {}
        self.counter = 0
        lines: List[str] = []
        lines.append(
            '<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" '
            'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" '
            'xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4">'
        )

        def walk(inst: Inst, depth: int) -> None:
            ind = "\t" * depth
            lines.append(f'{ind}<Item class="{inst.cls}" referent="{self._ref(inst)}">')
            lines.append(f"{ind}\t<Properties>")
            props: List[str] = []
            self.property_xml(inst, "Name", inst.name, props)
            for name, value in inst.props.items():
                self.property_xml(inst, name, value, props)
            lines.extend(f"{ind}\t\t{p}" for p in props)
            lines.append(f"{ind}\t</Properties>")
            for child in inst.children:
                walk(child, depth + 1)
            lines.append(f"{ind}</Item>")

        for child in root.children:
            walk(child, 1)
        lines.append("</roblox>")
        if self.errors:
            raise ValueError("RBXLX property validation failed:\n  " + "\n  ".join(self.errors))
        return "\n".join(lines) + "\n"
