from __future__ import annotations

import copy
import json
import math
from pathlib import Path

import argparse

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "prototypes/fps-sandbox/systems/construction/construction_profiles_axis_v1.json"
DST = ROOT / "prototypes/fps-sandbox/systems/construction/construction_profiles_axis_v3_roof.json"

PITCHES = (26, 45)
THICK = 0.12
RAFTER_THICK = 0.18
SEAT = 0.28
EAVE_OV = 0.14
CAP_ARM = 0.34
CAP_THICK = 0.10
HUB_LEN = 0.55
RAKE_WIDTH = 0.12
RAKE_THICK = 0.22
TAN = {p: math.tan(math.radians(p)) for p in PITCHES}
COS = {p: math.cos(math.radians(p)) for p in PITCHES}
SIN = {p: math.sqrt(0.5) if p == 45 else math.sin(math.radians(p)) for p in PITCHES}


def r(v: float) -> float:
    return round(v + 0.0, 6)


def vec(*xs: float) -> list[float]:
    return [r(x) for x in xs]


def anchor(aid: str, pos: list[float], normal: list[float], tangent: list[float],
           accepts: list[str], **extra) -> dict:
    d = {"id": aid, "position": pos, "normal": normal, "tangent": tangent, "accepts": accepts}
    d.update(extra)
    return d


def reqs(q: int = 3) -> list[dict]:
    return [{"item_id": "lab_wood", "quantity": q}]


# ---------- mesh / collider builders (local coordinates) ----------

def prism_x(poly_zy: list[tuple[float, float]], x_min: float, x_max: float):
    """Extrude a convex polygon in ZY along X from x_min to x_max."""
    pts = []
    for x in (x_min, x_max):
        for z, y in poly_zy:
            pts.append((x, y, z))
    n = len(poly_zy)
    tris = []
    # caps fan
    for i in range(1, n - 1):
        tris.append([i, i + 1, 0])
        tris.append([n, n + i, n + i + 1])
    for i in range(n):
        j = (i + 1) % n
        a, b, c, d = i, n + i, n + j, j
        tris.append([a, b, c])
        tris.append([a, c, d])
    return {
        "vertices": [vec(x, y, z) for x, y, z in pts],
        "triangles": tris,
    }, [vec(x, y, z) for x, y, z in pts]


def prism_z(poly_xy: list[tuple[float, float]], z_min: float, z_max: float):
    pts = []
    for z in (z_min, z_max):
        for x, y in poly_xy:
            pts.append((x, y, z))
    n = len(poly_xy)
    tris = []
    for i in range(1, n - 1):
        tris.append([0, i, i + 1])
        tris.append([n, n + i + 1, n + i])
    for i in range(n):
        j = (i + 1) % n
        a, b, c, d = i, n + i, n + j, j
        tris.append([a, c, b])
        tris.append([a, d, c])
    return {
        "vertices": [vec(x, y, z) for x, y, z in pts],
        "triangles": tris,
    }, [vec(x, y, z) for x, y, z in pts]


def box_mesh(cx, cy, cz, sx, sy, sz):
    hx, hy, hz = sx / 2, sy / 2, sz / 2
    pts = []
    for dx in (-hx, hx):
        for dy in (-hy, hy):
            for dz in (-hz, hz):
                pts.append((cx + dx, cy + dy, cz + dz))
    # index = dx*4 + dy*2 + dz (0/1)
    tris = []
    quads = [
        (0, 1, 3, 2), (4, 6, 7, 5),
        (0, 4, 5, 1), (2, 3, 7, 6),
        (0, 2, 6, 4), (1, 5, 7, 3),
    ]
    for a, b, c, d in quads:
        tris.append([a, b, c])
        tris.append([a, c, d])
    return {
        "vertices": [vec(x, y, z) for x, y, z in pts],
        "triangles": tris,
    }, [vec(x, y, z) for x, y, z in pts]


def part(mesh: dict, tag: str, tint: list[float] | None = None) -> dict:
    d = {"tag": tag, "vertices": mesh["vertices"], "triangles": mesh["triangles"]}
    if tint is not None:
        d["tint"] = tint
    return d


def top_y_slope(p: int, top_eave_y: float, run: float, z: float) -> float:
    return top_eave_y + (z + run / 2.0) * TAN[p]


def slab_profile_geometry(p: int, width: float, run: float, vertical: float,
                          top_eave_y: float, thickness: float, overhang: float,
                          seat_depth: float):
    """Return meshes/colliders for a slope-like slab with vertical cuts,
    optional eave overhang extension and optional eave seat wedge."""
    half_w = width / 2.0
    ridge_z = run / 2.0
    support_z = -run / 2.0
    z_outer = support_z - overhang
    top_outer = top_eave_y - overhang * TAN[p]
    bot_outer = top_outer - vertical
    ridge_top = top_eave_y + run * TAN[p]
    ridge_bot = ridge_top - vertical
    slab_poly = [
        (z_outer, top_outer),
        (z_outer, bot_outer),
        (ridge_z, ridge_bot),
        (ridge_z, ridge_top),
    ]
    mesh, coll = prism_x(slab_poly, -half_w, half_w)
    meshes = [part(mesh, "slab", [0.27, 0.205, 0.15])]
    colliders = [coll]
    if seat_depth > 0:
        z1 = support_z + seat_depth
        seat_poly = [(support_z, 0.0), (z1, 0.0), (z1, seat_depth * TAN[p])]
        smesh, scoll = prism_x(seat_poly, -half_w, half_w)
        meshes.append(part(smesh, "eave_seat", [0.43, 0.34, 0.245]))
        # Seat wedges are visual eave closures; the structural collision is
        # the slab prism so rafters can sit under the roof without phantom hits.
    return meshes, colliders


# ---------- profile factories ----------

def radial(sub: str, variant: str) -> dict:
    return {"subcategory": sub, "variant": variant}


