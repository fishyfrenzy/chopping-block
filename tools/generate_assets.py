#!/usr/bin/env python3
"""
CHOPPING BLOCK — Low-Poly PSX/PS2 3D Model + UV Template Generator
Generates all Step 1 + Round 2 models (.glb + .obj) and clean, non-overlapping,
labeled 1024x1024 UV layout PNG templates ready for ChatGPT texturing.

Models:
  1. desk           - Wooden tabletop + apron + 4 tapered legs
  2. hand_modular   - Contoured PS2 Palm + 5 articulated fingers (Proximal + Distal) + 5 stumps (Right Hand)
  2b. hand_left     - True anatomically mirrored Left Hand (uses same hand_modular / hand_enemy texture!)
  3. severed_finger - Standalone digit with fingernail + severed bone/flesh base
  4. finger_jar     - Hollow 12-sided glass mason jar + separate metal screw lid
  5. overhead_lamp  - Hanging cord + socket + industrial shade + wire cage + glowing bulb
  6. cleaver        - Heavy butcher's cleaver blade + bolster + wooden handle (for chop animations)
  7. chopping_block - Raised beveled butcher's chopping block slab + iron bands
"""

import json
import math
import os
import struct
from pathlib import Path
from typing import Dict, List, Optional, Tuple

from PIL import Image, ImageDraw, ImageFont

ROOT_DIR = Path(__file__).resolve().parent.parent
MODELS_DIR = ROOT_DIR / "assets" / "models"
UV_DIR = ROOT_DIR / "assets" / "uv_templates"

UV_SIZE = 1024


# ---------------------------------------------------------------------------
# Basic 3D Math Helpers
# ---------------------------------------------------------------------------

def v_sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def v_add(a, b):
    return (a[0] + b[0], a[1] + b[1], a[2] + b[2])


def v_cross(a, b):
    return (
        a[1] * b[2] - a[2] * b[1],
        a[2] * b[0] - a[0] * b[2],
        a[0] * b[1] - a[1] * b[0],
    )


def v_norm(v):
    l = math.sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2])
    if l < 1e-8:
        return (0.0, 1.0, 0.0)
    return (v[0] / l, v[1] / l, v[2] / l)


def rot_x(p, rad):
    c, s = math.cos(rad), math.sin(rad)
    return (p[0], p[1] * c - p[2] * s, p[1] * s + p[2] * c)


def rot_y(p, rad):
    c, s = math.cos(rad), math.sin(rad)
    return (p[0] * c + p[2] * s, p[1], -p[0] * s + p[2] * c)


def rot_z(p, rad):
    c, s = math.cos(rad), math.sin(rad)
    return (p[0] * c - p[1] * s, p[0] * s + p[1] * c, p[2])


def euler_xyz_to_quat(rx: float, ry: float, rz: float) -> Tuple[float, float, float, float]:
    cx, sx = math.cos(rx * 0.5), math.sin(rx * 0.5)
    cy, sy = math.cos(ry * 0.5), math.sin(ry * 0.5)
    cz, sz = math.cos(rz * 0.5), math.sin(rz * 0.5)
    qx = sx * cy * cz + cx * sy * sz
    qy = cx * sy * cz - sx * cy * sz
    qz = cx * cy * sz + sx * sy * cz
    qw = cx * cy * cz - sx * sy * sz
    return (qx, qy, qz, qw)


# ---------------------------------------------------------------------------
# Mesh & UV Island Builder
# ---------------------------------------------------------------------------

class UVRegion:
    """Stores a labeled UV region for generating crisp PNG templates."""
    def __init__(self, label: str, rect: Tuple[float, float, float, float], color: Tuple[int, int, int]):
        self.label = label
        self.rect = rect
        self.color = color
        self.tris: List[Tuple[Tuple[float, float], Tuple[float, float], Tuple[float, float]]] = []


class MeshData:
    """Flat-shaded PSX/PS2 triangle mesh with explicit per-corner UVs."""
    def __init__(self, name: str, material_index: int = 0):
        self.name = name
        self.material_index = material_index
        self.positions: List[Tuple[float, float, float]] = []
        self.normals: List[Tuple[float, float, float]] = []
        self.uvs: List[Tuple[float, float]] = []
        self.indices: List[int] = []

    def add_tri(
        self,
        p0, p1, p2,
        uv0, uv1, uv2,
        uv_region: Optional[UVRegion] = None,
        flip: bool = False,
    ):
        if flip:
            p1, p2 = p2, p1
            uv1, uv2 = uv2, uv1
        n = v_norm(v_cross(v_sub(p1, p0), v_sub(p2, p0)))
        base = len(self.positions)
        self.positions.extend([p0, p1, p2])
        self.normals.extend([n, n, n])
        self.uvs.extend([uv0, uv1, uv2])
        self.indices.extend([base, base + 1, base + 2])
        if uv_region is not None:
            uv_region.tris.append((uv0, uv1, uv2))

    def add_quad(
        self,
        p0, p1, p2, p3,
        uv0, uv1, uv2, uv3,
        uv_region: Optional[UVRegion] = None,
        flip: bool = False,
    ):
        self.add_tri(p0, p1, p2, uv0, uv1, uv2, uv_region=uv_region, flip=flip)
        self.add_tri(p0, p2, p3, uv0, uv2, uv3, uv_region=uv_region, flip=flip)

    def smooth_normals(self, crease_deg: float = 70.0):
        """Averages normals across shared vertex positions within crease angle for smooth PS2 organic shading."""
        cos_thresh = math.cos(math.radians(crease_deg))
        buckets: Dict[Tuple[int, int, int], List[int]] = {}
        for idx, p in enumerate(self.positions):
            key = (int(round(p[0] * 10000.0)), int(round(p[1] * 10000.0)), int(round(p[2] * 10000.0)))
            buckets.setdefault(key, []).append(idx)
        new_normals = list(self.normals)
        for idxs in buckets.values():
            if len(idxs) <= 1:
                continue
            for i in idxs:
                ni = self.normals[i]
                sx, sy, sz = 0.0, 0.0, 0.0
                for j in idxs:
                    nj = self.normals[j]
                    dot = ni[0] * nj[0] + ni[1] * nj[1] + ni[2] * nj[2]
                    if dot >= cos_thresh:
                        sx += nj[0]; sy += nj[1]; sz += nj[2]
                new_normals[i] = v_norm((sx, sy, sz))
        self.normals = new_normals


class SceneNode:
    def __init__(
        self,
        name: str,
        mesh: Optional[MeshData] = None,
        translation: Tuple[float, float, float] = (0.0, 0.0, 0.0),
        rotation_euler: Tuple[float, float, float] = (0.0, 0.0, 0.0),
        scale: Tuple[float, float, float] = (1.0, 1.0, 1.0),
    ):
        self.name = name
        self.mesh = mesh
        self.translation = translation
        self.rotation_euler = rotation_euler
        self.scale = scale
        self.children: List["SceneNode"] = []

    def add_child(self, child: "SceneNode") -> "SceneNode":
        self.children.append(child)
        return child


def rect_uv(rect: Tuple[float, float, float, float], u: float, v: float) -> Tuple[float, float]:
    u0, v0, u1, v1 = rect
    return (u0 + (u1 - u0) * u, v0 + (v1 - v0) * v)


def add_tapered_box(
    mesh: MeshData,
    x0_bot: float, x1_bot: float, z0_bot: float, z1_bot: float, y_bot: float,
    x0_top: float, x1_top: float, z0_top: float, z1_top: float, y_top: float,
    face_rects: Dict[str, Tuple[Tuple[float, float, float, float], Optional[UVRegion]]],
    skip_faces: Optional[set] = None,
):
    skip = skip_faces or set()
    b00 = (x0_bot, y_bot, z0_bot)
    b10 = (x1_bot, y_bot, z0_bot)
    b11 = (x1_bot, y_bot, z1_bot)
    b01 = (x0_bot, y_bot, z1_bot)
    t00 = (x0_top, y_top, z0_top)
    t10 = (x1_top, y_top, z0_top)
    t11 = (x1_top, y_top, z1_top)
    t01 = (x0_top, y_top, z1_top)

    def _emit(key, p0, p1, p2, p3, uv_coords=None):
        if key in skip or key not in face_rects:
            return
        rect, reg = face_rects[key]
        if uv_coords is None:
            uv_coords = ((0.0, 0.0), (1.0, 0.0), (1.0, 1.0), (0.0, 1.0))
        mesh.add_quad(
            p0, p1, p2, p3,
            rect_uv(rect, *uv_coords[0]),
            rect_uv(rect, *uv_coords[1]),
            rect_uv(rect, *uv_coords[2]),
            rect_uv(rect, *uv_coords[3]),
            uv_region=reg,
        )

    _emit("top", t00, t01, t11, t10, ((0.0, 0.0), (0.0, 1.0), (1.0, 1.0), (1.0, 0.0)))
    _emit("bottom", b01, b00, b10, b11, ((0.0, 1.0), (0.0, 0.0), (1.0, 0.0), (1.0, 1.0)))
    _emit("front", t01, b01, b11, t11, ((0.0, 0.0), (0.0, 1.0), (1.0, 1.0), (1.0, 0.0)))
    _emit("back", t10, b10, b00, t00, ((0.0, 0.0), (0.0, 1.0), (1.0, 1.0), (1.0, 0.0)))
    _emit("right", t11, b11, b10, t10, ((0.0, 0.0), (0.0, 1.0), (1.0, 1.0), (1.0, 0.0)))
    _emit("left", t00, b00, b01, t01, ((0.0, 0.0), (0.0, 1.0), (1.0, 1.0), (1.0, 0.0)))


def add_box(
    mesh: MeshData,
    cx: float, cy: float, cz: float,
    sx: float, sy: float, sz: float,
    face_rects: Dict[str, Tuple[Tuple[float, float, float, float], Optional[UVRegion]]],
    skip_faces: Optional[set] = None,
):
    hx, hy, hz = sx * 0.5, sy * 0.5, sz * 0.5
    add_tapered_box(
        mesh,
        cx - hx, cx + hx, cz - hz, cz + hz, cy - hy,
        cx - hx, cx + hx, cz - hz, cz + hz, cy + hy,
        face_rects=face_rects,
        skip_faces=skip_faces,
    )


def add_z_tube(
    mesh: MeshData,
    rings: List[Tuple[float, float, float, float]],
    sides: int,
    side_rect: Tuple[float, float, float, float],
    side_reg: UVRegion,
    cap_start_rect: Optional[Tuple[float, float, float, float]] = None,
    cap_start_reg: Optional[UVRegion] = None,
    cap_end_rect: Optional[Tuple[float, float, float, float]] = None,
    cap_end_reg: Optional[UVRegion] = None,
):
    ring_verts = []
    for (z, rx, ry, yoff) in rings:
        pts = []
        for i in range(sides):
            ang = -math.pi * 0.5 + (2.0 * math.pi * i) / sides
            x = math.cos(ang) * rx
            y = math.sin(ang) * ry + yoff
            pts.append((x, y, z))
        ring_verts.append(pts)

    n_rings = len(rings)
    for r in range(n_rings - 1):
        v0 = r / (n_rings - 1)
        v1 = (r + 1) / (n_rings - 1)
        for i in range(sides):
            ni = (i + 1) % sides
            u0 = i / sides
            u1 = (i + 1) / sides
            p00 = ring_verts[r][i]
            p10 = ring_verts[r][ni]
            p11 = ring_verts[r + 1][ni]
            p01 = ring_verts[r + 1][i]
            mesh.add_quad(
                p00, p01, p11, p10,
                rect_uv(side_rect, u0, v0),
                rect_uv(side_rect, u0, v1),
                rect_uv(side_rect, u1, v1),
                rect_uv(side_rect, u1, v0),
                uv_region=side_reg,
            )

    if cap_start_rect is not None:
        z0, _, _, yoff0 = rings[0]
        center = (0.0, yoff0, z0)
        c_uv = rect_uv(cap_start_rect, 0.5, 0.5)
        for i in range(sides):
            ni = (i + 1) % sides
            a0 = -math.pi * 0.5 + (2.0 * math.pi * i) / sides
            a1 = -math.pi * 0.5 + (2.0 * math.pi * ni) / sides
            uv0 = rect_uv(cap_start_rect, 0.5 + 0.45 * math.cos(a0), 0.5 + 0.45 * math.sin(a0))
            uv1 = rect_uv(cap_start_rect, 0.5 + 0.45 * math.cos(a1), 0.5 + 0.45 * math.sin(a1))
            mesh.add_tri(center, ring_verts[0][i], ring_verts[0][ni], c_uv, uv0, uv1, uv_region=cap_start_reg)

    if cap_end_rect is not None:
        z1, _, _, yoff1 = rings[-1]
        center = (0.0, yoff1, z1)
        c_uv = rect_uv(cap_end_rect, 0.5, 0.5)
        for i in range(sides):
            ni = (i + 1) % sides
            a0 = -math.pi * 0.5 + (2.0 * math.pi * i) / sides
            a1 = -math.pi * 0.5 + (2.0 * math.pi * ni) / sides
            uv0 = rect_uv(cap_end_rect, 0.5 + 0.45 * math.cos(a0), 0.5 + 0.45 * math.sin(a0))
            uv1 = rect_uv(cap_end_rect, 0.5 + 0.45 * math.cos(a1), 0.5 + 0.45 * math.sin(a1))
            mesh.add_tri(center, ring_verts[-1][ni], ring_verts[-1][i], c_uv, uv1, uv0, uv_region=cap_end_reg)


