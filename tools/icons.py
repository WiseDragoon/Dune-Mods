#!/usr/bin/env python3
"""Draws the build-menu icons of the NBS items in this repository (NBS item.ini: icon_file = Icons/<name>.png).

    python3 tools/icons.py            all of them
    python3 tools/icons.py TrashBin   one (Storage Sorter, Vehicle Crane, Trash Bin, Blood Tank, ATM, Portal Pillar, Portal Arc, Portal Console, and Portals, the mod's own icon)

The style of the set (the Elevator's and the Model Viewer's icons, drawn earlier): flat shapes with thick dark
outlines in three sand tones, 512 x 512 with a transparent background; an item's thing, and a round badge saying what
it does in the lower right. Drawn 4x larger and scaled down, for smooth edges. Needs Pillow.
"""
import math
import pathlib
import sys

from PIL import Image, ImageDraw, ImageFont

ROOT = pathlib.Path(__file__).resolve().parent.parent
LIGHT, MID, DARK = (0xF0, 0xDE, 0xB4, 255), (0xD6, 0xB2, 0x6E, 255), (0x46, 0x3A, 0x28, 255)
SHADE = (0xB8, 0x93, 0x52, 255)  # the far side of a box, between MID and DARK
BLOOD = (0x8E, 0x2B, 0x23, 255)  # the Blood Tank's one accent
S = 4                            # supersampling
FONT = '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'


class Canvas:
    """Coordinates in 512-pixel units; widths too."""

    def __init__(self):
        self.im = Image.new('RGBA', (512 * S, 512 * S), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.im)

    def rect(self, x0, y0, x1, y1, fill, outline=DARK, width=14, radius=0):
        box = [x0 * S, y0 * S, x1 * S, y1 * S]
        w = width * S if outline else 0
        if radius:
            self.d.rounded_rectangle(box, radius=radius * S, fill=fill, outline=outline, width=w)
        else:
            self.d.rectangle(box, fill=fill, outline=outline, width=w)

    def ellipse(self, x0, y0, x1, y1, fill, outline=DARK, width=14):
        self.d.ellipse([x0 * S, y0 * S, x1 * S, y1 * S], fill=fill, outline=outline, width=width * S if outline else 0)

    def poly(self, points, fill, outline=DARK, width=14):
        pts = [(x * S, y * S) for x, y in points]
        self.d.polygon(pts, fill=fill)
        if outline:
            self.d.line(pts + [pts[0]], fill=outline, width=width * S, joint='curve')
            for x, y in pts:  # round corners where the outline turns
                r = width * S / 2
                self.d.ellipse([x - r, y - r, x + r, y + r], fill=outline)

    def line(self, points, fill=DARK, width=14):
        pts = [(x * S, y * S) for x, y in points]
        self.d.line(pts, fill=fill, width=width * S, joint='curve')
        r = width * S / 2
        for x, y in (pts[0], pts[-1]):  # round ends
            self.d.ellipse([x - r, y - r, x + r, y + r], fill=fill)

    def arc(self, cx, cy, r, start, end, fill=DARK, width=16):
        self.d.arc([(cx - r) * S, (cy - r) * S, (cx + r) * S, (cy + r) * S], start, end, fill=fill, width=width * S)

    def badge(self, cx=372, cy=372, r=104):
        """The round badge of the set (the ATM's coin): a mid ring and a light face, dark outlines. Its face's radius."""
        self.ellipse(cx - r, cy - r, cx + r, cy + r, MID, width=16)
        inner = r - 26
        self.ellipse(cx - inner, cy - inner, cx + inner, cy + inner, LIGHT, width=8)
        return inner

    def save(self, path):
        path.parent.mkdir(parents=True, exist_ok=True)
        self.im.resize((512, 512), Image.LANCZOS).save(path)
        print('wrote', path.relative_to(ROOT))


