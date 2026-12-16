#!/usr/bin/env python3
"""Bakes a survey map of a world for the map page (scripts/endless/ui/map_page.gd)
and as large labelled sheets to look at outside the game. Made for Nahanni.

    python tools/map_survey.py                      # dump + bake, about 6-8 min
    python tools/map_survey.py --from-dump scratch/survey_nahanni   # bake only, ~40 s

The dump (tools/harness/survey_dump.gd, headless, --world=nahanni) reads the
game's own generator: ground heights and river/pond water every 8 m, the real
trees the woods stand (each block built as the game builds it) counted every
16 m, the placed sites in play, the falls the game dresses, the start. The bake
draws from it:

  assets/ui/map/land_nahanni.png   land: height tint, hill shade, contours
                                   (25 m, firm 250 m), water, the trees as a
                                   green wash darker where stands are thicker
  assets/ui/map/open_nahanni.png   open ground: flat, dry, treeless, far from
                                   any placed site (the page's toggle layer)
  scripts/endless/ui/map_land_nahanni.gd   the box, the start, the places
  captures/nahanni_map/nahanni_map.png       labelled sheet (km grid, names)
  captures/nahanni_map/nahanni_map_open.png  the same with open ground on

x right, z down: north (-z) up. The bake is a snapshot: rerun after the land,
the woods or the placed sites change, then import (python tools/godot.py
--import). Needs PIL and numpy.
"""
import argparse, json, math, os, subprocess, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BOX = "-5120,-4560,5120,5680"

# The sites' names on the map, by handle; their glyph (near_glyphs.gd) by kind.
NAMES = {
    "nahanni/great_ring": ("Great ring", "henge"), "nahanni/avenue": ("Avenue", "henge"),
    "nahanni/narrows_gate": ("Narrows gate", "henge"), "nahanni/drowned_ring": ("Drowned ring", "henge"),
    "nahanni/lake_arc": ("Lake arc", "henge"), "nahanni/isle_viaduct": ("Viaduct", "aqueduct"),
    "nahanni/ridge_cathedral": ("Cathedral", "cathedral"), "nahanni/isle_lake": ("Lake aqueduct", "aqueduct"),
    "nahanni/gorge_gate4": ("Gorge gate", "ruin"), "nahanni/gorge_bridge4": ("Gorge bridge", "ruin"),
    "nahanni/gorge_slalom4": ("Gorge slalom", "ruin"),
}
FALL_NAMES = {"FinFall0": "Fin falls", "ValeFall0": "Gorge falls"}
GLYPH = {"henge": "rock", "aqueduct": "arch", "cathedral": "temple", "ruin": "ruin", "falls": "falls"}
# Landforms named on the sheet only (the page names the places).
LANDFORMS = [("THE GORGE", -1450, -1300), ("WEST LAKE", -2600, -3350), ("EAST LAKE", 2830, -3050),
             ("THE NARROWS", -950, 3200), ("MAIN VALLEY", 330, 1500), ("SIDE VALLEY", -1750, 2550)]

RAMP_M = [0, 8, 30, 120, 300, 600, 1000, 1500, 2200, 2800, 3400]
RAMP = np.array([[226, 214, 166], [212, 214, 156], [200, 210, 140], [192, 204, 132], [196, 196, 128],
                 [196, 180, 124], [184, 160, 122], [160, 146, 132], [150, 148, 150], [214, 216, 220],
                 [244, 246, 248.0]])
LAKE = np.array([92, 156, 178.0])
DEEP = np.array([48, 108, 142.0])
RIVER = np.array([70, 140, 178.0])
FOREST = np.array([38, 86, 46.0])
CONTOUR = np.array([70, 58, 34.0])
INK = np.array([40, 36, 30.0])
OPEN = (226, 92, 40)


def dump(box, out):
    cmd = [sys.executable, os.path.join(ROOT, "tools", "drive.py"), "tools/harness/survey_dump.gd", "--timeout", "2400", "--",
           "--box=" + box, "--step=8", "--tree-cell=16", "--out=" + out, "--scene-args", "--world=nahanni"]
    r = subprocess.run(cmd, cwd=ROOT)
    if r.returncode != 0:
        sys.exit(r.returncode)


def load(base):
    meta = json.load(open(os.path.join(ROOT, base + ".json")))
    raw = open(os.path.join(ROOT, base + ".bin"), "rb").read()
    nx, nz, tnx, tnz = meta["nx"], meta["nz"], meta["tnx"], meta["tnz"]
    n = nx * nz
    h = np.frombuffer(raw, np.float32, n).reshape(nz, nx)
    w = np.frombuffer(raw, np.float32, n, n * 4).reshape(nz, nx)
    t = np.frombuffer(raw, np.uint16, tnx * tnz, n * 8).reshape(tnz, tnx).astype(np.float32)
    return meta, h, w, t


