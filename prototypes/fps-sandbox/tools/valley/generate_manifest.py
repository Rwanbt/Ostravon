"""Deterministic Jalon A valley manifest generator.

Reads the Jalon A topographic layout and heightfield, plus the 68 legacy
timber identities extracted from the VS01 plan, and writes
world/valley/valley_manifest.json. All world coordinates are metres, Y up,
north = -Z.
"""
import json
import math
import random
import struct
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "world" / "valley" / "source"
OUT = ROOT / "world" / "valley" / "valley_manifest.json"

LAYOUT = json.loads((SRC / "layout.json").read_text())
LEGACY = json.loads((SRC / "legacy_timber_identities.json").read_text())
RAW = (SRC / "Ostravon_2048_0_400.r16").read_bytes()
N = 2048


def H(x, z):
    ix = max(0, min(N - 1, int(round(x)) + 1024))
    iz = max(0, min(N - 1, int(round(z)) + 1024))
    return struct.unpack_from("<H", RAW, 2 * (iz * N + ix))[0] * 400.0 / 65535.0


def slope_at(x, z):
    return math.hypot(H(x + 2, z) - H(x - 2, z), H(x, z + 2) - H(x, z - 2)) / 4.0


SITES = {k: v for k, v in LAYOUT["sites"].items()}
ROADS = LAYOUT["roads"]
RIVER = LAYOUT["river_xyz"]
BRIDGES = LAYOUT["bridges"]
RIVER_BY_Z = {p[2]: p for p in RIVER}

# --- Road helpers -----------------------------------------------------------
def parse_route(key):
    pts = ROADS[key]["xyz"]
    segs = []
    total = 0.0
    for a, b in zip(pts, pts[1:]):
        dx = b[0] - a[0]
        dz = b[2] - a[2]
        length = math.hypot(dx, dz)
        segs.append({"a": a, "b": b, "len": length, "start": total,
                     "dir": (dx / length, dz / length)})
        total += length
    return {"key": key, "pts": pts, "segs": segs, "length": total}


ROUTES = {k: parse_route(k) for k in ("vallon_refuge", "vallon_scierie", "scierie_refuge")}


def route_at(key, s):
    r = ROUTES[key]
    s = max(0.0, min(r["length"], s))
    for seg in r["segs"]:
        if s <= seg["start"] + seg["len"] + 1e-6:
            t = (s - seg["start"]) / seg["len"]
            a, b = seg["a"], seg["b"]
            x = a[0] + (b[0] - a[0]) * t
            z = a[2] + (b[2] - a[2]) * t
            y = a[1] + (b[1] - a[1]) * t
            dx, dz = seg["dir"]
            return x, y, z, dx, dz, seg["len"]
    seg = r["segs"][-1]
    a, b = seg["a"], seg["b"]
    return b[0], b[1], b[2], seg["dir"][0], seg["dir"][1], seg["len"]


def route_point(key, s, lateral=0.0, use_ground=True):
    x, y, z, dx, dz, _ = route_at(key, s)
    rx, rz = -dz, dx  # right-hand side when walking start -> end
    px = x + rx * lateral
    pz = z + rz * lateral
    py = H(px, pz) if use_ground else y
    return px, py, pz


def dist_to_polyline(x, z, pts):
    best = 1e9
    for a, b in zip(pts, pts[1:]):
        ax, az = a[0], a[2]
        bx, bz = b[0], b[2]
        vx, vz = bx - ax, bz - az
        l2 = vx * vx + vz * vz
        t = 0.0 if l2 == 0 else max(0.0, min(1.0, ((x - ax) * vx + (z - az) * vz) / l2))
        px, pz = ax + vx * t, az + vz * t
        best = min(best, math.hypot(x - px, z - pz))
    return best


ROAD_POLYLINES = [ROUTES[k]["pts"] for k in ROUTES]


def dist_to_roads(x, z):
    return min(dist_to_polyline(x, z, pts) for pts in ROAD_POLYLINES)


def river_x(t):
    return -370 + 55 * math.sin((t + 500) / 158) + 23 * math.sin((t + 500) / 62)


def river_water_y(t):
    bed = 15 + 0.044 * (1024 - max(t, -500))
    return bed + 1.4


def dist_to_river(x, z):
    return abs(x - river_x(z))


