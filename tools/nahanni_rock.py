"""Place the Nahanni east valley's rock: giant boulders at its mouth, boulders
in the river at the narrows, the rockslide at the bend below them with its
outrun, and boulders in the lake's shallows. Writes the rows LandField's
`vale_blocks` takes (via nahanni.gd `_block_rows`) to
scripts/endless/world/nahanni/east_rock.gd.

It reads the land as it stands without the rock (tools/harness/land_dump.gd
with --east-rock=0), so it can keep blocks off the river's lane and the
lake's deep water:

    python tools/drive.py tools/harness/land_dump.gd --timeout 600 -- --out=res://scratch/east.bin --cx=1800 --cz=-1800 --r=1700 --step=8 --scene-args --world=nahanni --east-rock=0
    python tools/drive.py tools/harness/land_dump.gd --timeout 600 -- --out=res://scratch/bend.bin --cx=1900 --cz=-1350 --r=450 --step=3 --scene-args --world=nahanni --east-rock=0
    python tools/nahanni_rock.py scratch/east.bin scratch/bend.bin [--preview scratch/rock.png]

The same seed gives the same rows. Zones and their numbers are ZONES below.
"""
import argparse
import json
import math
import random
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "scripts/endless/world/nahanni/east_rock.gd"
SEA = -40.0
SEED = 7


class Dump:
    def __init__(self, path):
        with open(path, "rb") as f:
            head = json.loads(f.readline())
            n = head["n"]
            self.h = np.frombuffer(f.read(n * n * 4), dtype=np.float32).reshape(n, n)
            self.w = np.frombuffer(f.read(n * n * 4), dtype=np.float32).reshape(n, n)
        self.n = n
        self.step = head["step"]
        self.x0 = head["cx"] - head["r"]
        self.z0 = head["cz"] - head["r"]
        wet = np.isfinite(self.w) & (self.w > self.h - 0.3) & (self.h > SEA + 0.5)
        jj, ii = np.nonzero(wet)
        self.river = np.stack([self.x0 + ii * self.step, self.z0 + jj * self.step], axis=1)

    def inside(self, x, z, pad=0.0):
        e = self.x0 + (self.n - 1) * self.step
        f = self.z0 + (self.n - 1) * self.step
        return self.x0 + pad <= x <= e - pad and self.z0 + pad <= z <= f - pad

    def height(self, x, z):
        fx = (x - self.x0) / self.step
        fz = (z - self.z0) / self.step
        i = min(max(int(fx), 0), self.n - 2)
        j = min(max(int(fz), 0), self.n - 2)
        u, v = fx - i, fz - j
        h = self.h
        return float((h[j, i] * (1 - u) + h[j, i + 1] * u) * (1 - v) + (h[j + 1, i] * (1 - u) + h[j + 1, i + 1] * u) * v)

    def slope(self, x, z):
        s = self.step
        return math.hypot(self.height(x + s, z) - self.height(x - s, z), self.height(x, z + s) - self.height(x, z - s)) / (2 * s)

    def river_dist(self, x, z):
        if len(self.river) == 0:
            return 1e9
        d = self.river - np.array([x, z])
        return float(np.sqrt((d * d).sum(axis=1)).min())


class Land:
    def __init__(self, coarse, fine):
        self.coarse = coarse
        self.fine = fine

    def pick(self, x, z):
        return self.fine if self.fine.inside(x, z, 12.0) else self.coarse

    def height(self, x, z):
        return self.pick(x, z).height(x, z)

    def slope(self, x, z):
        return self.pick(x, z).slope(x, z)

    def river_dist(self, x, z):
        return self.pick(x, z).river_dist(x, z)


def seg_dist(p, a, b):
    ax, az = a
    bx, bz = b
    ex, ez = bx - ax, bz - az
    t = max(0.0, min(1.0, ((p[0] - ax) * ex + (p[1] - az) * ez) / max(ex * ex + ez * ez, 1e-9)))
    return math.hypot(p[0] - ax - ex * t, p[1] - az - ez * t)


