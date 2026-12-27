#!/usr/bin/env python3
"""Bake programmatic pixel-art sprites for the office props.

Generates RGBA PNGs (crisp pixel grid, no anti-aliasing, fully transparent
background) into assets/office/props/ and verifies every output on disk.
Output is fully deterministic (hash-based dithering only, no random/seed).

Usage:  python3 tools/office_art/bake.py
"""
import math
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets" / "office" / "props"

# --------------------------------------------------------------------------
# Palette: base colors from the art bible; shading derives darker/lighter
# tones of the same hue via shade().
# --------------------------------------------------------------------------
CARPET = "#171a21"
CORRIDOR = "#1d212a"
PLYWOOD_L = "#8a8171"
PLYWOOD_D = "#5f584a"
WOOD = "#6e5a3f"
WOOD_D = "#4a3d2a"
METAL = "#3a414d"
METAL_D = "#262c35"
CYAN = "#59f7d2"
AMBER = "#ffb454"
RED = "#ff5c5c"
GREEN = "#57e389"
PAPER = "#d8dbe0"
GOLD = "#ffd584"
CARD = "#2e3440"
MONCASE = "#14181f"
STEEL_L = "#8a919c"      # light appliance metal (copier / counter / fridge)
STEEL_D = "#565c66"      # darker shade of the same steel hue
SCREEN_OFF = "#0d1117"   # dead screen glass
LEAF_D = "#3e7d4f"       # plant leaves (dark)
LEAF_L = "#57a05f"       # plant leaves (light)
BOTTLE = "#3f6e8e"       # water-cooler bottle (desaturated blue)

LEAF_PLANT_COLORS = (LEAF_D, LEAF_L)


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
def canvas(w, h):
    return Image.new("RGBA", (w, h), (0, 0, 0, 0))


def px(img, x, y, color):
    if 0 <= x < img.width and 0 <= y < img.height:
        img.putpixel((x, y), hx(color))


def rect(img, x, y, w, h, color):
    for yy in range(y, y + h):
        for xx in range(x, x + w):
            px(img, xx, yy, color)


def clear(img, x, y, w, h):
    """Punch fully-transparent pixels (rounded corners, openings)."""
    for yy in range(y, y + h):
        for xx in range(x, x + w):
            if 0 <= xx < img.width and 0 <= yy < img.height:
                img.putpixel((xx, yy), (0, 0, 0, 0))


def frame(img, x, y, w, h, color, t=1):
    """1..t px border drawn *inside* the given box."""
    rect(img, x, y, w, t, color)
    rect(img, x, y + h - t, w, t, color)
    rect(img, x, y + t, t, h - 2 * t, color)
    rect(img, x + w - t, y + t, t, h - 2 * t, color)


def rim_br(img, x, y, w, h, color, t=1):
    """Signature 2.5D shading: darker rim on the bottom + right edges."""
    rect(img, x, y + h - t, w, t, color)
    rect(img, x + w - t, y, t, h, color)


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


def blade(img, cx, cy, ang_deg, r0, r1, color):
    """Tapered leaf blade radiating from (cx, cy)."""
    a = math.radians(ang_deg)
    ux, uy = math.cos(a), math.sin(a)
    qx, qy = int(round(-uy)), int(round(ux))
    mid = (r0 + r1) / 2.0
    t = r0
    while t <= r1:
        x, y = int(round(cx + ux * t)), int(round(cy + uy * t))
        px(img, x, y, color)
        if t < mid and (qx or qy):
            px(img, x + qx, y + qy, color)
        t += 0.8


def speckle(img, x0, y0, w, h, color_a, color_b, mod, salt=0):
    """Deterministic 1px dither noise (hash based, keeps palette)."""
    for y in range(y0, y0 + h):
        for x in range(x0, x0 + w):
            v = h2(x, y, salt) % mod
            if v == 0:
                px(img, x, y, color_a)
            elif v == 1:
                px(img, x, y, color_b)