def slope_family(pid: str, name: str, pitch: int, width: float, run: float,
                 kind: str = "slope") -> dict:
    tanp = TAN[pitch]
    cosp = COS[pitch]
    sinp = SIN[pitch]
    rise = run * tanp
    vertical = (RAFTER_THICK if kind == "rafter" else THICK) / cosp
    top_eave = vertical
    top_ridge = vertical + rise
    half_w = width / 2.0
    half_r = run / 2.0
    overhang = EAVE_OV if kind == "slope" else 0.0
    seat_depth = SEAT if kind in ("slope", "rafter") else 0.0
    meshes, colliders = slab_profile_geometry(pitch, width, run, vertical, top_eave,
                                              vertical, overhang, seat_depth)
    z_outer = -half_r - overhang
    top_outer = top_eave - overhang * tanp
    surface_n = [0.0, cosp, -sinp]
    if kind == "overhang":
        anchors = [
            anchor("attach_eave", vec(0, top_ridge, half_r), vec(0, 0, 1), vec(0, 1, 0),
                   ["roof_slope"], socket=f"eave_p{pitch}"),
        ]
        role = "roof_overhang"
        sub, var = "Débords", f"{pitch}° · 0,60 m"
        color = "#8f6542"
        quantity = 2
    elif kind == "rafter":
        anchors = [
            anchor("wall_support", vec(0, 0, -half_r), vec(0, -1, 0), vec(1, 0, 0),
                   ["wall", "half_wall", "door_frame", "window_wall", "post", "beam", "roof_riser"]),
            anchor("ridge_join", vec(0, top_ridge, half_r), vec(0, 0, 1), vec(0, 1, 0),
                   [role_target := "roof_rafter"], socket=f"ridge_p{pitch}_r{int(run)}"),
            anchor("deck_mount", vec(0, top_eave, -half_r), vec(0, -cosp, sinp),
                   vec(0, sinp, cosp), ["roof_slope"], socket=f"rafter_p{pitch}_r{int(run)}"),
        ]
        role = "roof_rafter"
        sub, var = "Charpente", f"Chevron {pitch}°"
        color = "#876748"
        quantity = 2
    else:
        anchors = [
            anchor("wall_support", vec(0, 0, -half_r), vec(0, -1, 0), vec(1, 0, 0),
                   ["wall", "half_wall", "door_frame", "window_wall", "post", "beam", "roof_riser"]),
            anchor("ridge_join", vec(0, top_ridge, half_r), vec(0, 0, 1), vec(0, 1, 0),
                   ["roof_slope"], socket=f"ridge_p{pitch}_r{int(run)}"),
            anchor("ridge_cap", vec(0, top_ridge, half_r), vec(0, 1, 0), vec(1, 0, 0),
                   ["roof_ridge", "roof_ridge_end"], socket=f"ridge_cap_p{pitch}"),
            anchor("eave_join", vec(0, top_outer, z_outer), vec(0, 0, -1), vec(0, 1, 0),
                   ["roof_overhang"], socket=f"eave_p{pitch}"),
            anchor("side_px", vec(half_w, top_eave + rise * 0.5, 0), vec(1, 0, 0), vec(0, 1, 0),
                   ["roof_slope"], socket=f"side_p{pitch}_r{int(run)}"),
            anchor("side_nx", vec(-half_w, top_eave + rise * 0.5, 0), vec(-1, 0, 0), vec(0, 1, 0),
                   ["roof_slope"], socket=f"side_p{pitch}_r{int(run)}"),
            anchor("rake_px", vec(half_w + 0.07, top_eave + rise * 0.5, 0), vec(1, 0, 0), vec(0, 1, 0),
                   ["roof_edge"], socket=f"rake_p{pitch}_p"),
            anchor("rake_nx", vec(-half_w - 0.07, top_eave + rise * 0.5, 0), vec(-1, 0, 0), vec(0, 1, 0),
                   ["roof_edge"], socket=f"rake_p{pitch}_n"),
            anchor("ridge_end_a", vec(-half_w, top_ridge, half_r), vec(0, 1, 0), vec(1, 0, 0),
                   ["roof_ridge_tee", "roof_ridge_corner", "roof_ridge_end"], socket=f"ridge_hub_p{pitch}"),
            anchor("ridge_end_b", vec(half_w, top_ridge, half_r), vec(0, 1, 0), vec(1, 0, 0),
                   ["roof_ridge_tee", "roof_ridge_corner", "roof_ridge_end"], socket=f"ridge_hub_p{pitch}"),
        ]
        if run == 2.0:
            xoff = 0.70 if width >= 2.0 else 0.35
            anchors.append(anchor("rafter_mount_a", vec(-xoff, 0, -half_r), vec(0, cosp, -sinp),
                                  vec(0, sinp, cosp), ["roof_rafter"], socket=f"rafter_p{pitch}_r2"))
            anchors.append(anchor("rafter_mount_b", vec(xoff, 0, -half_r), vec(0, cosp, -sinp),
                                  vec(0, sinp, cosp), ["roof_rafter"], socket=f"rafter_p{pitch}_r2"))
        if abs(width - 2.0) < 1e-6 and abs(run - 2.0) < 1e-6:
            dz = run + overhang
            dy = rise + overhang * tanp
            anchors.append(anchor("valley_corner_a", vec(-half_w, top_outer, z_outer), surface_n,
                                  vec(width, dy, dz), ["roof_valley"], socket=f"valley_p{pitch}_w2_r2"))
            anchors.append(anchor("valley_corner_b", vec(half_w, top_outer, z_outer), surface_n,
                                  vec(-width, dy, dz), ["roof_valley"], socket=f"valley_p{pitch}_w2_r2"))
        role = "roof_slope"
        if abs(width - 2.0) < 1e-6 and abs(run - 2.0) < 1e-6:
            sub, var = "Pentes", f"{pitch}°"
        elif abs(width - 1.0) < 1e-6:
            sub, var = "Demi-largeurs", f"{pitch}° · 1 m"
        else:
            sub, var = "Demi-portées", f"{pitch}° · 1 m"
        color = "#a9794f" if pitch == 26 else "#986844"
        quantity = 3 if width >= 2.0 else 2
    return {
        "id": pid,
        "display_name": name,
        "role": role,
        "category": "roofs",
        "subcategory": sub,
        "variant": var,
        "base_size": vec(width, rise + vertical, run + overhang),
        "origin": "bottom_center",
        "ground_allowed": False,
        "primitive": "box",
        "color": color,
        "requirements": reqs(quantity),
        "build_seconds": 0.9 if pitch == 26 else 1.0,
        "health_max": 110,
        "rotation_step_degrees": 90,
        "roof": {
            "geometry": "roof_v3",
            "kind": kind,
            "pitch_degrees": pitch,
            "width_m": r(width),
            "run_m": r(run),
            "rise_m": r(rise),
            "thickness_m": r(vertical),
            "vertical_thickness_m": r(vertical),
            "top_eave_y": r(top_eave),
            "top_ridge_y": r(top_ridge),
            "seat_depth_m": r(seat_depth),
            "eave_overhang_m": r(overhang),
            "surface_normal": vec(0, cosp, -sinp),
            "mesh_parts": meshes,
        },
        "convex_colliders": colliders,
        "anchors": anchors,
    }


