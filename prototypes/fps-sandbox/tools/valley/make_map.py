"""Renders the retained Jalon A valley positions map with Pillow + NumPy."""
import json
import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "world" / "valley" / "source"
OUT = ROOT / "docs" / "jalon-a-captures" / "carte-positions-retenues.png"
M = json.loads((ROOT / "world" / "valley" / "valley_manifest.json").read_text(encoding="utf-8"))
RAW = (SRC / "Ostravon_2048_0_400.r16").read_bytes()
H = np.frombuffer(RAW, dtype="<u2").reshape(2048, 2048).astype(np.float32) * 400.0 / 65535.0

X0, X1, Z0, Z1 = -650.0, -10.0, 170.0, 630.0
SCALE = 2.65
MAP_X0, MAP_Y0 = 46, 104
MAP_W = int((X1 - X0) * SCALE)
MAP_H = int((Z1 - Z0) * SCALE)
CANVAS_W, CANVAS_H = MAP_X0 + MAP_W + 440, MAP_Y0 + MAP_H + 76

FONT_DIR = Path(r"C:\Windows\Fonts")
def font(name, size):
    for candidate in (name, "segoeui.ttf", "arial.ttf"):
        try:
            return ImageFont.truetype(str(FONT_DIR / candidate), size)
        except OSError:
            continue
    return ImageFont.load_default()

F_TITLE = font("segoeuib.ttf", 28)
F_SUB = font("segoeui.ttf", 16)
F_LABEL = font("segoeuib.ttf", 15)
F_SMALL = font("segoeui.ttf", 13)
F_TINY = font("segoeui.ttf", 11)
F_LEG = font("segoeui.ttf", 15)
F_LEGB = font("segoeuib.ttf", 16)


def px(x, z):
    return (MAP_X0 + (x - X0) * SCALE, MAP_Y0 + (z - Z0) * SCALE)


def draw_polyline(draw, pts, fill, width, joint="curve"):
    coords = [px(float(p[0]), float(p[2])) for p in pts]
    draw.line(coords, fill=fill, width=width, joint=joint)
    r = width // 2
    for cx, cy in (coords[0], coords[-1]):
        draw.ellipse((cx - r, cy - r, cx + r, cy + r), fill=fill)


def draw_dot(draw, x, z, radius, fill, outline=None, width=1):
    cx, cy = px(x, z)
    draw.ellipse((cx - radius, cy - radius, cx + radius, cy + radius), fill=fill,
                 outline=outline, width=width)


def draw_star(draw, x, z, radius, fill, outline="#101010"):
    cx, cy = px(x, z)
    points = []
    for index in range(10):
        angle = -math.pi / 2 + index * math.pi / 5
        rad = radius if index % 2 == 0 else radius * 0.45
        points.append((cx + math.cos(angle) * rad, cy + math.sin(angle) * rad))
    draw.polygon(points, fill=fill, outline=outline)


def draw_diamond(draw, x, z, radius, fill, outline="#101010"):
    cx, cy = px(x, z)
    draw.polygon([(cx, cy - radius), (cx + radius, cy), (cx, cy + radius), (cx - radius, cy)],
                 fill=fill, outline=outline)


def draw_square(draw, x, z, radius, fill, outline="#101010"):
    cx, cy = px(x, z)
    draw.rectangle((cx - radius, cy - radius, cx + radius, cy + radius), fill=fill,
                   outline=outline, width=1)


def draw_cross(draw, x, z, radius, fill, outline="#101010"):
    cx, cy = px(x, z)
    draw.line([(cx - radius, cy - radius), (cx + radius, cy + radius)], fill=fill, width=4)
    draw.line([(cx - radius, cy + radius), (cx + radius, cy - radius)], fill=fill, width=4)


def text_box(draw, xy, lines, fill, color, border, font_obj=F_LABEL, pad=8, anchor="lt"):
    widths, heights = [], []
    for line in lines:
        box = draw.textbbox((0, 0), line, font=font_obj)
        widths.append(box[2] - box[0])
        heights.append(box[3] - box[1] + 5)
    w = max(widths) + pad * 2
    h = sum(heights) + pad * 2 - 4
    x, y = xy
    if "r" in anchor:
        x -= w
    if "b" in anchor:
        y -= h
    draw.rounded_rectangle((x, y, x + w, y + h), radius=7, fill=fill, outline=border, width=2)
    cy = y + pad
    for line, hh in zip(lines, heights):
        draw.text((x + pad, cy), line, font=font_obj, fill=color)
        cy += hh
    return (x, y, x + w, y + h)