def in_bridge_span(x, z, margin=0.0):
    for a, b in BRIDGES[:2]:
        if abs(z - a[2]) <= 5.0 + margin and a[0] - 3.0 - margin <= x <= b[0] + 3.0 + margin:
            return True
    return False


# --- Fixed sites and structures --------------------------------------------
SPAWN = {"position": [-182.0, H(-182, 546), 546.0], "yaw_deg": 0.0}
CAMPS = [
    {"id": "camp_ouest", "center": [-199.0, H(-199, 540), 540.0], "radius": 5.5},
    {"id": "camp_est", "center": [-165.0, H(-165, 540), 540.0], "radius": 5.5},
]

REFUGE_CENTER = [-27.0, 300.0]
REFUGE_GROUND = H(REFUGE_CENTER[0], REFUGE_CENTER[1])
REFUGE = {
    "center": [REFUGE_CENTER[0], REFUGE_GROUND, REFUGE_CENTER[1]],
    "yaw_deg": -90.0,
    "floor_top": round(REFUGE_GROUND + 0.15, 3),
    "modules_x": 3,   # local X (4 m bays): 12 m
    "modules_z": 2,   # local Z (4 m bays): 8 m
    "door_local": [0.0, 4.0],
    "merchant_local": [2.6, -2.2],
    "merchant_yaw_deg": -22.7,
    "counter_local": [2.3, -0.8],
    "porch_local": [0.0, 5.4],
    "sign_local": [-4.6, 6.4],
}

SCIERIE_CENTER = [-566.0, 311.0]
SCIERIE_GROUND = H(SCIERIE_CENTER[0], SCIERIE_CENTER[1])
SCIERIE_FLOOR = round(SCIERIE_GROUND + 1.2, 3)
SCIERIE_YAW = 90.0
STAIR_COUNT = 8
STAIR_RUN = 0.34
STAIR_TOP_Z = 7.4            # local z of platform front edge
STAIR_BOTTOM_Z = STAIR_TOP_Z + STAIR_COUNT * STAIR_RUN
STAIR_CENTER_X = -3.25
RAMP_CENTER_Z = 5.7


def _scierie_world(local_x, local_z):
    a = math.radians(SCIERIE_YAW)
    return (SCIERIE_CENTER[0] + local_x * math.cos(a) + local_z * math.sin(a),
            SCIERIE_CENTER[1] - local_x * math.sin(a) + local_z * math.cos(a))


_stair_world = _scierie_world(STAIR_CENTER_X, STAIR_BOTTOM_Z)
_ramp_world = _scierie_world(-14.0, RAMP_CENTER_Z)
STAIR_GROUND = H(*_stair_world)
RAMP_GROUND = H(*_ramp_world)
SCIERIE = {
    "center": [SCIERIE_CENTER[0], SCIERIE_GROUND, SCIERIE_CENTER[1]],
    "yaw_deg": SCIERIE_YAW,
    "floor_top": SCIERIE_FLOOR,
    "modules_x": 2,
    "modules_z": 2,
    "plinth_height": 1.2,
    "platform": {"local_center": [0.0, 5.7], "size": [10.0, 0.35, 3.4], "top_y": SCIERIE_FLOOR},
    "ramp": {"local_start": [-14.0, RAMP_CENTER_Z], "local_end": [-5.0, RAMP_CENTER_Z],
             "width": 2.4, "top_y": SCIERIE_FLOOR, "ground_y": round(RAMP_GROUND, 3),
             "run": 9.0},
    "stairs": {"local_center_x": STAIR_CENTER_X, "width": 1.7, "top_z": STAIR_TOP_Z,
               "bottom_z": STAIR_BOTTOM_Z, "top_y": SCIERIE_FLOOR,
               "ground_y": round(STAIR_GROUND, 3), "step_count": STAIR_COUNT,
               "step_rise": round((SCIERIE_FLOOR - STAIR_GROUND) / STAIR_COUNT, 4),
               "step_run": STAIR_RUN},
    "depot": {"local_position": [0.8, 5.9], "top_y": SCIERIE_FLOOR,
              "world_position": list(_scierie_world(0.8, 5.9)), "plank_count": 8},
    "repair_cost": 2,
}

STATION07 = {
    "center": [-540.0, round(H(-540, 278) + 0.55, 3), 278.0],
    "yaw_deg": 0.0,
    "base_y": round(H(-540, 278), 3),
    "slab_lift": 0.55,
    "label": "STATION 07 · POSTE DE MAINTENANCE",
}