def line_dist(p, line):
    return min(seg_dist(p, line[i], line[i + 1]) for i in range(len(line) - 1))


# --- the zones -----------------------------------------------------------------

# The slide: off the west wall at the bend, spilling east over the floor and
# the river. Its source (the scar's foot) and the way it ran (unit, east).
SLIDE_FROM = (1865.0, -1375.0)
SLIDE_WAY = (0.96, 0.27)
# The deposit's reach along that way and across it (m), and the scar: a bite
# out of the wall's crest above it (centre, half-width along the wall, its
# length down the fall over that, heading down the fall, depth).
SLIDE_RUN = 360.0
SLIDE_SPREAD = 190.0
# The debris heaped under the blocks: this tall (m) by the wall.
HEAP_TALL = 20.0
SCAR = {"at": (1858.0, -1378.0), "r": 58.0, "stretch": 1.0, "heading": 106.0, "deep": 26.0}
# The comfortable line: the river's lane kept this clear each side of the
# water's edge (m); the braver line: a slot along this polyline east of the
# river, this clear each side (m), between tall blocks.
LANE_CLEAR = 22.0
SLOT = [(2095.0, -1230.0), (2120.0, -1320.0), (2132.0, -1430.0), (2122.0, -1530.0)]
SLOT_CLEAR = 13.0
# The mouth's boulders: flat meadow in this box (x0, z0, x1, z1).
MOUTH_BOX = (520.0, -900.0, 1150.0, -330.0)
# The megaliths' lake arc and its clearing (world/nahanni/placed.gd).
ARC = (2840.0, -2405.0)
ARC_CLEAR = 230.0


def facets(rng, round_):
    n = rng.choice([5, 5, 6])
    return n


def block(rng, x, z, r, tall, *, heading=None, stretch=None, round_=None, power=None, tilt=0.25, sink=0.15):
    return {
        "x": round(x, 1), "z": round(z, 1), "r": round(r, 2), "tall": round(tall, 2),
        "heading": round(heading if heading is not None else rng.uniform(0, 360), 1),
        "stretch": round(stretch if stretch is not None else rng.uniform(1.0, 1.5), 2),
        "round": round(round_ if round_ is not None else rng.uniform(0.0, 0.2), 2),
        "tilt_x": round(rng.uniform(-tilt, tilt), 2), "tilt_z": round(rng.uniform(-tilt, tilt), 2),
        "power": round(power if power is not None else rng.uniform(1.05, 1.3), 2),
        "sink": round(tall * sink, 2),
        "facets": facets(rng, round_ if round_ is not None else 0.2),
        "seed": rng.randrange(1, 99999),
    }


def cluster(rng, x, z, R, T, n, sink=0.1):
    """One boulder as a few blocks run together: a main block and smaller
    ones leaning on it, so its outline and crown are lumpy, not a pyramid."""
    out = [block(rng, x, z, R * 0.8, T, stretch=rng.uniform(1.15, 1.5), round_=rng.uniform(0.2, 0.4), power=rng.uniform(3.0, 4.5), tilt=0.3, sink=sink)]
    a0 = rng.uniform(0, math.tau)
    for k in range(n - 1):
        a = a0 + math.tau * k / (n - 1) + rng.uniform(-0.5, 0.5)
        d = R * rng.uniform(0.45, 0.7)
        out.append(block(rng, x + math.cos(a) * d, z + math.sin(a) * d, R * rng.uniform(0.35, 0.5), T * rng.uniform(0.45, 0.8),
                         stretch=rng.uniform(1.1, 1.6), round_=rng.uniform(0.2, 0.4), power=rng.uniform(2.0, 3.2), tilt=0.35, sink=sink))
    return out


