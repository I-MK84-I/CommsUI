"""Draws the pictures of the radial menu, and the icon for DCS's Options. Run: python3 tools/wheel_pictures.py"""
import math, os
from PIL import Image, ImageDraw
HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__))) + "/mod/Mods/Services/CommsUI/"
SIZE, K = 960, 3                                   # drawn three times as large, then made smaller for smooth edges
c, HUB, RIM = SIZE * K / 2, SIZE * K * 108 / 640, SIZE * K * 300 / 640      # the same parts as in 12_wheel.lua
BACK, LINE, LIT, ACCENT = (20, 26, 32, 205), (90, 110, 125, 230), (44, 90, 134, 225), (242, 193, 78, 255)

def slice_(draw, i, n, fill, line, width):
    gap = 0.8 if n > 1 else 0
    a, b = (i - 0.5) * 360 / n - 90 + gap, (i + 0.5) * 360 / n - 90 - gap
    at = lambda r, t: (c + r * math.cos(math.radians(t)), c + r * math.sin(math.radians(t)))
    steps = [a + (b - a) * t / 120 for t in range(121)]
    outer, inner = [at(RIM, t) for t in steps], [at(HUB, t) for t in reversed(steps)]
    draw.polygon(outer + inner, fill=fill)
    if n > 1: draw.line(outer + inner + [outer[0]], fill=line, width=width, joint="curve")
    else: [draw.line(edge, fill=line, width=width, joint="curve") for edge in (outer, inner)]

def save(image, name, size=SIZE):
    image.resize((size, size), Image.LANCZOS).save(HERE + name, optimize=True)

def blank(colour): image = Image.new("RGBA", (SIZE * K,) * 2, colour[:3] + (0,)); return image, ImageDraw.Draw(image)

for n in range(1, 9):
    wheel, draw = blank(BACK)
    for i in range(n): slice_(draw, i, n, BACK, LINE, int(1.5 * K))
    r = HUB - 4 * K
    draw.ellipse([c - r, c - r, c + r, c + r], fill=(11, 15, 19, 215), outline=LINE, width=int(1.5 * K))
    save(wheel, f"Wheel/wheel{n}.png")
    for i in range(n):
        lit, draw = blank(LIT); slice_(draw, i, n, LIT, ACCENT, 3 * K); save(lit, f"Wheel/slice{n}-{i + 1}.png")
dot, draw = blank(ACCENT); m = SIZE * K * 0.06
draw.ellipse([m, m, SIZE * K - m, SIZE * K - m], fill=ACCENT, outline=(20, 26, 32, 255), width=int(SIZE * K * 0.08)); save(dot, "Wheel/dot.png", 32)
icon, draw = blank(BACK)
for i in range(8): slice_(draw, i, 8, LIT if i != 1 else ACCENT, (232, 237, 242, 255), 14 * K)
save(icon, "Options/icon.png", 38)