# --------------------------------------------------------------------------
# Sprite builders
# --------------------------------------------------------------------------
def build_desk():
    img = canvas(96, 48)
    frame_c = shade(WOOD, 1.3)               # lighter wood frame
    rect(img, 1, 1, 94, 46, frame_c)
    rect(img, 3, 3, 90, 42, WOOD)            # dark wood surface
    rim_br(img, 1, 1, 94, 46, WOOD_D, 2)     # outer rim
    rect(img, 3, 43, 90, 1, shade(WOOD, 0.85))   # inner shadow
    rect(img, 92, 3, 1, 41, shade(WOOD, 0.85))
    speckle(img, 3, 3, 90, 42, shade(WOOD, 1.06), shade(WOOD, 0.94), 97, 11)
    # keyboard strip near the top edge
    rect(img, 48, 6, 38, 11, METAL_D)
    frame(img, 48, 6, 38, 11, shade(METAL_D, 0.7), 1)
    for ky in (8, 10, 12):
        for kx in range(50, 84, 3):
            rect(img, kx, ky, 2, 1, shade(METAL, 1.35))
    rect(img, 58, 14, 20, 2, shade(METAL, 1.35))     # spacebar
    # two paper sheets
    rect(img, 13, 17, 12, 16, shade(PAPER, 0.7))
    rect(img, 12, 16, 12, 16, PAPER)
    for ly in (19, 22, 25):
        rect(img, 14, ly, 8, 1, shade(PAPER, 0.72))
    rect(img, 31, 19, 11, 14, shade(PAPER, 0.7))
    rect(img, 30, 18, 11, 14, PAPER)
    for ly in (21, 24, 27):
        rect(img, 32, ly, 7, 1, shade(PAPER, 0.72))
    return img


def _monitor(paint_screen, power_led):
    img = canvas(36, 30)
    rect(img, 0, 0, 36, 30, MONCASE)
    rim_br(img, 0, 0, 36, 30, shade(MONCASE, 0.55), 2)
    rect(img, 0, 0, 36, 1, shade(MONCASE, 1.7))   # top-left edge light
    rect(img, 0, 0, 1, 30, shade(MONCASE, 1.45))
    paint_screen(img)
    px(img, 33, 28, power_led)                    # power LED on the bezel
    px(img, 32, 28, shade(MONCASE, 0.8))
    return img


def _reflection(img, bright, faint):
    for y in range(2, 28):
        for x in range(2, 34):
            d = x - y - 6
            if d in (0, 1):
                px(img, x, y, bright)
            elif d in (-5, -4):
                px(img, x, y, faint)


def build_monitor():
    def paint(img):
        rect(img, 2, 2, 32, 26, CYAN)
        for y in range(4, 27, 3):                 # scanlines
            rect(img, 2, y, 32, 1, shade(CYAN, 0.85))
        rect(img, 2, 24, 32, 3, shade(CYAN, 0.75))  # taskbar shadow band
        rect(img, 4, 3, 12, 1, shade(CYAN, 1.18))   # glass highlight
        px(img, 4, 4, shade(CYAN, 1.18))
    return _monitor(paint, shade(CYAN, 0.85))


def build_monitor_off():
    def paint(img):
        rect(img, 2, 2, 32, 26, SCREEN_OFF)
        _reflection(img, shade(METAL, 1.08), shade(METAL, 0.9))
    return _monitor(paint, shade(METAL, 0.9))


def build_monitor_broken():
    def paint(img):
        rect(img, 2, 2, 32, 26, SCREEN_OFF)
        _reflection(img, shade(METAL, 0.85), shade(METAL, 0.75))
        dim = shade(CYAN, 0.4)                    # thin dim crack lines
        cracks = [
            ((18, 14), (15, 10), (12, 11), (9, 7)),
            ((18, 14), (21, 11), (25, 12), (28, 8)),
            ((18, 14), (20, 18), (24, 21), (27, 24)),
            ((18, 14), (14, 17), (10, 19), (6, 22)),
        ]
        for pts in cracks:
            for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
                line(img, x0, y0, x1, y1, dim)
        line(img, 21, 11, 23, 8, dim)             # small branches
        line(img, 20, 18, 17, 21, dim)
        for mx, my in ((7, 12), (13, 6), (22, 15), (26, 17), (16, 23),
                       (30, 12), (10, 15), (24, 6)):   # dead pixels
            px(img, mx, my, "#05080a")
        rect(img, 28, 20, 2, 1, "#05080a")
        rect(img, 9, 20, 1, 2, "#05080a")
    return _monitor(paint, shade(METAL, 0.9))