def add_y_lathe(
    mesh: MeshData,
    profile: List[Tuple[float, float]],
    sides: int,
    rect: Tuple[float, float, float, float],
    reg: UVRegion,
    flip_normals: bool = False,
):
    ring_verts = []
    for (rad, y) in profile:
        pts = []
        for i in range(sides):
            ang = (2.0 * math.pi * i) / sides
            pts.append((math.cos(ang) * rad, y, math.sin(ang) * rad))
        ring_verts.append(pts)

    arc = [0.0]
    for r in range(len(profile) - 1):
        dr = profile[r + 1][0] - profile[r][0]
        dy = profile[r + 1][1] - profile[r][1]
        arc.append(arc[-1] + math.hypot(dr, dy))
    total_arc = max(arc[-1], 1e-6)

    for r in range(len(profile) - 1):
        v0 = arc[r] / total_arc
        v1 = (arc[r + 1]) / total_arc
        for i in range(sides):
            ni = (i + 1) % sides
            u0 = i / sides
            u1 = (i + 1) / sides
            p00 = ring_verts[r][i]
            p10 = ring_verts[r][ni]
            p11 = ring_verts[r + 1][ni]
            p01 = ring_verts[r + 1][i]
            mesh.add_quad(
                p00, p01, p11, p10,
                rect_uv(rect, u0, v0),
                rect_uv(rect, u0, v1),
                rect_uv(rect, u1, v1),
                rect_uv(rect, u1, v0),
                uv_region=reg,
                flip=flip_normals,
            )


def add_y_disk(
    mesh: MeshData,
    y: float,
    radius: float,
    sides: int,
    rect: Tuple[float, float, float, float],
    reg: UVRegion,
    face_up: bool = True,
):
    center = (0.0, y, 0.0)
    c_uv = rect_uv(rect, 0.5, 0.5)
    pts = []
    uvs = []
    for i in range(sides):
        ang = (2.0 * math.pi * i) / sides
        pts.append((math.cos(ang) * radius, y, math.sin(ang) * radius))
        uvs.append(rect_uv(rect, 0.5 + 0.46 * math.cos(ang), 0.5 + 0.46 * math.sin(ang)))
    for i in range(sides):
        ni = (i + 1) % sides
        if face_up:
            mesh.add_tri(center, pts[ni], pts[i], c_uv, uvs[ni], uvs[i], uv_region=reg)
        else:
            mesh.add_tri(center, pts[i], pts[ni], c_uv, uvs[i], uvs[ni], uv_region=reg)


# ---------------------------------------------------------------------------
# MODEL 1: DESK
# ---------------------------------------------------------------------------

def build_desk():
    regions: List[UVRegion] = []

    def reg(label, rect, color):
        r = UVRegion(label, rect, color)
        regions.append(r)
        return rect, r

    r_top = reg("TABLETOP TOP", (0.03, 0.03, 0.97, 0.52), (120, 82, 56))
    r_edge_fb = reg("TABLETOP FRONT / BACK EDGE", (0.03, 0.55, 0.60, 0.63), (95, 65, 44))
    r_edge_lr = reg("TABLETOP LEFT / RIGHT EDGE", (0.63, 0.55, 0.97, 0.63), (88, 60, 40))
    r_apron_fb = reg("APRON FRONT / BACK", (0.03, 0.66, 0.58, 0.76), (78, 52, 36))
    r_apron_lr = reg("APRON SIDES", (0.61, 0.66, 0.97, 0.76), (72, 48, 34))
    r_legs = reg("TABLE LEGS (4X)", (0.03, 0.79, 0.62, 0.97), (68, 46, 32))
    r_under = reg("UNDERSIDE", (0.65, 0.79, 0.97, 0.97), (52, 36, 26))

    leg_rects = []
    lx0, ly0, lx1, ly1 = r_legs[0]
    lw = (lx1 - lx0) / 4.0
    for i in range(4):
        pad = 0.006
        leg_rects.append(((lx0 + i * lw + pad, ly0 + pad, lx0 + (i + 1) * lw - pad, ly1 - pad), r_legs[1]))

    m_top = MeshData("Tabletop", material_index=0)
    add_box(
        m_top, 0.0, -0.03, 0.0, 1.60, 0.06, 0.96,
        face_rects={
            "top": r_top,
            "bottom": r_under,
            "front": ((0.03, 0.55, 0.31, 0.63), r_edge_fb[1]),
            "back": ((0.32, 0.55, 0.60, 0.63), r_edge_fb[1]),
            "left": ((0.63, 0.55, 0.795, 0.63), r_edge_lr[1]),
            "right": ((0.805, 0.55, 0.97, 0.63), r_edge_lr[1]),
        },
    )

    m_apron = MeshData("Aprons", material_index=0)
    ap_f = ((0.03, 0.66, 0.30, 0.76), r_apron_fb[1])
    ap_b = ((0.31, 0.66, 0.58, 0.76), r_apron_fb[1])
    ap_l = ((0.61, 0.66, 0.785, 0.76), r_apron_lr[1])
    ap_r = ((0.795, 0.66, 0.97, 0.76), r_apron_lr[1])

    add_box(m_apron, 0.0, -0.105, 0.41, 1.44, 0.09, 0.03, {"front": ap_f, "back": ap_f, "bottom": r_under}, skip_faces={"top", "left", "right"})
    add_box(m_apron, 0.0, -0.105, -0.41, 1.44, 0.09, 0.03, {"front": ap_b, "back": ap_b, "bottom": r_under}, skip_faces={"top", "left", "right"})
    add_box(m_apron, -0.71, -0.105, 0.0, 0.03, 0.09, 0.80, {"left": ap_l, "right": ap_l, "bottom": r_under}, skip_faces={"top", "front", "back"})
    add_box(m_apron, 0.71, -0.105, 0.0, 0.03, 0.09, 0.80, {"left": ap_r, "right": ap_r, "bottom": r_under}, skip_faces={"top", "front", "back"})

    m_legs = MeshData("Legs", material_index=0)
    leg_coords = [(-0.71, 0.40), (0.71, 0.40), (-0.71, -0.40), (0.71, -0.40)]
    for idx, (lx, lz) in enumerate(leg_coords):
        lr_rect, lr_reg = leg_rects[idx]
        u0, v0, u1, v1 = lr_rect
        du = (u1 - u0) / 4.0
        add_tapered_box(
            m_legs,
            lx - 0.032, lx + 0.032, lz - 0.032, lz + 0.032, -0.78,
            lx - 0.044, lx + 0.044, lz - 0.044, lz + 0.044, -0.06,
            face_rects={
                "front": ((u0, v0, u0 + du, v1), lr_reg),
                "right": ((u0 + du, v0, u0 + 2 * du, v1), lr_reg),
                "back": ((u0 + 2 * du, v0, u0 + 3 * du, v1), lr_reg),
                "left": ((u0 + 3 * du, v0, u1, v1), lr_reg),
                "bottom": r_under,
            },
            skip_faces={"top"},
        )

    root = SceneNode("Desk")
    root.add_child(SceneNode("Tabletop", m_top))
    root.add_child(SceneNode("Aprons", m_apron))
    root.add_child(SceneNode("Legs", m_legs))

    materials = [
        {"name": "DeskWood", "baseColorFactor": [0.36, 0.24, 0.16, 1.0], "roughnessFactor": 0.88, "metallicFactor": 0.0}
    ]
    return root, materials, regions


# ---------------------------------------------------------------------------
# MODEL 2 & 2b: PS2-SCULPTED HAND_MODULAR (Right Hand + True Mirrored Left Hand)
# Uses the EXACT SAME UV layout as hand_modular_albedo.png & hand_enemy_albedo.png!
# ---------------------------------------------------------------------------

