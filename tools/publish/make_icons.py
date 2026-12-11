"""Build the 512x512 Creator Hub icons in assets/publish (see its README).

1. Rod-finish passes and the Angler's Club: composites the Studio renders in
   assets/publish/renders/<FinishId>.jpg (made with tools/studio/RenderRodIcon.luau:
   the rod on a flat green backdrop) over a themed background with a glow, a ring and
   sparkles; the Club icon adds an anchor emblem.
2. Painted 1024 px icons (pond passes, shrine products): writes <name>_512.png copies,
   because Creator Hub icons must not exceed 512 x 512.

Usage (from the repo root): python -I tools/publish/make_icons.py [render_dir] [out_dir]
Needs Pillow.
"""

import math
import random
import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[2]
RENDER_DIR = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / "assets/publish/renders"
OUT_DIR = Path(sys.argv[2]) if len(sys.argv) > 2 else ROOT / "assets/publish"

# Painted icons that only need a 512 px copy.
RESIZE = [
    "pass_pond_expansion_1",
    "pass_master_aquarium",
    "product_guaranteed_epic",
    "product_lucky_multipull",
]
SIZE = 512
SS = 2  # supersample for the drawn parts

ICONS = [
    {
        "render": "TidalGlass.jpg",
        "out": "pass_skin_tidal_glass.png",
        "inner": (40, 150, 190),
        "outer": (8, 40, 78),
        "glow": (150, 240, 255),
        "spark": (210, 250, 255),
    },
    {
        "render": "EmberForge.jpg",
        "out": "pass_skin_ember_forge.png",
        "inner": (150, 60, 24),
        "outer": (26, 12, 14),
        "glow": (255, 128, 40),
        "spark": (255, 190, 90),
    },
    {
        "render": "RoyalGold.jpg",
        "out": "pass_skin_royal_gold.png",
        "inner": (30, 120, 130),
        "outer": (10, 40, 60),
        "glow": (255, 214, 100),
        "spark": (255, 236, 160),
    },
    {
        "render": "ClubAurora.jpg",
        "out": "subscription_anglers_club.png",
        "inner": (70, 52, 150),
        "outer": (14, 22, 48),
        "glow": (120, 255, 214),
        "spark": (190, 255, 236),
        "anchor": True,
    },
]


def key_rod(path: Path) -> Image.Image:
    """Crop the centre square, key out the green backdrop, return RGBA at SIZE."""
    src = Image.open(path).convert("RGB")
    w, h = src.size
    side = min(w, h)
    left = (w - side) // 2
    top = (h - side) // 2
    src = src.crop((left, top, left + side, top + side))
    px = src.load()
    out = Image.new("RGBA", src.size)
    opx = out.load()
    t0, t1 = 35.0, 110.0
    for y in range(side):
        for x in range(side):
            r, g, b = px[x, y]
            spill = g - max(r, b)
            a = 1.0 - (spill - t0) / (t1 - t0)
            a = max(0.0, min(1.0, a))
            if a < 1.0 and g > max(r, b):
                g = max(r, b)  # despill edge pixels only (keeps mint accents)
            opx[x, y] = (r, g, b, int(a * 255))
    return out.resize((SIZE, SIZE), Image.LANCZOS)


def radial_background(inner, outer) -> Image.Image:
    bg = Image.new("RGB", (SIZE, SIZE))
    p = bg.load()
    c = SIZE / 2
    for y in range(SIZE):
        for x in range(SIZE):
            d = min(1.0, math.hypot(x - c, y - c) / (SIZE * 0.72))
            t = d**1.3
            p[x, y] = tuple(int(inner[i] * (1 - t) + outer[i] * t) for i in range(3))
    return bg.convert("RGBA")