def ridge_cap_v3(pid: str, name: str, pitch: int) -> dict:
    tanp = TAN[pitch]
    cosp = COS[pitch]
    v = CAP_THICK / cosp
    a = CAP_ARM
    right = [(0.0, 0.0), (0.0, v), (a, v - a * tanp), (a, -a * tanp)]
    left = [(-a, -a * tanp), (-a, v - a * tanp), (0.0, v), (0.0, 0.0)]
    m1, c1 = prism_x(right, -1.0, 1.0)
    m2, c2 = prism_x(left, -1.0, 1.0)
    low = -a * tanp
    return {
        "id": pid,
        "display_name": name,
        "role": "roof_ridge",
        "category": "roofs",
        "subcategory": "Faîtages",
        "variant": f"Faîtière {pitch}°",
        "base_size": vec(2.0, v - low, a * 2.0),
        "ground_allowed": False,
        "primitive": "box",
        "color": "#7f5638" if pitch == 26 else "#744c30",
        "requirements": reqs(2),
        "build_seconds": 0.6,
        "health_max": 80,
        "rotation_step_degrees": 90,
        "roof": {
            "geometry": "roof_v3",
            "kind": "ridge_cap",
            "pitch_degrees": pitch,
            "width_m": 2.0,
            "arm_run_m": a,
            "thickness_m": CAP_THICK,
            "vertical_thickness_m": r(v),
            "pivot": "inner_ridge_apex_center",
            "mesh_parts": [
                part(m1, "ridge_arm", [0.24, 0.18, 0.13]),
                part(m2, "ridge_arm", [0.24, 0.18, 0.13]),
            ],
        },
        "convex_colliders": [c1, c2],
        "anchors": [
            anchor("base", vec(0, 0, 0), vec(0, -1, 0), vec(1, 0, 0),
                   ["roof_slope"], socket=f"ridge_cap_p{pitch}"),
            anchor("end_a", vec(-1, 0, 0), vec(-1, 0, 0), vec(0, 1, 0),
                   ["roof_ridge", "roof_ridge_end"], socket=f"cap_end_p{pitch}"),
            anchor("end_b", vec(1, 0, 0), vec(1, 0, 0), vec(0, 1, 0),
                   ["roof_ridge", "roof_ridge_end"], socket=f"cap_end_p{pitch}"),
        ],
    }


def gable_v3(pid: str, name: str, pitch: int) -> dict:
    run = 2.0
    width = 4.0
    rise = run * TAN[pitch]
    thick = 0.14
    mesh, coll = prism_z([(-2.0, 0.0), (2.0, 0.0), (0.0, rise)], -thick / 2, thick / 2)
    return {
        "id": pid,
        "display_name": name,
        "role": "roof_gable",
        "category": "roofs",
        "subcategory": "Pignons",
        "variant": f"Deux pans {pitch}°",
        "base_size": vec(width, rise, thick),
        "origin": "bottom_center",
        "ground_allowed": False,
        "primitive": "box",
        "color": "#b08962",
        "requirements": reqs(4),
        "build_seconds": 1.1,
        "health_max": 120,
        "rotation_step_degrees": 90,
        "roof": {
            "geometry": "roof_v3",
            "kind": "gable",
            "pitch_degrees": pitch,
            "run_m": run,
            "width_m": width,
            "rise_m": r(rise),
            "thickness_m": thick,
            "mesh_parts": [part(mesh, "gable", [0.58, 0.47, 0.35])],
        },
        "convex_colliders": [coll],
        "anchors": [
            anchor("base", vec(0, 0, 0), vec(0, -1, 0), vec(1, 0, 0),
                   ["wall", "half_wall", "door_frame", "window_wall"]),
        ],
    }


def gable_half_run(pid: str, name: str, pitch: int) -> dict:
    run = 1.0
    width = 2.0
    rise = run * TAN[pitch]
    thick = 0.14
    mesh, coll = prism_z([(-1.0, 0.0), (1.0, 0.0), (0.0, rise)], -thick / 2, thick / 2)
    return {
        "id": pid,
        "display_name": name,
        "role": "roof_gable_half",
        "category": "roofs",
        "subcategory": "Pignons",
        "variant": f"Demi-portée {pitch}°",
        "base_size": vec(width, rise, thick),
        "origin": "bottom_center",
        "ground_allowed": False,
        "primitive": "box",
        "color": "#b08962",
        "requirements": reqs(2),
        "build_seconds": 0.7,
        "health_max": 80,
        "rotation_step_degrees": 90,
        "roof": {
            "geometry": "roof_v3",
            "kind": "gable_half_run",
            "pitch_degrees": pitch,
            "run_m": run,
            "width_m": width,
            "rise_m": r(rise),
            "thickness_m": thick,
            "mesh_parts": [part(mesh, "gable_half", [0.58, 0.47, 0.35])],
        },
        "convex_colliders": [coll],
        "anchors": [
            anchor("base", vec(0, 0, 0), vec(0, -1, 0), vec(1, 0, 0),
                   ["wall", "half_wall", "door_frame", "window_wall"],
                   socket=f"gable_half_p{pitch}_r1"),
        ],
    }


def mono_gable(pid: str, name: str, pitch: int) -> dict:
    run = 2.0
    rise = run * TAN[pitch]
    thick = 0.14
    mesh, coll = prism_z([(-1.0, 0.0), (1.0, 0.0), (1.0, rise)], -thick / 2, thick / 2)
    return {
        "id": pid,
        "display_name": name,
        "role": "roof_mono_gable",
        "category": "roofs",
        "subcategory": "Pignons",
        "variant": f"Monopente {pitch}°",
        "base_size": vec(run, rise, thick),
        "origin": "bottom_center",
        "ground_allowed": False,
        "primitive": "box",
        "color": "#b08962",
        "requirements": reqs(3),
        "build_seconds": 0.9,
        "health_max": 100,
        "rotation_step_degrees": 90,
        "roof": {
            "geometry": "roof_v3",
            "kind": "mono_gable",
            "pitch_degrees": pitch,
            "run_m": run,
            "width_m": run,
            "rise_m": r(rise),
            "thickness_m": thick,
            "mesh_parts": [part(mesh, "mono_gable", [0.58, 0.47, 0.35])],
        },
        "convex_colliders": [coll],
        "anchors": [
            anchor("base", vec(0, 0, 0), vec(0, -1, 0), vec(1, 0, 0),
                   ["wall", "half_wall", "door_frame", "window_wall"],
                   socket=f"mono_gable_p{pitch}_r2"),
        ],
    }