def add_sculpted_ps2_palm(
    mesh: MeshData,
    r_top, r_bot, r_sides,
    mirror_x: bool = False,
):
    """Builds a contoured PS2-style low-poly anatomical palm (arched back, curved
    knuckle ridge, thumb thenar bulge, tapered wrist) mapped cleanly onto the
    existing hand_modular UV islands."""
    # Grid of 5 columns across X (0=thumb side .. 4=pinky side) x 4 rows along Z (0=knuckles -Z .. 3=wrist +Z)
    # Each row defines (x_list, z_list, y_top_list, y_bot_list)
    # Row 0: Curved knuckle ridge (Middle knuckle projects furthest forward, Pinky tapers back!)
    # Row 1: Upper metacarpal arch (broadest + highest dorsal arch)
    # Row 2: Lower palm / thumb thenar pad bulge on -X side
    # Row 3: Tapered rounded wrist junction
    rows = [
        # Row 0 (Knuckles, v=0.0)
        [
            (-0.044, -0.050,  0.008, -0.009),  # Index outer edge
            (-0.025, -0.057,  0.017, -0.014),  # Index knuckle peak
            (-0.004, -0.060,  0.019, -0.015),  # Middle knuckle peak
            ( 0.020, -0.056,  0.016, -0.014),  # Ring knuckle
            ( 0.042, -0.047,  0.007, -0.009),  # Pinky outer edge
        ],
        # Row 1 (Mid-upper metacarpals, v=0.35)
        [
            (-0.051, -0.018,  0.008, -0.013),  # Thumb web flare
            (-0.026, -0.022,  0.020, -0.016),  # Dorsal ridge
            (-0.002, -0.022,  0.022, -0.015),  # Center dorsal arch
            ( 0.023, -0.020,  0.019, -0.016),  # Outer dorsal
            ( 0.046, -0.016,  0.008, -0.011),  # Outer blade of hand
        ],
        # Row 2 (Lower palm + thenar pad, v=0.70)
        [
            (-0.048,  0.018,  0.008, -0.018),  # Thenar muscle pad (thumb heel)
            (-0.024,  0.018,  0.019, -0.020),
            ( 0.000,  0.018,  0.020, -0.017),
            ( 0.023,  0.018,  0.018, -0.017),
            ( 0.042,  0.018,  0.008, -0.013),  # Hypothenar heel
        ],
        # Row 3 (Wrist taper, v=1.0)
        [
            (-0.036,  0.048,  0.007, -0.010),
            (-0.018,  0.050,  0.017, -0.015),
            ( 0.000,  0.051,  0.018, -0.016),
            ( 0.018,  0.050,  0.017, -0.015),
            ( 0.036,  0.048,  0.007, -0.010),
        ],
    ]

    v_vals = [0.0, 0.35, 0.70, 1.0]
    u_vals = [0.0, 0.25, 0.50, 0.75, 1.0]

    def pt_top(r, c):
        x, z, yt, _ = rows[r][c]
        return (-x if mirror_x else x, yt, z)

    def pt_bot(r, c):
        x, z, _, yb = rows[r][c]
        return (-x if mirror_x else x, yb, z)

    # Top (dorsal back of hand) & Bottom (palmar underside)
    for r in range(len(rows) - 1):
        for c in range(4):
            u0, u1 = u_vals[c], u_vals[c + 1]
            v0, v1 = v_vals[r], v_vals[r + 1]
            if mirror_x:
                u0_uv, u1_uv = 1.0 - u0, 1.0 - u1
            else:
                u0_uv, u1_uv = u0, u1

            # Dorsal top (+Y normal)
            mesh.add_quad(
                pt_top(r, c), pt_top(r + 1, c), pt_top(r + 1, c + 1), pt_top(r, c + 1),
                rect_uv(r_top[0], u0_uv, v0),
                rect_uv(r_top[0], u0_uv, v1),
                rect_uv(r_top[0], u1_uv, v1),
                rect_uv(r_top[0], u1_uv, v0),
                uv_region=r_top[1],
                flip=mirror_x,
            )

            # Palmar underside (-Y normal)
            mesh.add_quad(
                pt_bot(r + 1, c), pt_bot(r, c), pt_bot(r, c + 1), pt_bot(r + 1, c + 1),
                rect_uv(r_bot[0], u0_uv, v1),
                rect_uv(r_bot[0], u0_uv, v0),
                rect_uv(r_bot[0], u1_uv, v0),
                rect_uv(r_bot[0], u1_uv, v1),
                uv_region=r_bot[1],
                flip=mirror_x,
            )

    # Perimeter side bands mapped onto PALM SIDES & KNUCKLES (4 strips)
    ps_u0, ps_v0, ps_u1, ps_v1 = r_sides[0]
    ps_dw = (ps_u1 - ps_u0) / 4.0
    s_knuckle = (ps_u0, ps_v0, ps_u0 + ps_dw, ps_v1)
    s_left = (ps_u0 + ps_dw, ps_v0, ps_u0 + 2 * ps_dw, ps_v1)
    s_right = (ps_u0 + 2 * ps_dw, ps_v0, ps_u0 + 3 * ps_dw, ps_v1)
    s_wrist = (ps_u0 + 3 * ps_dw, ps_v0, ps_u1, ps_v1)

    # Knuckle front edge (row 0, facing -Z)
    for c in range(4):
        mesh.add_quad(
            pt_top(0, c + 1), pt_bot(0, c + 1), pt_bot(0, c), pt_top(0, c),
            rect_uv(s_knuckle, u_vals[c + 1], 0.0),
            rect_uv(s_knuckle, u_vals[c + 1], 1.0),
            rect_uv(s_knuckle, u_vals[c], 1.0),
            rect_uv(s_knuckle, u_vals[c], 0.0),
            uv_region=r_sides[1],
            flip=mirror_x,
        )

    # Thumb-side edge (col 0, facing -X for right hand)
    for r in range(len(rows) - 1):
        mesh.add_quad(
            pt_top(r, 0), pt_bot(r, 0), pt_bot(r + 1, 0), pt_top(r + 1, 0),
            rect_uv(s_left, v_vals[r], 0.0),
            rect_uv(s_left, v_vals[r], 1.0),
            rect_uv(s_left, v_vals[r + 1], 1.0),
            rect_uv(s_left, v_vals[r + 1], 0.0),
            uv_region=r_sides[1],
            flip=mirror_x,
        )

    # Pinky-side edge (col 4, facing +X for right hand)
    for r in range(len(rows) - 1):
        mesh.add_quad(
            pt_top(r + 1, 4), pt_bot(r + 1, 4), pt_bot(r, 4), pt_top(r, 4),
            rect_uv(s_right, v_vals[r + 1], 0.0),
            rect_uv(s_right, v_vals[r + 1], 1.0),
            rect_uv(s_right, v_vals[r], 1.0),
            rect_uv(s_right, v_vals[r], 0.0),
            uv_region=r_sides[1],
            flip=mirror_x,
        )

    # Wrist back edge (row 3, facing +Z)
    for c in range(4):
        mesh.add_quad(
            pt_top(3, c), pt_bot(3, c), pt_bot(3, c + 1), pt_top(3, c + 1),
            rect_uv(s_wrist, u_vals[c], 0.0),
            rect_uv(s_wrist, u_vals[c], 1.0),
            rect_uv(s_wrist, u_vals[c + 1], 1.0),
            rect_uv(s_wrist, u_vals[c + 1], 0.0),
            uv_region=r_sides[1],
            flip=mirror_x,
        )


def build_hand_modular(mirror_x: bool = False):
    regions: List[UVRegion] = []

    def reg(label, rect, color):
        r = UVRegion(label, rect, color)
        regions.append(r)
        return rect, r

    r_palm_top = reg("PALM BACK (TOP)", (0.03, 0.03, 0.35, 0.34), (210, 168, 142))
    r_palm_bot = reg("PALM UNDERSIDE", (0.38, 0.03, 0.70, 0.34), (222, 178, 152))
    r_wrist = reg("WRIST / FOREARM", (0.73, 0.03, 0.97, 0.34), (186, 146, 124))
    r_palm_sides = reg("PALM SIDES & KNUCKLES", (0.03, 0.37, 0.97, 0.46), (195, 154, 130))

    finger_specs = [
        ("Thumb",  0.03, 0.20, (-0.050, -0.004, -0.012),  0.62, 0.036, 0.030, 0.0135, (214, 170, 144)),
        ("Index",  0.22, 0.39, (-0.033,  0.002, -0.055),  0.06, 0.044, 0.038, 0.0115, (206, 162, 136)),
        ("Middle", 0.41, 0.58, (-0.009,  0.004, -0.059),  0.00, 0.048, 0.042, 0.0118, (212, 166, 140)),
        ("Ring",   0.60, 0.77, ( 0.015,  0.002, -0.055), -0.04, 0.044, 0.038, 0.0110, (204, 160, 134)),
        ("Pinky",  0.79, 0.97, ( 0.036, -0.002, -0.047), -0.10, 0.035, 0.030, 0.0096, (198, 154, 128)),
    ]

    r_nails = reg("FINGERNAILS (5X)", (0.03, 0.84, 0.50, 0.97), (235, 214, 200))
    r_stumps = reg("SEVERED STUMPS (5X)", (0.53, 0.84, 0.97, 0.97), (145, 42, 46))

    # Sculpted PS2 anatomical palm!
    m_palm = MeshData("Palm", material_index=0)
    add_sculpted_ps2_palm(m_palm, r_palm_top, r_palm_bot, r_palm_sides, mirror_x=mirror_x)

    # Elongated low-poly forearm/wrist tucked cleanly into palm Row 3 (~2.3x longer, open end for shader fade-out)
    wu0, wv0, wu1, wv1 = r_wrist[0]
    add_z_tube(
        m_palm,
        rings=[
            (0.320, 0.042, 0.029, 0.002),
            (0.255, 0.040, 0.027, 0.002),
            (0.190, 0.038, 0.024, 0.001),
            (0.118, 0.0365, 0.0205, 0.001),
            (0.054, 0.0368, 0.0182, 0.001),
            (0.038, 0.0360, 0.0175, 0.001),
        ],
        sides=10,
        side_rect=(wu0, wv0, wu1, wv1 - 0.04),
        side_reg=r_wrist[1],
    )

    m_palm.smooth_normals(72.0)
    root = SceneNode("HandLeft" if mirror_x else "HandModular")
    root.add_child(SceneNode("Palm", m_palm))

    n_u0, n_v0, n_u1, n_v1 = r_nails[0]
    n_dw = (n_u1 - n_u0) / 5.0
    s_u0, s_v0, s_u1, s_v1 = r_stumps[0]
    s_dw = (s_u1 - s_u0) / 5.0

    for idx, (fname, ux0, ux1, kpos, ry, lp, ld, rad, fcol) in enumerate(finger_specs):
        if mirror_x:
            kpos = (-kpos[0], kpos[1], kpos[2])
            ry = -ry

        f_rect = (ux0, 0.49, ux1, 0.81)
        f_reg = UVRegion(fname.upper(), f_rect, fcol)
        regions.append(f_reg)

        prox_rect = (ux0, 0.49, ux1, 0.635)
        dist_rect = (ux0, 0.642, ux1, 0.758)
        tip_rect = (ux0 + 0.015, 0.764, ux1 - 0.015, 0.81)

        nail_rect = (n_u0 + idx * n_dw + 0.006, n_v0 + 0.01, n_u0 + (idx + 1) * n_dw - 0.006, n_v1 - 0.01)
        stump_side_rect = (s_u0 + idx * s_dw + 0.005, s_v0 + 0.008, s_u0 + (idx + 1) * s_dw - 0.005, s_v0 + 0.058)
        stump_cap_rect = (s_u0 + idx * s_dw + 0.005, s_v0 + 0.064, s_u0 + (idx + 1) * s_dw - 0.005, s_v1 - 0.008)

        finger_node = SceneNode(f"Finger_{fname}", translation=kpos, rotation_euler=(0.0, ry, 0.0))

        m_prox = MeshData(f"Proximal_{fname}", material_index=0)
        add_z_tube(
            m_prox,
            rings=[
                (0.005, rad * 1.08, rad * 1.04, 0.0),
                (-lp * 0.50, rad * 0.96, rad * 0.94, 0.0),
                (-lp, rad * 0.98, rad * 0.94, 0.0),
            ],
            sides=8,
            side_rect=prox_rect,
            side_reg=f_reg,
        )
        m_prox.smooth_normals(75.0)
        finger_node.add_child(SceneNode(f"Proximal_{fname}", m_prox))

        m_dist = MeshData(f"Distal_{fname}", material_index=0)
        add_z_tube(
            m_dist,
            rings=[
                (0.003, rad * 0.94, rad * 0.92, 0.0),
                (-ld * 0.58, rad * 0.86, rad * 0.82, 0.0),
                (-ld * 0.92, rad * 0.68, rad * 0.60, -rad * 0.05),
                (-ld, rad * 0.36, rad * 0.30, -rad * 0.08),
            ],
            sides=8,
            side_rect=dist_rect,
            side_reg=f_reg,
            cap_end_rect=tip_rect,
            cap_end_reg=f_reg,
        )

        nw = rad * 0.72
        ny = rad * 0.76
        nz_back = -ld * 0.56
        nz_front = -ld * 0.92
        m_dist.add_quad(
            (-nw, ny, nz_front),
            (-nw, ny + 0.001, nz_back),
            ( nw, ny + 0.001, nz_back),
            ( nw, ny, nz_front),
            rect_uv(nail_rect, 0.0, 1.0),
            rect_uv(nail_rect, 0.0, 0.0),
            rect_uv(nail_rect, 1.0, 0.0),
            rect_uv(nail_rect, 1.0, 1.0),
            uv_region=r_nails[1],
        )
        m_dist.smooth_normals(70.0)

        dist_node = SceneNode(f"Distal_{fname}", m_dist, translation=(0.0, 0.0, -lp))
        finger_node.add_child(dist_node)
        root.add_child(finger_node)

        m_stump = MeshData(f"Stump_{fname}", material_index=1)
        add_z_tube(
            m_stump,
            rings=[
                (0.006, rad * 1.02, rad * 0.98, 0.0),
                (-0.008, rad * 0.90, rad * 0.86, 0.0),
            ],
            sides=6,
            side_rect=stump_side_rect,
            side_reg=r_stumps[1],
            cap_end_rect=stump_cap_rect,
            cap_end_reg=r_stumps[1],
        )
        root.add_child(SceneNode(f"Stump_{fname}", m_stump, translation=kpos, rotation_euler=(0.0, ry, 0.0)))

    materials = [
        {"name": "HandSkin", "baseColorFactor": [0.76, 0.62, 0.54, 1.0], "roughnessFactor": 0.82, "metallicFactor": 0.0},
        {"name": "SeveredStump", "baseColorFactor": [0.42, 0.08, 0.09, 1.0], "roughnessFactor": 0.45, "metallicFactor": 0.0},
    ]
    return root, materials, regions


def build_hand_left():
    return build_hand_modular(mirror_x=True)