def _server_rack(alive):
    img = canvas(56, 48)
    rect(img, 0, 0, 56, 48, METAL)
    rect(img, 2, 2, 52, 44, shade(METAL, 0.92))
    rim_br(img, 0, 0, 56, 48, METAL_D, 2)
    rect(img, 0, 0, 56, 1, shade(METAL, 1.25))
    rect(img, 0, 0, 1, 48, shade(METAL, 1.1))
    rect(img, 6, 5, 24, 3, METAL_D)               # label strip
    off = shade(METAL, 0.55) if not alive else "#1a1f27"
    g_dim = shade(GREEN, 0.8)
    for i in range(8):                            # LED row 1
        x = 8 + i * 5
        if alive:
            c = off if i % 5 == 2 else (RED if i % 7 == 3 else (GREEN if i % 2 == 0 else g_dim))
        else:
            c = off
        rect(img, x, 12, 2, 2, c)
    for i in range(8):                            # LED row 2
        x = 8 + i * 5
        if alive:
            c = off if i % 6 == 4 else (RED if i % 4 == 1 else (GREEN if i % 2 else g_dim))
        else:
            c = off
        rect(img, x, 30, 2, 2, c)
    for vy in range(8, 42, 4):                    # ventilation slots
        rect(img, 46, vy, 6, 2, METAL_D)
    for sx, sy in ((4, 4), (51, 4), (4, 43)):     # corner screws
        px(img, sx, sy, shade(METAL, 1.3))
    return img


def build_server_rack():
    return _server_rack(True)


def build_server_rack_dead():
    return _server_rack(False)


def build_copier():
    img = canvas(64, 44)
    rect(img, 1, 1, 62, 42, STEEL_L)
    rect(img, 1, 1, 62, 1, shade(STEEL_L, 1.12))
    rim_br(img, 1, 1, 62, 42, STEEL_D, 2)
    rect(img, 10, 8, 28, 28, STEEL_D)             # glass platen
    rect(img, 11, 9, 26, 26, shade(STEEL_L, 0.85))
    rect(img, 12, 10, 24, 24, shade(STEEL_L, 0.78))
    rect(img, 42, 6, 18, 22, METAL)               # control panel strip
    frame(img, 42, 6, 18, 22, shade(METAL, 0.8), 1)
    rect(img, 44, 7, 14, 3, SCREEN_OFF)           # little display
    px(img, 46, 8, shade(GREEN, 0.9))
    for py in (12, 16, 20):                       # amber buttons
        for pxx in (45, 50, 55):
            rect(img, pxx, py, 2, 2, AMBER)
    rect(img, 6, 36, 20, 4, shade(STEEL_L, 0.9))  # paper tray
    frame(img, 6, 36, 20, 4, STEEL_D, 1)
    return img


def build_vending():
    img = canvas(80, 60)
    rect(img, 1, 1, 78, 58, CARD)
    rim_br(img, 1, 1, 78, 58, shade(CARD, 0.7), 2)
    rect(img, 1, 1, 78, 1, shade(CARD, 1.35))
    rect(img, 4, 4, 52, 52, METAL_D)              # window frame
    rect(img, 6, 6, 48, 48, shade(METAL_D, 0.8))
    muted = (shade(RED, 0.85), shade(AMBER, 0.9), shade(GREEN, 0.8))
    for row, ry in enumerate((8, 22, 36)):
        for col, cxx in enumerate((8, 17, 26, 35, 44)):
            if h2(row, col, 7) % 7 == 3:          # empty slot
                rect(img, cxx, ry, 8, 8, shade(METAL, 1.05))
                rect(img, cxx, ry + 7, 8, 1, shade(METAL, 0.8))
                continue
            base = muted[(row + col) % 3]
            rect(img, cxx, ry, 8, 8, base)
            rect(img, cxx, ry + 7, 8, 1, shade(base, 0.75))
            px(img, cxx, ry, shade(base, 1.2))
        rect(img, 6, ry + 10, 48, 1, shade(METAL_D, 1.35))  # shelf line
    rect(img, 58, 4, 18, 52, METAL)               # side panel
    frame(img, 58, 4, 18, 52, shade(METAL, 0.8), 1)
    rect(img, 59, 5, 1, 50, AMBER)                # glowing panel edge
    for gy in (10, 26, 42):
        px(img, 59, gy, shade(AMBER, 1.15))
    rect(img, 62, 8, 10, 3, METAL_D)              # coin slot
    rect(img, 63, 9, 8, 1, shade(METAL_D, 0.6))
    bcolors = (AMBER, shade(RED, 0.9), shade(GREEN, 0.85))
    for bi, by in enumerate((16, 22, 28)):        # buttons
        rect(img, 62, by, 12, 4, shade(METAL, 1.15))
        rect(img, 64, by + 1, 2, 2, bcolors[bi])
    rect(img, 62, 36, 12, 10, SCREEN_OFF)         # display
    frame(img, 62, 36, 12, 10, shade(METAL_D, 1.3), 1)
    rect(img, 64, 40, 4, 1, shade(CYAN, 0.9))
    px(img, 70, 40, shade(CYAN, 0.9))
    return img