def clear_of(b, placed, k):
    for o in placed:
        d = math.hypot(b["x"] - o["x"], b["z"] - o["z"])
        if d < (b["r"] * max(b["stretch"], 1.0) ** 0.5 + o["r"] * max(o["stretch"], 1.0) ** 0.5) * k:
            return False
    return True


def reach(b):
    return b["r"] * max(b["stretch"], 1.0)


def mouth(land, rng):
    """A few giant lone boulders in the meadow at the mouth."""
    out = []
    d = land.coarse
    cand = []
    for j in range(d.n):
        for i in range(d.n):
            x = d.x0 + i * d.step
            z = d.z0 + j * d.step
            if MOUTH_BOX[0] <= x <= MOUTH_BOX[2] and MOUTH_BOX[1] <= z <= MOUTH_BOX[3] and d.slope(x, z) < 0.07 and 45.0 < d.river_dist(x, z) < 230.0:
                cand.append((x, z))
    rng.shuffle(cand)
    sizes = [(16.0, 25.0), (13.0, 19.0), (15.0, 22.0), (11.0, 16.0)]
    spots = []
    for x, z in cand:
        if len(spots) >= len(sizes):
            break
        if any(math.hypot(x - sx, z - sz) < 150.0 for sx, sz in spots):
            continue
        r, tall = sizes[len(spots)]
        spots.append((x, z))
        out.extend(cluster(rng, x, z, r, tall, 5))
    return out


def narrows(land, rng):
    """Boulders standing in the river through the narrows."""
    out = []
    d = land.coarse
    pts = [p for p in d.river if 1330 <= p[0] <= 1720 and -900 <= p[1] <= -560]
    rng.shuffle(pts)
    for p in pts:
        if len(out) >= 8:
            break
        x, z = float(p[0]) + rng.uniform(-4, 4), float(p[1]) + rng.uniform(-4, 4)
        r = rng.uniform(5.5, 9.0)
        b = block(rng, x, z, r, 2.0 + r * rng.uniform(1.0, 1.3), stretch=rng.uniform(1.2, 1.7), round_=rng.uniform(0.2, 0.4), power=rng.uniform(2.0, 3.0), sink=0.1)
        if clear_of(b, out, 3.2):
            out.append(b)
    return out


def scar():
    s = SCAR
    return {"x": s["at"][0], "z": s["at"][1], "r": s["r"], "tall": -s["deep"], "heading": s["heading"], "stretch": s["stretch"],
            "round": 0.65, "tilt_x": 0.0, "tilt_z": 0.3, "power": 2.2, "sink": 0.0, "facets": 6, "seed": 11}


def heaps(land, rng):
    """The slide's debris under its blocks: low rounded heaps over the
    deposit, highest by the wall, kept off the river's lane."""
    out = []
    wx, wz = SLIDE_WAY
    ax, az = -wz, wx
    for u in range(30, int(SLIDE_RUN), 34):
        for v in range(-int(SLIDE_SPREAD), int(SLIDE_SPREAD) + 1, 34):
            x = SLIDE_FROM[0] + wx * u + ax * v + rng.uniform(-8, 8)
            z = SLIDE_FROM[1] + wz * u + az * v + rng.uniform(-8, 8)
            t = u / SLIDE_RUN
            e = (v / (SLIDE_SPREAD * (0.55 + 0.45 * t))) ** 2 + t ** 2
            if e >= 0.8:
                continue
            r = rng.uniform(30.0, 40.0)
            b = block(rng, x, z, r, HEAP_TALL * (1.0 - e / 0.8) ** 0.7 + 2.0, stretch=rng.uniform(1.1, 1.4), round_=1.0, power=2.0, tilt=0.15)
            b["sink"] = -1.0
            if land.river_dist(x, z) - reach(b) < LANE_CLEAR - 8.0:
                continue
            out.append(b)
    return out