# ---------------------------------------------------------------------------
# MODEL 3: SEVERED_FINGER
# ---------------------------------------------------------------------------

def build_severed_finger():
    regions: List[UVRegion] = []

    def reg(label, rect, color):
        r = UVRegion(label, rect, color)
        regions.append(r)
        return rect, r

    r_skin = reg("FINGER SKIN (WRAP)", (0.04, 0.04, 0.66, 0.96), (210, 165, 140))
    r_nail = reg("FINGERNAIL", (0.70, 0.04, 0.96, 0.34), (235, 215, 200))
    r_tip = reg("FINGERTIP", (0.70, 0.38, 0.96, 0.62), (195, 150, 128))
    r_base = reg("SEVERED BASE (BONE/FLESH)", (0.70, 0.66, 0.96, 0.96), (160, 44, 48))

    m_finger = MeshData("SeveredFinger", material_index=0)
    rings = [
        ( 0.043, 0.0125, 0.0118,  0.000),
        ( 0.018, 0.0112, 0.0108,  0.002),
        ( 0.002, 0.0120, 0.0112,  0.003),
        (-0.022, 0.0102, 0.0096,  0.001),
        (-0.038, 0.0086, 0.0074, -0.002),
        (-0.043, 0.0046, 0.0038, -0.003),
    ]
    add_z_tube(
        m_finger,
        rings=rings,
        sides=8,
        side_rect=r_skin[0],
        side_reg=r_skin[1],
        cap_start_rect=r_base[0],
        cap_start_reg=r_base[1],
        cap_end_rect=r_tip[0],
        cap_end_reg=r_tip[1],
    )

    m_finger.add_quad(
        (-0.0068, 0.0062, -0.039),
        (-0.0076, 0.0096, -0.024),
        ( 0.0076, 0.0096, -0.024),
        ( 0.0068, 0.0062, -0.039),
        rect_uv(r_nail[0], 0.0, 1.0),
        rect_uv(r_nail[0], 0.0, 0.0),
        rect_uv(r_nail[0], 1.0, 0.0),
        rect_uv(r_nail[0], 1.0, 1.0),
        uv_region=r_nail[1],
    )

    m_finger.smooth_normals(72.0)
    root = SceneNode("SeveredFinger", m_finger)
    materials = [
        {"name": "SeveredFingerSkin", "baseColorFactor": [0.74, 0.58, 0.50, 1.0], "roughnessFactor": 0.78, "metallicFactor": 0.0}
    ]
    return root, materials, regions


# ---------------------------------------------------------------------------
# MODEL 4: FINGER_JAR
# ---------------------------------------------------------------------------

def build_finger_jar():
    regions: List[UVRegion] = []

    def reg(label, rect, color):
        r = UVRegion(label, rect, color)
        regions.append(r)
        return rect, r

    r_glass_outer = reg("MASON GLASS BODY & GRIME", (0.03, 0.03, 0.62, 0.50), (140, 160, 128))
    r_glass_inner = reg("DIRTY GLASS INNER", (0.03, 0.53, 0.62, 0.80), (108, 126, 98))
    r_glass_base = reg("THICK GLASS BASE", (0.03, 0.83, 0.30, 0.97), (95, 112, 88))
    r_lid_top = reg("RUSTED LID TOP (HIDDEN)", (0.65, 0.03, 0.97, 0.44), (140, 112, 86))
    r_lid_rim = reg("RUSTED MASON RING BAND", (0.65, 0.47, 0.97, 0.72), (128, 92, 68))
    r_lid_bot = reg("RING BAND INNER", (0.65, 0.75, 0.97, 0.97), (92, 72, 56))

    sides = 14
    m_jar = MeshData("JarGlass", material_index=0)
    # Classic vintage Mason jar profile: thick base ridge, broad body, high rounded shoulder,
    # and 3 sculpted glass screw-thread ridges circling the wide mouth neck!
    outer_profile = [
        (0.070, 0.000), (0.082, 0.008), (0.080, 0.015), (0.085, 0.022),
        (0.085, 0.138), (0.079, 0.156), (0.066, 0.170),
        # Glass screw-thread ridges on neck
        (0.071, 0.176), (0.066, 0.181),
        (0.072, 0.187), (0.066, 0.192),
        (0.071, 0.198), (0.067, 0.205),
        (0.060, 0.205),
    ]
    add_y_lathe(m_jar, outer_profile, sides=sides, rect=r_glass_outer[0], reg=r_glass_outer[1], flip_normals=True)

    inner_profile = [
        (0.060, 0.205), (0.060, 0.168), (0.076, 0.140), (0.076, 0.016), (0.066, 0.011),
    ]
    add_y_lathe(m_jar, inner_profile, sides=sides, rect=r_glass_inner[0], reg=r_glass_inner[1], flip_normals=True)

    add_y_disk(m_jar, 0.000, 0.070, sides=sides, rect=(0.03, 0.83, 0.16, 0.97), reg=r_glass_base[1], face_up=False)
    add_y_disk(m_jar, 0.011, 0.066, sides=sides, rect=(0.17, 0.83, 0.30, 0.97), reg=r_glass_base[1], face_up=True)

    # Open rusted vintage metal canning ring band sitting around the lower neck threads
    # (open center so severed fingers drop straight into the jar!)
    m_collar = MeshData("JarCollar", material_index=1)
    collar_profile = [
        (0.067, 0.168), (0.074, 0.170), (0.075, 0.180), (0.074, 0.184), (0.068, 0.183),
    ]
    add_y_lathe(m_collar, collar_profile, sides=sides, rect=r_lid_rim[0], reg=r_lid_rim[1], flip_normals=True)

    m_lid = MeshData("JarLid", material_index=1)
    lid_profile = [(0.071, 0.000), (0.071, 0.022), (0.067, 0.025)]
    add_y_lathe(m_lid, lid_profile, sides=sides, rect=r_lid_rim[0], reg=r_lid_rim[1], flip_normals=True)
    add_y_disk(m_lid, 0.025, 0.067, sides=sides, rect=r_lid_top[0], reg=r_lid_top[1], face_up=True)
    add_y_disk(m_lid, 0.000, 0.071, sides=sides, rect=r_lid_bot[0], reg=r_lid_bot[1], face_up=False)

    root = SceneNode("FingerJar")
    root.add_child(SceneNode("Jar_Glass", m_jar))
    root.add_child(SceneNode("Jar_Collar", m_collar))
    root.add_child(SceneNode("Jar_Lid", m_lid, translation=(0.165, 0.0, 0.035), rotation_euler=(0.0, 0.45, 0.0)))

    materials = [
        {"name": "JarGlass", "baseColorFactor": [0.64, 0.68, 0.52, 0.30], "roughnessFactor": 0.28, "metallicFactor": 0.04, "alphaMode": "BLEND"},
        {"name": "JarLidMetal", "baseColorFactor": [0.42, 0.30, 0.22, 1.0], "roughnessFactor": 0.78, "metallicFactor": 0.58},
    ]
    return root, materials, regions


# ---------------------------------------------------------------------------
# MODEL 5: OVERHEAD_LAMP
# ---------------------------------------------------------------------------

def build_overhead_lamp():
    regions: List[UVRegion] = []

    def reg(label, rect, color):
        r = UVRegion(label, rect, color)
        regions.append(r)
        return rect, r

    r_shade_out = reg("LAMP SHADE OUTER", (0.03, 0.03, 0.64, 0.45), (68, 76, 72))
    r_shade_in = reg("LAMP SHADE INNER", (0.03, 0.48, 0.64, 0.78), (196, 186, 162))
    r_cord = reg("CORD & SOCKET", (0.67, 0.03, 0.97, 0.45), (56, 54, 58))
    r_cage = reg("WIRE CAGE", (0.67, 0.48, 0.97, 0.78), (88, 82, 76))
    r_bulb = reg("GLOWING BULB", (0.03, 0.81, 0.97, 0.97), (255, 224, 148))

    m_cord = MeshData("CordAndSocket", material_index=0)
    add_y_lathe(
        m_cord,
        profile=[(0.008, 0.000), (0.008, -0.580), (0.036, -0.585), (0.042, -0.650)],
        sides=8, rect=r_cord[0], reg=r_cord[1], flip_normals=False,
    )

    m_shade = MeshData("Shade", material_index=0)
    add_y_lathe(
        m_shade,
        profile=[(0.042, -0.640), (0.115, -0.680), (0.215, -0.785), (0.222, -0.798)],
        sides=12, rect=r_shade_out[0], reg=r_shade_out[1], flip_normals=False,
    )
    add_y_lathe(
        m_shade,
        profile=[(0.222, -0.798), (0.208, -0.785), (0.108, -0.685), (0.038, -0.650)],
        sides=12, rect=r_shade_in[0], reg=r_shade_in[1], flip_normals=False,
    )

    m_cage = MeshData("WireCage", material_index=0)
    c_u0, c_v0, c_u1, c_v1 = r_cage[0]
    for s_idx in range(4):
        ang = (math.pi * 0.5) * s_idx + math.pi * 0.25
        ca, sa = math.cos(ang), math.sin(ang)
        pts_rib = [
            (ca * 0.175, -0.785, sa * 0.175),
            (ca * 0.125, -0.885, sa * 0.125),
            (ca * 0.045, -0.925, sa * 0.045),
        ]
        tx, tz = -sa * 0.0055, ca * 0.0055
        su0 = c_u0 + (c_u1 - c_u0) * (s_idx / 5.0)
        su1 = c_u0 + (c_u1 - c_u0) * ((s_idx + 0.85) / 5.0)
        for seg in range(len(pts_rib) - 1):
            a, b = pts_rib[seg], pts_rib[seg + 1]
            p0 = (a[0] - tx, a[1], a[2] - tz)
            p1 = (a[0] + tx, a[1], a[2] + tz)
            p2 = (b[0] + tx, b[1], b[2] + tz)
            p3 = (b[0] - tx, b[1], b[2] - tz)
            m_cage.add_quad(
                p0, p1, p2, p3,
                rect_uv((su0, c_v0, su1, c_v1), 0.0, seg * 0.5),
                rect_uv((su0, c_v0, su1, c_v1), 1.0, seg * 0.5),
                rect_uv((su0, c_v0, su1, c_v1), 1.0, (seg + 1) * 0.5),
                rect_uv((su0, c_v0, su1, c_v1), 0.0, (seg + 1) * 0.5),
                uv_region=r_cage[1],
            )
            m_cage.add_quad(
                p0, p3, p2, p1,
                rect_uv((su0, c_v0, su1, c_v1), 0.0, seg * 0.5),
                rect_uv((su0, c_v0, su1, c_v1), 0.0, (seg + 1) * 0.5),
                rect_uv((su0, c_v0, su1, c_v1), 1.0, (seg + 1) * 0.5),
                rect_uv((su0, c_v0, su1, c_v1), 1.0, seg * 0.5),
                uv_region=r_cage[1],
            )

    ring_rect = (c_u0 + (c_u1 - c_u0) * 0.82, c_v0, c_u1, c_v1)
    add_y_lathe(
        m_cage,
        profile=[(0.128, -0.880), (0.128, -0.892), (0.118, -0.892), (0.118, -0.880)],
        sides=12, rect=ring_rect, reg=r_cage[1], flip_normals=False,
    )

    m_bulb = MeshData("Bulb", material_index=1)
    add_y_lathe(
        m_bulb,
        profile=[(0.022, -0.665), (0.038, -0.715), (0.046, -0.765), (0.038, -0.810), (0.015, -0.835), (0.001, -0.840)],
        sides=10, rect=r_bulb[0], reg=r_bulb[1], flip_normals=False,
    )

    root = SceneNode("OverheadLamp")
    root.add_child(SceneNode("CordAndSocket", m_cord))
    root.add_child(SceneNode("Shade", m_shade))
    root.add_child(SceneNode("WireCage", m_cage))
    root.add_child(SceneNode("Bulb", m_bulb))

    materials = [
        {"name": "LampMetal", "baseColorFactor": [0.22, 0.24, 0.22, 1.0], "roughnessFactor": 0.62, "metallicFactor": 0.55},
        {"name": "LampBulb", "baseColorFactor": [1.0, 0.90, 0.62, 1.0], "roughnessFactor": 0.2, "metallicFactor": 0.0, "emissiveFactor": [1.0, 0.84, 0.45]},
    ]
    return root, materials, regions