def mono_riser(pid: str, name: str, pitch: int) -> dict:
    rise = 2.0 * TAN[pitch]
    return {
        "id": pid,
        "display_name": name,
        "role": "roof_riser",
        "category": "roofs",
        "subcategory": "Rehausses",
        "variant": f"Monopente {pitch}°",
        "base_size": vec(2.0, rise, 0.14),
        "origin": "bottom_center",
        "ground_allowed": False,
        "primitive": "box",
        "color": "#b08962",
        "requirements": reqs(2),
        "build_seconds": 0.8,
        "health_max": 110,
        "rotation_step_degrees": 90,
        "roof": {
            "geometry": "roof_v3",
            "kind": "mono_riser",
            "pitch_degrees": pitch,
            "width_m": 2.0,
            "rise_m": r(rise),
            "thickness_m": 0.14,
        },
        "collision_boxes": [{"center": vec(0, rise / 2, 0), "size": vec(2.0, rise, 0.14)}],
        "anchors": [
            anchor("base", vec(0, 0, 0), vec(0, -1, 0), vec(1, 0, 0),
                   ["wall", "half_wall", "door_frame", "window_wall", "beam"]),
            anchor("top", vec(0, rise, 0), vec(0, 1, 0), vec(1, 0, 0),
                   ["roof_slope", "roof_overhang", "roof_rafter"]),
        ],
    }


def hip_module(pid: str, name: str, pitch: int) -> dict:
    run = 2.0
    rise = run * TAN[pitch]
    vertical = THICK / COS[pitch]
    top_eave = vertical
    half_w = 2.0
    z0, z1 = -1.0, 1.0
    z_outer = z0 - EAVE_OV
    top_outer = top_eave - EAVE_OV * TAN[pitch]
    bot_outer = top_outer - vertical
    # main triangular-plan wedge with 0.14 m eave overhang wrapping wall top
    top = [(-half_w, top_outer, z_outer), (half_w, top_outer, z_outer), (0.0, top_eave + rise, z1)]
    bot = [(-half_w, bot_outer, z_outer), (half_w, bot_outer, z_outer), (0.0, rise, z1)]
    verts = top + bot
    tris = [
        [0, 1, 2], [3, 5, 4],
        [0, 3, 4], [0, 4, 1],
        [1, 4, 5], [1, 5, 2],
        [2, 5, 3], [2, 3, 0],
    ]
    main_mesh = {"vertices": [vec(*p) for p in verts], "triangles": tris}
    coll_main = [vec(*p) for p in verts]
    # seat wedge visual closure along eave support (width 4)
    zs = z0 + SEAT
    seat_poly = [(z0, 0.0), (zs, 0.0), (zs, SEAT * TAN[pitch])]
    smesh, scoll = prism_x(seat_poly, -half_w, half_w)
    surface_n = [0.0, COS[pitch], -SIN[pitch]]
    dy = rise + EAVE_OV * TAN[pitch]
    dz = 2.0 + EAVE_OV
    return {
        "id": pid,
        "display_name": name,
        "role": "roof_hip",
        "category": "roofs",
        "subcategory": "Toits à pans",
        "variant": f"4 pans {pitch}°",
        "base_size": vec(4.0, rise + vertical, run),
        "origin": "bottom_center",
        "ground_allowed": False,
        "primitive": "box",
        "color": "#a9794f" if pitch == 26 else "#986844",
        "requirements": reqs(4),
        "build_seconds": 1.2,
        "health_max": 140,
        "rotation_step_degrees": 90,
        "roof": {
            "geometry": "roof_v3",
            "kind": "hip",
            "pitch_degrees": pitch,
            "width_m": 4.0,
            "run_m": run,
            "rise_m": r(rise),
            "thickness_m": r(vertical),
            "vertical_thickness_m": r(vertical),
            "top_eave_y": r(top_eave),
            "top_ridge_y": r(top_eave + rise),
            "seat_depth_m": SEAT,
            "surface_normal": surface_n,
            "mesh_parts": [
                part(main_mesh, "hip_slope", [0.24, 0.18, 0.13]),
                part(smesh, "eave_seat", [0.40, 0.31, 0.22]),
            ],
        },
        "convex_colliders": [coll_main],
        "anchors": [
            anchor("wall_support", vec(0, 0, z0), vec(0, -1, 0), vec(1, 0, 0),
                   ["wall", "half_wall", "door_frame", "window_wall", "beam"],
                   socket=f"hip_wall_p{pitch}"),
            anchor("hip_corner_a", vec(-half_w, top_outer, z_outer), surface_n,
                   vec(half_w, dy, dz), ["roof_hip_ridge"], socket=f"hip_diag_p{pitch}"),
            anchor("hip_corner_b", vec(half_w, top_outer, z_outer), surface_n,
                   vec(-half_w, dy, dz), ["roof_hip_ridge"], socket=f"hip_diag_p{pitch}"),
        ],
    }


def diag_profile(pid: str, name: str, pitch: int, kind: str) -> dict:
    """Diagonal valley trough cover or hip ridge cover."""
    run = 2.0
    width = 2.0
    rise = run * TAN[pitch]
    dy = rise + EAVE_OV * TAN[pitch]
    dz = run + EAVE_OV
    length = math.sqrt(width * width + dy * dy + dz * dz)
    if kind == "valley":
        # Slim raised valley flashing ribbon above the roof seam (keeps the
        # crease readable without bulky crossing boards).
        mesh, coll = box_mesh(0.0, 0.085, 0.0, length, 0.045, 0.28)
        extra_parts_colliders = ([], [])
        role = "roof_valley"
        sub = "Noues & arêtiers"
        var = f"Noue {pitch}°"
        color = "#5c4634"
        tint = [0.22, 0.165, 0.12]
        socket = f"valley_p{pitch}_w2_r2"
        anchor_accepts = ["roof_slope"]
        quantity = 2
    else:
        extra_parts_colliders = ([], [])
        poly = [(-0.18, 0.0), (0.18, 0.0), (0.0, 0.085)]
        mesh, coll = prism_x(poly, -length / 2, length / 2)
        role = "roof_hip_ridge"
        sub = "Noues & arêtiers"
        var = f"Arêtier {pitch}°"
        color = "#6e4d34"
        tint = [0.24, 0.18, 0.13]
        socket = f"hip_diag_p{pitch}"
        anchor_accepts = ["roof_hip"]
        quantity = 2
    mesh_parts_list = [part(mesh, kind, tint)] + list(extra_parts_colliders[0])
    colliders_list = [coll] + list(extra_parts_colliders[1])
    return {
        "id": pid,
        "display_name": name,
        "role": role,
        "category": "roofs",
        "subcategory": sub,
        "variant": var,
        "base_size": vec(length, 0.085 if kind == "hip" else 0.05, 0.40 if kind == "valley" else 0.36),
        "origin": "bottom_center",
        "ground_allowed": False,
        "primitive": "box",
        "color": color,
        "requirements": reqs(quantity),
        "build_seconds": 0.5,
        "health_max": 70,
        "rotation_step_degrees": 90,
        "roof": {
            "geometry": "roof_v3",
            "kind": kind,
            "pitch_degrees": pitch,
            "length_m": r(length),
            "width_m": r(width),
            "run_m": run,
            "rise_m": r(rise),
            "eave_overhang_m": EAVE_OV,
            "mesh_parts": mesh_parts_list,
        },
        "convex_colliders": colliders_list,
        "anchors": [
            anchor("start", vec(-length / 2, 0, 0), vec(0, -1, 0), vec(1, 0, 0),
                   anchor_accepts, socket=socket),
        ],
    }


