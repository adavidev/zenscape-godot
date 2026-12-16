"""Bake seamless coastal shale for crag.gdshaderinc. Needs NumPy.

Run python tools/bake_crag.py (or tools/blender.py run tools/bake_crag.py).
RG stores slopes, B carries crevice shading, A carries mineral colour.
All four channels are linear data. Keep mipmaps and disable alpha bleed.
"""
import struct
import zlib
from pathlib import Path

import numpy as np


SIZE = 1024
OUT = Path(__file__).resolve().parents[1] / "assets/textures/crag.png"


def save_png(rgba, out=OUT):
    # The Python bundled with Blender has NumPy but no Pillow.
    def chunk(name, data):
        return struct.pack(">I", len(data)) + name + data + struct.pack(">I", zlib.crc32(name + data))
    header = struct.pack(">IIBBBBB", SIZE, SIZE, 8, 6, 0, 0, 0)
    rows = b"".join(b"\0" + row.tobytes() for row in rgba)
    out.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header)
                    + chunk(b"IDAT", zlib.compress(rows, 8)) + chunk(b"IEND", b""))


def smooth(x):
    t = np.clip(x, 0, 1)
    return t * t * (3 - 2 * t)


def lattice(x, y, cols, rows):
    u, v = x * cols, y * rows
    a, b = np.floor(u).astype("i"), np.floor(v).astype("i")
    return a, b, u - a, v - b


def noise(rng, x, y, cols, rows):
    keys = rng.uniform(-1, 1, (rows, cols))
    i, j, u, v = lattice(x, y, cols, rows)
    u, v = smooth(u), smooth(v)

    def line(b):
        return keys[b, i % cols] * (1 - u) + keys[b, (i + 1) % cols] * u
    return line(j % rows) * (1 - v) + line((j + 1) % rows) * v


def plates(rng, x, y, cols, rows):
    # Distance between the two closest seeds narrows to zero at an
    # open joint. Different mineral content and tilt on each plane.
    seeds = rng.uniform(-1, 1, (5, rows, cols))
    i, j, u, v = lattice(x, y, cols, rows)
    first = second = 10.0
    face = 0.0
    for a in (-1, 0, 1):
        for b in (-1, 0, 1):
            sx, sy, colour, tilt, lean = seeds[:, (j+b) % rows, (i+a) % cols]
            dx = u - (a + 0.5 + 0.4*sx)
            dy = v - (b + 0.5 + 0.4*sy)
            d = dx*dx + dy*dy
            second = np.minimum(second, np.maximum(first, d))
            face = np.where(d < first, colour + tilt*dx + lean*dy, face)
            first = np.minimum(first, d)
    return face, np.sqrt(second) - np.sqrt(first)


def bake():
    rng = np.random.default_rng(92275)
    y, x = (np.indices((SIZE, SIZE)) + 0.5) / SIZE

    # Bent shale beds with short, steep faults. Warp the two joint
    # families together so the broken edges share smaller chips.
    grit = noise(rng, x, y, 218, 288)
    chips = noise(rng, x, y, 59, 116) + 0.48*grit
    u = x + 0.031*noise(rng, x, y, 5, 3) + 0.004*chips
    v = y + 0.018*noise(rng, x, y, 4, 5) + 0.0026*chips
    bed, joint = plates(rng, u, v, 6, 14)
    flake, split = plates(rng, u, v, 20, 43)
    water = noise(rng, u, v, 42, 5) + 0.42*noise(rng, u, v, 94, 11)
    grain = noise(rng, u, v, 13, 88) + 0.5*noise(rng, u, v, 54, 205)
    open_bed = smooth(0.64 + 0.56*flake + 0.36*grain)
    groove = open_bed * (1 - smooth(joint / 0.15))
    rim = open_bed * (1 - smooth(abs(joint - 0.155) / 0.08))
    fissure = smooth(0.42 + 0.6*water + 0.25*bed) * (1 - smooth(split / 0.13))

    height = (2.9*bed + 0.86*flake + 0.48*grain + 0.65*water + 0.26*chips
              - 4.6*groove + 0.68*rim - 1.75*fissure)
    # Bounded negative derivatives. Wrap at every edge, including corners.
    def slope(axis):
        rise = np.roll(height, 1, axis) - np.roll(height, -1, axis)
        return 0.5 + 0.5*np.tanh(0.41*rise)
    value = (0.52 + 0.085*bed + 0.058*flake + 0.067*grain + 0.052*chips
             - 0.41*groove + 0.13*rim - 0.23*fissure)
    mineral = 0.5 + 0.26*water + 0.10*grain + 0.13*bed + 0.086*chips
    packed = np.stack([slope(1), slope(0), value, mineral], axis=-1)
    return np.rint(255*np.clip(packed, 0, 1)).astype("uint8")


if __name__ == "__main__":
    save_png(bake())
    print("Baked", OUT)
