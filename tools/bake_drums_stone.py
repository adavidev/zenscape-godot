"""Drums stone, a seamless projected height bake. Run with
python3 tools/blender.py run tools/bake_drums_stone.py (NumPy).
RG = signed gradient, B = cavity visibility, A = chipped edges and pigment.
"""

import numpy as np

from bake_crag import SIZE, OUT, noise, plates, save_png, smooth


def relief(height):
    # Eight horizons, measured at five radii on a continuous, wrapping tile.
    # Thus both large joints and the thin cast under a chip survive filtering.
    occlusion = np.zeros_like(height)
    curvature = np.zeros_like(height)
    for dy, dx in [(0, 1), (1, 0), (1, 1), (1, -1)]:
        for sign in [-1, 1]:
            horizon = np.zeros_like(height)
            for r in (1, 2, 5, 11, 26):
                delta = np.roll(height, (dy*sign*r, dx*sign*r), axis=(0, 1)) - height
                slope = delta / (r * np.hypot(dy, dx))
                horizon = np.maximum(horizon, slope)
                curvature -= slope / 40
            occlusion += horizon / np.hypot(1, horizon) / 8
    return occlusion, curvature


def bake():
    rng = np.random.default_rng(2148)
    v, u = (np.indices((SIZE, SIZE)) + 0.5) / SIZE
    # Project on a 76 m tile. Split the long vertical columns in places
    # where thin fresh flakes have peeled away along the fracture.
    scar = noise(rng, u, v, 14, 9)
    grit = noise(rng, u, v, 122, 105)
    x = u + 0.007 * scar + 0.0017 * grit
    y = v + 0.019 * noise(rng, u, v, 7, 4) + 0.0024 * grit
    face, seam = plates(rng, x, y, 10, 3)
    flake, line = plates(rng, x, y, 22, 16)
    chip, cut = plates(rng, x, y, 63, 56)
    fissure = (1 - smooth(seam / 0.10)) * smooth(0.45 + 0.8 * scar)
    peel = smooth(0.03 + 0.72 * flake + 0.46 * chip + 0.11 * grit)
    broken = 0.2 + 0.8 * smooth(0.5 + scar - seam)
    height = 3.3 * face + 1.8 * flake + 0.8 * chip - 7 * fissure
    height -= 2.7 * broken * (1 - smooth(line / 0.14)) + 2.3 * peel
    height -= 0.93 * peel * (1 - smooth(cut / 0.20))
    height += 0.26 * grit
    occlusion, curvature = relief(height)

    def derivative(axis):
        a = np.roll(height, 1, axis) - np.roll(height, -1, axis)
        b = np.roll(height, 3, axis) - np.roll(height, -3, axis)
        return 0.5 + 0.5 * np.tanh(0.32 * a + 0.06 * b)

    visibility = 1.0 - 1.55 * occlusion - 0.23 * fissure
    pigment = 0.45 + 0.17 * face + 0.13 * flake + 0.06 * chip
    pigment += 0.25 * peel + 0.33 * np.tanh(2.2 * curvature)
    rgba = np.stack([derivative(1), derivative(0), visibility, pigment], axis=-1)
    return np.rint(np.clip(rgba, 0, 1) * 255).astype("uint8")


if __name__ == "__main__":
    save_png(bake(), OUT.with_name("drums_stone.png"))