def slide(land, rng):
    """The slide's blocks: big near the wall, thinning out over the floor and
    across the river, with the river's lane and the slot kept open."""
    out = []
    wx, wz = SLIDE_WAY
    ax, az = -wz, wx
    tries = 0
    while tries < 60000 and len(out) < 150:
        tries += 1
        u = rng.uniform(25.0, SLIDE_RUN)
        v = rng.uniform(-SLIDE_SPREAD, SLIDE_SPREAD)
        x = SLIDE_FROM[0] + wx * u + ax * v
        z = SLIDE_FROM[1] + wz * u + az * v
        t = max(u, 0.0) / SLIDE_RUN
        e = (v / (SLIDE_SPREAD * (0.55 + 0.45 * t))) ** 2 + t ** 2
        if e >= 1.0 or rng.random() > (1.0 - e) ** 0.6:
            continue
        # Bigger near the wall.
        big = 1.0 - 0.6 * e
        r = rng.uniform(8.0, 10.0 + 16.0 * big)
        tall = r * rng.uniform(1.0, 1.3)
        heading = math.degrees(math.atan2(wx, -wz)) + rng.uniform(-50, 50)
        b = block(rng, x, z, r, tall, heading=heading, tilt=0.35)
        rd = land.river_dist(x, z)
        if rd - reach(b) * 1.05 < LANE_CLEAR:
            continue
        if line_dist((x, z), SLOT) - reach(b) * 1.05 < SLOT_CLEAR:
            continue
        if land.slope(x, z) > 1.0:
            continue
        if clear_of(b, out, 0.55 + 0.6 * e):
            out.append(b)
    # Rubble between them: smaller blocks, mostly near the wall.
    rubble = []
    tries = 0
    while tries < 40000 and len(rubble) < 90:
        tries += 1
        u = rng.uniform(25.0, SLIDE_RUN * 1.05)
        v = rng.uniform(-SLIDE_SPREAD, SLIDE_SPREAD)
        x = SLIDE_FROM[0] + wx * u + ax * v
        z = SLIDE_FROM[1] + wz * u + az * v
        t = max(u, 0.0) / SLIDE_RUN
        e = (v / (SLIDE_SPREAD * (0.6 + 0.45 * t))) ** 2 + t ** 2
        if e >= 1.0 or rng.random() > (1.0 - e):
            continue
        r = rng.uniform(2.5, 5.5)
        b = block(rng, x, z, r, r * rng.uniform(1.1, 1.4), tilt=0.35)
        if land.river_dist(x, z) - reach(b) < LANE_CLEAR - 6.0:
            continue
        if line_dist((x, z), SLOT) - reach(b) < SLOT_CLEAR - 3.0:
            continue
        if land.slope(x, z) > 0.8:
            continue
        if clear_of(b, out + rubble, 0.9):
            rubble.append(b)
    return out + rubble


def outrun(land, rng, slide_blocks):
    """The slide's outrun down the valley: blocks thinning to a boulder field
    over the meadow, in clumps with open grass between."""
    out = []
    # Its line down the floor, from the slide's foot.
    line = [(1990.0, -1560.0), (2010.0, -1800.0), (2010.0, -2050.0), (2040.0, -2250.0)]
    clumps = [(1975.0, -1640.0), (2090.0, -1700.0), (1940.0, -1830.0), (2110.0, -1910.0), (2060.0, -2040.0), (1950.0, -2120.0), (2120.0, -2200.0)]
    tries = 0
    while tries < 40000 and len(out) < 75:
        tries += 1
        c = rng.choice(clumps)
        k = clumps.index(c) / (len(clumps) - 1)
        ang = rng.uniform(0, math.tau)
        rad = abs(rng.gauss(0, 30.0 + 15.0 * k))
        x, z = c[0] + math.cos(ang) * rad, c[1] + math.sin(ang) * rad
        big = 1.0 - k
        r = rng.uniform(4.0, 6.0 + 9.0 * big)
        b = block(rng, x, z, r, r * rng.uniform(1.0, 1.25), stretch=rng.uniform(1.2, 1.7), tilt=0.35, round_=rng.uniform(0.2, 0.4), power=rng.uniform(2.0, 3.2))
        if land.river_dist(x, z) - reach(b) < 14.0:
            continue
        if land.slope(x, z) > 0.5:
            continue
        if not clear_of(b, slide_blocks + out, 1.1):
            continue
        out.append(b)
    return out