def storage_sorter():
    """A crate, and a badge with the sort sign: bars from long to short, an arrow down beside them."""
    c = Canvas()
    # the crate, seen from above a corner (the Model Viewer's box, as a crate: a lid and planks)
    top = [(215, 70), (360, 145), (215, 220), (70, 145)]
    h = 190
    left = [(70, 145), (215, 220), (215, 220 + h), (70, 145 + h)]
    right = [(215, 220), (360, 145), (360, 145 + h), (215, 220 + h)]
    c.poly(left, MID)
    c.poly(right, SHADE)
    c.poly(top, LIGHT)
    lid = 34  # the lid's edge, under the top
    c.line([(70, 145 + lid), (215, 220 + lid), (360, 145 + lid)], width=10)
    for t in (0.5,):  # a plank seam down the middle of each side
        c.line([(70 + 145 * t, 145 + 75 * t + lid), (70 + 145 * t, 145 + 75 * t + h)], width=8)
        c.line([(215 + 145 * t, 220 - 75 * t + lid), (215 + 145 * t, 220 - 75 * t + h)], width=8)
    # the badge: the sort sign
    cx, cy = 372, 372
    c.badge(cx, cy)
    for i, length in enumerate((70, 50, 30)):  # inside the face: the top bar's end clears its ring by 13
        y = cy - 30 + i * 30
        c.line([(cx - 16, y), (cx - 16 + length, y)], width=14)
    c.line([(cx - 48, cy - 42), (cx - 48, cy + 26)], width=12)
    c.poly([(cx - 66, cy + 18), (cx - 30, cy + 18), (cx - 48, cy + 46)], DARK, outline=None)
    c.save(ROOT / 'StorageSorter' / 'Icons' / 'StorageSorter.png')


def trash_bin():
    """A bin with a lid, and a badge with three chasing arrows (what is put in it is recycled)."""
    c = Canvas()
    c.rect(184, 62, 248, 104, LIGHT, radius=12, width=12)            # the lid's handle
    c.poly([(112, 140), (320, 140), (300, 452), (132, 452)], MID)     # the body, narrower at the foot
    for i in range(3):                                                # its ribs
        t = (i + 1) / 4
        top_x = 112 + (320 - 112) * t
        foot_x = 132 + (300 - 132) * t
        c.line([(top_x + (foot_x - top_x) * 0.12, 180), (top_x + (foot_x - top_x) * 0.88, 412)], width=10)
    c.rect(92, 96, 340, 146, LIGHT, radius=14)                        # the lid
    # the badge: three arrows chasing one another round a circle, clockwise
    cx, cy = 372, 372
    c.badge(cx, cy)
    r, width = 46, 15
    for k in range(3):
        start = -90 + k * 120 + 22
        end = start + 72
        c.arc(cx, cy, r, start, end, width=width)
        a = math.radians(end)
        px, py = cx + r * math.cos(a), cy + r * math.sin(a)
        tx, ty = -math.sin(a), math.cos(a)  # the way round (clockwise on screen)
        nx, ny = math.cos(a), math.sin(a)   # outwards
        c.poly([(px + tx * 24, py + ty * 24), (px + nx * 18 - tx * 4, py + ny * 18 - ty * 4),
                (px - nx * 18 - tx * 4, py - ny * 18 - ty * 4)], DARK, outline=None)
    c.save(ROOT / 'StorageSorter' / 'Icons' / 'TrashBin.png')