# Reserved rectangles (x_min, z_min, x_max, z_max) around structures.
def rect_centered(cx, cz, half_x, half_z, margin):
    return (cx - half_x - margin, cz - half_z - margin, cx + half_x + margin, cz + half_z + margin)


RESERVED_RECTS = [
    ("refuge", (-33.5, 292.0, -20.5, 308.0)),                  # building + eaves
    ("refuge_yard", (-60.0, 286.0, -33.0, 312.0)),              # doorstep, yard, counter approach
    ("scierie", (-572.5, 303.0, -560.5, 319.0)),                # building incl. eaves
    ("scierie_quai", (-565.5, 301.0, -552.0, 327.0)),           # platform + ramp + stairs
    ("station07", (-550.0, 271.0, -530.0, 286.0)),              # station slab + steps
]


def in_reserved(x, z, margin=0.0):
    for _, r in RESERVED_RECTS:
        if r[0] - margin <= x <= r[2] + margin and r[1] - margin <= z <= r[3] + margin:
            return True
    return False


# --- Resource families -------------------------------------------------------
occupied = []  # (x, z, radius, kind)


def can_place(x, z, min_dist=1.6, road_min=1.4, check_river=True, reserved=True):
    if reserved and in_reserved(x, z, 0.5):
        return False
    if dist_to_roads(x, z) < road_min:
        return False
    if check_river and dist_to_river(x, z) < 9.0:
        return False
    if in_bridge_span(x, z, 1.0):
        return False
    for cx, cz, rad, _ in occupied:
        if math.hypot(x - cx, z - cz) < rad + min_dist:
            return False
    return True


def add_resource(kind, item, x, z, radius=0.9, y_offset=0.16):
    occupied.append((x, z, radius, kind))
    return {"kind": kind, "item": item, "position": [round(x, 3), round(H(x, z), 3), round(z, 3)],
            "radius": radius}


resources = []

# Opening lanes around the Vallon spawn, then both routes and the Scierie-Refuge link.
BRANCHES = [
    ("spawn", -180.2, 543.9), ("spawn", -184.7, 543.3), ("spawn", -178.0, 541.2),
    ("spawn", -186.2, 539.4), ("vallon_refuge", 24, 2.6), ("vallon_refuge", 64, -3.2),
    ("vallon_refuge", 112, 3.0), ("vallon_scierie", 30, -2.6), ("vallon_scierie", 72, 2.8),
    ("vallon_scierie", 120, -3.0), ("scierie_refuge", 42, 3.0), ("scierie_refuge", 78, -3.0),
]
for entry in BRANCHES:
    if entry[0] == "spawn":
        x, z = entry[1], entry[2]
    else:
        x, z = route_point(entry[0], entry[1], entry[2])[::2]
    resources.append(add_resource("branch", "primitive_branch", x, z, 0.75))

BUSHES = [
    ("spawn", -176.2, 533.6),
    ("vallon_scierie", 18, 3.3), ("vallon_scierie", 46, -3.4), ("vallon_scierie", 86, 3.6),
    ("vallon_scierie", 148, 4.0), ("vallon_scierie", 332, -3.6), ("vallon_scierie", 458, 3.4),
    ("vallon_refuge", 20, -3.6), ("vallon_refuge", 54, 3.4), ("vallon_refuge", 96, -3.8),
    ("vallon_refuge", 150, 3.6), ("vallon_refuge", 214, -3.8),
    ("scierie_refuge", 34, 3.5), ("scierie_refuge", 76, -3.4), ("scierie_refuge", 178, 3.6),
    ("scierie_refuge", 366, -4.0), ("scierie_refuge", 470, 3.6), ("scierie_refuge", 508, -3.4),
]
for key, s, lat in BUSHES:
    if key == "spawn":
        x, z = s, lat
    else:
        x, z = route_point(key, s, lat)[::2]
    if can_place(x, z, min_dist=1.8):
        resources.append(add_resource("bush", "woody_bush", x, z, 1.3))
    else:
        print("skip bush", key, s, lat)

