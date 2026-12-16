"""Bake linear grass data. R is blade shading, GB are oat coverage and tone."""
from math import exp, sin
from pathlib import Path
from random import Random

from PIL import Image, ImageDraw

out = Path(__file__).resolve().parents[1] / "assets/textures/meadow_grass.png"
w, h = 128, 512
blade = Image.new("L", (w, h))
for j in range(h):
    t = j / h
    for i in range(w):
        x = (i + .5) / w - .5 + .012 * sin(t * 9)
        ribs = 5 * sin(128*x + sin(9*t)) + 4 * sin(57*x - t)
        fold = 24 * sin(6*x) + 44 * exp(-1700*x*x)
        rim = 31 * exp(-2200*(abs(x)-.48)**2)
        blade.putpixel((i, j), round(121 + fold + ribs + rim))

# A nodding stem with paired rows of husks and fine projecting awns.
seed = Image.new("RGB", (4*w, 4*h))
draw = ImageDraw.Draw(seed)
rng = Random(103)


def stroke(x, y, u, v, radius, tone):
    pts = [(x+(u-x)*f+side*radius*r, y+(v-y)*f)
           for side in (-1, 1)
           for f, r in ([(0, 0), (.35, 1), (.68, .73), (1, 0)][::side])]
    draw.polygon([(a*4, b*4) for a, b in pts], (255, tone, 0))


def axis(y):
    return 64 + 13*(y/512)**2


for y in range(455):
    x = axis(y)*4
    draw.line((x-9+y*.012, y*4, x+9-y*.012, y*4), (255, 93, 0), 4)
for i in range(19):
    y = 30 + i*22
    side = (-1)**i
    x = axis(y)
    dx = side * rng.uniform(22, 45) * (1-y/540)
    dy = rng.uniform(50, 86)
    stroke(x, y, x+dx*1.37, y+dy*1.64, 1.9, 234)
    stroke(x, y, x+dx, y+dy, rng.uniform(5, 9), rng.randrange(104, 208))
    stroke(x, y, x+dx*.83, y+dy*.9, 2, 247)
coverage, light = seed.resize((w, h), Image.Resampling.LANCZOS).split()[:2]
Image.merge("RGB", (blade, coverage, light)).save(out)