def blood_tank():
    """A tank with a window on its level, and a badge with a drop of blood."""
    c = Canvas()
    x0, x1, top, foot, rim = 104, 336, 104, 440, 30
    c.ellipse(x0, foot - rim, x1, foot + rim, SHADE)                  # the foot's curve
    c.rect(x0, top, x1, foot, MID, outline=None)                      # the body
    c.line([(x0, top), (x0, foot)], width=14)
    c.line([(x1, top), (x1, foot)], width=14)
    for y in (196, 352):                                              # two hoops round it (their front halves)
        c.d.arc([x0 * S, (y - rim) * S, x1 * S, (y + rim) * S], 0, 180, fill=DARK, width=12 * S)
    c.ellipse(x0, top - rim, x1, top + rim, LIGHT)                    # the top
    c.ellipse((x0 + x1) / 2 - 34, top - 12, (x0 + x1) / 2 + 34, top + 12, MID, width=8)  # its cap
    # the window on the level: blood up to two thirds
    wx0, wx1, wy0, wy1 = 196, 244, 214, 336
    c.rect(wx0, wy0, wx1, wy1, LIGHT, radius=12, width=10)
    c.rect(wx0 + 7, wy0 + (wy1 - wy0) * 0.36, wx1 - 7, wy1 - 7, BLOOD, outline=None, radius=6)
    # the badge: a drop of blood
    cx, cy = 372, 372
    c.badge(cx, cy)
    def drop(grow, fill):
        rr = 30 + grow
        c.ellipse(cx - rr, cy + 14 - rr, cx + rr, cy + 14 + rr, fill, outline=None)
        c.poly([(cx, cy - 52 - grow * 1.6), (cx - 26 - grow, cy + 2), (cx + 26 + grow, cy + 2)], fill, outline=None)
    drop(7, DARK)  # its outline
    drop(0, BLOOD)
    c.ellipse(cx - 18, cy + 2, cx - 6, cy + 22, (0xF0, 0xDE, 0xB4, 160), outline=None)  # a highlight
    c.save(ROOT / 'BloodTanks' / 'Icons' / 'BloodTank.png')


def atm():
    """A terminal with a screen, a card slot and keys, and a badge with a Solari coin's S (ATM 0.1.0)."""
    c = Canvas()
    c.rect(96, 70, 336, 452, MID, radius=26)                          # body
    c.rect(124, 102, 308, 230, LIGHT, radius=10)                      # screen
    for i, y in enumerate((136, 166, 196)):                           # lines on the screen
        c.rect(146, y - 7, 286 - i * 40, y + 7, MID, outline=None, radius=7)
    c.rect(150, 252, 282, 274, DARK, outline=None, radius=8)          # card slot
    for row in range(3):                                              # keys
        for col in range(3):
            x, y = 140 + col * 52, 300 + row * 40
            c.rect(x, y, x + 40, y + 28, LIGHT, width=8, radius=6)
    c.rect(76, 440, 356, 470, DARK, outline=None, radius=10)          # foot
    cx, cy = 372, 372
    c.badge(cx, cy)
    font = ImageFont.truetype(FONT, 124 * S)
    c.d.text((cx * S, (cy + 4) * S), 'S', font=font, fill=DARK, anchor='mm')
    c.save(ROOT / 'ATM' / 'Icons' / 'ATM.png')


def storage_terminal():
    """A terminal whose screen shows a grid of storage slots, and a badge with three crates joined into one (every
    base's storage in one window: Storage Sorter 0.8's Storage Terminal)."""
    c = Canvas()
    c.rect(96, 70, 336, 452, MID, radius=26)                          # body
    c.rect(124, 102, 308, 300, LIGHT, radius=10)                      # screen
    for row in range(4):                                              # slots on the screen
        for col in range(4):
            x, y = 140 + col * 40, 118 + row * 44
            c.rect(x, y, x + 30, y + 32, MID if (row + col) % 3 else SHADE, width=6, radius=5)
    c.rect(150, 326, 282, 348, DARK, outline=None, radius=8)          # a slot for... the hand
    c.rect(76, 440, 356, 470, DARK, outline=None, radius=10)          # foot
    cx, cy = 372, 372
    c.badge(cx, cy)
    for dx, dy in ((-34, 14), (34, 14), (0, -26)):                   # three crates, stacked as one
        c.rect(cx + dx - 26, cy + dy - 20, cx + dx + 26, cy + dy + 20, MID, width=8, radius=4)
        c.line([(cx + dx - 26, cy + dy - 6), (cx + dx + 26, cy + dy - 6)], width=6)
    c.save(ROOT / 'StorageSorter' / 'Icons' / 'StorageTerminal.png')