def arrow(draw, start, end, color):
    draw.line([start, end], fill=color, width=2)
    angle = math.atan2(end[1] - start[1], end[0] - start[0])
    size = 11
    for delta in (2.6, -2.6):
        draw.line([end, (end[0] + math.cos(angle + delta) * size,
                         end[1] + math.sin(angle + delta) * size)], fill=color, width=2)


# --- Background ---------------------------------------------------------------
canvas = Image.new("RGB", (CANVAS_W, CANVAS_H), (15, 26, 31))
draw = ImageDraw.Draw(canvas, "RGBA")

xs = np.arange(int(X0), int(X1))
zs = np.arange(int(Z0), int(Z1))
sub = H[np.ix_(zs + 1024, xs + 1024)]
lo, hi = 38.0, 108.0
t = np.clip((sub - lo) / (hi - lo), 0.0, 1.0)
stops = [(0.0, (34, 66, 58)), (0.35, (82, 104, 70)), (0.6, (138, 128, 88)),
         (0.82, (176, 152, 112)), (1.0, (222, 210, 186))]
rgb = np.zeros(sub.shape + (3,), dtype=np.float32)
for (p0, c0), (p1, c1) in zip(stops, stops[1:]):
    mask = (t >= p0) & (t <= p1)
    f = ((t - p0) / max(1e-6, p1 - p0))[..., None]
    for channel in range(3):
        rgb[..., channel][mask] = (np.array(c0[channel]) * (1 - f[..., 0]) + np.array(c1[channel]) * f[..., 0])[mask]
gy, gx = np.gradient(sub)
shade = np.clip(0.82 - gx * 0.09 + gy * 0.11, 0.55, 1.25)
rgb = np.clip(rgb * shade[..., None], 0, 255).astype(np.uint8)
relief = Image.fromarray(rgb, "RGB").resize((MAP_W, MAP_H), Image.Resampling.BICUBIC)
canvas.paste(relief, (MAP_X0, MAP_Y0))

# Contour lines every 10 m (light edge overlay).
above = np.floor(sub / 10.0)
edges = np.zeros_like(above, dtype=bool)
edges[:, 1:] |= above[:, 1:] != above[:, :-1]
edges[1:, :] |= above[1:, :] != above[:-1, :]
edge_img = Image.fromarray((edges * 46).astype(np.uint8), "L").resize((MAP_W, MAP_H), Image.Resampling.BILINEAR)
overlay = Image.new("RGB", (MAP_W, MAP_H), (18, 26, 28))
canvas.paste(overlay, (MAP_X0, MAP_Y0), edge_img)

# Border of map area
draw.rectangle((MAP_X0, MAP_Y0, MAP_X0 + MAP_W, MAP_Y0 + MAP_H), outline=(86, 106, 112), width=2)

# Grid lines every 100 m
for gx_m in range(-600, -10, 100):
    x, _ = px(gx_m, Z0)
    draw.line([(x, MAP_Y0), (x, MAP_Y0 + MAP_H)], fill=(255, 255, 255, 22), width=1)
    draw.text((x + 4, MAP_Y0 + MAP_H + 6), f"{gx_m}", font=F_SMALL, fill=(200, 214, 218))
for gz_m in range(200, 630, 100):
    _, y = px(X0, gz_m)
    draw.line([(MAP_X0, y), (MAP_X0 + MAP_W, y)], fill=(255, 255, 255, 22), width=1)
    draw.text((MAP_X0 - 40, y - 7), f"{gz_m}", font=F_SMALL, fill=(200, 214, 218))