def lake(land, rng):
    """Boulders standing in the lake's shallows, by the river's mouth."""
    out = []
    d = land.coarse
    cand = []
    for j in range(d.n):
        for i in range(d.n):
            x = d.x0 + i * d.step
            z = d.z0 + j * d.step
            h = float(d.h[j, i])
            if SEA - 3.5 < h < SEA - 0.6 and 2350 <= x <= 2800 and -3000 <= z <= -2600 and math.hypot(x - ARC[0], z - ARC[1]) > ARC_CLEAR:
                cand.append((x, z, h))
    rng.shuffle(cand)
    for x, z, h in cand:
        if len(out) >= 8:
            break
        depth = SEA - h
        r = rng.uniform(6.0, 11.0)
        b = block(rng, x + rng.uniform(-3, 3), z + rng.uniform(-3, 3), r, depth + r * rng.uniform(1.0, 1.25), stretch=rng.uniform(1.15, 1.6), round_=rng.uniform(0.2, 0.4), power=rng.uniform(2.0, 3.2), sink=0.0)
        if clear_of(b, out, 3.0):
            out.append(b)
    return out


# --- the preview: the rows laid on the land in Python (nahanni.gd's facets) --

def hash01(seed, k):
    v = math.sin(seed * 12.9898 + k * 78.233) * 43758.5453
    return v - math.floor(v)


def expand_facets(b):
    # As nahanni.gd `_block_rows`.
    n = b["facets"]
    out = []
    for k in range(n):
        a = math.tau * (k + 0.6 * (hash01(b["seed"], k) - 0.5)) / n
        rk = 0.86 + 0.26 * hash01(b["seed"], k + 17)
        out.append((math.cos(a) / rk, math.sin(a) / rk))
    while len(out) < 6:
        out.append(out[0])
    return out


def block_h(b, fac, x, z):
    hd = math.radians(b["heading"])
    ca, sa = math.cos(hd), math.sin(hd)
    dx, dz = x - b["x"], z - b["z"]
    qx = (dx * ca + dz * sa) / b["r"]
    qz = (dz * ca - dx * sa) / (b["r"] * b["stretch"])
    dr = math.hypot(qx, qz)
    if dr >= 1.5:
        return 0.0
    da = max(qx * fx + qz * fz for fx, fz in fac)
    d = da + (dr - da) * b["round"]
    if d >= 1.0:
        return 0.0
    lean = max(1.0 + b["tilt_x"] * qx + b["tilt_z"] * qz, 0.0)
    h = b["tall"] * (1.0 - max(d, 0.0) ** b["power"]) ** 0.8 * lean
    if b["tall"] < 0 or b["sink"] < 0:
        return h
    for c, off in ((0, 0.18), (1, -0.24)):
        fx, fz = fac[c * 2]
        s = abs((qz * fx - qx * fz) / max(math.hypot(fx, fz), 1e-6) - off)
        if s < 0.07:
            h -= b["tall"] * 0.07 * (1.0 - s / 0.07)
    return max(h - b["sink"], 0.0)