def blur(a, r):
    out = a.astype(np.float64)
    if r <= 0:
        return out.astype(np.float32)
    k = 2 * r + 1
    for _ in range(2):
        c = np.cumsum(np.pad(out, ((r + 1, r), (0, 0)), mode="edge"), axis=0)
        out = (c[k:] - c[:-k]) / k
        c = np.cumsum(np.pad(out, ((0, 0), (r + 1, r)), mode="edge"), axis=1)
        out = (c[:, k:] - c[:, :-k]) / k
    return out.astype(np.float32)


def grow(m, r):
    """A boolean mask grown r cells (a square, step by step)."""
    out = m.copy()
    for _ in range(r):
        g = out.copy()
        g[1:, :] |= out[:-1, :]; g[:-1, :] |= out[1:, :]
        g[:, 1:] |= out[:, :-1]; g[:, :-1] |= out[:, 1:]
        out = g
    return out


def shrink(m, r):
    return ~grow(~m, r)


def resize(a, px, how=Image.BICUBIC):
    return np.asarray(Image.fromarray(a.astype(np.float32), mode="F").resize((px, px), how), dtype=np.float32)


def edges(mask):
    e = np.zeros(mask.shape, dtype=bool)
    e[:, 1:] |= mask[:, 1:] != mask[:, :-1]
    e[1:, :] |= mask[1:, :] != mask[:-1, :]
    return e


def over(rgb, a, col):
    a = a[..., None]
    return rgb * (1 - a) + col * a


def layers(meta, h, w, t):
    """The world's layers on the dump's 8 m grid: water, tree density (0..1),
    open ground."""
    sea, step = meta["sea"], meta["step"]
    x0, z0 = meta["box"][0], meta["box"][1]
    nz, nx = h.shape
    lake = h < sea
    river = np.isfinite(w) & (w > h - 0.3)
    pond = np.zeros(h.shape, dtype=bool)
    zz, xx = (np.mgrid[0:nz, 0:nx] + 0.5) * step
    zz += z0; xx += x0
    for p in meta["ponds"]:
        pond |= (xx - p["x"]) ** 2 + (zz - p["z"]) ** 2 <= p["radius"] ** 2
    water = lake | river | pond
    # Trees a 16 m cell to the 8 m grid, then a density: a 48 m neighbourhood's
    # trees against a thick stand's.
    tf = np.asarray(Image.fromarray(t, mode="F").resize((nx, nz), Image.NEAREST), dtype=np.float32) / 4.0
    near = blur(tf, 2)
    thick = max(float(np.percentile(near[near > 0.02], 97)) if (near > 0.02).any() else 1.0, 0.05)
    dens = np.clip(near / thick, 0, 1)
    # Open ground: the slope over ~24 m under 0.1 (about 6 degrees), dry and
    # 24 m from water, near treeless, 250 m past any placed site's clear and
    # 200 m from a fall, then opened so specks under ~50 m go.
    soft = blur(h, 1)
    gz, gx = np.gradient(soft, step)
    slope = blur(np.hypot(gx, gz), 2)
    far = np.ones(h.shape, dtype=bool)
    for s in meta["sites"]:
        r = 250.0 + float(s.get("clear", 0.0))
        far &= (xx - s["x"]) ** 2 + (zz - s["z"]) ** 2 > r * r
    for f in meta["falls"]:
        far &= (xx - f["x"]) ** 2 + (zz - f["z"]) ** 2 > 200.0 ** 2
    sx, sz = meta["start"]
    far &= (xx - sx) ** 2 + (zz - sz) ** 2 > 150.0 ** 2
    open_ = (slope < 0.1) & ~grow(water, 3) & (blur(tf, 2) < 0.06) & far & (h > sea + 1.0)
    open_ = grow(shrink(open_, 3), 3) & open_
    return water, lake, river | pond, dens, open_, slope