def vehicle_crane():
    """A crane (a tower, a long boom with its counterweight, a cable and claws), and a badge with a wrench: the service."""
    c = Canvas()
    # the slab it stands on: its top face lighter than its edge
    c.rect(40, 392, 292, 444, MID, radius=8)
    c.rect(40, 392, 292, 412, LIGHT, radius=8)
    # the tower, and the strut from it to the boom
    c.line([(170, 322), (258, 152)], width=12)
    c.rect(110, 110, 170, 392, LIGHT)
    c.line([(140, 150), (140, 392)], width=6)
    # the boom, with its counterweight at the short end
    c.rect(56, 96, 446, 150, MID, radius=6)
    c.rect(56, 96, 446, 114, LIGHT, radius=6)
    c.rect(34, 90, 100, 176, SHADE, radius=8)
    # the cable and the claws
    c.line([(404, 150), (404, 180)], width=8)
    c.rect(382, 174, 426, 202, MID, radius=6)
    c.poly([(384, 202), (400, 202), (378, 238), (358, 226)], LIGHT)
    c.poly([(408, 202), (424, 202), (450, 226), (430, 238)], LIGHT)
    # the badge: a wrench (a handle, and an open end at its top right)
    cx, cy = 372, 372
    c.badge(cx, cy)
    c.line([(cx - 36, cy + 38), (cx + 14, cy - 12)], width=18)
    c.ellipse(cx - 2, cy - 46, cx + 46, cy + 2, DARK, outline=None)
    c.ellipse(cx + 13, cy - 31, cx + 31, cy - 13, LIGHT, outline=None)
    c.poly([(cx + 22, cy - 22), (cx + 46, cy - 52), (cx + 58, cy - 34)], LIGHT, outline=None)
    c.save(ROOT / 'StorageSorter' / 'Icons' / 'VehicleCrane.png')


def elevator_platform(a, b):
    """An Elevator Platform of a x b tiles (Elevator 0.12), as the hand-drawn 1x1 and 2x2 ones: a slab seen from a
    corner with its tiles, a console standing at its right corner, and the up/down arrow above. Any size fills the same
    space: the tiles shrink."""
    c = Canvas()
    side = (0x78, 0x62, 0x3C, 255)                                    # the slab's right side, sampled from the 2x2
    k = 440 / (a + b)                                                 # a tile's step along the screen's X
    r = 0.43                                                          # the view's slope (the 2x2's rhombus)
    eu, ev = (k, k * r), (-k, k * r)                                  # one tile along the slab's two sides
    top = (256 - (a - b) * k / 2, 245)

    def at(u, v):
        return top[0] + u * eu[0] + v * ev[0], top[1] + u * eu[1] + v * ev[1]

    depth = 40
    right, bottom, left = at(a, 0), at(a, b), at(0, b)
    c.poly([left, bottom, (bottom[0], bottom[1] + depth), (left[0], left[1] + depth)], DARK, width=10)
    c.poly([bottom, right, (right[0], right[1] + depth), (bottom[0], bottom[1] + depth)], side, width=10)
    c.poly([at(0, 0), right, bottom, left], MID, width=14)
    line = int(max(5, min(10, round(k / 11))))
    for i in range(1, a):
        c.line([at(i, 0), at(i, b)], width=line)
    for j in range(1, b):
        c.line([at(0, j), at(a, j)], width=line)
    cx, cy = at(a - 0.55, 0.55)                                       # the console, by the right corner
    w, h = 26, 50
    c.poly([(cx - w / 2, cy - h), (cx + w / 2, cy - h - 8), (cx + w / 2, cy - 8), (cx - w / 2, cy)], DARK, outline=MID, width=6)
    arrow = (0xD9, 0xC2, 0x8E, 255)                                   # the arrow's thin edge
    c.poly([(208, 80), (256, 16), (304, 80)], LIGHT, outline=arrow, width=2)
    c.poly([(208, 150), (256, 214), (304, 150)], LIGHT, outline=arrow, width=2)
    c.rect(242, 78, 270, 152, LIGHT, outline=None)
    c.save(ROOT / 'Elevator' / 'Icons' / f'ElevatorPlatform{a}x{b}.png')