# ---------------------------------------------------------------------------
# MODEL 6: CLEAVER (Butcher's Chopping Cleaver for Interactive Finger Chops!)
# ---------------------------------------------------------------------------

def build_cleaver():
    regions: List[UVRegion] = []

    def reg(label, rect, color):
        r = UVRegion(label, rect, color)
        regions.append(r)
        return rect, r

    r_blade_l = reg("CLEAVER BLADE LEFT", (0.03, 0.03, 0.97, 0.36), (140, 144, 148))
    r_blade_r = reg("CLEAVER BLADE RIGHT", (0.03, 0.39, 0.97, 0.72), (132, 136, 140))
    r_spine = reg("BLADE SPINE & EDGE", (0.03, 0.75, 0.48, 0.97), (105, 108, 112))
    r_handle = reg("WOOD HANDLE (WRAP)", (0.51, 0.75, 0.82, 0.97), (112, 74, 48))
    r_bolster = reg("METAL BOLSTER & POMMEL", (0.85, 0.75, 0.97, 0.97), (96, 92, 86))

    # Origin (0,0,0) at handle grip center; blade extends forward along -Z!
    # Cutting edge faces DOWN (-Y), thick spine at top (+Y)
    m_blade = MeshData("CleaverBlade", material_index=0)
    z_heel = -0.045
    z_tip = -0.245
    y_spine = 0.036
    y_bevel = -0.044
    y_edge = -0.060
    hw_spine = 0.0042
    hw_bevel = 0.0032
    hw_edge = 0.0005

    # Upper blade body (rectangular heavy slab, spine -> bevel)
    # Left side (-X facing):
    m_blade.add_quad(
        (-hw_spine, y_spine, z_tip), (-hw_bevel, y_bevel, z_tip),
        (-hw_bevel, y_bevel, z_heel), (-hw_spine, y_spine, z_heel),
        rect_uv(r_blade_l[0], 0.0, 0.0), rect_uv(r_blade_l[0], 0.0, 0.80),
        rect_uv(r_blade_l[0], 1.0, 0.80), rect_uv(r_blade_l[0], 1.0, 0.0),
        uv_region=r_blade_l[1],
    )
    # Left sharp bevel strip (bevel -> cutting edge):
    m_blade.add_quad(
        (-hw_bevel, y_bevel, z_tip), (-hw_edge, y_edge, z_tip),
        (-hw_edge, y_edge, z_heel), (-hw_bevel, y_bevel, z_heel),
        rect_uv(r_blade_l[0], 0.0, 0.80), rect_uv(r_blade_l[0], 0.0, 1.0),
        rect_uv(r_blade_l[0], 1.0, 1.0), rect_uv(r_blade_l[0], 1.0, 0.80),
        uv_region=r_blade_l[1],
    )

    # Right side (+X facing):
    m_blade.add_quad(
        (hw_spine, y_spine, z_heel), (hw_bevel, y_bevel, z_heel),
        (hw_bevel, y_bevel, z_tip), (hw_spine, y_spine, z_tip),
        rect_uv(r_blade_r[0], 0.0, 0.0), rect_uv(r_blade_r[0], 0.0, 0.80),
        rect_uv(r_blade_r[0], 1.0, 0.80), rect_uv(r_blade_r[0], 1.0, 0.0),
        uv_region=r_blade_r[1],
    )
    # Right sharp bevel strip:
    m_blade.add_quad(
        (hw_bevel, y_bevel, z_heel), (hw_edge, y_edge, z_heel),
        (hw_edge, y_edge, z_tip), (hw_bevel, y_bevel, z_tip),
        rect_uv(r_blade_r[0], 0.0, 0.80), rect_uv(r_blade_r[0], 0.0, 1.0),
        rect_uv(r_blade_r[0], 1.0, 1.0), rect_uv(r_blade_r[0], 1.0, 0.80),
        uv_region=r_blade_r[1],
    )

    # Spine (+Y), Tip (-Z), Heel (+Z), and thin Edge (-Y) packed cleanly in r_spine
    su0, sv0, su1, sv1 = r_spine[0]
    sv_m = (sv0 + sv1) * 0.5
    su_m = (su0 + su1) * 0.5
    # Spine top (+Y)
    m_blade.add_quad(
        (-hw_spine, y_spine, z_tip), (-hw_spine, y_spine, z_heel),
        ( hw_spine, y_spine, z_heel), ( hw_spine, y_spine, z_tip),
        rect_uv((su0, sv0, su1, sv0 + 0.05), 0.0, 0.0), rect_uv((su0, sv0, su1, sv0 + 0.05), 1.0, 0.0),
        rect_uv((su0, sv0, su1, sv0 + 0.05), 1.0, 1.0), rect_uv((su0, sv0, su1, sv0 + 0.05), 0.0, 1.0),
        uv_region=r_spine[1],
    )
    # Front tip (-Z)
    m_blade.add_quad(
        (hw_spine, y_spine, z_tip), (hw_bevel, y_bevel, z_tip),
        (-hw_bevel, y_bevel, z_tip), (-hw_spine, y_spine, z_tip),
        rect_uv((su0, sv0 + 0.06, su_m - 0.01, sv1 - 0.05), 0.0, 0.0),
        rect_uv((su0, sv0 + 0.06, su_m - 0.01, sv1 - 0.05), 0.0, 1.0),
        rect_uv((su0, sv0 + 0.06, su_m - 0.01, sv1 - 0.05), 1.0, 1.0),
        rect_uv((su0, sv0 + 0.06, su_m - 0.01, sv1 - 0.05), 1.0, 0.0),
        uv_region=r_spine[1],
    )
    # Heel back (+Z)
    m_blade.add_quad(
        (-hw_spine, y_spine, z_heel), (-hw_bevel, y_bevel, z_heel),
        (hw_bevel, y_bevel, z_heel), (hw_spine, y_spine, z_heel),
        rect_uv((su_m + 0.01, sv0 + 0.06, su1, sv1 - 0.05), 0.0, 0.0),
        rect_uv((su_m + 0.01, sv0 + 0.06, su1, sv1 - 0.05), 0.0, 1.0),
        rect_uv((su_m + 0.01, sv0 + 0.06, su1, sv1 - 0.05), 1.0, 1.0),
        rect_uv((su_m + 0.01, sv0 + 0.06, su1, sv1 - 0.05), 1.0, 0.0),
        uv_region=r_spine[1],
    )
    # Bottom edge cap (-Y)
    m_blade.add_quad(
        (-hw_edge, y_edge, z_heel), (-hw_edge, y_edge, z_tip),
        ( hw_edge, y_edge, z_tip), ( hw_edge, y_edge, z_heel),
        rect_uv((su0, sv1 - 0.04, su1, sv1), 0.0, 0.0), rect_uv((su0, sv1 - 0.04, su1, sv1), 1.0, 0.0),
        rect_uv((su0, sv1 - 0.04, su1, sv1), 1.0, 1.0), rect_uv((su0, sv1 - 0.04, su1, sv1), 0.0, 1.0),
        uv_region=r_spine[1],
    )

    # Metal bolster collar + wooden grip handle
    m_handle = MeshData("CleaverHandle", material_index=0)
    bu0, bv0, bu1, bv1 = r_bolster[0]
    add_z_tube(
        m_handle,
        rings=[(-0.025, 0.012, 0.018, 0.015), (-0.048, 0.010, 0.017, 0.015)],
        sides=8,
        side_rect=(bu0, bv0, bu1, (bv0 + bv1) * 0.5 - 0.005),
        side_reg=r_bolster[1],
    )
    add_z_tube(
        m_handle,
        rings=[
            ( 0.095, 0.014, 0.020, 0.012),
            ( 0.045, 0.015, 0.021, 0.014),
            (-0.025, 0.012, 0.018, 0.015),
        ],
        sides=8,
        side_rect=r_handle[0],
        side_reg=r_handle[1],
        cap_start_rect=(bu0, (bv0 + bv1) * 0.5 + 0.005, bu1, bv1),
        cap_start_reg=r_bolster[1],
    )

    root = SceneNode("Cleaver")
    root.add_child(SceneNode("CleaverBlade", m_blade))
    root.add_child(SceneNode("CleaverHandle", m_handle))

    materials = [
        {"name": "CleaverMat", "baseColorFactor": [0.72, 0.72, 0.74, 1.0], "roughnessFactor": 0.58, "metallicFactor": 0.45}
    ]
    return root, materials, regions


# ---------------------------------------------------------------------------
# MODEL 7: CHOPPING_BLOCK (Raised Butcher's Chopping Slab + Iron Bands)
# ---------------------------------------------------------------------------

def build_chopping_block():
    regions: List[UVRegion] = []

    def reg(label, rect, color):
        r = UVRegion(label, rect, color)
        regions.append(r)
        return rect, r

    r_top = reg("CHOPPING BLOCK TOP (HERO)", (0.03, 0.03, 0.97, 0.54), (146, 102, 68))
    r_side_fb = reg("SIDE WOOD FRONT / BACK", (0.03, 0.57, 0.60, 0.74), (112, 74, 48))
    r_side_lr = reg("SIDE WOOD LEFT / RIGHT", (0.63, 0.57, 0.97, 0.74), (104, 68, 44))
    r_iron = reg("IRON STRAPS & RIVETS", (0.03, 0.77, 0.60, 0.97), (76, 78, 82))
    r_under = reg("UNDERSIDE", (0.63, 0.77, 0.97, 0.97), (64, 44, 30))

    # Main heavy butcher block slab (0.34m wide x 0.25m deep x 0.036m tall, beveled top lip)
    m_slab = MeshData("ChoppingSlab", material_index=0)
    add_tapered_box(
        m_slab,
        -0.170, 0.170, -0.125, 0.125, 0.000,
        -0.164, 0.164, -0.119, 0.119, 0.036,
        face_rects={
            "top": r_top,
            "bottom": r_under,
            "front": ((0.03, 0.57, 0.31, 0.74), r_side_fb[1]),
            "back": ((0.32, 0.57, 0.60, 0.74), r_side_fb[1]),
            "left": ((0.63, 0.57, 0.795, 0.74), r_side_lr[1]),
            "right": ((0.805, 0.57, 0.97, 0.74), r_side_lr[1]),
        },
    )

    # Perimeter iron reinforcement band hugging the middle of the block
    m_iron = MeshData("IronBand", material_index=0)
    iu0, iv0, iu1, iv1 = r_iron[0]
    idw = (iu1 - iu0) / 4.0
    add_box(
        m_iron, 0.0, 0.017, 0.0, 0.346, 0.014, 0.256,
        face_rects={
            "front": ((iu0, iv0, iu0 + idw, iv1), r_iron[1]),
            "back": ((iu0 + idw, iv0, iu0 + 2 * idw, iv1), r_iron[1]),
            "left": ((iu0 + 2 * idw, iv0, iu0 + 3 * idw, iv1), r_iron[1]),
            "right": ((iu0 + 3 * idw, iv0, iu1, iv1), r_iron[1]),
            "top": ((iu0, iv0, iu0 + idw, iv0 + 0.04), r_iron[1]),
        },
        skip_faces={"bottom"},
    )

    root = SceneNode("ChoppingBlock")
    root.add_child(SceneNode("ChoppingSlab", m_slab))
    root.add_child(SceneNode("IronBand", m_iron))

    materials = [
        {"name": "ChoppingBlockWood", "baseColorFactor": [0.46, 0.31, 0.20, 1.0], "roughnessFactor": 0.86, "metallicFactor": 0.0}
    ]
    return root, materials, regions


# ---------------------------------------------------------------------------
# MODEL 8: JEWELRY_BOX (Ornate Heirloom Ring Chest with Hinged Lid + Velvet Slots)
# ---------------------------------------------------------------------------