FIBERS = [
    ("spawn", -187.6, 534.2),
    # Vallon -> Scierie before and after bridge 1
    ("vallon_scierie", 23, -2.9), ("vallon_scierie", 38, 2.9), ("vallon_scierie", 60, -3.6),
    ("vallon_scierie", 98, 3.0), ("vallon_scierie", 140, -3.4), ("vallon_scierie", 186, 3.4),
    ("vallon_scierie", 330, -3.2), ("vallon_scierie", 470, 3.4),
    # Vallon -> Refuge
    ("vallon_refuge", 26, 3.0), ("vallon_refuge", 48, -3.2), ("vallon_refuge", 78, 3.2),
    ("vallon_refuge", 118, -3.4), ("vallon_refuge", 160, 3.4), ("vallon_refuge", 205, -3.5),
    ("vallon_refuge", 246, 3.4), ("vallon_refuge", 274, -3.4),
    # Scierie -> Refuge
    ("scierie_refuge", 45, 3.4), ("scierie_refuge", 75, -3.5), ("scierie_refuge", 180, 3.6),
    ("scierie_refuge", 230, -3.6), ("scierie_refuge", 300, 3.5), ("scierie_refuge", 425, -3.6),
    ("scierie_refuge", 480, 3.5),
]
for key, s, lat in FIBERS:
    if key == "spawn":
        x, z = s, lat
    else:
        x, z = route_point(key, s, lat)[::2]
    if can_place(x, z, min_dist=1.9):
        resources.append(add_resource("fiber", "fiber_patch", x, z, 1.1))
    else:
        print("skip fiber", key, s, lat)

STONES = [
    ("spawn", -177.2, 538.6), ("spawn", -186.8, 537.4),
    ("vallon_scierie", 22, 2.7), ("vallon_scierie", 34, -2.7), ("vallon_scierie", 52, 3.1),
    ("vallon_scierie", 66, -3.2), ("vallon_scierie", 82, 3.4), ("vallon_scierie", 104, -3.0),
    ("vallon_scierie", 128, 3.2), ("vallon_scierie", 152, -3.6), ("vallon_scierie", 176, 3.0),
    ("vallon_scierie", 205, -3.4), ("vallon_scierie", 336, 3.0), ("vallon_scierie", 392, -3.4),
    ("vallon_scierie", 455, 3.2), ("vallon_scierie", 478, -3.0),
    ("vallon_refuge", 16, 2.8), ("vallon_refuge", 31, -2.6), ("vallon_refuge", 42, 3.2),
    ("vallon_refuge", 58, -3.0), ("vallon_refuge", 74, 3.4), ("vallon_refuge", 92, -3.2),
    ("vallon_refuge", 110, 3.5), ("vallon_refuge", 132, -3.4), ("vallon_refuge", 150, 3.0),
    ("vallon_refuge", 176, -3.6), ("vallon_refuge", 232, 3.0), ("vallon_refuge", 262, -3.0),
    ("scierie_refuge", 28, -3.0), ("scierie_refuge", 52, 3.0), ("scierie_refuge", 170, -3.4),
    ("scierie_refuge", 210, 3.4), ("scierie_refuge", 262, -3.2), ("scierie_refuge", 318, 3.0),
    ("scierie_refuge", 400, -3.4), ("scierie_refuge", 454, 3.0),
]
for key, s, lat in STONES:
    if key == "spawn":
        x, z = s, lat
    else:
        x, z = route_point(key, s, lat)[::2]
    if can_place(x, z, min_dist=1.5):
        resources.append(add_resource("stone", "lab_stone", x, z, 0.7))
    else:
        print("skip stone", key, s, lat)

# --- Minable deposits (alternative stone / iron sources) --------------------
DEPOSITS = []
DEPOSIT_PLAN = [
    ("deposit_stone_a", "lab_stone", "ostravon-stone-cell-deposit", 24, 1, "vallon_scierie", 94, 7.0),
    ("deposit_stone_b", "lab_stone", "ostravon-stone-cell-deposit", 24, 1, "vallon_refuge", 70, -7.0),
    ("deposit_stone_c", "lab_stone", "ostravon-stone-cell-deposit", 24, 1, "scierie_refuge", 242, 7.2),
    ("deposit_iron_a", "lab_iron_ore", "ostravon-fer-cellulaire-v01", 23, 3, "scierie_refuge", 190, -7.0),
    ("deposit_iron_b", "lab_iron_ore", "ostravon-fer-cellulaire-v01", 23, 3, "vallon_scierie", 372, 7.4),
]
for did, resource, asset, capacity, strikes, key, s, lat in DEPOSIT_PLAN:
    x, z = route_point(key, s, lat)[::2]
    if in_reserved(x, z, 1.0) or dist_to_river(x, z) < 10.0 or in_bridge_span(x, z, 1.0):
        print("adjust deposit", did)
        x, z = route_point(key, s + 14, lat * 0.9)[::2]
    occupied.append((x, z, 3.4, "deposit"))
    DEPOSITS.append({"id": did, "kind": "deposit", "resource": resource, "asset": asset,
                     "capacity": capacity, "strikes": strikes,
                     "position": [round(x, 3), round(H(x, z), 3), round(z, 3)],
                     "rotation_y_deg": (len(DEPOSITS) * 73.0) % 360.0, "scale": 1.0})

