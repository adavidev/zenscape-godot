"""Bake four original bough masks and a bark tile for the sprays mesh. Run with Python + Pillow.

R = needle light, G = fresh growth, B = coverage. Linear data. The spine
runs from left to right, with the two sides hanging off it in UV2.x.
"""
import math
import random
from pathlib import Path

from PIL import Image, ImageDraw

OUT = Path(__file__).resolve().parents[1] / "assets/textures/spruce_needles.png"
W, H, SCALE = 1024, 512, 3


def bough(seed):
    rng = random.Random(seed)
    uniform = rng.uniform
    image = Image.new("RGB", (W * SCALE, H * SCALE), (27, 0, 0))
    pen = ImageDraw.Draw(image)

    def stroke(a, b, width, light, fresh=0.0):
        delta = b - a
        side = 0.5j * width * delta / abs(delta)
        points = [a - side, a + side, a + 0.58 * delta + side * 0.8, b,
                  a + 0.58 * delta - side * 0.8]
        pen.polygon([(p.real * SCALE, p.imag * SCALE) for p in points],
                    (int(min(255, light)), int(fresh * 255), 255))

    def shoot(a, b, tone, fresh):
        d = b - a
        unit = d / abs(d)
        stroke(a, b, 6, tone * 0.48)
        # Fan needles forward, shortening them into a pale new bud.
        count = max(7, int(abs(d) / 2.7))
        for j in range(count):
            t = (j + rng.random()) / count
            start = a + d * t
            for sign in (-1, 1):
                angle = sign * (uniform(0.55, 1.19) * (1.0 - 0.54 * t))
                direction = unit * complex(math.cos(angle), math.sin(angle))
                end = start + direction * uniform(14, 41) * (1 - 0.38 * t)
                stroke(start, end, uniform(1.9, 4.5), tone * uniform(0.63, 1.34) * (0.8 + 0.47*t),
                       fresh * t**2)

    spine = H * 0.5j
    stroke(spine, spine + W, 16, 87)
    for sign in (-1, 1):
        for i in range(19):
            t = (i + uniform(-0.32, 0.32)) / 19
            a = spine + t * W
            d = complex(min((1-t)*W, uniform(104, 227)), sign*uniform(174, 255))
            tone = uniform(101, 156) + t*22
            stroke(a, a+d, 7, tone*0.4)
            for j in range(6):
                f = (j + uniform(0.1, 0.9)) / 7
                tip = a + d * (f + uniform(0.18, 0.31))
                tip += complex(uniform(-56, -18) if j % 2 else uniform(19, 47), sign*uniform(6, 30))
                shoot(a + f*d, tip, tone*uniform(0.69, 1.08), uniform(0.15, 0.98))
            shoot(a + d * 0.43, a + d, tone*1.1, uniform(0.32, 1.0))
    for i in range(16):
        a = spine + W*i/16
        shoot(a, a+complex(84, uniform(-23,23)), uniform(129, 185), 0.65)
    return image.resize((W, H), Image.Resampling.LANCZOS)


def bark():
    """Weathered bark plates. R is value, G is lichen, B is warm inner bark."""
    rng = random.Random(457)
    tile = Image.new("RGB", (W, W), (51, 0, 30))
    pen = ImageDraw.Draw(tile)

    def mark(points, color):
        # Wrap both edges, including the corner crossings.
        for dx in ([0, W] if min(x for x,y in points)<0 else
                   [0, -W] if max(x for x,y in points)>=W else [0]):
            for dy in ([0, W] if min(y for x,y in points)<0 else
                       [0, -W] if max(y for x,y in points)>=W else [0]):
                pen.polygon([(x + dx, y + dy) for x, y in points], color)

    for i in range(1650):
        x, y = rng.randrange(W), rng.randrange(W)
        w, h = rng.uniform(6, 25), rng.uniform(27, 108)
        outline = []
        for j in range(16):
            a = j * math.tau / 16
            r = rng.uniform(0.70, 1.15)
            outline.append((r*w*math.cos(a), r*h*math.sin(a)))
        v = rng.randrange(91, 174)
        warm = rng.randrange(12, 159)
        for scale, value in [(1, 48), (0.92, v+40), (0.83, v)]:
            mark([(x+scale*a, y+scale*b) for a,b in outline], (value, 0, warm))
        for j in range(12):
            a, b = x + rng.uniform(-w,w), y + rng.uniform(-h,h)
            mark([(a,b),(a+1.8,b-1),(a+rng.uniform(-4,4), b+rng.uniform(4,32))],
                 (rng.randrange(43, 194), 0, warm))
    for i in range(72):
        x, y = rng.randrange(W), rng.randrange(W)
        for j in range(52):
            a, b = x + rng.gauss(0,12), y + rng.gauss(0,14)
            radius = rng.uniform(0.7,4)
            mark([(a-radius,b),(a,b-radius),(a+radius,b),(a+1,b+radius)],
                 (rng.randrange(116,195), rng.randrange(90,250), 0))
    return tile


if __name__ == "__main__":
    atlas = Image.new("RGB", (2 * W, 2 * H))
    for i in range(4):
        atlas.paste(bough(735 + i), ((i % 2) * W, (i // 2) * H))
    atlas.save(OUT)
    bark().save(OUT.with_name("spruce_bark.png"))