def ridge_hub(pid: str, name: str, pitch: int, kind: str) -> dict:
    tanp = TAN[pitch]
    cosp = COS[pitch]
    v = CAP_THICK / cosp
    a = CAP_ARM
    right = [(0.0, 0.0), (0.0, v), (a, v - a * tanp), (a, -a * tanp)]
    left = [(-a, -a * tanp), (-a, v - a * tanp), (0.0, v), (0.0, 0.0)]
    meshes = []
    colliders = []
    # arms along X:
    x_ranges = [(-HUB_LEN, 0.0), (0.0, HUB_LEN)] if kind == "tee" else [(-HUB_LEN, 0.0)]
    for xmin, xmax in x_ranges:
        for poly in (right, left):
            m, c = prism_x(poly, xmin, xmax)
            meshes.append(part(m, "ridge_hub_arm", [0.23, 0.17, 0.12]))
            colliders.append(c)
    # arms along Z (branch): cross-section in XY extruded along Z
    z_ranges = [(0.0, HUB_LEN)] if kind == "tee" else [(-HUB_LEN, 0.0)]
    # for ridge along Z, V-band slopes along X: arm cross-section in XY
    right_xy = [(0.0, 0.0), (a, -a * tanp), (a, v - a * tanp), (0.0, v)]
    left_xy = [(0.0, v), (-a, v - a * tanp), (-a, -a * tanp), (0.0, 0.0)]
    for zmin, zmax in z_ranges:
        for poly in (right_xy, left_xy):
            m, c = prism_z(poly, zmin, zmax)
            meshes.append(part(m, "ridge_hub_branch", [0.23, 0.17, 0.12]))
            colliders.append(c)
    role = "roof_ridge_tee" if kind == "tee" else "roof_ridge_corner"
    sub = "Faîtages"
    var = f"{'Té' if kind == 'tee' else 'Angle'} {pitch}°"
    return {
        "id": pid,
        "display_name": name,
        "role": role,
        "category": "roofs",
        "subcategory": sub,
        "variant": var,
        "base_size": vec(HUB_LEN * 2 if kind == "tee" else HUB_LEN,
                         v + a * tanp, HUB_LEN + a),
        "ground_allowed": False,
        "primitive": "box",
        "color": "#7a5236",
        "requirements": reqs(2),
        "build_seconds": 0.7,
        "health_max": 90,
        "rotation_step_degrees": 90,
        "roof": {
            "geometry": "roof_v3",
            "kind": f"ridge_{kind}",
            "pitch_degrees": pitch,
            "arm_run_m": a,
            "hub_length_m": HUB_LEN,
            "thickness_m": CAP_THICK,
            "pivot": "ridge_junction_inner_apex",
            "mesh_parts": meshes,
        },
        "convex_colliders": colliders,
        "anchors": [
            anchor("base", vec(0, 0, 0), vec(0, -1, 0), vec(1, 0, 0),
                   ["roof_slope"], socket=f"ridge_hub_p{pitch}"),
        ],
    }


def ridge_end(pid: str, name: str, pitch: int) -> dict:
    tanp = TAN[pitch]
    cosp = COS[pitch]
    v = CAP_THICK / cosp
    a = CAP_ARM
    right = [(0.0, 0.0), (0.0, v), (a, v - a * tanp), (a, -a * tanp)]
    left = [(-a, -a * tanp), (-a, v - a * tanp), (0.0, v), (0.0, 0.0)]
    meshes = []
    colliders = []
    for poly in (right, left):
        m, c = prism_x(poly, 0.0, 0.18)
        meshes.append(part(m, "ridge_end", [0.23, 0.17, 0.12]))
        colliders.append(c)
    return {
        "id": pid,
        "display_name": name,
        "role": "roof_ridge_end",
        "category": "roofs",
        "subcategory": "Faîtages",
        "variant": f"Bout de faîtage {pitch}°",
        "base_size": vec(0.18, v + a * tanp, a * 2),
        "ground_allowed": False,
        "primitive": "box",
        "color": "#734d31",
        "requirements": reqs(1),
        "build_seconds": 0.35,
        "health_max": 50,
        "rotation_step_degrees": 90,
        "roof": {
            "geometry": "roof_v3",
            "kind": "ridge_end",
            "pitch_degrees": pitch,
            "arm_run_m": a,
            "length_m": 0.18,
            "thickness_m": CAP_THICK,
            "pivot": "ridge_end_inner_apex",
            "mesh_parts": meshes,
        },
        "convex_colliders": colliders,
        "anchors": [
            anchor("mount", vec(0, 0, 0), vec(-1, 0, 0), vec(0, 1, 0),
                   ["roof_ridge"], socket=f"cap_end_p{pitch}"),
        ],
    }


