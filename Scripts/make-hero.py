#!/usr/bin/env python3
"""Compose the README banners from the panel screenshots. Requires Pillow.

Run this again after replacing normal.png or awake.png in Docs or Docs/en.
"""
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

SIZE = (1840, 1160)
GAP = 88
RADIUS = 48
# Night to sunrise, matching the artwork in the two panels.
STOPS = [(0.0, (24, 30, 74)), (0.45, (88, 72, 138)), (0.75, (214, 128, 128)), (1.0, (250, 196, 142))]


def color(t):
    for (a, start), (b, end) in zip(STOPS, STOPS[1:]):
        if t <= b:
            f = (t - a) / (b - a)
            return tuple(round(x + (y - x) * f) for x, y in zip(start, end))
    return STOPS[-1][1]


def background():
    small = Image.new("RGB", (SIZE[0] // 4, SIZE[1] // 4))
    w, h = small.size
    small.putdata([color(0.78 * x / (w - 1) + 0.22 * y / (h - 1)) for y in range(h) for x in range(w)])
    return small.resize(SIZE, Image.Resampling.BICUBIC).convert("RGBA")


def place(canvas, panel, x, y):
    shadow = Image.new("RGBA", SIZE)
    shadow.paste((12, 12, 36, 120), (x, y + 24), panel.getchannel("A"))
    canvas.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(32)))
    canvas.alpha_composite(panel, (x, y))


def compose(folder):
    normal, awake = (Image.open(folder / f"{name}.png").convert("RGBA") for name in ("normal", "awake"))
    canvas = background()
    left = (SIZE[0] - normal.width - GAP - awake.width) // 2
    top = (SIZE[1] - awake.height) // 2
    place(canvas, normal, left, top)
    place(canvas, awake, left + normal.width + GAP, top)
    mask = Image.new("L", (SIZE[0] * 2, SIZE[1] * 2))
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, mask.width - 1, mask.height - 1), RADIUS * 2, fill=255)
    canvas.putalpha(mask.resize(SIZE, Image.Resampling.LANCZOS))
    canvas.save(folder / "hero.png", optimize=True)


docs = Path(__file__).resolve().parent.parent / "Docs"
for folder in (docs, docs / "en"):
    compose(folder)