def build_plant():
    img = canvas(32, 32)
    cx, cy = 16, 18
    disc(img, cx, cy, 8, METAL_D)                 # pot
    ring(img, cx, cy, 8, shade(METAL_D, 0.62))
    disc(img, cx, cy, 6, shade(METAL_D, 0.8))     # opening
    disc(img, cx, cy, 5, shade(WOOD, 0.45))       # soil
    for i, ang in enumerate(range(0, 360, 45)):   # radiating leaves
        col = LEAF_PLANT_COLORS[i % 2]
        r1 = 13 if i % 2 == 0 else 10
        blade(img, cx, cy, ang, 4, r1, col)
        tipx = int(round(cx + math.cos(math.radians(ang)) * r1))
        tipy = int(round(cy + math.sin(math.radians(ang)) * r1))
        px(img, tipx, tipy, LEAF_L if col == LEAF_D else LEAF_D)
    disc(img, cx, cy, 3, LEAF_D)                  # crown
    px(img, cx - 1, cy - 1, LEAF_L)
    px(img, cx + 1, cy + 1, LEAF_L)
    return img


def build_kitchen_counter():
    img = canvas(96, 40)
    rect(img, 0, 0, 96, 40, STEEL_L)
    rect(img, 0, 0, 96, 1, shade(STEEL_L, 1.1))
    rim_br(img, 0, 0, 96, 40, STEEL_D, 2)
    rect(img, 28, 0, 1, 40, shade(STEEL_L, 0.9))  # seams
    rect(img, 52, 0, 1, 40, shade(STEEL_L, 0.9))
    rect(img, 56, 8, 30, 24, STEEL_D)             # sink
    rect(img, 58, 10, 26, 20, shade(STEEL_L, 0.78))
    rim_br(img, 58, 10, 26, 20, shade(STEEL_L, 0.68), 2)
    disc(img, 70, 24, 2, STEEL_D)                 # drain
    rect(img, 70, 11, 2, 4, METAL_D)              # faucet
    rect(img, 66, 14, 4, 2, METAL_D)
    px(img, 66, 16, METAL_D)
    return img


def build_fridge():
    img = canvas(48, 52)
    rect(img, 1, 1, 46, 50, STEEL_L)
    rect(img, 1, 1, 46, 2, shade(STEEL_L, 1.1))
    rim_br(img, 1, 1, 46, 50, STEEL_D, 2)
    rect(img, 1, 24, 46, 2, STEEL_D)              # door seam
    rect(img, 40, 19, 4, 12, STEEL_D)             # handle across the seam
    px(img, 41, 20, shade(STEEL_L, 1.05))
    px(img, 12, 12, shade(AMBER, 0.9))            # magnets
    px(img, 15, 34, shade(GREEN, 0.85))
    speckle(img, 3, 3, 40, 19, shade(STEEL_L, 1.05), shade(STEEL_L, 0.96), 89, 3)
    return img


def build_wc_stall():
    img = canvas(40, 52)
    rect(img, 0, 0, 40, 52, STEEL_L)              # pale metal panels
    rect(img, 0, 0, 40, 1, shade(STEEL_L, 1.12))
    rect(img, 5, 5, 30, 42, CORRIDOR)             # interior floor
    frame(img, 5, 5, 30, 42, shade(CORRIDOR, 0.8), 1)
    rim_br(img, 0, 0, 40, 52, STEEL_D, 2)
    rect(img, 14, 7, 12, 5, PAPER)                # tank against the wall
    rim_br(img, 14, 7, 12, 5, shade(PAPER, 0.8), 1)
    disc(img, 20, 20, 6, PAPER)                   # bowl
    ring(img, 20, 20, 6, shade(PAPER, 0.78))
    disc(img, 20, 20, 4, shade(PAPER, 0.92))
    disc(img, 20, 20, 2, shade(PAPER, 0.82))      # water
    px(img, 34, 13, METAL_D)                      # roll holder
    px(img, 33, 13, PAPER)
    clear(img, 14, 47, 12, 5)                     # entrance opening
    return img