# --- 68 legacy timber identities relocated in the valley ---------------------
TREE_CONTRACT_MODEL = "labs/world_lab_v02/"
rng = random.Random(20261219)
tree_candidates = []
for key, count, s_ranges in (
    ("vallon_scierie", 22, [(12, 225), (312, 470)]),
    ("vallon_refuge", 20, [(12, 268)]),
    ("scierie_refuge", 16, [(12, 88), (168, 390), (410, 515)]),
):
    for _ in range(count):
        for _attempt in range(400):
            lo, hi = s_ranges[rng.randrange(len(s_ranges))]
            s = rng.uniform(lo, hi)
            side = 1.0 if rng.random() < 0.5 else -1.0
            lat = side * rng.uniform(7.0, 15.5)
            x, y, z = route_point(key, s, lat)
            if not (1.0 < x < 1023 and -1023 < z < 1023):
                continue
            if dist_to_roads(x, z) < 6.0:
                continue
            if dist_to_river(x, z) < 12.0 or H(x, z) < river_water_y(z) + 2.0:
                continue
            if slope_at(x, z) > 0.48:
                continue
            if can_place(x, z, min_dist=4.5, road_min=6.0):
                occupied.append((x, z, 2.6, "timber"))
                tree_candidates.append((x, z, key, s, lat))
                break
# Complete to 68 with trees in the larger site surroundings when needed.
guard = 0
while len(tree_candidates) < 68 and guard < 4000:
    guard += 1
    key = rng.choice(["vallon_scierie", "vallon_refuge", "scierie_refuge"])
    s = rng.uniform(14.0, ROUTES[key]["length"] - 14.0)
    lat = rng.choice([-1.0, 1.0]) * rng.uniform(10.0, 18.0)
    x, y, z = route_point(key, s, lat)
    if dist_to_roads(x, z) < 6.0 or dist_to_river(x, z) < 12.0 or slope_at(x, z) > 0.5:
        continue
    if in_bridge_span(x, z, 2.0) or not can_place(x, z, min_dist=5.0, road_min=6.0):
        continue
    occupied.append((x, z, 2.6, "timber"))
    tree_candidates.append((x, z, key, s, lat))

rng.shuffle(tree_candidates)
TREES = []
for index, (x, z, _key, _s, _lat) in enumerate(tree_candidates[:68]):
    ident = LEGACY[index]
    TREES.append({
        "id": ident["id"], "order": ident["order"], "stock_instance_id": ident["stock_instance_id"],
        "tree_contract": ident["tree_contract"], "kind": "timber",
        "position": [round(x, 3), round(H(x, z), 3), round(z, 3)],
        "rotation_y_deg": round((index * 137.5) % 360.0, 2), "scale": 1.0,
    })
print("timber placed", len(TREES), "of 68")
assert len(TREES) == 68

# --- Decorative conifers, boulders, ground cover -----------------------------
FIR_HEIGHTS = {"fir_a_lod0": 18.7, "fir_a_lod1": 18.5, "fir_b_lod0": 13.9, "fir_b_lod1": 13.7,
               "fir_c_lod0": 14.4, "fir_c_lod1": 12.4}
CONIFERS = []
rng = random.Random(51031)
occupied_backup = list(occupied)


def road_anywhere_point(min_lat, max_lat, rng):
    key = rng.choice(["vallon_scierie", "vallon_refuge", "scierie_refuge"])
    s = rng.uniform(4.0, ROUTES[key]["length"] - 4.0)
    lat = rng.choice([-1.0, 1.0]) * rng.uniform(min_lat, max_lat)
    return route_point(key, s, lat)


