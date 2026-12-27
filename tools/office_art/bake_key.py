#!/usr/bin/env python3
"""Bake programmatic pixel-art key-scene frames (cutscene stills).

Unlike the office props in bake.py these frames are OPAQUE scenes: the dark
backdrop is part of the picture.  Writes into assets/office/key/ and
verifies every output on disk (mode, exact size, fully opaque alpha).
Output is fully deterministic (hash-based star field only, no random/seed).

Usage:  python3 tools/office_art/bake_key.py
"""
import math
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets" / "office" / "key"

# --------------------------------------------------------------------------
# Palette: shared art-bible colors plus scene-specific tones.
# --------------------------------------------------------------------------
CYAN = "#59f7d2"
AMBER = "#ffb454"
RED = "#ff5c5c"
PAPER = "#d8dbe0"
GOLD = "#ffd584"

CRT_BG = "#0a0e12"        # ai_face: near-black CRT glass
CRT_SCAN = "#070b0e"      # scanline rows (subtle, every 3px)
NIGHT = "#0b0d12"         # oleg_angel: near-black night sky
ROBE = "#e8d9a8"
ROBE_D = "#d4bf80"
SKIN = "#e6c39c"
SKIN_D = "#c99b72"
HAIR = "#3a3028"
CLOUD_L = "#cfe3ef"
CLOUD_D = "#a9c4d8"

EYE_CORE = "#8dffe4"      # brighter-than-wireframe cyan for the AI eyes
EYE_HOT = "#d9fff2"


def hx(color):
    """Normalize '#rrggbb' or (r,g,b[,a]) to an RGBA tuple."""
    if isinstance(color, str):
        return (int(color[1:3], 16), int(color[3:5], 16), int(color[5:7], 16), 255)
    if len(color) == 3:
        return (color[0], color[1], color[2], 255)
    return color


def shade(color, f):
    """Darker (f<1) / lighter (f>1) tone of the same hue."""
    r, g, b, _ = hx(color)
    cl = lambda v: max(0, min(255, int(v * f)))
    return (cl(r), cl(g), cl(b), 255)


def h2(x, y, s=0):
    """Deterministic integer hash (no random module, stable across runs)."""
    n = (x * 374761393 + y * 668265263 + s * 1442695041) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    return (n ^ (n >> 16)) & 0xFFFFFFFF


# --------------------------------------------------------------------------
# Tiny drawing toolkit (manual pixel ops -> hard edges, no anti-aliasing).
# --------------------------------------------------------------------------
def scene(w, h, bg):
    """Opaque cutscene canvas: the backdrop is part of the picture."""
    return Image.new("RGBA", (w, h), hx(bg))


def px(img, x, y, color):
    if 0 <= x < img.width and 0 <= y < img.height:
        img.putpixel((x, y), hx(color))


def rect(img, x, y, w, h, color):
    for yy in range(y, y + h):
        for xx in range(x, x + w):
            px(img, xx, yy, color)


def disc(img, cx, cy, r, color, cond=None):
    lim = (r + 0.5) ** 2
    for y in range(cy - r - 1, cy + r + 2):
        for x in range(cx - r - 1, cx + r + 2):
            dx, dy = x - cx, y - cy
            d2 = dx * dx + dy * dy
            if d2 <= lim:
                if cond is None or cond(dx, dy, math.sqrt(d2)):
                    px(img, x, y, color)


def ring(img, cx, cy, r, color, cond=None):
    lo, hi = (r - 0.5) ** 2, (r + 0.5) ** 2
    for y in range(cy - r - 1, cy + r + 2):
        for x in range(cx - r - 1, cx + r + 2):
            dx, dy = x - cx, y - cy
            d2 = dx * dx + dy * dy
            if lo <= d2 <= hi:
                if cond is None or cond(dx, dy, math.sqrt(d2)):
                    px(img, x, y, color)


def line(img, x0, y0, x1, y1, color):
    """Bresenham, 1px hard line."""
    dx, dy = abs(x1 - x0), -abs(y1 - y0)
    sx = 1 if x0 < x1 else -1
    sy = 1 if y0 < y1 else -1
    err = dx + dy
    while True:
        px(img, x0, y0, color)
        if x0 == x1 and y0 == y1:
            break
        e2 = 2 * err
        if e2 >= dy:
            err += dy
            x0 += sx
        if e2 <= dx:
            err += dx
            y0 += sy


def poly(img, pts, color):
    """Chain of 1px segments through an explicit point list."""
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        line(img, x0, y0, x1, y1, color)