def preview(land, rows, path, box):
    from PIL import Image
    x0, z0, x1, z1 = box
    step = 2.0
    nx, nz = int((x1 - x0) / step), int((z1 - z0) / step)
    h = np.zeros((nz, nx), dtype=np.float32)
    for j in range(nz):
        for i in range(nx):
            h[j, i] = land.height(x0 + i * step, z0 + j * step)
    add = np.zeros_like(h)
    heap = np.zeros_like(h)
    dig = np.zeros_like(h)
    for b in rows:
        fac = expand_facets(b)
        rr = reach(b) * 1.5
        ia, ib = max(int((b["x"] - rr - x0) / step), 0), min(int((b["x"] + rr - x0) / step) + 1, nx)
        ja, jb = max(int((b["z"] - rr - z0) / step), 0), min(int((b["z"] + rr - z0) / step) + 1, nz)
        for j in range(ja, jb):
            for i in range(ia, ib):
                v = block_h(b, fac, x0 + i * step, z0 + j * step)
                if b["tall"] < 0:
                    dig[j, i] += v
                elif b["sink"] < 0:
                    heap[j, i] = max(heap[j, i], v)
                elif v > add[j, i]:
                    add[j, i] = v
    h = h + add + heap + dig
    gz, gx = np.gradient(h, step)
    ls = np.array([-0.6, -0.7, 0.6])
    ls /= np.linalg.norm(ls)
    nrm = np.dstack([-gx, -gz, np.ones_like(h)])
    nrm /= np.linalg.norm(nrm, axis=2, keepdims=True)
    shade = np.clip(nrm @ ls, 0, 1)
    up = nrm[..., 2]
    col = np.dstack([0.35 + 0 * h, 0.55 + 0 * h, 0.28 + 0 * h])
    col[up < 0.8] = [0.62, 0.58, 0.52]
    img = col * (0.3 + 0.8 * shade[..., None])
    Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8)).resize((nx * 2, nz * 2)).save(path)
    print("preview", path)


def gd_rows(rows):
    keys = ["x", "z", "r", "tall", "heading", "stretch", "round", "tilt_x", "tilt_z", "power", "sink", "facets", "seed"]
    return "\n".join("\t[" + ",".join(repr(float(b[k])) if k not in ("facets", "seed") else str(int(b[k])) for k in keys) + "]," for b in rows)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("coarse")
    ap.add_argument("fine")
    ap.add_argument("--preview", default="")
    ap.add_argument("--box", default="1650,-1700,2250,-1100")
    a = ap.parse_args()
    land = Land(Dump(a.coarse), Dump(a.fine))
    rng = random.Random(SEED)
    zones = {}
    zones["mouth"] = mouth(land, rng)
    zones["narrows"] = narrows(land, rng)
    zones["scar"] = [scar()]
    zones["heaps"] = heaps(land, rng)
    zones["slide"] = slide(land, rng)
    zones["outrun"] = outrun(land, rng, zones["slide"])
    zones["lake"] = lake(land, rng)
    total = sum(len(v) for v in zones.values())
    lines = [
        "extends RefCounted",
        "## The east valley's rock on the Nahanni map (LandField `vale_blocks`, via",
        "## nahanni.gd `_block_rows`), written by tools/nahanni_rock.py from the land",
        "## without it: do not edit by hand, change the tool and run it again.",
        "## Each row: x, z, radius (m across), height (m; under 0 a scar dug that",
        "## deep), heading (degrees clockwise from -z: its length runs that way),",
        "## stretch, round, tilt across, tilt along, power, sink (m), facets, seed.",
        "## (%d rows.)" % total,
        "",
    ]
    for name, rows in zones.items():
        lines.append("const %s := [" % name.upper())
        lines.append(gd_rows(rows))
        lines.append("]")
        lines.append("")
    lines.append("const ALL := [%s]" % ",".join(n.upper() for n in zones))
    OUT.write_text("\n".join(lines) + "\n", encoding="utf-8")
    for n, v in zones.items():
        print("%-8s %d" % (n, len(v)))
    print("wrote", OUT, total, "rows")
    if a.preview:
        box = [float(v) for v in a.box.split(",")]
        preview(land, [b for v in zones.values() for b in v], a.preview, box)


if __name__ == "__main__":
    main()