for attempt in range(4000):
    if len(CONIFERS) >= 170:
        break
    x, y, z = road_anywhere_point(7.5, 34.0, rng)
    if not (-1023 < x < 1023 and -1023 < z < 1023):
        continue
    if dist_to_roads(x, z) < 6.8 or dist_to_river(x, z) < 11.0:
        continue
    if H(x, z) < river_water_y(z) + 1.5 or slope_at(x, z) > 0.62:
        continue
    if in_bridge_span(x, z, 4.0) or not can_place(x, z, min_dist=3.6, road_min=6.8):
        continue
    # do not crowd the two Vallon camp footprints
    if any(math.hypot(x - c["center"][0], z - c["center"][2]) < c["radius"] + 3.0 for c in CAMPS):
        continue
    if any(math.hypot(x - SPAWN["position"][0], z - SPAWN["position"][2]) < 7.0 for _ in [0]):
        continue
    base = rng.choice(["fir_a", "fir_b", "fir_c"])
    # Always the dense LOD0 card mesh: distant LOD1 cards read as bare giant
    # trunks in the mist, which the Jalon A direction forbids.
    mesh = base + "_lod0"
    scale = rng.uniform(0.62, 0.88)
    occupied.append((x, z, 2.4, "conifer"))
    CONIFERS.append({"mesh": mesh, "position": [round(x, 3), round(H(x, z), 3), round(z, 3)],
                     "scale": round(scale, 3), "rotation_y_deg": round(rng.uniform(0, 360), 1),
                     "trunk_radius": round(0.28 * scale, 3),
                     "height": round(FIR_HEIGHTS[mesh] * scale, 2)})

ROCKS = []
rng = random.Random(51037)
rock_names = ["rock_moss_01", "rock_moss_02", "rock_moss_03", "rock_moss_04", "rock_moss_05", "rock_moss_06"]
for attempt in range(1200):
    if len(ROCKS) >= 26:
        break
    x, y, z = road_anywhere_point(7.0, 22.0, rng)
    if dist_to_roads(x, z) < 6.0 or dist_to_river(x, z) < 10.0 or slope_at(x, z) > 0.6:
        continue
    if in_bridge_span(x, z, 3.0) or in_reserved(x, z, 2.0):
        continue
    if not can_place(x, z, min_dist=4.0, road_min=6.0):
        continue
    scale = rng.uniform(0.65, 1.05)
    occupied.append((x, z, 2.2, "rock"))
    ROCKS.append({"mesh": rng.choice(rock_names),
                  "position": [round(x, 3), round(H(x, z), 3), round(z, 3)],
                  "scale": round(scale, 3), "rotation_y_deg": round(rng.uniform(0, 360), 1),
                  "collider": scale >= 0.8})

# Ground cover: ferns and grasses hugging verges, never on the road.
COVER = {"ferns": [], "grass": [], "moss": []}
rng = random.Random(51041)


def cover_point(min_lat, max_lat):
    key = rng.choice(["vallon_scierie", "vallon_refuge", "scierie_refuge"])
    s = rng.uniform(0.0, ROUTES[key]["length"])
    lat = rng.choice([-1.0, 1.0]) * rng.uniform(min_lat, max_lat)
    x, y, z = route_point(key, s, lat)
    return x, y, z


fern_meshes = ["fern_a", "fern_b", "fern_c", "fern_d"]
grass_meshes = ["grass_large_a", "grass_large_b", "grass_mid_a", "grass_mid_b", "grass_tall_a"]
for _ in range(900):
    if len(COVER["ferns"]) >= 620:
        break
    x, y, z = cover_point(3.2, 16.0)
    if dist_to_roads(x, z) < 2.8 or dist_to_river(x, z) < 10.0 or H(x, z) < river_water_y(z) + 0.6:
        continue
    if in_reserved(x, z, 1.2):
        continue
    if any(math.hypot(x - c[0], z - c[1]) < c[2] + 0.6 for c in occupied):
        continue
    COVER["ferns"].append({"mesh": rng.choice(fern_meshes),
                           "position": [round(x, 3), round(H(x, z), 3), round(z, 3)],
                           "scale": round(rng.uniform(0.85, 1.5), 3),
                           "rotation_y_deg": round(rng.uniform(0, 360), 1)})
for _ in range(1100):
    if len(COVER["grass"]) >= 760:
        break
    x, y, z = cover_point(1.9, 13.0)
    if dist_to_roads(x, z) < 1.7 or dist_to_river(x, z) < 10.0 or H(x, z) < river_water_y(z) + 0.5:
        continue
    if in_reserved(x, z, 1.2):
        continue
    COVER["grass"].append({"mesh": rng.choice(grass_meshes),
                           "position": [round(x, 3), round(H(x, z), 3), round(z, 3)],
                           "scale": round(rng.uniform(0.75, 1.25), 3),
                           "rotation_y_deg": round(rng.uniform(0, 360), 1)})