def elevator_triangles(n):
    """An Elevator Platform of n triangle floors (Elevator 1.1: 1, 2 or 4), drawn like elevator_platform: a slab seen
    from the front and above with its tiles, a console beside a corner and the up/down arrow above. A triangle's
    apex points away from the viewer."""
    c = Canvas()
    side = (0x78, 0x62, 0x3C, 255)
    h = math.sqrt(3) / 2
    # the slab's outline (clockwise on the screen), the lines between its triangles and the console's place, in tile
    # units (a triangle's side is 1; Y grows toward the viewer)
    if n == 1:
        outline, inner, console = [(0.5, 0), (1, h), (0, h)], [], (0.68, h * 0.8)
    elif n == 2:
        outline, inner, console = [(0.5, 0), (1, h), (0.5, 2 * h), (0, h)], [((0, h), (1, h))], (0.66, h * 1.6)
    else:
        outline = [(1, 0), (2, 2 * h), (0, 2 * h)]
        inner = [((0.5, h), (1.5, h)), ((0.5, h), (1, 2 * h)), ((1.5, h), (1, 2 * h))]
        console = (1.45, h * 1.78)
    squash = 0.55                                                     # how flat the slab is seen
    xs, ys = [p[0] for p in outline], [p[1] * squash for p in outline]
    k = min(440 / (max(xs) - min(xs)), 190 / (max(ys) - min(ys)))
    ox, oy = 256 - (max(xs) + min(xs)) * k / 2, 255 - min(ys) * k

    def view(points):
        return [(ox + x * k, oy + y * squash * k) for x, y in points]

    top = view(outline)
    mid = (sum(p[0] for p in top) / len(top), sum(p[1] for p in top) / len(top))
    depth = 40
    for i in range(len(top)):                                         # the sides that face the viewer
        a, b = top[i], top[(i + 1) % len(top)]
        nx, ny = b[1] - a[1], a[0] - b[0]
        if (nx * (a[0] - mid[0]) + ny * (a[1] - mid[1])) < 0:
            nx, ny = -nx, -ny
        if ny > 1:
            c.poly([a, b, (b[0], b[1] + depth), (a[0], a[1] + depth)], side if nx > 0 else DARK, width=10)
    c.poly(top, MID, width=14)
    for a, b in inner:
        c.line(view([a, b]), width=7)
    cx, cy = view([console])[0]
    w, hh = 26, 50
    c.poly([(cx - w / 2, cy - hh), (cx + w / 2, cy - hh - 8), (cx + w / 2, cy - 8), (cx - w / 2, cy)], DARK, outline=MID, width=6)
    arrow = (0xD9, 0xC2, 0x8E, 255)
    c.poly([(208, 80), (256, 16), (304, 80)], LIGHT, outline=arrow, width=2)
    c.poly([(208, 150), (256, 214), (304, 150)], LIGHT, outline=arrow, width=2)
    c.rect(242, 78, 270, 152, LIGHT, outline=None)
    c.save(ROOT / 'Elevator' / 'Icons' / f'ElevatorPlatform{n}T.png')