def rake_profile(pid: str, name: str, pitch: int) -> dict:
    run = 2.0
    width = RAKE_WIDTH
    rise = run * TAN[pitch]
    vertical_drop = RAKE_THICK
    top_eave = THICK / COS[pitch]
    top_ridge = top_eave + rise
    # vertical-cut slab prism top plane same as roof, thicker (hangs below edge)
    half_r = run / 2
    slab_poly = [
        (-half_r, top_eave),
        (-half_r, top_eave - vertical_drop),
        (half_r, top_ridge - vertical_drop),
        (half_r, top_ridge),
    ]
    mesh, coll = prism_x(slab_poly, -width / 2, width / 2)
    return {
        "id": pid,
        "display_name": name,
        "role": "roof_edge",
        "category": "roofs",
        "subcategory": "Finitions",
        "variant": f"Rive {pitch}°",
        "base_size": vec(width, rise + vertical_drop, run),
        "origin": "bottom_center",
        "ground_allowed": False,
        "primitive": "box",
        "color": "#6c4a31",
        "requirements": reqs(1),
        "build_seconds": 0.45,
        "health_max": 60,
        "rotation_step_degrees": 90,
        "roof": {
            "geometry": "roof_v3",
            "kind": "rake",
            "pitch_degrees": pitch,
            "width_m": width,
            "run_m": run,
            "rise_m": r(rise),
            "thickness_m": vertical_drop,
            "top_eave_y": r(top_eave),
            "top_ridge_y": r(top_ridge),
            "mesh_parts": [part(mesh, "rake", [0.22, 0.165, 0.12])],
        },
        "convex_colliders": [coll],
        "anchors": [
            anchor("mount_px", vec(0, top_eave + rise * 0.5, 0), vec(-1, 0, 0), vec(0, 1, 0),
                   ["roof_slope"], socket=f"rake_p{pitch}_p"),
            anchor("mount_nx", vec(0, top_eave + rise * 0.5, 0), vec(1, 0, 0), vec(0, 1, 0),
                   ["roof_slope"], socket=f"rake_p{pitch}_n"),
        ],
    }


def ridge_beam_v3(pid: str, name: str) -> dict:
    return {
        "id": pid,
        "display_name": name,
        "role": "roof_ridge_beam",
        "category": "roofs",
        "subcategory": "Charpente",
        "variant": "2 m",
        "base_size": vec(2.0, 0.22, 0.22),
        "origin": "bottom_center",
        "ground_allowed": False,
        "primitive": "box",
        "color": "#936c48",
        "requirements": reqs(3),
        "build_seconds": 0.8,
        "health_max": 100,
        "rotation_step_degrees": 90,
        "roof": {
            "geometry": "roof_v3",
            "kind": "ridge_beam",
            "section_m": vec(0.22, 0.22),
            "length_m": 2.0,
        },
        "collision_boxes": [{"center": vec(0, 0.11, 0), "size": vec(2.0, 0.22, 0.22)}],
        "anchors": [
            anchor("base", vec(0, 0, 0), vec(0, -1, 0), vec(1, 0, 0),
                   ["post", "wall", "half_wall", "beam", "roof_riser"]),
            anchor("end_a", vec(-1.0, 0.11, 0), vec(-1, 0, 0), vec(0, 1, 0),
                   ["roof_ridge_beam", "roof_rafter", "beam"]),
            anchor("end_b", vec(1.0, 0.11, 0), vec(1, 0, 0), vec(0, 1, 0),
                   ["roof_ridge_beam", "roof_rafter", "beam"]),
        ],
    }


