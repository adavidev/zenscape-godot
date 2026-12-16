"""Bake the repeating value map used by isles_sward.gdshaderinc (Pillow)."""
from math import cos, sin, tau
from pathlib import Path
from random import Random

from PIL import Image, ImageDraw, ImageStat


def bake():
    rng = Random(685)
    sample = rng.uniform
    size = 1024
    scale = 3
    tile = Image.new("L", (size * scale,) * 2, 112)
    brush = ImageDraw.Draw(tile)

    # A loose fan of bent strokes. Larger fans share a dark pocket below
    # the tips. Draw across the seams before downsampling for an even mip.
    for _ in range(4900):
        x, y = sample(0, size), sample(0, size)
        angle = 0.47 * sin(tau * (3*x + y) / size) + sample(-0.34, 0.34)
        height = sample(14, 38)
        value = sample(52, 190)
        for i in range(-3, 4):
            a = angle + i * 0.14 + sample(-0.09, 0.09)
            length = height * sample(0.68, 1.3)
            width = sample(1, 3)
            base = x + i * 1.7
            offset = y + sample(-4, 4)
            tone = value + sample(-42, 42)
            for dx in (0, size if x < size/2 else -size):
                if dx and 65 < x < size - 65:
                    continue
                for dy in (0, size if y < size/2 else -size):
                    if dy and 65 < y < size - 65:
                        continue
                    def point(t, w):
                        return (scale * (base + dx + length * t * (sin(a) + 0.2*t) + width*w*cos(a)),
                                scale * (offset + dy - length*t*cos(a) + width*w*sin(a)))

                    tip = point(1, 0)
                    left, right = point(0.32, -1), point(0.4, 1)
                    brush.polygon([point(-0.1, 0), left, tip, right], round(tone * 0.58))
                    brush.polygon([point(0.22, 0), left, tip, right], round(tone))
                    brush.polygon([point(0.43, 0), tip, right], round(tone + 42))

    tile = tile.resize((size, size), Image.Resampling.LANCZOS)
    bias = 128 - ImageStat.Stat(tile).mean[0]
    return tile.point(lambda x: x + bias)


if __name__ == "__main__":
    bake().save(Path(__file__).resolve().parents[1] / "assets/textures/isles_sward.png")