# --------------------------------------------------------------------------
# Scene 1: the villainous AI face on a CRT (160x120, opaque)
# --------------------------------------------------------------------------
def _bloom(img):
    """1px dim halo around glowing wireframe pixels (backdrop only)."""
    colors = {hx(CYAN): shade(CYAN, 0.22),
              hx(AMBER): shade(AMBER, 0.2),
              hx(RED): shade(RED, 0.3)}
    base = {hx(CRT_BG), hx(CRT_SCAN)}
    w, h = img.size
    data = img.load()
    glow = []
    for y in range(h):
        for x in range(w):
            c = data[x, y]
            if c in colors:
                glow.append((x, y, colors[c]))
    for x, y, c in glow:
        for nx, ny in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)):
            if 0 <= nx < w and 0 <= ny < h and data[nx, ny] in base:
                data[nx, ny] = c
    return img


def build_ai_face():
    img = scene(160, 120, CRT_BG)
    for y in range(0, 120, 3):                    # CRT scanlines, every 3px
        rect(img, 0, y, 160, 1, CRT_SCAN)

    dim = shade(CYAN, 0.45)
    # polygonal skull mask: cranium, temples, cheek planes, jaw, chin
    skull = [
        (44, 44), (50, 32), (62, 26), (80, 25), (98, 26), (110, 32), (116, 44),
        (118, 54), (114, 66),
        (107, 78), (96, 87), (86, 92), (80, 94), (74, 92),
        (64, 87), (53, 78), (46, 66), (42, 54), (44, 44),
    ]
    poly(img, skull, CYAN)
    # inner cheek planes
    poly(img, [(54, 62), (48, 72), (56, 82)], CYAN)
    poly(img, [(106, 62), (112, 72), (104, 82)], CYAN)
    # angular nose bridge + mandible vent lines (dim)
    poly(img, [(80, 60), (78, 68), (80, 72)], dim)
    rect(img, 74, 84, 1, 5, dim)
    rect(img, 86, 84, 1, 5, dim)
    # jagged mouth
    poly(img, [(66, 80), (72, 77), (78, 81), (84, 77), (90, 80)], CYAN)
    # amber accents: angry brows, forehead sigil, corner nodes
    poly(img, [(52, 46), (66, 50)], AMBER)
    poly(img, [(108, 46), (94, 50)], AMBER)
    poly(img, [(76, 37), (80, 32), (84, 37), (76, 37)], AMBER)
    px(img, 80, 36, AMBER)
    for ax, ay in ((44, 44), (116, 44), (86, 92), (74, 92),
                   (54, 62), (106, 62), (66, 80), (90, 80)):
        px(img, ax, ay, AMBER)
    # thin crack of red across the left cheek plane
    poly(img, [(55, 56), (53, 62), (56, 68), (53, 74), (55, 81)], RED)
    for bx, by in ((54, 59), (57, 71), (55, 77)):
        px(img, bx, by, shade(RED, 0.55))
    # eyes: soft under-glow, dim 1px halo, bright core, hot center
    for ecx in (62, 98):
        ecy = 57
        disc(img, ecx, ecy, 4, shade(CYAN, 0.18))
        for ddx in range(-3, 4):
            for ddy in range(-3, 4):
                if abs(ddx) + abs(ddy) == 3:
                    px(img, ecx + ddx, ecy + ddy, shade(CYAN, 0.5))
        for ddx in range(-2, 3):
            for ddy in range(-2, 3):
                if abs(ddx) + abs(ddy) <= 2:
                    px(img, ecx + ddx, ecy + ddy, EYE_CORE)
        px(img, ecx, ecy, EYE_HOT)
    _bloom(img)
    return img