def build_jewelry_box():
    regions: List[UVRegion] = []

    def reg(label, rect, color):
        r = UVRegion(label, rect, color)
        regions.append(r)
        return rect, r

    r_wood_out = reg("CHEST WOOD EXTERIOR", (0.03, 0.03, 0.48, 0.46), (92, 46, 32))
    r_wood_lid = reg("LID TOP & BEVEL", (0.52, 0.03, 0.97, 0.46), (108, 56, 38))
    r_velvet = reg("CRIMSON VELVET CUSHION", (0.03, 0.50, 0.48, 0.97), (138, 28, 38))
    r_brass = reg("BRASS CLASP & TRIM", (0.52, 0.50, 0.97, 0.74), (206, 168, 86))
    r_silk = reg("INNER LID LINING", (0.52, 0.77, 0.97, 0.97), (186, 152, 126))

    all_wood = {k: r_wood_out for k in ("top", "bottom", "front", "back", "left", "right")}
    all_lid = {k: r_wood_lid for k in ("top", "bottom", "front", "back", "left", "right")}
    all_lid["bottom"] = r_silk
    all_brass = {k: r_brass for k in ("top", "bottom", "front", "back", "left", "right")}
    all_velvet = {k: r_velvet for k in ("top", "bottom", "front", "back", "left", "right")}

    m_base = MeshData("BoxBase", material_index=0)
    # 4 sturdy little corner feet + beveled lower plinth
    for sx in (-1.0, 1.0):
        for sz in (-1.0, 1.0):
            add_box(m_base, sx * 0.072, 0.004, sz * 0.050, 0.022, 0.008, 0.022, all_brass)

    # Lower molded base skirt
    add_tapered_box(
        m_base,
        -0.088, 0.088, -0.065, 0.065, 0.006,
        -0.082, 0.082, -0.060, 0.060, 0.014,
        all_wood,
    )
    # Bottom floor slab
    add_box(m_base, 0.0, 0.016, 0.0, 0.160, 0.008, 0.116, all_wood)
    # 4 hollow chest walls (y = 0.014 .. 0.044)
    add_box(m_base, 0.0, 0.029,  0.054, 0.164, 0.030, 0.012, all_wood)  # Front
    add_box(m_base, 0.0, 0.029, -0.054, 0.164, 0.030, 0.012, all_wood)  # Back
    add_box(m_base, -0.076, 0.029, 0.0, 0.012, 0.030, 0.096, all_wood)  # Left
    add_box(m_base,  0.076, 0.029, 0.0, 0.012, 0.030, 0.096, all_wood)  # Right

    # Ornate front brass escutcheon lock plate + corner trims
    m_brass = MeshData("BoxBrass", material_index=1)
    add_box(m_brass, 0.0, 0.032, 0.062, 0.034, 0.018, 0.005, all_brass)
    add_box(m_brass, 0.0, 0.038, 0.064, 0.012, 0.010, 0.004, all_brass)
    for sx in (-1.0, 1.0):
        for sz in (-1.0, 1.0):
            add_box(m_brass, sx * 0.081, 0.029, sz * 0.059, 0.012, 0.031, 0.012, all_brass)

    # Slotted plush velvet ring cushion inside the base (3 horizontal padded rolls -> 2 crisp ring grooves!)
    m_cushion = MeshData("BoxCushion", material_index=2)
    add_box(m_cushion, 0.0, 0.022, 0.0, 0.140, 0.010, 0.096, all_velvet)
    for zc in (-0.030, 0.0, 0.030):
        add_tapered_box(
            m_cushion,
            -0.069, 0.069, zc - 0.013, zc + 0.013, 0.024,
            -0.067, 0.067, zc - 0.009, zc + 0.009, 0.036,
            all_velvet,
        )
    m_cushion.smooth_normals(65.0)

    # Hinged Domed Lid (origin at rear hinge (0.0, 0.044, -0.060) so rotation.x opens cleanly!)
    m_lid = MeshData("BoxLid", material_index=0)
    # Lid rim frame sitting from z = 0.0 .. +0.120 in lid-local space
    add_box(m_lid, 0.0, 0.006, 0.060, 0.168, 0.012, 0.122, all_lid)
    # Beveled domed crown
    add_tapered_box(
        m_lid,
        -0.084, 0.084, 0.000, 0.120, 0.012,
        -0.068, 0.068, 0.014, 0.106, 0.026,
        all_lid,
    )
    # Recessed inner silk cushion panel on underside of lid
    m_lid_silk = MeshData("BoxLidSilk", material_index=3)
    add_box(m_lid_silk, 0.0, 0.0005, 0.060, 0.138, 0.002, 0.094, {k: r_silk for k in ("top", "bottom", "front", "back", "left", "right")})

    # Brass clasp lip & decorative top filigree strip on the lid
    m_lid_brass = MeshData("BoxLidBrass", material_index=1)
    add_box(m_lid_brass, 0.0, 0.004, 0.122, 0.022, 0.012, 0.005, all_brass)
    add_box(m_lid_brass, 0.0, 0.027, 0.060, 0.056, 0.003, 0.024, all_brass)
    for sx in (-1.0, 1.0):
        add_box(m_lid_brass, sx * 0.083, 0.006, 0.060, 0.006, 0.013, 0.123, all_brass)

    root = SceneNode("JewelryBox")
    base_node = SceneNode("Box_Base", m_base)
    base_node.add_child(SceneNode("Box_Brass", m_brass))
    base_node.add_child(SceneNode("Box_Cushion", m_cushion))
    root.add_child(base_node)

    lid_pivot = SceneNode("Box_Lid", m_lid, translation=(0.0, 0.044, -0.060))
    lid_pivot.add_child(SceneNode("Box_Lid_Silk", m_lid_silk))
    lid_pivot.add_child(SceneNode("Box_Lid_Brass", m_lid_brass))
    root.add_child(lid_pivot)

    materials = [
        {"name": "ChestWood", "baseColorFactor": [0.36, 0.18, 0.12, 1.0], "roughnessFactor": 0.72, "metallicFactor": 0.04},
        {"name": "ChestBrass", "baseColorFactor": [0.78, 0.62, 0.28, 1.0], "roughnessFactor": 0.36, "metallicFactor": 0.76},
        {"name": "ChestVelvet", "baseColorFactor": [0.42, 0.06, 0.09, 1.0], "roughnessFactor": 0.96, "metallicFactor": 0.0},
        {"name": "ChestSilk", "baseColorFactor": [0.76, 0.66, 0.56, 1.0], "roughnessFactor": 0.80, "metallicFactor": 0.0},
    ]
    return root, materials, regions


# ---------------------------------------------------------------------------
# MODEL 9: LUCKY_RING (Ornate Golden Signet Ring — fits around Thumb along -Z)
# ---------------------------------------------------------------------------

def build_lucky_ring():
    regions: List[UVRegion] = []

    def reg(label, rect, color):
        r = UVRegion(label, rect, color)
        regions.append(r)
        return rect, r

    r_band = reg("GOLD BAND (WRAP)", (0.03, 0.03, 0.62, 0.58), (235, 192, 74))
    r_bezel = reg("SIGNET BEZEL & CREST", (0.65, 0.03, 0.97, 0.58), (245, 208, 96))
    r_gem = reg("LUCKY EYE GEM", (0.03, 0.62, 0.97, 0.97), (255, 224, 118))

    m_gold = MeshData("RingGold", material_index=0)
    # 14-sided torus band lying in the XY plane (hole runs along Z axis so it slips cleanly over a finger!)
    major_sides = 14
    minor_sides = 6
    r_major = 0.0172  # Inner radius ~0.0144 (fits neatly over Thumb radius 0.0135!), outer ~0.020
    r_minor_r = 0.0028
    r_minor_z = 0.0046

    rings_pts = []
    for i in range(major_sides):
        theta = (2.0 * math.pi * i) / major_sides
        ct, st = math.cos(theta), math.sin(theta)
        # Slightly thicken the top signet shoulder (+Y)
        shoulder = 1.0 + 0.42 * max(0.0, st)
        loop = []
        for j in range(minor_sides):
            phi = (2.0 * math.pi * j) / minor_sides
            cp, sp = math.cos(phi), math.sin(phi)
            rr = r_major + cp * r_minor_r * shoulder
            zz = sp * r_minor_z * shoulder
            loop.append((ct * rr, st * rr, zz))
        rings_pts.append(loop)

    for i in range(major_sides):
        ni = (i + 1) % major_sides
        u0, u1 = i / major_sides, (i + 1) / major_sides
        for j in range(minor_sides):
            nj = (j + 1) % minor_sides
            v0, v1 = j / minor_sides, (j + 1) / minor_sides
            m_gold.add_quad(
                rings_pts[i][j], rings_pts[ni][j], rings_pts[ni][nj], rings_pts[i][nj],
                rect_uv(r_band[0], u0, v0), rect_uv(r_band[0], u1, v0),
                rect_uv(r_band[0], u1, v1), rect_uv(r_band[0], u0, v1),
                uv_region=r_band[1],
            )

    # Raised octagonal-feel golden signet bezel atop +Y
    all_bezel = {k: r_bezel for k in ("top", "bottom", "front", "back", "left", "right")}
    add_tapered_box(
        m_gold,
        -0.0085, 0.0085, -0.0085, 0.0085, 0.0175,
        -0.0068, 0.0068, -0.0068, 0.0068, 0.0242,
        all_bezel,
    )
    m_gold.smooth_normals(68.0)

    # Gleaming faceted fortune gem inset atop the bezel
    m_gem = MeshData("RingGem", material_index=1)
    all_gem = {k: r_gem for k in ("top", "bottom", "front", "back", "left", "right")}
    add_tapered_box(
        m_gem,
        -0.0052, 0.0052, -0.0052, 0.0052, 0.0238,
        -0.0028, 0.0028, -0.0028, 0.0028, 0.0272,
        all_gem,
    )

    root = SceneNode("LuckyRing")
    root.add_child(SceneNode("Ring_Band", m_gold))
    root.add_child(SceneNode("Ring_Gem", m_gem))

    materials = [
        {"name": "LuckyGold", "baseColorFactor": [0.96, 0.78, 0.28, 1.0], "roughnessFactor": 0.28, "metallicFactor": 0.88, "emissiveFactor": [0.42, 0.40, 0.34]},
        {"name": "LuckyGem", "baseColorFactor": [1.0, 0.90, 0.45, 1.0], "roughnessFactor": 0.16, "metallicFactor": 0.20, "emissiveFactor": [0.85, 0.80, 0.65]},
    ]
    return root, materials, regions


# ---------------------------------------------------------------------------
# MODELS 10-12: DIEGETIC 3D RPS TOTEM ICONS (Rock, Paper, Scissors)
# ---------------------------------------------------------------------------