def elevator_variable():
    """The variable Elevator Platform: a slab in the shape of a C, seen from a corner like the fixed ones'
    (elevator_platform), with its console by a corner and the up/down arrow above: its car takes the shape of its shaft."""
    c = Canvas()
    side = (0x78, 0x62, 0x3C, 255)
    cells = [(0, 0), (1, 0), (2, 0), (0, 1), (0, 2), (1, 2), (2, 2)]    # the C: its notch opens toward +X (u)
    n = 3
    k = 440 / (n + n)
    r = 0.43
    eu, ev = (k, k * r), (-k, k * r)
    top = (256, 245)

    def at(u, v):
        return top[0] + u * eu[0] + v * ev[0], top[1] + u * eu[1] + v * ev[1]

    depth = 40
    ground = set(cells)
    for u, v in sorted(cells, key=lambda c: (c[0] + c[1], c[0])):        # far to near, so near cells cover the far ones' sides
        right, bottom, left = at(u + 1, v), at(u + 1, v + 1), at(u, v + 1)
        if (u, v + 1) not in ground:                                     # a side that faces the viewer's left
            c.poly([left, bottom, (bottom[0], bottom[1] + depth), (left[0], left[1] + depth)], DARK, width=10)
        if (u + 1, v) not in ground:
            c.poly([bottom, right, (right[0], right[1] + depth), (bottom[0], bottom[1] + depth)], side, width=10)
        c.poly([at(u, v), right, bottom, left], MID, width=14)
    cx, cy = at(0.5, 0.5)                                                # the console, on the C's first tile
    w, h = 26, 50
    c.poly([(cx - w / 2, cy - h), (cx + w / 2, cy - h - 8), (cx + w / 2, cy - 8), (cx - w / 2, cy)], DARK, outline=MID, width=6)
    arrow = (0xD9, 0xC2, 0x8E, 255)
    c.poly([(208, 80), (256, 16), (304, 80)], LIGHT, outline=arrow, width=2)
    c.poly([(208, 150), (256, 214), (304, 150)], LIGHT, outline=arrow, width=2)
    c.rect(242, 78, 270, 152, LIGHT, outline=None)
    c.save(ROOT / 'Elevator' / 'Icons' / 'ElevatorPlatformVariable.png')


PORTAL = (0x4F, 0xAE, 0x86, 255)  # the Portals' one accent: the green of a working shield


def portal_badge(c):
    """The badge of the Portals pieces: a gate (two posts and a lintel) with its shield, green, between them."""
    cx, cy = 372, 372
    c.badge(cx, cy)
    c.rect(cx - 30, cy - 34, cx + 30, cy + 44, PORTAL, outline=None)
    c.line([(cx - 36, cy - 40), (cx - 36, cy + 46)], width=15)
    c.line([(cx + 36, cy - 40), (cx + 36, cy + 46)], width=15)
    c.line([(cx - 46, cy - 40), (cx + 46, cy - 40)], width=15)


PORTAL_LIGHT = (0x9A, 0xDB, 0xBC, 255)  # the shield's highlight


def portal():
    """The Portals mod's own icon (not a build-menu icon: Portals/assets/, for its page): the whole portal seen from the front, two
    stone pillars and the arc over them on a slab, the green shield, with rings round its middle, filling the opening between them."""
    c = Canvas()
    # the shield first, so that the pillars and the arc cover its edges
    c.rect(140, 118, 372, 446, PORTAL, outline=None)
    for rx, ry, w in ((92, 150, 14), (54, 98, 12), (20, 40, 10)):      # rings round the middle of the opening: a vortex, not a window
        c.ellipse(256 - rx, 282 - ry, 256 + rx, 282 + ry, None, outline=PORTAL_LIGHT, width=w)
    c.rect(140, 118, 372, 446, None, width=10)                          # its outline
    c.rect(26, 436, 486, 488, MID, radius=10, width=14)                # the slab
    c.rect(40, 450, 472, 462, LIGHT, outline=None)                     # its lit top edge, inside the outline
    for x in (52, 366):                                                # the two pillars
        c.rect(x, 118, x + 94, 440, MID, width=14)
        c.rect(x + 56, 125, x + 87, 433, SHADE, outline=None)
        c.line([(x, 118), (x, 440)], width=14)
        c.line([(x + 94, 118), (x + 94, 440)], width=14)
        c.line([(x + 32, 160), (x + 32, 400)], width=8)                # a flute
        c.rect(x - 12, 392, x + 106, 440, LIGHT, width=14)             # the foot block
        c.rect(x - 12, 118, x + 106, 156, LIGHT, width=14)             # the capital
    c.rect(24, 40, 488, 126, MID, width=14)                            # the arc across the top
    c.rect(24, 40, 488, 66, LIGHT, outline=None)
    c.rect(24, 40, 488, 126, None, width=14)
    for y in (88, 108):                                                # two flutes along it
        c.line([(66, y), (446, y)], width=8)
    c.save(ROOT / 'Portals' / 'assets' / 'Icon.png')