draw.text((MAP_X0 + MAP_W // 2 - 190, MAP_Y0 + MAP_H + 32), "X (m) — est vers la droite  ·  Z (m) — sud vers le bas  ·  nord = −Z",
          font=F_SUB, fill=(220, 230, 232))

# --- River & roads ------------------------------------------------------------
river = M["river_sector"]
coords = [px(float(p[0]), float(p[2])) for p in river]
for width, color in ((24, (44, 86, 102, 150)), (16, (82, 166, 196, 225)), (5, (170, 224, 240, 150))):
    draw.line(coords, fill=color, width=width, joint="curve")
rx, ry = px(float(river[30][0]), float(river[30][2]))
draw.text((rx + 14, ry + 8), "rivière river_xyz (lit suivi)", font=F_SMALL, fill=(190, 236, 248))

road_style = {
    "vallon_scierie": ((255, 203, 120), "Vallon → Scierie  ·  492 m  ·  pont 1"),
    "vallon_refuge": ((242, 155, 110), "Vallon → Refuge  ·  288 m"),
    "scierie_refuge": ((165, 214, 111), "Scierie → Refuge  ·  529 m  ·  pont 2"),
}
for key, pts in M["roads"].items():
    color, label = road_style[key]
    draw_polyline(draw, pts, color + (245,), 7)
label_anchor = {"vallon_scierie": ((-350, 466), (-360, 436)),
                "vallon_refuge": ((-128, 420), (-64, 420)),
                "scierie_refuge": ((-300, 240), (-250, 205))}
for key, (at, box_at) in label_anchor.items():
    color, label = road_style[key]
    box = text_box(draw, px(*box_at), [label], (18, 32, 36, 230), color, color, F_SMALL, 6)
    arrow(draw, ((box[0] + box[2]) / 2, (box[1] + box[3]) / 2), px(*at), color)

# Bridges
for bridge in M["bridges"]:
    a, b = bridge["start"], bridge["end"]
    x0, y0 = px(a[0], a[2] - 3.4)
    x1, y1 = px(b[0], b[2] + 3.4)
    draw.rectangle((min(x0, x1), min(y0, y1), max(x0, x1), max(y0, y1)), fill=(214, 177, 122, 255),
                   outline=(58, 42, 24, 255), width=3)
    mid = ((a[0] + b[0]) / 2, a[2])
    if "vallon" in bridge["id"]:
        label = ["PONT 1 — tablier Y=55 m, 60 m", "Vallon–Scierie · Z=477"]
    else:
        label = ["PONT 2 — tablier Y=67 m, 60 m", "Scierie–Refuge · Z=249"]
    tx, ty = px(mid[0], mid[1] - 10 if "vallon" in bridge["id"] else mid[1] + 16)
    box = text_box(draw, (tx, ty), label, (20, 30, 34, 235), (255, 226, 176), (214, 177, 122),
                   F_SMALL, 6, "mb" if "vallon" in bridge["id"] else "lt")
    arrow(draw, ((box[0] + box[2]) / 2, (box[1] + box[3]) / 2), px(mid[0], mid[1]), (255, 226, 176))

# --- Decorative conifers, timber, resources ------------------------------------
for conifer in M["conifers"]:
    x, y = px(conifer["position"][0], conifer["position"][2])
    s = 4
    draw.polygon([(x, y - s), (x + s * 0.8, y + s * 0.8), (x - s * 0.8, y + s * 0.8)],
                 fill=(50, 112, 76, 170))
for tree in M["trees"]:
    x, y = px(tree["position"][0], tree["position"][2])
    draw.rectangle((x - 4, y - 4, x + 4, y + 4), fill=(156, 232, 132), outline=(18, 50, 28), width=1)
for entry in M["resources"]:
    x, y = px(entry["position"][0], entry["position"][2])
    kind = entry["kind"]
    if kind == "branch":
        draw.ellipse((x - 3, y - 3, x + 3, y + 3), fill=(201, 139, 74), outline=(20, 12, 6))
    elif kind == "stone":
        draw.ellipse((x - 4, y - 4, x + 4, y + 4), fill=(206, 212, 218), outline=(20, 24, 28))
    elif kind == "fiber":
        draw_diamond(draw, 0, 0, 0, (0, 0, 0))  # placeholder no-op
for entry in M["resources"]:
    x, y = px(entry["position"][0], entry["position"][2])
    kind = entry["kind"]
    if kind == "fiber":
        draw.polygon([(x, y - 6), (x + 5, y), (x, y + 6), (x - 5, y)], fill=(79, 209, 165), outline=(8, 34, 26))
    elif kind == "bush":
        draw.ellipse((x - 7, y - 6, x + 7, y + 6), fill=(126, 91, 58), outline=(34, 20, 10), width=1)
for deposit in M["deposits"]:
    draw_star(draw, deposit["position"][0], deposit["position"][2], 10, (227, 217, 255), (28, 19, 43))

# --- Structures ---------------------------------------------------------------
sc = M["scierie"]
rf = M["refuge"]
# Scierie building, dock, ramp, stairs
x0, y0 = px(-570.5, 304.5)
x1, y1 = px(-561.5, 317.0)
draw.rectangle((x0, y0, x1, y1), fill=(185, 130, 76, 235), outline=(255, 240, 208), width=3)
deck_a = px(-562.0, 306.0)
deck_b = px(-558.6, 316.0)
draw.rectangle((deck_a[0], deck_a[1], deck_b[0], deck_b[1]), fill=(255, 210, 138, 190), outline=(255, 240, 208), width=2)
draw.line([px(-560.3, 326.2), px(-560.3, 316.0)], fill=(255, 227, 168), width=7)
draw.line([px(-558.6, 314.25), px(-555.9, 314.25)], fill=(255, 107, 91), width=5)
draw_dot(draw, -560.1, 310.2, 8, (255, 244, 194), (58, 42, 16), 2)
draw_cross(draw, -555.88, 314.25, 7, (255, 107, 91))
box = text_box(draw, px(-620, 342), ["SCIERIE — centre (-566, 311)", "plancher Y=66.20 · quai + rampe à l'ouest",
                                     "stock commun 8 planches (-560.1, 310.2)", "marches cassées (-555.9, 314.3) · 2 bois"],
               (20, 33, 36, 238), (255, 240, 208), (255, 210, 138), F_SMALL, 8)
arrow(draw, (box[2] - 30, (box[1] + box[3]) / 2 + 10), px(-559.5, 311.5), (255, 210, 138))

# Station 07
sx0, sy0 = px(-547.5, 273.5)
sx1, sy1 = px(-532.5, 282.5)
draw.rectangle((sx0, sy0, sx1, sy1), fill=(120, 142, 152, 230), outline=(255, 220, 168), width=2)
text_box(draw, px(-524, 263), ["STATION 07", "poste de maintenance", "(-540, 278) · Y=65.55"], (20, 33, 36, 230),
         (255, 220, 168), (120, 142, 152), F_SMALL, 6)

# Refuge
x0, y0 = px(-31.0, 294.0)
x1, y1 = px(-23.0, 306.0)
draw.rectangle((x0, y0, x1, y1), fill=(185, 130, 76, 235), outline=(255, 240, 208), width=3)
draw_dot(draw, -24.8, 302.6, 7, (255, 214, 107), (58, 42, 16), 2)
box = text_box(draw, px(-106, 320), ["REFUGE — centre (-27, 300)", "plancher Y=68.15 · porte ouverte à l'ouest",
                                     "marchand (-24.8, 302.6) · comptoir"], (20, 33, 36, 238), (255, 240, 208),
               (255, 210, 138), F_SMALL, 8)
arrow(draw, (box[2] - 20, (box[1] + box[3]) / 2 + 6), px(-28.5, 300.5), (255, 210, 138))

# Camps
for camp in M["camps"]:
    cx, cz = camp["center"][0], camp["center"][2]
    x, y = px(cx, cz)
    radius = camp["radius"] * SCALE
    draw.ellipse((x - radius, y - radius, x + radius, y + radius), fill=(216, 179, 106, 60),
                 outline=(244, 213, 141, 230), width=3)
    label = "camp ouest\n(-199, 540)\nconstructible" if cx < -182 else "camp est\n(-165, 540)\nconstructible"
    draw.multiline_text((x, y), label, font=F_SMALL, fill=(255, 232, 184), anchor="mm",
                        align="center", stroke_width=2, stroke_fill=(10, 18, 20))

# Spawn, fork, deposits labels
spawn = M["spawn"]["position"]
draw_star(draw, spawn[0], spawn[2], 15, (255, 255, 255), (10, 10, 10))
box = text_box(draw, px(-272, 588), ["DÉPART VALLON (-182, 546) · Y=51.0",
                                      "première personne · sac vide · 0 crédit"], (20, 33, 36, 238),
               (255, 255, 255), (255, 255, 255), F_SMALL, 8)
arrow(draw, ((box[0] + box[2]) / 2, box[1]), px(spawn[0], spawn[2]), (255, 255, 255))
draw_dot(draw, -182, 528, 8, (255, 180, 73), (42, 26, 5), 2)
fork_box = text_box(draw, px(-430, 612), ["Vallon / fourche (-182, 528) · Y=51.1", "panneau ← SCIERIE · REFUGE →"], (20, 33, 36, 230),
                    (255, 224, 166), (255, 180, 73), F_SMALL, 6)
arrow(draw, (fork_box[2], (fork_box[1] + fork_box[3]) / 2), px(-182, 528), (255, 180, 73))

# North arrow and scale bar
ax, ay = px(-34, 214)
draw.line([(ax, ay), (ax, ay - 52)], fill=(255, 224, 166), width=4)
draw.polygon([(ax, ay - 64), (ax - 10, ay - 44), (ax + 10, ay - 44)], fill=(255, 224, 166))
draw.text((ax, ay - 82), "N (−Z)", font=F_LABEL, fill=(255, 224, 166), anchor="mm")
sx, sy = px(-120, 612)
draw.line([(sx, sy), (sx + 100 * SCALE, sy)], fill=(255, 255, 255), width=6)
draw.line([(sx, sy - 8), (sx, sy + 8)], fill=(255, 255, 255), width=3)
draw.line([(sx + 100 * SCALE, sy - 8), (sx + 100 * SCALE, sy + 8)], fill=(255, 255, 255), width=3)
draw.text((sx + 50 * SCALE, sy - 18), "100 m", font=F_LABEL, fill=(255, 255, 255), anchor="mm")

# --- Title ---------------------------------------------------------------------
draw.text((MAP_X0, 22), "OSTRAVON · JALON A · CARTE DES POSITIONS RÉELLEMENT RETENUES", font=F_TITLE,
          fill=(255, 224, 166))
draw.text((MAP_X0, 60), "Vallon · Refuge · Scierie — relief r16 (0–400 m) rechargé dans Terrain3D, Y = hauteur du terrain retenue",
          font=F_SUB, fill=(206, 222, 226))

# --- Legend panel --------------------------------------------------------------
lx = MAP_X0 + MAP_W + 26
ly = MAP_Y0
draw.rounded_rectangle((lx, ly, CANVAS_W - 18, ly + MAP_H), radius=10, fill=(18, 35, 39, 245),
                       outline=(75, 91, 96), width=2)
draw.text((lx + 16, ly + 14), "LÉGENDE", font=F_LEGB, fill=(255, 224, 166))
cy = ly + 48
legend_items = [
    ("star", (255, 255, 255), "Départ Vallon (-182, 546)"),
    ("dot", (255, 180, 73), "Fourche / sites de référence"),
    ("line", (255, 203, 120), "Vallon → Scierie 492 m (pont 1)"),
    ("line", (242, 155, 110), "Vallon → Refuge 288 m"),
    ("line", (165, 214, 111), "Scierie → Refuge 529 m (pont 2)"),
    ("rect", (214, 177, 122), "Ponts : tabliers 60 m + garde-corps"),
    ("line", (82, 166, 196), "Rivière river_xyz (secteur Z 141–637)"),
    ("square", (156, 232, 132), "68 pins récoltables (IDs 3101–3168)"),
    ("tri", (50, 112, 76), "170 conifères décoratifs (LOD0)"),
    ("dot", (201, 139, 74), "12 branches au sol"),
    ("bush", (126, 91, 58), "17 buissons ligneux"),
    ("diamond", (79, 209, 165), "20 plants de fibres"),
    ("dot", (206, 212, 218), "31 galets / pierres"),
    ("star_small", (227, 217, 255), "5 gisements minables (3 pierre, 2 fer)"),
    ("rect_build", (185, 130, 76), "Bâtiments Refuge / Scierie (kit)"),
    ("rect_station", (120, 142, 152), "Station 07 (poste maintenance)"),
    ("depot", (255, 244, 194), "Stock commun 8 planches"),
    ("cross", (255, 107, 91), "Marches cassées (réparation 2 bois)"),
    ("dashed", (244, 213, 141), "2 emprises de camp constructibles"),
]
for kind, color, label in legend_items:
    ix, iy = lx + 26, cy
    if kind in ("dot", "bush", "star_small"):
        r = 9 if kind == "bush" else 6
        draw.ellipse((ix - r, iy - r + 1, ix + r, iy + r + 1), fill=color, outline=(15, 20, 22))
    elif kind == "star":
        draw_star(draw, 0, 0, 0, color) if False else None
        pts = []
        for index in range(10):
            angle = -math.pi / 2 + index * math.pi / 5
            rad = 10 if index % 2 == 0 else 4.5
            pts.append((ix + math.cos(angle) * rad, iy + math.sin(angle) * rad))
        draw.polygon(pts, fill=color, outline=(10, 10, 10))
    elif kind == "square":
        draw.rectangle((ix - 7, iy - 5, ix + 7, iy + 7), fill=color, outline=(18, 50, 28))
    elif kind == "diamond":
        draw.polygon([(ix, iy - 7), (ix + 7, iy + 1), (ix, iy + 9), (ix - 7, iy + 1)], fill=color, outline=(8, 34, 26))
    elif kind == "tri":
        draw.polygon([(ix, iy - 7), (ix + 8, iy + 7), (ix - 8, iy + 7)], fill=color, outline=(10, 30, 18))
    elif kind == "line":
        draw.line([(ix - 13, iy + 1), (ix + 13, iy + 1)], fill=color, width=6)
    elif kind == "rect":
        draw.rectangle((ix - 13, iy - 4, ix + 13, iy + 6), fill=color, outline=(40, 30, 16), width=2)
    elif kind == "rect_build":
        draw.rectangle((ix - 10, iy - 6, ix + 10, iy + 8), fill=color, outline=(255, 240, 208), width=2)
    elif kind == "rect_station":
        draw.rectangle((ix - 10, iy - 6, ix + 10, iy + 8), fill=color, outline=(255, 220, 168), width=2)
    elif kind == "depot":
        draw.ellipse((ix - 7, iy - 5, ix + 7, iy + 9), fill=color, outline=(58, 42, 16), width=2)
    elif kind == "cross":
        draw.line([(ix - 7, iy - 5), (ix + 7, iy + 9)], fill=color, width=4)
        draw.line([(ix - 7, iy + 9), (ix + 7, iy - 5)], fill=color, width=4)
    elif kind == "dashed":
        for off in (-12, 0, 12):
            draw.ellipse((ix + off - 5, iy - 4, ix + off + 5, iy + 6), outline=color, width=2)
    draw.text((ix + 26, iy - 9), label, font=F_LEG, fill=(224, 233, 235))
    cy += 29

cy += 8
draw.line([(lx + 16, cy), (CANVAS_W - 34, cy)], fill=(75, 91, 96), width=1)
cy += 12
draw.text((lx + 16, cy), "POSITIONS RETENUES (m)", font=F_LEGB, fill=(255, 224, 166))
cy += 26
table = [
    "Vallon départ · (-182.0, 51.0, 546.0) · yaw 0° (−Z)",
    "Fourche Vallon · (-182.0, 51.2, 528.0)",
    "Camp ouest · (-199.0, 51.0, 540.0) · r 5.5 m libre",
    "Camp est · (-165.0, 51.0, 540.0) · r 5.5 m libre",
    "Scierie centre · (-566.0, 65.0, 311.0) · yaw 90°",
    "Scierie plancher · Y=66.20 m · quai 10 × 3.4 m",
    "Rampe quai · X=-560.3, Z 325.0 → 316.0 (9 m)",
    "Marches · X -558.6 → -555.9, Z=314.25 · Y 64.74→66.2",
    "Stock planches · (-560.1, 66.20, 310.2) · 8 unités",
    "Station 07 · (-540.0, 65.55, 278.0) · Y=65.55",
    "Refuge centre · (-27.0, 68.15, 300.0) · yaw -90°",
    "Marchand · (-24.8, 68.15, 302.6) · comptoir local",
    "Pont 1 · Z=477, X -407 → -347, tablier Y=55.0",
    "Pont 2 · Z=249, X -466 → -406, tablier Y=67.0",
    "Rivière · secteur Z 141 → 637 (125 pts, 10 m)",
    "Relief · r16 2048², 0–400 m, 1 m, 16 régions 512",
]
for line in table:
    draw.text((lx + 16, cy), line, font=F_SMALL, fill=(208, 223, 226))
    cy += 22

OUT.parent.mkdir(parents=True, exist_ok=True)
canvas.save(OUT, optimize=True)
print("wrote", OUT, OUT.stat().st_size, canvas.size)