def ring_and_sparkles(colour, spark, seed) -> Image.Image:
    big = SIZE * SS
    layer = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    c = big / 2
    r = big * 0.44
    d.ellipse((c - r, c - r, c + r, c + r), outline=colour + (150,), width=5 * SS)
    rng = random.Random(seed)
    for _ in range(16):
        ang = rng.uniform(0, 2 * math.pi)
        rad = rng.uniform(0.25, 0.46) * big
        x, y = c + math.cos(ang) * rad, c + math.sin(ang) * rad
        s = rng.uniform(4, 11) * SS
        alpha = rng.randint(150, 240)
        d.polygon(
            [(x, y - s), (x + s * 0.28, y - s * 0.28), (x + s, y), (x + s * 0.28, y + s * 0.28),
             (x, y + s), (x - s * 0.28, y + s * 0.28), (x - s, y), (x - s * 0.28, y - s * 0.28)],
            fill=spark + (alpha,),
        )
    layer = layer.resize((SIZE, SIZE), Image.LANCZOS)
    glow = layer.filter(ImageFilter.GaussianBlur(6))
    return Image.alpha_composite(glow, layer)


def anchor(colour) -> Image.Image:
    """A simple ship's anchor, drawn large behind the rod."""
    big = SIZE * SS
    layer = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    c = big / 2
    w = int(26 * SS)
    fill = colour + (95,)
    top, bottom = c - big * 0.30, c + big * 0.24
    ring_r = big * 0.055
    d.ellipse((c - ring_r, top - ring_r * 2, c + ring_r, top), outline=fill, width=w // 2)
    arc_r = big * 0.24
    cy = bottom - arc_r * 0.55  # centre of the arm arc
    d.rectangle((c - w / 2, top, c + w / 2, cy + arc_r), fill=fill)  # shank
    bar_y = top + big * 0.07
    d.rounded_rectangle((c - big * 0.15, bar_y - w / 2, c + big * 0.15, bar_y + w / 2), radius=w / 2, fill=fill)
    d.arc((c - arc_r, cy - arc_r, c + arc_r, cy + arc_r), start=20, end=160, fill=fill, width=w)
    for side in (-1, 1):  # flukes on the arm ends, pointing up and out
        ang = math.radians(20 if side == 1 else 160)
        ex = c + math.cos(ang) * (arc_r - w / 2)
        ey = cy + math.sin(ang) * (arc_r - w / 2)
        d.polygon(
            [(ex + side * big * 0.03, ey - big * 0.085),
             (ex - side * big * 0.035, ey + big * 0.015),
             (ex + side * big * 0.06, ey + big * 0.015)],
            fill=fill,
        )
    return layer.resize((SIZE, SIZE), Image.LANCZOS)


def build(spec, seed):
    rod = key_rod(RENDER_DIR / spec["render"])
    img = radial_background(spec["inner"], spec["outer"])
    img = Image.alpha_composite(img, ring_and_sparkles(spec["glow"], spec["spark"], seed))
    if spec.get("anchor"):
        img = Image.alpha_composite(img, anchor(spec["glow"]))
    # Accent glow behind the rod.
    alpha = rod.getchannel("A")
    glow_mask = alpha.filter(ImageFilter.MaxFilter(9)).filter(ImageFilter.GaussianBlur(16))
    glow_mask = glow_mask.point(lambda v: int(v * 0.85))
    glow = Image.new("RGBA", (SIZE, SIZE), spec["glow"] + (0,))
    glow.putalpha(glow_mask)
    img = Image.alpha_composite(img, glow)
    # Thin dark rim so the rod separates from the glow.
    rim_mask = ImageChops.subtract(alpha.filter(ImageFilter.MaxFilter(3)), alpha).point(lambda v: int(v * 0.6))
    rim = Image.new("RGBA", (SIZE, SIZE), (10, 12, 20, 0))
    rim.putalpha(rim_mask)
    img = Image.alpha_composite(img, rim)
    img = Image.alpha_composite(img, rod)
    return img.convert("RGB")


OUT_DIR.mkdir(parents=True, exist_ok=True)
for i, spec in enumerate(ICONS):
    render = RENDER_DIR / spec["render"]
    if not render.exists():
        print("skipped", spec["out"], "(no render at", render, ")")
        continue
    build(spec, 7 + i).save(OUT_DIR / spec["out"], optimize=True)
    print("wrote", spec["out"])

for name in RESIZE:
    source = OUT_DIR / f"{name}.png"
    if source.exists():
        Image.open(source).convert("RGB").resize((SIZE, SIZE), Image.LANCZOS).save(
            OUT_DIR / f"{name}_512.png", optimize=True
        )
        print("wrote", f"{name}_512.png")