def portal_pillar():
    """The Portal Pillar: a stone column on a plinth, with a capital, and the gate badge."""
    c = Canvas()
    c.rect(96, 410, 284, 466, MID, radius=8, width=12)                 # the plinth
    c.rect(130, 124, 250, 414, MID, width=14)                          # the shaft, its right side in shade
    c.rect(206, 131, 243, 407, SHADE, outline=None)
    c.line([(130, 124), (130, 414)], width=14)
    c.line([(250, 124), (250, 414)], width=14)
    for x in (172, 212):                                               # two flutes
        c.line([(x, 160), (x, 380)], width=8)
    c.rect(100, 64, 280, 132, LIGHT, radius=10, width=14)              # the capital
    c.line([(112, 106), (268, 106)], width=8)
    portal_badge(c)
    c.save(ROOT / 'Portals' / 'Icons' / 'PortalPillar.png')


def portal_arc():
    """The Portal Arc: the same stone column lying across the tops of two pillars, and the gate badge."""
    c = Canvas()
    for x, foot in ((64, 340), (296, 300)):                            # the two pillars it rests on (the right one is partly behind the badge)
        c.rect(x, 214, x + 80, foot, MID, width=14)
        c.rect(x + 46, 221, x + 73, foot - 7, SHADE, outline=None)
        c.line([(x, 214), (x, foot)], width=14)
        c.line([(x + 80, 214), (x + 80, foot)], width=14)
    c.poly([(40, 118), (100, 66), (470, 66), (410, 118)], LIGHT)       # the beam's top
    c.poly([(410, 118), (470, 66), (470, 170), (410, 222)], SHADE)     # its end
    c.rect(40, 118, 410, 222, MID, width=14)                           # its front
    for y in (156, 186):                                               # two flutes along it
        c.line([(78, y), (372, y)], width=8)
    portal_badge(c)
    c.save(ROOT / 'Portals' / 'Icons' / 'PortalArc.png')


def portal_console():
    """The Portal Console: the hand scanner on its stand, its palm print on the face, and the gate badge."""
    c = Canvas()
    c.rect(110, 438, 290, 478, MID, radius=8, width=12)                # the foot
    c.rect(168, 300, 232, 444, SHADE, width=14)                        # the stand
    c.poly([(300, 96), (338, 62), (338, 262), (300, 300)], SHADE)      # the head's side
    c.poly([(100, 96), (138, 62), (338, 62), (300, 96)], LIGHT)        # its top
    c.rect(100, 96, 300, 300, MID, radius=18, width=14)                # the head's face
    c.rect(118, 114, 282, 282, LIGHT, radius=12, width=8)              # its glass
    palm = (0x9C, 0x7A, 0x3E, 255)
    c.ellipse(166, 188, 234, 262, palm, width=7)                       # the palm
    for dx, top, h in ((-34, 150, 56), (-12, 134, 66), (12, 130, 70), (34, 146, 58)):  # four fingers
        c.rect(200 + dx - 9, top, 200 + dx + 9, top + h, palm, radius=9, width=7)
    c.ellipse(142, 206, 172, 244, palm, width=7)                       # the thumb
    portal_badge(c)
    c.save(ROOT / 'Portals' / 'Icons' / 'PortalConsole.png')