for entry in CONIFERS + ROCKS:
    for _ in range(2):
        if len(COVER["moss"]) >= 320:
            break
        angle = rng.uniform(0, math.tau)
        rad = rng.uniform(0.6, 2.2)
        x = entry["position"][0] + math.cos(angle) * rad
        z = entry["position"][2] + math.sin(angle) * rad
        if dist_to_roads(x, z) < 3.0 or in_reserved(x, z, 0.8):
            continue
        COVER["moss"].append({"mesh": rng.choice(["moss_tall_a", "moss_b"]),
                              "position": [round(x, 3), round(H(x, z), 3), round(z, 3)],
                              "scale": round(rng.uniform(0.8, 1.4), 3),
                              "rotation_y_deg": round(rng.uniform(0, 360), 1)})

# --- Bridges and river -------------------------------------------------------
BRIDGE_SPECS = []
for index, (a, b) in enumerate(BRIDGES[:2]):
    mid_x = (a[0] + b[0]) * 0.5
    BRIDGE_SPECS.append({
        "id": ["bridge_vallon_scierie", "bridge_scierie_refuge"][index],
        "route": ["vallon_scierie", "scierie_refuge"][index],
        "start": a, "end": b, "center": [mid_x, a[1], a[2]],
        "length": abs(b[0] - a[0]), "width": 5.0, "deck_top_y": a[1],
        "deck_thickness": 0.5, "walkable_half_width": 2.2,
        "water_y": round(river_water_y(a[2]), 2),
        # Bridge 2: the Scierie road joins the deck diagonally from the south
        # bank near the west end, so the south guardrail leaves a 7.4 m mouth
        # there. Bridge 1 is entered along its axis at the two ends (no gap).
        "south_entry_gap_m": 7.4 if index == 1 else 0.0,
    })
RIVER_SECTOR = [p for p in RIVER if 140 <= p[2] <= 640]

# --- Map bounds summary ------------------------------------------------------
def r3(v):
    return round(float(v), 3)

manifest = {
    "schema_version": 1,
    "generator": "tools/valley/generate_manifest.py",
    "seed": 20261219,
    "axis": "Godot X east, Y up, Z south; north = -Z; metres",
    "terrain": {"source": "world/valley/source/Ostravon_2048_0_400.r16", "pixels": 2048,
                "height_range_m": [0, 400], "vertex_spacing_m": 1.0, "region_size_m": 512,
                "origin_xz": [-1024, -1024], "data_directory": "res://world/valley/terrain3d_data"},
    "sites": {k: [r3(v[0]), r3(H(v[0], v[2])), r3(v[2])] for k, v in SITES.items()},
    "layout_sites": SITES,
    "roads": {k: ROUTES[k]["pts"] for k in ROUTES},
    "spawn": SPAWN,
    "camps": CAMPS,
    "refuge": REFUGE,
    "scierie": SCIERIE,
    "station07": STATION07,
    "bridges": BRIDGE_SPECS,
    "river_sector": RIVER_SECTOR,
    "reserved_rects": [{"name": n, "rect": [r3(x) for x in r]} for n, r in RESERVED_RECTS],
    "resources": resources,
    "deposits": DEPOSITS,
    "trees": TREES,
    "conifers": CONIFERS,
    "rocks": ROCKS,
    "cover": COVER,
}

OUT.write_text(json.dumps(manifest, ensure_ascii=False, indent=1), encoding="utf-8")
counts = {}
for entry in resources:
    counts[entry["kind"]] = counts.get(entry["kind"], 0) + 1
print("wrote", OUT)
print("counts:", counts, "deposits", len(DEPOSITS), "trees", len(TREES),
      "conifers", len(CONIFERS), "rocks", len(ROCKS),
      "cover", {k: len(v) for k, v in COVER.items()})
print("routes length", {k: round(v["length"], 1) for k, v in ROUTES.items()})
print("spawn", SPAWN, "camps", [c["center"] for c in CAMPS])
print("refuge", REFUGE["center"], REFUGE["floor_top"], "scierie", SCIERIE["center"], SCIERIE["floor_top"])
print("station07", STATION07)