def build_locker():
    img = canvas(44, 48)
    rect(img, 1, 1, 42, 46, METAL)
    rect(img, 1, 1, 42, 1, shade(METAL, 1.25))
    rim_br(img, 1, 1, 42, 46, METAL_D, 2)
    rect(img, 21, 1, 2, 46, METAL_D)              # two-door seam
    for vx in (6, 27):                            # vents
        for vy in (8, 12, 16):
            rect(img, vx, vy, 10, 2, METAL_D)
    rect(img, 16, 26, 4, 8, shade(METAL, 1.4))    # handles near the seam
    rect(img, 24, 26, 4, 8, shade(METAL, 1.4))
    rect(img, 9, 5, 6, 3, shade(METAL, 1.2))      # number plates
    rect(img, 28, 5, 6, 3, shade(METAL, 1.2))
    return img


def build_shelf():
    img = canvas(60, 34)
    rect(img, 0, 0, 60, 34, WOOD_D)
    rect(img, 3, 3, 54, 28, shade(WOOD_D, 0.72))
    rim_br(img, 0, 0, 60, 34, shade(WOOD_D, 0.75), 2)
    rect(img, 0, 0, 60, 1, shade(WOOD_D, 1.3))
    boxes = [                                     # (x, y, w, h, color)
        (6, 6, 16, 11, PAPER), (6, 18, 16, 10, shade(PAPER, 0.92)),
        (25, 6, 14, 11, WOOD), (25, 18, 14, 10, shade(WOOD, 0.9)),
        (42, 7, 12, 10, shade(WOOD, 1.12)), (42, 18, 12, 10, PAPER),
    ]
    for bx, by, bw, bh, bc in boxes:
        rect(img, bx, by, bw, bh, bc)
        frame(img, bx, by, bw, bh, shade(bc, 0.78), 1)
        rect(img, bx, by + bh // 2, bw, 1, shade(bc, 0.8))  # lid flap line
    return img


def build_file_cabinet():
    img = canvas(40, 40)
    rect(img, 1, 1, 38, 38, METAL)
    rect(img, 1, 1, 38, 1, shade(METAL, 1.3))
    rim_br(img, 1, 1, 38, 38, METAL_D, 2)
    for sy in (13, 21, 29):                       # 3 drawer seams
        rect(img, 3, sy, 34, 1, METAL_D)
    for hy in (7, 16, 25):                        # handles
        rect(img, 15, hy - 1, 10, 4, METAL_D)
        rect(img, 16, hy, 8, 2, shade(METAL, 1.5))
    for ly in (7, 16, 25):                        # label plates
        rect(img, 5, ly, 6, 3, shade(METAL, 1.15))
    px(img, 19, 34, shade(METAL, 1.4))            # lock
    return img


def build_chair():
    img = canvas(24, 24)
    cx, cy = 12, 13
    for r, c in ((9, METAL), (10, shade(METAL, 0.9))):
        ring(img, cx, cy, r, c, cond=lambda dx, dy, d: dy < -2.2)  # backrest arc
    disc(img, cx, cy, 7, METAL_D)                 # seat
    ring(img, cx, cy, 7, shade(METAL_D, 0.78), cond=lambda dx, dy, d: dy > 2)
    ring(img, cx, cy, 7, shade(METAL_D, 1.35), cond=lambda dx, dy, d: dy < -2)
    px(img, cx, cy, shade(METAL_D, 1.5))          # seat button
    rect(img, 2, 14, 2, 6, METAL)                 # armrests
    rect(img, 20, 14, 2, 6, METAL)
    return img


def build_meeting_table():
    img = canvas(72, 44)
    rect(img, 0, 0, 72, 44, WOOD)
    rim_br(img, 0, 0, 72, 44, WOOD_D, 2)
    rect(img, 0, 0, 72, 1, shade(WOOD, 1.25))
    for gx, gy, gw in ((6, 10, 60), (10, 22, 52), (8, 33, 56)):
        rect(img, gx, gy, gw, 1, shade(WOOD, 0.88))
    speckle(img, 2, 2, 68, 40, shade(WOOD, 1.05), shade(WOOD, 0.94), 101, 5)
    rect(img, 21, 13, 12, 16, shade(PAPER, 0.7))  # paper sheets
    rect(img, 20, 12, 12, 16, PAPER)
    for ly in (15, 18, 21):
        rect(img, 22, ly, 8, 1, shade(PAPER, 0.72))
    rect(img, 41, 17, 11, 14, shade(PAPER, 0.7))
    rect(img, 40, 16, 11, 14, PAPER)
    for ly in (19, 22, 25):
        rect(img, 42, ly, 7, 1, shade(PAPER, 0.72))
    return img


def build_water_cooler():
    img = canvas(28, 28)
    rect(img, 5, 10, 18, 17, STEEL_L)             # body
    rect(img, 5, 8, 18, 3, shade(STEEL_L, 1.1))   # top plate
    rim_br(img, 5, 10, 18, 17, shade(STEEL_L, 0.72), 1)
    disc(img, 14, 9, 7, BOTTLE)                   # bottle
    ring(img, 14, 9, 7, shade(BOTTLE, 0.7),
         cond=lambda dx, dy, d: dx + dy > 1.5)
    ring(img, 14, 9, 6, shade(BOTTLE, 1.45),
         cond=lambda dx, dy, d: dx < -1.5 and dy < -1.5)
    px(img, 11, 6, shade(BOTTLE, 1.8))
    rect(img, 9, 21, 2, 2, METAL_D)               # taps
    rect(img, 16, 21, 2, 2, METAL_D)
    px(img, 10, 23, shade(BOTTLE, 1.2))
    px(img, 17, 23, shade(BOTTLE, 1.2))
    return img


def build_partition_tile():
    img = canvas(64, 64)
    rect(img, 0, 0, 64, 64, PLYWOOD_L)            # opaque, tileable base
    grain_rows = (4, 11, 19, 26, 34, 41, 49, 57)
    for i, gy in enumerate(grain_rows):           # full-width grain lines
        rect(img, 0, gy, 64, 1, PLYWOOD_D if i % 2 == 0 else shade(PLYWOOD_L, 0.86))
        if i % 2 == 0:
            rect(img, 0, gy + 1, 64, 1, shade(PLYWOOD_L, 0.92))
    ticks = ((9, 7, 5), (20, 30, 6), (33, 3, 4), (45, 44, 7), (54, 12, 5),
             (15, 50, 6), (38, 55, 4), (58, 25, 6), (27, 12, 4), (4, 38, 5))
    for tx, ty, tl in ticks:                      # vertical grain (kept inside)
        rect(img, tx, ty, 1, tl, shade(PLYWOOD_L, 0.88))
    for kx, ky in ((26, 40), (50, 18)):           # knots
        rect(img, kx, ky, 2, 2, PLYWOOD_D)
        px(img, kx + 2, ky + 2, shade(PLYWOOD_L, 1.08))
    speckle(img, 0, 0, 64, 64, shade(PLYWOOD_L, 0.9), shade(PLYWOOD_L, 1.06), 89, 9)
    return img


def build_token():
    img = canvas(14, 14)
    disc(img, 7, 7, 6, GOLD)
    ring(img, 7, 7, 6, shade(GOLD, 0.72))
    ring(img, 7, 7, 6, shade(GOLD, 0.58),
         cond=lambda dx, dy, d: dx > 0.8 and dy > 0.8)   # bottom-right crescent
    ring(img, 7, 7, 4, shade(GOLD, 0.85))
    rect(img, 6, 6, 2, 2, "#ffe9b8")              # bright center dot
    px(img, 5, 4, "#ffe9b8")
    px(img, 4, 5, shade(GOLD, 1.1))
    return img


def build_ammo():
    img = canvas(18, 14)
    rect(img, 1, 1, 16, 12, METAL)
    rect(img, 1, 3, 16, 1, shade(METAL, 0.85))    # lid line
    rect(img, 1, 6, 16, 3, AMBER)                 # amber stripe
    rect(img, 1, 8, 16, 1, shade(AMBER, 0.78))
    rim_br(img, 1, 1, 16, 12, shade(METAL, 0.72), 1)
    for rx, ry in ((2, 2), (15, 2), (2, 10), (15, 10)):
        px(img, rx, ry, shade(METAL, 1.4))        # rivets
    return img


def build_medkit():
    img = canvas(16, 14)
    rect(img, 0, 0, 16, 14, PAPER)
    rim_br(img, 0, 0, 16, 14, shade(PAPER, 0.72), 1)
    rect(img, 6, 2, 4, 10, RED)                   # cross
    rect(img, 3, 5, 10, 4, RED)
    px(img, 2, 1, shade(PAPER, 1.08))             # glint
    return img


def build_food():
    img = canvas(16, 16)
    rect(img, 0, 6, 2, 4, shade(AMBER, 0.8))      # twisted ends
    rect(img, 14, 6, 2, 4, shade(AMBER, 0.8))
    rect(img, 2, 4, 12, 8, AMBER)                 # wrapper
    rect(img, 4, 4, 1, 8, shade(AMBER, 0.85))     # crimp lines
    rect(img, 11, 4, 1, 8, shade(AMBER, 0.85))
    rect(img, 2, 7, 12, 3, shade(AMBER, 1.14))    # lighter middle
    rect(img, 2, 4, 12, 1, shade(AMBER, 1.15))
    rect(img, 2, 11, 12, 1, shade(AMBER, 0.75))
    return img


def _card(body, stripe):
    img = canvas(18, 12)
    rect(img, 0, 0, 18, 12, body)
    rim_br(img, 0, 0, 18, 12, shade(body, 0.7), 1)
    rect(img, 0, 3, 18, 3, stripe)                # rank stripe
    px(img, 1, 3, shade(stripe, 1.15))
    rect(img, 3, 8, 4, 3, PAPER)                  # chip
    px(img, 4, 9, shade(PAPER, 0.8))
    for cx, cy in ((0, 0), (17, 0), (0, 11), (17, 11)):   # rounded corners
        clear(img, cx, cy, 1, 1)
    clear(img, 1, 0, 1, 1)
    clear(img, 16, 0, 1, 1)
    clear(img, 0, 1, 1, 1)
    clear(img, 17, 1, 1, 1)
    clear(img, 0, 10, 1, 1)
    clear(img, 17, 10, 1, 1)
    clear(img, 1, 11, 1, 1)
    clear(img, 16, 11, 1, 1)
    return img


# The aikido ladder: one key-card color per floor, white (start) to black
# (the main server on the top floor). The stripe is a darker tone of the
# same hue; the chip stays paper so it reads on every body color.
CARD_WHITE = "#d8dbe0"
CARD_YELLOW = "#e3c93f"
CARD_ORANGE = "#d98a3a"
CARD_BLACK = "#26262c"


def build_keycard_white():
    return _card(CARD_WHITE, shade(CARD_WHITE, 0.55))


def build_keycard_yellow():
    return _card(CARD_YELLOW, shade(CARD_YELLOW, 0.72))


def build_keycard_orange():
    return _card(CARD_ORANGE, shade(CARD_ORANGE, 0.72))


def build_keycard_black():
    return _card(CARD_BLACK, shade(CARD_BLACK, 2.6))


def build_save_point():
    img = canvas(28, 28)
    cx, cy = 14, 14
    disc(img, cx, cy, 12, CARPET)                 # dark disc
    ring(img, cx, cy, 12, shade(CARPET, 2.0),
         cond=lambda dx, dy, d: dx < 0 or dy < 0)
    ring(img, cx, cy, 12, shade(CARPET, 0.6),
         cond=lambda dx, dy, d: dx > 0.8 and dy > 0.8)
    ring(img, cx, cy, 11, shade(GREEN, 0.35))     # glow halo
    ring(img, cx, cy, 10, GREEN)                  # glowing ring
    ring(img, cx, cy, 8, shade(GREEN, 0.45))      # faint inner ring
    disc(img, cx, cy, 2, GREEN)                   # center dot
    px(img, cx - 1, cy - 1, "#9df2bd")
    return img


def build_door_office():
    img = canvas(96, 32)
    rect(img, 0, 0, 96, 32, WOOD)
    frame(img, 0, 0, 96, 32, WOOD_D, 2)           # darker frame
    rect(img, 0, 0, 96, 1, shade(WOOD, 1.25))
    frame(img, 6, 5, 84, 22, shade(WOOD, 0.82), 1)
    for gy in (14, 21):                           # grain
        rect(img, 10, gy, 76, 1, shade(WOOD, 0.9))
    disc(img, 82, 16, 2, shade(WOOD, 0.55))       # handle dot
    disc(img, 82, 16, 1, STEEL_L)
    px(img, 81, 15, shade(STEEL_L, 1.25))
    rect(img, 2, 7, 2, 5, shade(WOOD, 0.75))      # hinges
    rect(img, 2, 20, 2, 5, shade(WOOD, 0.75))
    return img


def build_door_server():
    img = canvas(96, 32)
    rect(img, 0, 0, 96, 32, METAL)
    frame(img, 0, 0, 96, 32, shade(METAL, 0.7), 2)
    rect(img, 0, 0, 96, 1, shade(METAL, 1.25))
    rect(img, 2, 11, 92, 1, shade(METAL, 0.65))   # hazard band edges
    rect(img, 2, 20, 92, 1, shade(METAL, 0.65))
    for y in range(12, 20):                       # diagonal hazard stripes
        for x in range(2, 94):
            px(img, x, y, RED if ((x + y) // 3) % 2 == 0 else shade(METAL, 0.88))
    rect(img, 76, 4, 12, 12, METAL_D)             # keypad square
    frame(img, 76, 4, 12, 12, shade(METAL_D, 0.75), 1)
    for ky in (6, 9):
        for kx in (78, 81, 84):
            rect(img, kx, ky, 2, 2, shade(METAL, 1.35))
    px(img, 86, 10, GREEN)
    rect(img, 10, 13, 3, 6, shade(METAL, 1.4))    # handle bar
    return img


def build_door_stair():
    img = canvas(40, 32)
    rect(img, 0, 0, 40, 32, METAL)
    frame(img, 0, 0, 40, 32, shade(METAL, 0.7), 2)
    rect(img, 0, 0, 40, 1, shade(METAL, 1.25))
    rect(img, 15, 10, 10, 12, shade(METAL, 1.12))  # push plate
    frame(img, 15, 10, 10, 12, shade(METAL, 0.85), 1)
    rect(img, 33, 5, 3, 3, METAL_D)               # LED dot near a corner
    px(img, 34, 6, RED)
    px(img, 34, 5, shade(RED, 0.55))
    rect(img, 5, 24, 8, 1, METAL_D)               # vents
    rect(img, 5, 27, 8, 1, METAL_D)
    return img


# --------------------------------------------------------------------------
# Bake + verify
# --------------------------------------------------------------------------
SPECS = [
    ("desk", 96, 48, build_desk),
    ("monitor", 36, 30, build_monitor),
    ("monitor_off", 36, 30, build_monitor_off),
    ("monitor_broken", 36, 30, build_monitor_broken),
    ("server_rack", 56, 48, build_server_rack),
    ("server_rack_dead", 56, 48, build_server_rack_dead),
    ("copier", 64, 44, build_copier),
    ("vending", 80, 60, build_vending),
    ("plant", 32, 32, build_plant),
    ("kitchen_counter", 96, 40, build_kitchen_counter),
    ("fridge", 48, 52, build_fridge),
    ("wc_stall", 40, 52, build_wc_stall),
    ("locker", 44, 48, build_locker),
    ("shelf", 60, 34, build_shelf),
    ("file_cabinet", 40, 40, build_file_cabinet),
    ("chair", 24, 24, build_chair),
    ("meeting_table", 72, 44, build_meeting_table),
    ("water_cooler", 28, 28, build_water_cooler),
    ("partition_tile", 64, 64, build_partition_tile),
    ("token", 14, 14, build_token),
    ("ammo", 18, 14, build_ammo),
    ("medkit", 16, 14, build_medkit),
    ("food", 16, 16, build_food),
    ("keycard_white", 18, 12, build_keycard_white),
    ("keycard_yellow", 18, 12, build_keycard_yellow),
    ("keycard_orange", 18, 12, build_keycard_orange),
    ("keycard_black", 18, 12, build_keycard_black),
    ("save_point", 28, 28, build_save_point),
    ("door_office", 96, 32, build_door_office),
    ("door_server", 96, 32, build_door_server),
    ("door_stair", 40, 32, build_door_stair),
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
            if not alphas <= {0, 255}:
                raise SystemExit(f"FAIL {name}.png: partial alpha {sorted(alphas)}")
            if name == "partition_tile" and alphas != {255}:
                raise SystemExit(f"FAIL partition_tile.png: must be fully opaque")
        print(f"{name}.png {w}x{h} OK")
        n += 1
    print(f"BAKE OK n={n}")


if __name__ == "__main__":
    main()