def landsraad_symbol(c, cx, top, k):
    """The game's Landsraad symbol: an arch over a beam, a wide column between two thin ones. 351 x 455 units, scaled by k."""
    arch = [(-133, 110), (-133, 55), (-70, 55)]
    arch += [(72 * math.cos(math.radians(a)), 72 - 72 * math.sin(math.radians(a))) for a in range(166, 13, -4)]
    arch += [(70, 55), (133, 55), (133, 110), (36, 110)]
    arch += [(36 * math.cos(math.radians(a)), 91 - 36 * math.sin(math.radians(a))) for a in range(0, 181, 6)] + [(-36, 110)]
    parts = [arch, [(-176, 133), (176, 133), (176, 180), (-176, 180)],
             [(-68, 170), (68, 170), (68, 425), (0, 455), (-68, 425)]]
    parts += [[(s * 135, 170), (s * 97, 170), (s * 97, 405), (s * 135, 390)] for s in (-1, 1)]
    parts = [[(cx + x * k, top + y * k) for x, y in part] for part in parts]
    for part in parts:                                                 # the outline round all of it, then the parts
        c.poly(part, DARK, width=24)
    for part in parts:
        c.poly(part, MID, outline=None)


def handset(c, cx, cy):
    """A telephone handset, tilted, its hollow side to the upper right, with two sound waves there."""
    def turned(x, y):
        k = 0.9 * math.sqrt(0.5)
        return cx + (y - x) * k, cy - (x + y) * k
    grip = [(r * math.sin(math.radians(a)), 44 - r * math.cos(math.radians(a)))
            for r, angles in ((73, range(-46, 47, 2)), (51, range(46, -47, -2))) for a in angles]
    c.poly([turned(x, y) for x, y in grip], DARK, outline=None)
    for side in (-1, 1):                                               # the earpiece and the mouthpiece
        c.poly([turned(side * x, y) for x, y in ((32, 0), (54, -8), (62, 14), (40, 22))], DARK, width=12)
    for radius in (22, 42):
        c.arc(cx + 6, cy - 6, radius, 280, 350, width=9)


def landsraad_hotline():
    """The Landsraad Hotline: the Landsraad's symbol in the projector's light, and a telephone handset on the badge."""
    c = Canvas()
    c.rect(70, 420, 370, 470, MID, radius=14)                          # the projector
    c.rect(116, 388, 324, 424, SHADE, radius=10)                       # its rim
    c.poly([(140, 384), (300, 384), (330, 262), (110, 262)], LIGHT, outline=None)  # the light
    landsraad_symbol(c, 220, 44, 0.62)
    cx, cy = 372, 372
    c.badge(cx, cy)
    handset(c, cx - 5, cy + 5)
    c.save(ROOT / 'LandsraadHotline' / 'Icons' / 'LandsraadHotline.png')


ICONS = {'StorageSorter': storage_sorter, 'VehicleCrane': vehicle_crane, 'TrashBin': trash_bin, 'StorageTerminal': storage_terminal, 'BloodTank': blood_tank, 'ATM': atm,
         'ElevatorPlatform3x3': lambda: elevator_platform(3, 3), 'ElevatorPlatform3x4': lambda: elevator_platform(3, 4),
         'ElevatorPlatform3x5': lambda: elevator_platform(3, 5), 'ElevatorPlatform5x9': lambda: elevator_platform(5, 9),
         'ElevatorPlatform1T': lambda: elevator_triangles(1), 'ElevatorPlatform2T': lambda: elevator_triangles(2),
         'ElevatorPlatform4T': lambda: elevator_triangles(4), 'ElevatorPlatformVariable': elevator_variable, 'Portals': portal, 'PortalPillar': portal_pillar, 'PortalArc': portal_arc, 'PortalConsole': portal_console, 'LandsraadHotline': landsraad_hotline}

if __name__ == '__main__':
    names = sys.argv[1:] or list(ICONS)
    for name in names:
        ICONS[name]()