def paint(meta, h, w, water, lake, stream, dens, px):
    sea = meta["sea"]
    span = meta["box"][2] - meta["box"][0]
    m_px = span / px
    H = resize(h, px)
    soft = blur(H, 2)
    rel = soft - sea
    tint = np.where(rel < 30.0, rel, np.floor(rel / 25.0) * 25.0)
    rgb = np.dstack([np.interp(tint, RAMP_M, RAMP[:, i]) for i in range(3)])
    # Shade from the north-west: ink on paper.
    gz, gx = np.gradient(soft, m_px)
    n = np.dstack((-gx, -gz, np.full(H.shape, 1.4, np.float32)))
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    lit = n @ np.array([-0.5, -0.55, 0.67]) - 0.67
    rgb = rgb * np.clip(1.0 + 1.05 * lit, 0.5, 1.15)[..., None]
    # The woods: a green wash, darker where the stands are thicker.
    D = np.clip(resize(dens, px), 0, 1)
    rgb = over(rgb, 0.78 * D ** 0.75, FOREST * (1.15 - 0.35 * D[..., None]))
    land = resize(1.0 - water.astype(np.float32), px) > 0.5
    contours = lambda every: edges(np.floor(rel / every)) & land
    rgb = over(rgb, contours(25.0) * 0.16, CONTOUR)
    rgb = over(rgb, grow(contours(250.0), 1) * 0.38, CONTOUR)
    # Water: lakes darker with depth, rivers and ponds a brighter blue.
    L = resize(lake.astype(np.float32), px) > 0.5
    S = resize(stream.astype(np.float32), px) > 0.35
    depth = np.clip((sea - H) / 40.0, 0, 1)[..., None]
    rgb = np.where(L[..., None], LAKE * (1 - depth) + DEEP * depth, rgb)
    rgb = np.where(S[..., None] & ~L[..., None], RIVER, rgb)
    wet = L | S
    rgb = over(rgb, edges(wet) * 0.75, np.array([30, 74, 100.0]))
    return Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8)), H


