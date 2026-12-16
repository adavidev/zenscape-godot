"""Bake seamless river shingle for endless_ground.gdshader (NumPy and Pillow).

RG encode the two ground slopes, B mineral value with contact shading,
A warmth from slate through limestone to ochre. All four are linear data.
"""
from math import cos, sin, tau
from pathlib import Path
from random import Random

import numpy as np
from PIL import Image


def bake():
    size = 1024
    rng = Random(570166)
    pick = rng.uniform
    noise = np.random.default_rng(411)
    height = np.zeros((size, size), dtype=np.float32)
    value = np.full_like(height, 0.38)
    warmth = np.full_like(height, 0.53)
    # Lay the largest stones first, leaving the interstices for the finer
    # sizes. Wrap both the spacing test and the relief at the tile seams.
    for lo, hi, tries in [(17, 33, 510), (8, 18, 2600), (4, 9, 11500), (2, 5, 26000)]:
        for _ in range(tries):
            x, y = rng.randrange(size), rng.randrange(size)
            if height[y, x] > 0:
                continue
            radius = pick(lo, hi)
            short = radius * pick(0.48, 0.93)
            a = pick(-1.3, 1.3)
            c, s = cos(a), sin(a)
            w = int(radius * 1.2) + 1
            d = np.arange(-w, w+1, dtype=np.float32)
            coords = np.ix_((y+d.astype(int)) % size, (x+d.astype(int)) % size)
            u = (c*d + s*d[:, None]) / radius
            v = (c*d[:, None] - s*d) / short
            angle = np.arctan2(v, u)
            edge = 1 + 0.082*np.sin(angle*3 + pick(0, tau)) + 0.045*np.cos(angle*5 + pick(0, tau))
            dist = (u*u + v*v) / (edge*edge)
            bed = height[coords]
            if np.any((dist < 0.64) & (bed > 0)):
                continue
            # Rounded shoulders, with a pitched face and occasional thin vein.
            stone = np.maximum(1 - dist, 0)**0.67
            z = short * pick(0.24, 0.59) * stone * (1 + u*pick(-0.32, 0.32))
            take = z > bed
            mineral = rng.triangular(0.16, 0.94, 0.58)
            vein = 0
            if radius > 8 and rng.random() < 0.21:
                vein = 0.22 * np.exp(-((v + 0.35*u + pick(-0.6, 0.6))*16)**2)
            height[coords] = np.maximum(z, bed)
            value[coords] = np.where(take, (mineral+vein)*(0.60+0.48*stone), value[coords])
            warmth[coords] = np.where(take, pick(0.07, 0.93), warmth[coords])

    # A narrow contact shadow in the gaps, independent of sun direction.
    shelter = sum(np.roll(height, shift, axis) for axis in [0, 1] for shift in [-3, 3])/4
    value *= 1 - 0.36*np.clip(shelter-height, 0, 1)
    value += noise.normal(0, 0.035, value.shape)
    height += noise.normal(0, 0.045, height.shape)
    slopes = [0.5 + 0.24*(np.roll(height, -1, axis)-np.roll(height, 1, axis)) for axis in [1, 0]]
    data = np.stack([*slopes, value, warmth], axis=-1)
    return Image.fromarray(np.rint(np.clip(data, 0, 1)*255).astype(np.uint8))


if __name__ == "__main__":
    bake().save(Path(__file__).resolve().parents[1] / "assets/textures/river_shingle.png")