# --------------------------------------------------------------------------
# Scene 2: Oleg's angel on a small cloud (160x160, opaque)
# --------------------------------------------------------------------------
def build_oleg_angel():
    img = scene(160, 160, NIGHT)
    # deterministic 1px star field (~25 stars, mostly paper-white)
    star_tones = (PAPER, shade(PAPER, 0.7), PAPER, shade(PAPER, 0.85))
    for y in range(160):
        for x in range(160):
            if h2(x, y, 31) % 900 == 0:
                px(img, x, y, star_tones[h2(x, y, 77) % 4])

    # halo with a soft radial glow (stepped solid tones, no alpha)
    hcx, hcy = 80, 66
    ring(img, hcx, hcy, 9, shade(GOLD, 0.16))
    ring(img, hcx, hcy, 8, shade(GOLD, 0.3))
    ring(img, hcx, hcy, 7, shade(GOLD, 0.55))
    ring(img, hcx, hcy, 6, GOLD)
    px(img, hcx - 7, hcy - 4, "#ffe9b8")          # tiny sparkles
    px(img, hcx + 8, hcy + 3, "#ffe9b8")

    # head: dark hair cap over a calm face (serene closed eyes, small smile)
    disc(img, 80, 82, 5, HAIR)
    for yy, hw in ((81, 5), (82, 5), (83, 5), (84, 4), (85, 4), (86, 3), (87, 1)):
        rect(img, 80 - hw, yy, 2 * hw + 1, 1, SKIN)
    px(img, 76, 81, HAIR)
    px(img, 84, 81, HAIR)
    px(img, 75, 82, HAIR)
    px(img, 85, 82, HAIR)
    px(img, 75, 83, HAIR)
    px(img, 85, 83, HAIR)
    rect(img, 77, 82, 2, 1, "#453629")            # closed eyes
    rect(img, 82, 82, 2, 1, "#453629")
    px(img, 80, 84, SKIN_D)                       # nose
    px(img, 79, 85, SKIN_D)                       # gentle smile
    px(img, 81, 85, SKIN_D)
    px(img, 80, 86, SKIN_D)
    rect(img, 78, 87, 5, 4, SKIN)                 # neck
    px(img, 81, 88, SKIN_D)
    px(img, 81, 89, SKIN_D)

    # robe torso (waist tucks behind the cloud, drawn next)
    for y in range(91, 113):
        t = (y - 91) / 21.0
        lx = int(round(73 - 8 * t))
        rx = int(round(87 + 8 * t))
        rect(img, lx, y, rx - lx + 1, 1, ROBE)
        rect(img, rx - 1, y, 2, 1, ROBE_D)        # shaded right side
        px(img, lx, y, shade(ROBE, 1.08))         # lit left edge
    rect(img, 78, 91, 5, 1, ROBE_D)               # collar line
    rect(img, 77, 94, 1, 14, ROBE_D)              # robe folds
    rect(img, 83, 94, 1, 14, ROBE_D)

    # small fluffy cloud he sits on (pale blue-white, shaded underside)
    puffs = [(60, 119, 8), (74, 113, 10), (90, 113, 10), (104, 119, 8),
             (80, 121, 11), (96, 121, 9), (68, 123, 9)]
    for cx, cy, r in puffs:
        disc(img, cx, cy, r, CLOUD_L)
    for cx, cy, r in puffs:
        disc(img, cx, cy, r, CLOUD_D,
             cond=lambda dx, dy, d, r=r: dy > r * 0.3)
        disc(img, cx, cy, r, shade(CLOUD_D, 0.82),
             cond=lambda dx, dy, d, r=r: dy > r * 0.66)
        disc(img, cx, cy, r, "#e9f3f9",
             cond=lambda dx, dy, d, r=r: dy < -r * 0.45 and dx <= 0)

    # left arm (viewer right): folded, hand resting on the cloud
    line(img, 85, 92, 91, 100, ROBE)
    line(img, 86, 92, 92, 100, ROBE)
    rect(img, 91, 101, 3, 1, ROBE_D)
    rect(img, 91, 102, 4, 3, SKIN)
    rect(img, 91, 104, 4, 1, SKIN_D)

    # right arm (viewer left): extended down past the cloud edge
    line(img, 73, 92, 67, 117, ROBE)
    line(img, 74, 92, 68, 117, ROBE)
    line(img, 75, 92, 69, 117, ROBE)
    rect(img, 64, 118, 6, 3, ROBE_D)              # flared cuff
    rect(img, 65, 121, 4, 3, SKIN)                # wrist
    rect(img, 62, 124, 11, 6, SKIN)               # open palm
    rect(img, 71, 124, 2, 6, SKIN_D)              # palm edge shading
    rect(img, 62, 129, 11, 1, SKIN_D)
    rect(img, 59, 124, 2, 5, SKIN)                # thumb
    px(img, 61, 125, SKIN)
    px(img, 61, 126, SKIN)
    px(img, 60, 128, SKIN_D)
    for fx0, fy1 in ((62, 133), (65, 134), (68, 134), (71, 133)):
        rect(img, fx0, 130, 2, fy1 - 129, SKIN)   # fingers, 2px wide, 1px gaps
    return img


# --------------------------------------------------------------------------
# Bake + verify
# --------------------------------------------------------------------------
SPECS = [
    ("ai_face", 160, 120, build_ai_face),
    ("oleg_angel", 160, 160, build_oleg_angel),
]


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    n = 0
    for name, w, h, builder in SPECS:
        img = builder()
        if img.mode != "RGBA" or img.size != (w, h):
            raise SystemExit(f"FAIL {name}: built {img.mode} {img.size}, "
                             f"expected RGBA ({w},{h})")
        path = OUT / f"{name}.png"
        img.save(path)
        with Image.open(path) as chk:             # verify what landed on disk
            chk.load()
            if chk.mode != "RGBA" or chk.size != (w, h):
                raise SystemExit(f"FAIL {name}.png on disk: "
                                 f"{chk.mode} {chk.size}")
            alphas = set(chk.getchannel("A").getdata())
            if alphas != {255}:
                raise SystemExit(f"FAIL {name}.png: key scenes are opaque, "
                                 f"alpha {sorted(alphas)}")
        print(f"{name}.png {w}x{h} opaque OK")
        n += 1
    print(f"KEY BAKE OK n={n}")


if __name__ == "__main__":
    main()