def paint_open(open_, px):
    O = resize(open_.astype(np.float32), px) > 0.5
    rgba = np.zeros((px, px, 4), np.uint8)
    yy, xx = np.mgrid[0:px, 0:px]
    hatch = ((xx + yy) // 4) % 3 == 0
    rgba[O] = (*OPEN, 92)
    rgba[O & hatch] = (*OPEN, 150)
    e = grow(edges(O), 1) & O
    rgba[e] = (150, 50, 20, 230)
    return Image.fromarray(rgba, "RGBA")


def places(meta):
    out = []
    for s in meta["sites"]:
        name, kind = NAMES.get(s["handle"], (s["handle"].split("/")[-1].replace("_", " ").capitalize(), "ruin"))
        out.append((name, kind, GLYPH.get(kind, "ruin"), s["x"], s["z"]))
    for f in meta["falls"]:
        out.append((FALL_NAMES.get(f["name"], "Falls"), "falls", "falls", f["x"], f["z"]))
    return out


META_GD = '''extends RefCounted
## Written by tools/map_survey.py with the pictures beside it: what the map
## page's Nahanni survey covers. Bake again rather than edit.

const PICTURE := "res://assets/ui/map/land_nahanni.png"
## Flat, dry, treeless ground far from any placed site (the page's toggle).
const OPEN := "res://assets/ui/map/open_nahanni.png"
const SEED := %d
const WORLD := "nahanni"
## The pictures' box, world x and z (m): x right, z down.
const BOX := Rect2(%.1f,%.1f,%.1f,%.1f)
const START := Vector2(%.1f,%.1f)
## The places: [name, kind, glyph, x, z].
const PLACES := [
%s]
'''


def font(size):
    for p in (os.path.join(ROOT, "assets", "fonts", "CormorantGaramond-SemiBold-latin.ttf"), "arial.ttf", "DejaVuSans.ttf"):
        try:
            return ImageFont.truetype(p, size)
        except OSError:
            continue
    return ImageFont.load_default()


def sheet(land, open_img, meta, pl, path):
    x0, z0, x1, z1 = meta["box"]
    px = land.size[0]
    M = 150
    img = Image.new("RGB", (px + 2 * M, px + 2 * M + 120), (236, 229, 208))
    base = land.convert("RGBA")
    if open_img is not None:
        base = Image.alpha_composite(base, open_img.resize((px, px), Image.NEAREST))
    img.paste(base.convert("RGB"), (M, M))
    d = ImageDraw.Draw(img, "RGBA")
    to = lambda x, z: (M + (x - x0) / (x1 - x0) * px, M + (z - z0) / (z1 - z0) * px)
    f_edge, f_name, f_land, f_title = font(30), font(34), font(40), font(64)
    # The kilometre grid, coordinates along the edges.
    for v in range(int(math.ceil(x0 / 1000)) * 1000, int(x1) + 1, 1000):
        sx, _ = to(v, z0)
        d.line([(sx, M), (sx, M + px)], fill=(30, 26, 20, 70), width=2)
        for y, anchor in ((M - 12, "mb"), (M + px + 12, "mt")):
            d.text((sx, y), "x %d" % v if v else "x 0", font=f_edge, fill=(40, 36, 30), anchor=anchor)
    for v in range(int(math.ceil(z0 / 1000)) * 1000, int(z1) + 1, 1000):
        _, sy = to(x0, v)
        d.line([(M, sy), (M + px, sy)], fill=(30, 26, 20, 70), width=2)
        for x, anchor in ((M - 12, "rm"), (M + px + 12, "lm")):
            d.text((x, sy), "z %d" % v, font=f_edge, fill=(40, 36, 30), anchor=anchor)
    d.rectangle([M - 2, M - 2, M + px + 2, M + px + 2], outline=(40, 36, 30), width=4)
    for name, x, z in LANDFORMS:
        d.text(to(x, z), name, font=f_land, fill=(30, 50, 70, 200), anchor="mm", stroke_width=3, stroke_fill=(236, 229, 208, 160))
    for name, kind, glyph, x, z in pl:
        sx, sy = to(x, z)
        col = (40, 90, 140) if kind == "falls" else (40, 36, 30)
        d.ellipse([sx - 11, sy - 11, sx + 11, sy + 11], fill=(239, 232, 212), outline=col, width=5)
        d.text((sx + 18, sy), name, font=f_name, fill=col, anchor="lm", stroke_width=4, stroke_fill=(239, 232, 212))
    sx, sy = to(*meta["start"])
    d.polygon([(sx, sy - 16), (sx + 14, sy + 10), (sx - 14, sy + 10)], fill=(194, 80, 28), outline=(40, 36, 30))
    d.text((sx + 18, sy), "Start", font=f_name, fill=(194, 80, 28), anchor="lm", stroke_width=4, stroke_fill=(239, 232, 212))
    # Title and legend under the map.
    y = M + px + 70
    d.text((M, y), "Nahanni survey" + (" - open ground" if open_img is not None else ""), font=f_title, fill=(40, 36, 30), anchor="lm")
    lx = M + 900
    for label, col in (("water", tuple(int(c) for c in RIVER)), ("trees (darker: thicker)", tuple(int(c) for c in FOREST))) + \
            ((("open ground: flat, dry, treeless, 250 m past placed sites", OPEN),) if open_img is not None else ()):
        d.rectangle([lx, y - 18, lx + 36, y + 18], fill=col, outline=(40, 36, 30))
        d.text((lx + 50, y), label, font=f_edge, fill=(40, 36, 30), anchor="lm")
        lx += 120 + int(d.textlength(label, font=f_edge))
    d.text((M + px, M + px + 120), "north up (-z); grid 1 km; contours 25 m, firm 250 m; %.1f m a px" % ((x1 - x0) / px),
           font=f_edge, fill=(90, 84, 70), anchor="rm")
    img.save(path, optimize=True)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--box", default=BOX, help="x0,z0,x1,z1 (world m), square")
    ap.add_argument("--px", type=int, default=3072, help="the page's picture side")
    ap.add_argument("--sheet-px", type=int, default=5120, help="the sheets' map side")
    ap.add_argument("--from-dump", default="", help="a survey dump already made (base path, no extension)")
    args = ap.parse_args()
    base = args.from_dump or "scratch/survey_nahanni"
    if not args.from_dump:
        dump(args.box, base)
    meta, h, w, t = load(base)
    water, lake, stream, dens, open_, _ = layers(meta, h, w, t)
    land, _ = paint(meta, h, w, water, lake, stream, dens, args.px)
    ui = os.path.join(ROOT, "assets", "ui", "map")
    os.makedirs(ui, exist_ok=True)
    land.save(os.path.join(ui, "land_nahanni.png"), optimize=True)
    paint_open(open_, args.px // 2).save(os.path.join(ui, "open_nahanni.png"), optimize=True)
    pl = places(meta)
    x0, z0, x1, z1 = meta["box"]
    rows = "".join('\t["%s","%s","%s",%.1f,%.1f],\n' % p for p in pl)
    with open(os.path.join(ROOT, "scripts", "endless", "ui", "map_land_nahanni.gd"), "w", newline="\n") as f:
        f.write(META_GD % (int(meta["seed"]), x0, z0, x1 - x0, z1 - z0, meta["start"][0], meta["start"][1], rows))
    caps = os.path.join(ROOT, "captures", "nahanni_map")
    os.makedirs(caps, exist_ok=True)
    big, _ = paint(meta, h, w, water, lake, stream, dens, args.sheet_px)
    sheet(big, None, meta, pl, os.path.join(caps, "nahanni_map.png"))
    sheet(big, paint_open(open_, args.sheet_px), meta, pl, os.path.join(caps, "nahanni_map_open.png"))
    # The open ground's share and a few of its biggest patches' middles, for the handoff.
    print("map_survey: %d trees, open ground %.1f km2, %.2f m a px (page), sheets in %s"
          % (meta["trees"], open_.sum() * meta["step"] ** 2 / 1e6, (x1 - x0) / args.px, caps))


if __name__ == "__main__":
    main()