def main() -> None:
    document = json.loads(SRC.read_text(encoding="utf-8-sig"))
    result = copy.deepcopy(document)
    contract = result["contract"]
    contract["version"] = "2.1.0-roof-proposal"
    contract["status"] = "proposed_experimental"
    contract["base_contract"] = "ostravon-construction-axis-2m 2.0.0-proposal (construction_profiles_axis_v1.json untouched)"
    contract["supersedes_candidate"] = "P0.1.6 roof proposal 2.0.0-roof-proposal (kept unchanged in construction_profiles_axis_v2_roof.json)"
    compat = contract["assembly_compatibility"]
    compat.pop("roof_future", None)
    compat["roof_p0161"] = (
        "P0.1.6.1 roof proposal: unified visual/collision prisms, eave seat + 0.14 m eave overhang, "
        "pitch/run socket compatibility, valleys, hip roof modules + hip ridges, ridge tee/corner/end, "
        "monopitch gables + risers, lateral rake finishes, rafters mounted under slopes"
    )

    # base profile metadata + accepts
    base_sub = {
        "foundation": ("Fondations", "2 m"),
        "floor": ("Planchers", "2 m"),
        "small_floor": ("Planchers", "1 m"),
        "floor_opening": ("Trémies", "2 × 4 m"),
        "wall": ("Murs", "2 m"),
        "half_wall": ("Murs", "1 m"),
        "post": ("Poteaux", "0,22 m"),
        "beam_1m": ("Poutres", "1 m"),
        "beam_2m": ("Poutres", "2 m"),
        "workbench": ("Mobilier", "Établi"),
        "door_frame": ("Portes", "0,90 × 2,10 m"),
        "window_wall": ("Fenêtres", "1,00 × 1,00 m"),
        "stair": ("Escalier", "2 × 4 m"),
    }
    top_slope_roles = ["roof_slope", "roof_overhang", "roof_rafter", "roof_ridge_beam", "roof_riser"]
    for profile in result["profiles"]:
        pid = profile["id"]
        if pid in base_sub:
            profile["subcategory"], profile["variant"] = base_sub[pid]
        else:
            profile["subcategory"], profile["variant"] = profile["category"], pid
        if pid in ("wall", "half_wall", "door_frame", "window_wall", "post", "beam_1m", "beam_2m"):
            for entry in profile["anchors"]:
                if entry["id"] in ("top_center", "top"):
                    for role in top_slope_roles:
                        if role not in entry["accepts"]:
                            entry["accepts"].append(role)
        if pid in ("wall", "half_wall", "door_frame", "window_wall"):
            hw = float(profile["base_size"][0]) / 2.0
            profile["anchors"].append(anchor("gable_join_a", vec(-hw, 2.5, 0), vec(0, 1, 0), vec(1, 0, 0), ["roof_gable"]))
            profile["anchors"].append(anchor("gable_join_b", vec(hw, 2.5, 0), vec(0, 1, 0), vec(1, 0, 0), ["roof_gable"]))
            for pitch in PITCHES:
                profile["anchors"].append(anchor(f"gable_mono_{pitch}", vec(0, 2.5, 0), vec(0, 1, 0), vec(1, 0, 0),
                                                 ["roof_mono_gable"], socket=f"mono_gable_p{pitch}_r2"))
                profile["anchors"].append(anchor(f"gable_half_{pitch}", vec(0, 2.5, 0), vec(0, 1, 0), vec(1, 0, 0),
                                                 ["roof_gable_half"], socket=f"gable_half_p{pitch}_r1"))
                profile["anchors"].append(anchor(f"hip_join_a_{pitch}", vec(-hw, 2.5, 0), vec(0, 1, 0), vec(1, 0, 0),
                                                 ["roof_hip"], socket=f"hip_wall_p{pitch}"))
                profile["anchors"].append(anchor(f"hip_join_b_{pitch}", vec(hw, 2.5, 0), vec(0, 1, 0), vec(1, 0, 0),
                                                 ["roof_hip"], socket=f"hip_wall_p{pitch}"))

    profiles = result["profiles"]
    for p in PITCHES:
        profiles.append(slope_family(f"roof_slope_2m_{p}", f"Pente 2 m — {p}°", p, 2.0, 2.0))
        profiles.append(slope_family(f"roof_half_2m_{p}", f"Demi-toit largeur — {p}°", p, 1.0, 2.0))
        profiles.append(slope_family(f"roof_slope_1m_{p}", f"Demi-pente 1 m — {p}°", p, 2.0, 1.0))
        profiles.append(slope_family(f"roof_overhang_2m_{p}", f"Débord de toit — {p}°", p, 2.0, 0.6, "overhang"))
        profiles.append(ridge_cap_v3(f"roof_ridge_2m_{p}", f"Faîtière 2 m — {p}°", p))
        profiles.append(gable_v3(f"roof_gable_4m_{p}", f"Pignon deux pans 4 m — {p}°", p))
        profiles.append(gable_half_run(f"roof_gable_2m_{p}", f"Pignon demi-portée 2 m — {p}°", p))
        profiles.append(mono_gable(f"roof_gable_mono_2m_{p}", f"Pignon monopente 2 m — {p}°", p))
        profiles.append(mono_riser(f"roof_mono_riser_2m_{p}", f"Rehausse monopente 2 m — {p}°", p))
        profiles.append(slope_family(f"roof_rafter_2m_{p}", f"Chevron incliné 2 m — {p}°", p, 0.12, 2.0, "rafter"))
        profiles.append(hip_module(f"roof_hip_2m_{p}", f"Toit à quatre pans 2 m — {p}°", p))
        profiles.append(diag_profile(f"roof_valley_2m_{p}", f"Noue intérieure 2 m — {p}°", p, "valley"))
        profiles.append(diag_profile(f"roof_hip_ridge_2m_{p}", f"Arêtier extérieur 2 m — {p}°", p, "hip"))
        profiles.append(ridge_hub(f"roof_ridge_tee_{p}", f"Raccord de faîtage en T — {p}°", p, "tee"))
        profiles.append(ridge_hub(f"roof_ridge_corner_{p}", f"Raccord de faîtage en angle — {p}°", p, "corner"))
        profiles.append(ridge_end(f"roof_ridge_end_{p}", f"Bout de faîtage — {p}°", p))
        profiles.append(rake_profile(f"roof_rake_2m_{p}", f"Planche de rive 2 m — {p}°", p))
    profiles.append(ridge_beam_v3("roof_ridge_beam_2m", "Poutre faîtière 2 m"))

    roof_contract = {
        "status": "proposed_experimental_not_adopted",
        "version": "2.1.0-roof-proposal",
        "supersedes": "2.0.0-roof-proposal (P0.1.6, kept in construction_profiles_axis_v2_roof.json)",
        "base_contract_file": "construction_profiles_axis_v1.json",
        "units": "meter",
        "angles_degrees": [26, 45],
        "root_cause_fixes": [
            "Visual slabs/rafters/ridge caps rebuilt from the exact convex collider prisms (no rotated box mismatch).",
            "Eave seat wedge (0.28 m flat support band) closes the sloped underside gap over walls, beams and posts.",
            "0.14 m eave overhang envelope extends the slab past the support axis, wrapping the wall top edge; bounded roof/structural joint overlap is explicitly allowed.",
            "Ridge caps are folded V-band prisms matching the slope top planes; ridge tee/corner/end hubs close junctions.",
            "Rafters have deck_mount anchors aligned to the slope underside (no gap between rafter and roof).",
            "Valleys, hip modules, hip ridges, monopitch gables/risers and lateral rakes added; slope-run pitch compatibility is encoded in socket names.",
        ],
        "structural_module": {
            "horizontal_run_m": 2.0,
            "eave_width_m": 2.0,
            "half_eave_width_m": 1.0,
            "half_run_m": 1.0,
            "overhang_horizontal_run_m": 0.6,
            "eave_seat_depth_m": SEAT,
            "eave_overhang_envelope_m": EAVE_OV,
            "rise_formula": "rise = horizontal_run * tan(pitch)",
            "eave_support_datum": "support top at seat plane y=0; seat band spans +/-0.14 m around support axis",
            "ridge_top_formula": "support_top + vertical_thickness + rise",
            "vertical_thickness_formula": "0.12 / cos(pitch) (rafter 0.18 / cos(pitch))",
            "rise_26deg_full_run_m": r(2.0 * TAN[26]),
            "rise_45deg_full_run_m": r(2.0 * TAN[45]),
            "vertical_thickness_26_m": r(THICK / COS[26]),
            "vertical_thickness_45_m": r(THICK / COS[45]),
            "dimensions_separation": {
                "nominal_structural_run_m": 2.0,
                "visual_collision_cover_run_m_26_45_full": r(2.0 + EAVE_OV),
                "support_seat_depth_m": SEAT,
                "note": "Rise stays 2.00*tan(pitch) from support eave to ridge; the extra 0.14 m is an eave overhang envelope with vertical thickness, not extra structural run.",
            },
        },
        "profiles": {
            "slopes": ["roof_slope_2m_26", "roof_slope_2m_45"],
            "half_width": ["roof_half_2m_26", "roof_half_2m_45"],
            "half_run": ["roof_slope_1m_26", "roof_slope_1m_45"],
            "overhang": ["roof_overhang_2m_26", "roof_overhang_2m_45"],
            "ridge_cap": ["roof_ridge_2m_26", "roof_ridge_2m_45"],
            "gable_two_pane": ["roof_gable_4m_26", "roof_gable_4m_45"],
            "gable_half_run": ["roof_gable_2m_26", "roof_gable_2m_45"],
            "gable_monopitch": ["roof_gable_mono_2m_26", "roof_gable_mono_2m_45"],
            "monopitch_riser": ["roof_mono_riser_2m_26", "roof_mono_riser_2m_45"],
            "rafter": ["roof_rafter_2m_26", "roof_rafter_2m_45"],
            "hip_4_panes": ["roof_hip_2m_26", "roof_hip_2m_45"],
            "valley": ["roof_valley_2m_26", "roof_valley_2m_45"],
            "hip_ridge": ["roof_hip_ridge_2m_26", "roof_hip_ridge_2m_45"],
            "ridge_tee": ["roof_ridge_tee_26", "roof_ridge_tee_45"],
            "ridge_corner": ["roof_ridge_corner_26", "roof_ridge_corner_45"],
            "ridge_end": ["roof_ridge_end_26", "roof_ridge_end_45"],
            "rake_edge": ["roof_rake_2m_26", "roof_rake_2m_45"],
            "ridge_beam": ["roof_ridge_beam_2m"],
        },
        "pivots": {
            "slope_overhang_rafter_hip": "bottom_center of logical AABB; local +X = eave direction, +Z = uphill run, +Y = up",
            "ridge_cap": "inner ridge apex line center; base anchor at ridge top point; end anchors at +/-1.00 m",
            "ridge_tee_corner": "inner ridge junction apex at origin; base anchor at junction point",
            "ridge_end": "inner apex at outer cap end; mount anchor at cap end point",
            "valley_hip_ridge": "midpoint of diagonal cover strip; start anchor at lower/eave corner",
            "gable": "bottom_center base rectangle; triangle rises in +Y, spans local X, thickness local Z",
            "monopitch_gable": "bottom_center; right triangle low at -X, high at +X",
            "mono_riser": "bottom_center; 2.00 m wide wall-height adapter",
            "rake": "same frame as slope; mounted outboard of lateral edge",
            "ridge_beam": "bottom_center 2.00 x 0.22 x 0.22 m",
        },
        "collision_contract": {
            "unified_visual_collision": "Every roof_v3 profile stores explicit mesh_parts generated from the same prisms as convex_colliders; visuals and collision envelopes coincide.",
            "slope_rafter": "slab convex prism (vertical cuts, vertical thickness, includes 0.14 m eave overhang on slopes) + eave seat wedge prism",
            "ridge_cap": "two convex V-band arm prisms resting on slope top planes",
            "hip": "triangular-plan hip wedge prism + eave seat wedge prism",
            "valley_hip_ridge_rake_end_hub": "convex prisms/boxes matching exact visual parts",
            "joint_allowance": "roof/structural bounded joint for eave overhang wrap; roof/roof bounded joint; trim pieces (ridge hub/end, valley, hip ridge, rake) may overlap parent roof pieces within bounded volume 0.12 m3",
            "not_structural_fea": True,
        },
        "visual_envelopes": {
            "wood_look": "provisional raw stacked planks visual direction: pin fume and ropes; each roof profile exposes mesh_parts with tag/tint for future layered plank treatment",
            "slope": "vertical-cut slab matching collision + lighter eave seat wedge closing underside",
            "ridge": "folded V-band arms, no crossed boxes or diamond spikes",
            "hips_valleys": "dark wood diagonal cover strips",
            "gables": "solid wood prism, light wall-wood tint",
            "monopitch_riser": "plank wall kit matching walls",
            "rake": "outboard dark sloped barge board on slope lateral edges",
        },
        "accessibility": {
            "attic": "no roof ceiling collider; seats only close the eave band; gable/hip/ridge pieces remain vertical or overhead",
            "mandatory_truss": False,
            "free_build": "roof profiles remain placeable in FREE mode subject to profile/collision validation",
            "roof_walkability": "convex roof slabs form walkable surfaces; slope pitch 26/45 deg; FPS step height lab 0.46 m",
        },
        "compatibility_rules": {
            "ridge": "same pitch AND same horizontal run required (socket ridge_p{pitch}_r{run}); widths may differ for partial ridge coverage",
            "side": "same pitch AND same run required (socket side_p{pitch}_r{run}); widths may differ and still meet edge-to-edge",
            "eave_overhang": "same pitch required; overhang run 0.60 m works on any matching-pitch slope",
            "ridge_cap": "pitch-specific socket ridge_cap_p{pitch}; cap end sockets cap_end_p{pitch}",
            "ridge_hub": "pitch-specific socket ridge_hub_p{pitch} on slope ridge endpoints",
            "valley": "full 2.00 x 2.00 m module only (valley_p{pitch}_w2_r2); mismatch refused by socket",
            "hip_ridge": "hip module corner socket hip_diag_p{pitch}",
            "monopitch": "gable/riser pitch and run sockets match the slope pitch; mono gable on wall edge anchor",
            "rafter": "deck_mount socket rafter_p{pitch}_r{run}; wall_support accepts structural tops including riser",
            "rake": "side-specific socket rake_p{pitch}_p/n; preserves slope orientation",
            "gable_two_pane": "wall top edge anchors gable_join_a/b; base wide 4.00 m",
        },
        "known_limits": [
            "No dormer or skylight profiles.",
            "Valley/hip diagonal covers are designed for full 2.00 x 2.00 m modules; half-width/run diagonal covers are not separate profiles yet.",
            "No advanced structural load/wind/snow simulation.",
            "Crossed gable volumes on L/T remain modular gable roofs dressed with valley/ridge hub finishes; true clipped valley slopes are not generated.",
            "No final Asset Factory art; provisional raw-wood mesh parts only.",
        ],
        "asset_factory_b3_handoff": {
            "status": "contract_only_no_assets_produced",
            "b2_untouched": True,
            "visual_direction": "raw stacked planks, pin fume and ropes, matching B.1/B.2 direction C; mesh_parts tags/tints indicate plank layering zones",
            "required_assets": [
                f'{p["id"]} — {p["display_name"]} ({p.get("variant", "")})'
                for p in profiles if p.get("category") == "roofs"
            ] + ["optional lashing_* sockets and separate ropes/pegs GLBs"],
            "per_asset_requirements": "dimensions, pivots, anchors, sockets, orientation 90/22.5, convex collisions, visual envelopes and joint zones are all in this JSON/roof_contract",
            "lod_compression": "to define at B.3; keep rope assets separate and capped as in B.2",
        },
        "radial_menu": {
            "subcategory_source": "profile.subcategory",
            "variant_source": "profile.variant",
            "thumbnail_source": "ConstructionPieceFactory.build_visual(profile) (real GLB model if present, procedural fallback otherwise)",
            "resource_costs": "reserved slot; no recipe invented",
        },
    }
    contract["roof_contract"] = roof_contract

    parser = argparse.ArgumentParser(description="Vérifie le catalogue V3. Écriture sur demande uniquement.")
    parser.add_argument("--output", type=Path, help="Nouveau fichier à créer sans écraser un fichier existant.")
    args = parser.parse_args()
    if args.output:
        with args.output.open("x", encoding="utf-8") as handle:
            handle.write(json.dumps(result, ensure_ascii=False, indent=2) + "\n")
        return
    if json.loads(DST.read_text(encoding="utf-8-sig")) != result:
        raise SystemExit("Écart avec le catalogue V3. Aucun fichier modifié.")
    print(f"Catalogue identique après lecture JSON, {len(profiles)} profils.")


if __name__ == "__main__":
    main()