def build_rps_icon_rock():
    regions: List[UVRegion] = []
    r_stone = UVRegion("CRAGGY STONE ROCK", (0.04, 0.04, 0.96, 0.96), (178, 162, 134))
    regions.append(r_stone)

    m_rock = MeshData("RockTotem", material_index=0)
    # Chunky faceted PSX craggy boulder built from stacked asymmetric octagons
    rings = [
        (-0.022, 0.006, 0.006, 0.000),
        (-0.015, 0.021, 0.018, -0.002),
        (-0.002, 0.026, 0.024,  0.001),
        ( 0.012, 0.022, 0.020,  0.002),
        ( 0.022, 0.010, 0.009, -0.001),
    ]
    sides = 7
    ring_pts = []
    for ri, (y, rx, rz, xoff) in enumerate(rings):
        pts = []
        for i in range(sides):
            ang = (2.0 * math.pi * i) / sides + ri * 0.24
            jitter = 1.0 + 0.14 * math.sin(i * 2.7 + ri * 1.9)
            pts.append((math.cos(ang) * rx * jitter + xoff, y, math.sin(ang) * rz * jitter))
        ring_pts.append(pts)

    for ri in range(len(rings) - 1):
        v0, v1 = ri / (len(rings) - 1), (ri + 1) / (len(rings) - 1)
        for i in range(sides):
            ni = (i + 1) % sides
            u0, u1 = i / sides, (i + 1) / sides
            m_rock.add_quad(
                ring_pts[ri][i], ring_pts[ri][ni], ring_pts[ri + 1][ni], ring_pts[ri + 1][i],
                rect_uv(r_stone.rect, u0, v0), rect_uv(r_stone.rect, u1, v0),
                rect_uv(r_stone.rect, u1, v1), rect_uv(r_stone.rect, u0, v1),
                uv_region=r_stone,
            )
    # Cap top & bottom
    bot_c = (0.0, -0.025, 0.0)
    top_c = (0.0,  0.026, 0.0)
    for i in range(sides):
        ni = (i + 1) % sides
        m_rock.add_tri(bot_c, ring_pts[0][ni], ring_pts[0][i], rect_uv(r_stone.rect, 0.5, 0.05), rect_uv(r_stone.rect, 0.6, 0.15), rect_uv(r_stone.rect, 0.4, 0.15), uv_region=r_stone)
        m_rock.add_tri(top_c, ring_pts[-1][i], ring_pts[-1][ni], rect_uv(r_stone.rect, 0.5, 0.95), rect_uv(r_stone.rect, 0.4, 0.85), rect_uv(r_stone.rect, 0.6, 0.85), uv_region=r_stone)

    root = SceneNode("RPSIconRock")
    root.add_child(SceneNode("Rock_Mesh", m_rock))
    materials = [
        {"name": "RockTotemMat", "baseColorFactor": [0.80, 0.72, 0.56, 1.0], "roughnessFactor": 0.78, "metallicFactor": 0.12, "emissiveFactor": [0.46, 0.44, 0.40]},
    ]
    return root, materials, regions


def build_rps_icon_paper():
    regions: List[UVRegion] = []
    r_page = UVRegion("PARCHMENT SCROLL SHEET", (0.04, 0.04, 0.68, 0.96), (234, 218, 184))
    r_seal = UVRegion("CRIMSON WAX SEAL", (0.72, 0.04, 0.96, 0.96), (176, 42, 46))
    regions.extend([r_page, r_seal])

    m_paper = MeshData("PaperTotem", material_index=0)
    # Gently S-curved vertical parchment sheet with CONTINUOUS V mapping (0.0 top -> 1.0 bottom)
    # so the full occult parchment sigil & tally marks map 1-to-1 cleanly across the scroll!
    segs_y = 6
    w = 0.046
    h = 0.056
    thick = 0.0036
    u0, v0_all, u1, v1_all = r_page.rect
    edge_rect = (u0, v0_all, u0 + 0.08, v0_all + 0.08)
    for s in range(segs_y):
        t0, t1 = s / segs_y, (s + 1) / segs_y
        y0, y1 = -h * 0.5 + t0 * h, -h * 0.5 + t1 * h
        z0 = math.sin(t0 * math.pi * 1.45) * 0.0055
        z1 = math.sin(t1 * math.pi * 1.45) * 0.0055
        # Top of sheet (t=1) maps to v0_all, bottom (t=0) maps to v1_all!
        va = v1_all + (v0_all - v1_all) * t1
        vb = v1_all + (v0_all - v1_all) * t0
        seg_rect = (u0, va, u1, vb)
        seg_faces = {
            "front": (seg_rect, r_page),
            "back": (seg_rect, r_page),
            "top": (edge_rect, r_page),
            "bottom": (edge_rect, r_page),
            "left": (edge_rect, r_page),
            "right": (edge_rect, r_page),
        }
        add_tapered_box(
            m_paper,
            -w * 0.5, w * 0.5, z0 - thick * 0.5, z0 + thick * 0.5, y0,
            -w * 0.5, w * 0.5, z1 - thick * 0.5, z1 + thick * 0.5, y1,
            seg_faces,
        )
    # Curled top & bottom scroll dowels using top/bottom strips of parchment
    top_dowel = {k: ((u0, v0_all, u1, v0_all + 0.12), r_page) for k in ("top", "bottom", "front", "back", "left", "right")}
    bot_dowel = {k: ((u0, v1_all - 0.12, u1, v1_all), r_page) for k in ("top", "bottom", "front", "back", "left", "right")}
    add_box(m_paper, 0.0,  h * 0.5 + 0.002, math.sin(1.45 * math.pi) * 0.0055, w + 0.008, 0.007, 0.008, top_dowel)
    add_box(m_paper, 0.0, -h * 0.5 - 0.002, 0.0, w + 0.008, 0.007, 0.008, bot_dowel)

    # Raised crimson wax seal stamp near bottom-right of the front face so it doesn't cover the center sigil!
    m_seal = MeshData("PaperSeal", material_index=1)
    seal_center_rect = (0.72, 0.30, 0.96, 0.66)
    all_seal = {k: (seal_center_rect, r_seal) for k in ("top", "bottom", "front", "back", "left", "right")}
    add_box(m_seal, 0.011, -0.014, 0.0068, 0.014, 0.014, 0.0045, all_seal)

    root = SceneNode("RPSIconPaper")
    root.add_child(SceneNode("Paper_Sheet", m_paper))
    root.add_child(SceneNode("Paper_Seal", m_seal))
    materials = [
        {"name": "PaperTotemMat", "baseColorFactor": [0.95, 0.88, 0.72, 1.0], "roughnessFactor": 0.82, "metallicFactor": 0.02, "emissiveFactor": [0.44, 0.42, 0.38]},
        {"name": "PaperSealMat", "baseColorFactor": [0.76, 0.16, 0.18, 1.0], "roughnessFactor": 0.55, "metallicFactor": 0.08, "emissiveFactor": [0.42, 0.36, 0.36]},
    ]
    return root, materials, regions


def build_rps_icon_scissors():
    regions: List[UVRegion] = []
    r_blade = UVRegion("STEEL SHEAR BLADES", (0.04, 0.04, 0.54, 0.96), (204, 212, 222))
    r_handle = UVRegion("BRASS HANDLES & PIVOT", (0.58, 0.04, 0.96, 0.96), (214, 174, 84))
    regions.extend([r_blade, r_handle])

    all_blade = {k: (r_blade.rect, r_blade) for k in ("top", "bottom", "front", "back", "left", "right")}
    all_handle = {k: (r_handle.rect, r_handle) for k in ("top", "bottom", "front", "back", "left", "right")}

    def make_half(side: float):
        m_b = MeshData(f"ShearBlade_{'L' if side < 0 else 'R'}", material_index=0)
        # Tapered sharp blade extending upward (+Y)
        add_tapered_box(
            m_b,
            -0.0045, 0.0045, -0.0022, 0.0022, -0.004,
            -0.0014, 0.0014, -0.0014, 0.0014,  0.032,
            all_blade,
        )
        # Brass finger-loop handle below pivot (-Y) built as a chunky rectangular ring
        m_h = MeshData(f"ShearHandle_{'L' if side < 0 else 'R'}", material_index=1)
        add_box(m_h, 0.0, -0.008, 0.0, 0.006, 0.010, 0.0045, all_handle)
        add_box(m_h, -0.007, -0.019, 0.0, 0.004, 0.016, 0.0045, all_handle)
        add_box(m_h,  0.007, -0.019, 0.0, 0.004, 0.016, 0.0045, all_handle)
        add_box(m_h,  0.0,   -0.012, 0.0, 0.018, 0.004, 0.0045, all_handle)
        add_box(m_h,  0.0,   -0.026, 0.0, 0.018, 0.004, 0.0045, all_handle)
        half = SceneNode(
            f"ShearHalf_{'L' if side < 0 else 'R'}",
            m_b,
            translation=(0.0, 0.0, side * 0.0024),
            rotation_euler=(0.0, 0.0, side * 0.36),
        )
        half.add_child(SceneNode(f"ShearHandle_{'L' if side < 0 else 'R'}", m_h))
        return half

    m_pivot = MeshData("ShearPivot", material_index=1)
    add_box(m_pivot, 0.0, 0.0, 0.0, 0.007, 0.007, 0.010, all_handle)

    root = SceneNode("RPSIconScissors")
    root.add_child(make_half(-1.0))
    root.add_child(make_half(1.0))
    root.add_child(SceneNode("Shear_Pivot", m_pivot))
    materials = [
        {"name": "ScissorsBladeMat", "baseColorFactor": [0.88, 0.90, 0.94, 1.0], "roughnessFactor": 0.32, "metallicFactor": 0.82, "emissiveFactor": [0.46, 0.46, 0.48]},
        {"name": "ScissorsBrassMat", "baseColorFactor": [0.90, 0.72, 0.30, 1.0], "roughnessFactor": 0.38, "metallicFactor": 0.76, "emissiveFactor": [0.46, 0.44, 0.38]},
    ]
    return root, materials, regions


# ---------------------------------------------------------------------------
# GLB 2.0 & OBJ & UV PNG Exporters
# ---------------------------------------------------------------------------

def export_glb(root: SceneNode, materials: List[dict], out_path: Path):
    nodes_json = []
    meshes_json = []
    accessors_json = []
    buffer_views_json = []
    bin_blob = bytearray()

    def append_bytes(raw: bytes, target: Optional[int] = None) -> int:
        while len(bin_blob) % 4 != 0:
            bin_blob.append(0)
        offset = len(bin_blob)
        bin_blob.extend(raw)
        bv = {"buffer": 0, "byteOffset": offset, "byteLength": len(raw)}
        if target is not None:
            bv["target"] = target
        bv_idx = len(buffer_views_json)
        buffer_views_json.append(bv)
        return bv_idx

    def add_mesh(m: MeshData) -> int:
        pos_bytes = bytearray()
        min_p = [1e9, 1e9, 1e9]
        max_p = [-1e9, -1e9, -1e9]
        for (x, y, z) in m.positions:
            pos_bytes.extend(struct.pack("<fff", x, y, z))
            min_p[0] = min(min_p[0], x); max_p[0] = max(max_p[0], x)
            min_p[1] = min(min_p[1], y); max_p[1] = max(max_p[1], y)
            min_p[2] = min(min_p[2], z); max_p[2] = max(max_p[2], z)
        pos_bv = append_bytes(bytes(pos_bytes), target=34962)
        pos_acc = len(accessors_json)
        accessors_json.append({
            "bufferView": pos_bv, "componentType": 5126, "count": len(m.positions),
            "type": "VEC3", "min": [round(v, 6) for v in min_p], "max": [round(v, 6) for v in max_p],
        })

        nrm_bytes = bytearray()
        for (x, y, z) in m.normals:
            nrm_bytes.extend(struct.pack("<fff", x, y, z))
        nrm_bv = append_bytes(bytes(nrm_bytes), target=34962)
        nrm_acc = len(accessors_json)
        accessors_json.append({"bufferView": nrm_bv, "componentType": 5126, "count": len(m.normals), "type": "VEC3"})

        uv_bytes = bytearray()
        for (u, v) in m.uvs:
            uv_bytes.extend(struct.pack("<ff", u, v))
        uv_bv = append_bytes(bytes(uv_bytes), target=34962)
        uv_acc = len(accessors_json)
        accessors_json.append({"bufferView": uv_bv, "componentType": 5126, "count": len(m.uvs), "type": "VEC2"})

        idx_bytes = bytearray()
        for idx in m.indices:
            idx_bytes.extend(struct.pack("<H", idx))
        idx_bv = append_bytes(bytes(idx_bytes), target=34963)
        idx_acc = len(accessors_json)
        accessors_json.append({"bufferView": idx_bv, "componentType": 5123, "count": len(m.indices), "type": "SCALAR"})

        mesh_idx = len(meshes_json)
        meshes_json.append({
            "name": m.name,
            "primitives": [{"attributes": {"POSITION": pos_acc, "NORMAL": nrm_acc, "TEXCOORD_0": uv_acc}, "indices": idx_acc, "material": m.material_index}],
        })
        return mesh_idx

    def visit(node: SceneNode) -> int:
        idx = len(nodes_json)
        entry = {"name": node.name}
        nodes_json.append(entry)
        if node.translation != (0.0, 0.0, 0.0):
            entry["translation"] = [round(v, 6) for v in node.translation]
        if node.rotation_euler != (0.0, 0.0, 0.0):
            entry["rotation"] = [round(v, 6) for v in euler_xyz_to_quat(*node.rotation_euler)]
        if node.scale != (1.0, 1.0, 1.0):
            entry["scale"] = [round(v, 6) for v in node.scale]
        if node.mesh is not None and len(node.mesh.positions) > 0:
            entry["mesh"] = add_mesh(node.mesh)
        if node.children:
            entry["children"] = [visit(ch) for ch in node.children]
        return idx

    root_idx = visit(root)
    gltf_materials = []
    for mat in materials:
        gm = {
            "name": mat["name"],
            "pbrMetallicRoughness": {
                "baseColorFactor": mat.get("baseColorFactor", [0.8, 0.8, 0.8, 1.0]),
                "roughnessFactor": mat.get("roughnessFactor", 0.85),
                "metallicFactor": mat.get("metallicFactor", 0.0),
            },
            "doubleSided": True,
        }
        if "alphaMode" in mat:
            gm["alphaMode"] = mat["alphaMode"]
        if "emissiveFactor" in mat:
            gm["emissiveFactor"] = mat["emissiveFactor"]
        gltf_materials.append(gm)

    while len(bin_blob) % 4 != 0:
        bin_blob.append(0)

    gltf = {
        "asset": {"version": "2.0", "generator": "Chopping Block PSX/PS2 Asset Generator"},
        "scene": 0,
        "scenes": [{"name": root.name, "nodes": [root_idx]}],
        "nodes": nodes_json, "meshes": meshes_json, "materials": gltf_materials,
        "accessors": accessors_json, "bufferViews": buffer_views_json,
        "buffers": [{"byteLength": len(bin_blob)}],
    }

    json_bytes = json.dumps(gltf, separators=(",", ":")).encode("utf-8")
    while len(json_bytes) % 4 != 0:
        json_bytes += b" "

    total_length = 12 + 8 + len(json_bytes) + 8 + len(bin_blob)
    header = struct.pack("<III", 0x46546C67, 2, total_length)
    json_chunk = struct.pack("<II", len(json_bytes), 0x4E4F534A) + json_bytes
    bin_chunk = struct.pack("<II", len(bin_blob), 0x004E4942) + bytes(bin_blob)

    out_path.parent.mkdir(parents=True, exist_ok=True)
    with open(out_path, "wb") as f:
        f.write(header + json_chunk + bin_chunk)


def transform_point(p, translation, rot_euler, scale):
    x, y, z = p[0] * scale[0], p[1] * scale[1], p[2] * scale[2]
    q = rot_z(rot_y(rot_x((x, y, z), rot_euler[0]), rot_euler[1]), rot_euler[2])
    return v_add(q, translation)


def transform_normal(n, rot_euler):
    q = rot_z(rot_y(rot_x(n, rot_euler[0]), rot_euler[1]), rot_euler[2])
    return v_norm(q)


def export_obj(root: SceneNode, out_path: Path):
    lines = ["# CHOPPING BLOCK - Low-Poly PSX/PS2 Model", f"# Root: {root.name}"]
    v_offset = vt_offset = vn_offset = 1

    def walk(node: SceneNode, parent_xforms: List[Tuple]):
        nonlocal v_offset, vt_offset, vn_offset
        chain = parent_xforms + [(node.translation, node.rotation_euler, node.scale)]
        if node.mesh is not None and len(node.mesh.positions) > 0:
            lines.append(f"o {node.name}")
            for p in node.mesh.positions:
                wp = p
                for (t, r, s) in reversed(chain):
                    wp = transform_point(wp, t, r, s)
                lines.append(f"v {wp[0]:.6f} {wp[1]:.6f} {wp[2]:.6f}")
            for (u, v) in node.mesh.uvs:
                lines.append(f"vt {u:.6f} {1.0 - v:.6f}")
            for n in node.mesh.normals:
                wn = n
                for (_, r, _) in reversed(chain):
                    wn = transform_normal(wn, r)
                lines.append(f"vn {wn[0]:.6f} {wn[1]:.6f} {wn[2]:.6f}")
            idxs = node.mesh.indices
            for i in range(0, len(idxs), 3):
                a, b, c = idxs[i], idxs[i + 1], idxs[i + 2]
                lines.append(f"f {v_offset+a}/{vt_offset+a}/{vn_offset+a} {v_offset+b}/{vt_offset+b}/{vn_offset+b} {v_offset+c}/{vt_offset+c}/{vn_offset+c}")
            v_offset += len(node.mesh.positions)
            vt_offset += len(node.mesh.uvs)
            vn_offset += len(node.mesh.normals)
        for ch in node.children:
            walk(ch, chain)

    walk(root, [])
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text("\n".join(lines) + "\n", encoding="utf-8")


def load_font(size: int):
    for path in [
        "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
        "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf",
    ]:
        if os.path.exists(path):
            try:
                return ImageFont.truetype(path, size)
            except Exception:
                pass
    return ImageFont.load_default()


def export_uv_template(model_name: str, regions: List[UVRegion], out_path: Path):
    img = Image.new("RGBA", (UV_SIZE, UV_SIZE), (22, 22, 26, 255))
    draw = ImageDraw.Draw(img, "RGBA")

    step = UV_SIZE // 16
    for g in range(0, UV_SIZE + 1, step):
        col = (44, 44, 52, 255) if (g % (step * 4) == 0) else (30, 30, 36, 255)
        draw.line([(g, 0), (g, UV_SIZE)], fill=col, width=1)
        draw.line([(0, g), (UV_SIZE, g)], fill=col, width=1)

    for reg in regions:
        u0, v0, u1, v1 = reg.rect
        x0, y0, x1, y1 = int(u0 * UV_SIZE), int(v0 * UV_SIZE), int(u1 * UV_SIZE), int(v1 * UV_SIZE)
        r, g, b = reg.color
        draw.rectangle([x0, y0, x1, y1], fill=(r, g, b, 55), outline=(r, g, b, 230), width=3)
        for (uv0, uv1, uv2) in reg.tris:
            p0 = (uv0[0] * UV_SIZE, uv0[1] * UV_SIZE)
            p1 = (uv1[0] * UV_SIZE, uv1[1] * UV_SIZE)
            p2 = (uv2[0] * UV_SIZE, uv2[1] * UV_SIZE)
            draw.polygon([p0, p1, p2], fill=(r, g, b, 105), outline=(245, 245, 250, 210))

    for reg in regions:
        u0, v0, u1, v1 = reg.rect
        x0, y0, x1, y1 = int(u0 * UV_SIZE), int(v0 * UV_SIZE), int(u1 * UV_SIZE), int(v1 * UV_SIZE)
        rw, rh = max(1, x1 - x0), max(1, y1 - y0)
        font_size = min(26, max(12, int(min(rw * 0.14, rh * 0.32))))
        font = load_font(font_size)
        label = reg.label
        bbox = draw.textbbox((0, 0), label, font=font)
        tw, th = bbox[2] - bbox[0], bbox[3] - bbox[1]
        while (tw > rw - 12 or th > rh - 8) and font_size > 10:
            font_size -= 2
            font = load_font(font_size)
            bbox = draw.textbbox((0, 0), label, font=font)
            tw, th = bbox[2] - bbox[0], bbox[3] - bbox[1]
        cx, cy = (x0 + x1) // 2, (y0 + y1) // 2
        draw.rectangle(
            [cx - tw // 2 - 6, cy - th // 2 - 4, cx + tw // 2 + 6, cy + th // 2 + 4],
            fill=(14, 14, 18, 210), outline=(255, 255, 255, 180), width=1,
        )
        draw.text((cx - tw // 2, cy - th // 2 - bbox[1]), label, fill=(255, 255, 255, 255), font=font)

    out_path.parent.mkdir(parents=True, exist_ok=True)
    img.convert("RGB").save(out_path, "PNG")


def validate_scene(name: str, root: SceneNode):
    tri_count = vert_count = 0
    def check(node: SceneNode):
        nonlocal tri_count, vert_count
        if node.mesh is not None:
            m = node.mesh
            assert len(m.positions) == len(m.normals) == len(m.uvs)
            assert len(m.indices) % 3 == 0
            for p in m.positions:
                assert all(math.isfinite(c) for c in p)
            for (u, v) in m.uvs:
                assert -0.001 <= u <= 1.001 and -0.001 <= v <= 1.001, f"{name}/{node.name}: UV {(u,v)}"
            tri_count += len(m.indices) // 3
            vert_count += len(m.positions)
        for ch in node.children:
            check(ch)
    check(root)
    print(f"  [OK] {name:16s} | verts: {vert_count:4d} | tris: {tri_count:4d}")


def export_procedural_uv_templates():
    procedural_specs = [
        (
            "trench_coat_merchant",
            [
                UVRegion("OUTER TRENCH COAT FABRIC", (0.03, 0.03, 0.48, 0.48), (112, 94, 72)),
                UVRegion("INNER QUILTED LINING", (0.52, 0.03, 0.97, 0.48), (132, 48, 44)),
                UVRegion("LAPELS, COLLAR & POCKETS", (0.03, 0.52, 0.48, 0.76), (86, 70, 54)),
                UVRegion("DARK HAT & INNER VEST", (0.52, 0.52, 0.97, 0.76), (54, 48, 46)),
                UVRegion("MERCHANT HANDS", (0.03, 0.80, 0.48, 0.97), (168, 136, 112)),
                UVRegion("BRASS BUTTONS & HOOKS", (0.52, 0.80, 0.97, 0.97), (182, 146, 76)),
            ],
        ),
        (
            "flap_scoreboard",
            [
                UVRegion("AGED FLIP CARD PAPER", (0.03, 0.03, 0.48, 0.48), (224, 212, 186)),
                UVRegion("WALL METAL FRAME", (0.52, 0.03, 0.97, 0.48), (64, 58, 54)),
                UVRegion("BASEMENT BACK WALL", (0.03, 0.52, 0.62, 0.97), (58, 50, 44)),
                UVRegion("BRASS RINGS & SCONCE HOOD", (0.66, 0.52, 0.97, 0.97), (176, 140, 74)),
            ],
        ),
        (
            "pot_tray",
            [
                UVRegion("OXBLOOD FELT BED", (0.03, 0.03, 0.56, 0.62), (118, 32, 34)),
                UVRegion("DARK WOOD RAILS", (0.60, 0.03, 0.97, 0.62), (112, 78, 56)),
                UVRegion("BRASS CORNER BRACKETS", (0.03, 0.66, 0.97, 0.97), (178, 142, 74)),
            ],
        ),
    ]
    for name, regions in procedural_specs:
        export_uv_template(name, regions, UV_DIR / f"{name}_uv_template.png")
        print(f"  [UV] {name:24s} -> assets/uv_templates/{name}_uv_template.png")


def main():
    builders = [
        ("desk", build_desk, True),
        ("hand_modular", build_hand_modular, True),
        ("hand_left", build_hand_left, False),  # Shares hand_modular_albedo.png / hand_enemy_albedo.png!
        ("severed_finger", build_severed_finger, True),
        ("finger_jar", build_finger_jar, True),
        ("overhead_lamp", build_overhead_lamp, True),
        ("cleaver", build_cleaver, True),
        ("chopping_block", build_chopping_block, True),
        ("jewelry_box", build_jewelry_box, True),
        ("lucky_ring", build_lucky_ring, True),
        ("rps_icon_rock", build_rps_icon_rock, True),
        ("rps_icon_paper", build_rps_icon_paper, True),
        ("rps_icon_scissors", build_rps_icon_scissors, True),
    ]

    print("Generating CHOPPING BLOCK PSX/PS2 3D Assets + UV Templates...")
    for name, fn, emit_uv in builders:
        root, materials, regions = fn()
        validate_scene(name, root)
        export_glb(root, materials, MODELS_DIR / f"{name}.glb")
        export_obj(root, MODELS_DIR / f"{name}.obj")
        if emit_uv:
            export_uv_template(name, regions, UV_DIR / f"{name}_uv_template.png")

    export_procedural_uv_templates()
    print("\nAll models (.glb + .obj) and UV templates generated cleanly!")


if __name__ == "__main__":
    main()
