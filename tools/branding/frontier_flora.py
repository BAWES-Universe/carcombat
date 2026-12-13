"""Draw the Living Frontiers botanical atlas. Original CC0 art.

Run python3 tools/branding/frontier_flora.py with Pillow (13.0 for the
checked-in PNG). All outlines, veins, fruit and fibers are generated here.
The regions match frontier_plants.gd. No input images or runtime dependency.
"""
import math
import random
from pathlib import Path

from PIL import Image, ImageDraw

S = 3
rng = random.Random(306965)
rand = rng.uniform
pick = rng.choice
atlas = Image.new("RGBA", (1024, 1024))


def start(w=256, h=256):
    global patch, pen
    patch = Image.new("RGBA", (w * S, h * S))
    pen = ImageDraw.Draw(patch)


def save(x, y):
    # BOX gives coverage alpha without ringing into another plant's cell.
    atlas.paste(patch.resize((patch.width // S, patch.height // S), Image.Resampling.BOX), (x, y))


def shade(c, light):
    return tuple(int(min(255, x * light)) for x in c)


def shape(points, color):
    pen.polygon([(round(x * S), round(y * S)) for x, y in points], color)


def line(points, color, size=1):
    pen.line([(round(x * S), round(y * S)) for x, y in points], color, round(size * S))


def dot(x, y, a, b, color):
    pen.ellipse(((x-a) * S, (y-b) * S, (x+a) * S, (y+b) * S), color)


def blade(x, y, dx, dy, w, color, bend=0):
    """Two tinted halves separated by a rib, curving to a narrow tip."""
    length = max(1, math.hypot(dx, dy))
    nx, ny = dy / length, -dx / length
    path = []
    widths = []
    for t, weight in [(0, .13), (.16, .79), (.46, 1), (.78, .64), (1, .03)]:
        off = bend * 4 * t * (1-t)
        path.append((x + dx*t + nx*off, y + dy*t + ny*off))
        widths.append(w * weight)
    for sign, val in [(-1, .83), (1, 1.12)]:
        pts = [(a + nx*r*sign, b + ny*r*sign) for (a, b), r in zip(path, widths)]
        shape(pts + path[::-1], shade(color, val))
    if length > 18:
        line(path, shade(color, 1.31), max(.45, w*.15))


def frond():
    start(512, 768)
    for side in [-1, 1]:
        for i in range(39):
            t = i / 39
            y = 70 + t * 600 + rand(-5, 5)
            reach = 221 * (.09 + .91 * math.sin(math.pi*t)**.66)
            if rng.random() < .065:
                reach *= .65
            dx = side * reach * rand(.83, 1.09)
            dy = -min(y-14, 124 - t * 52 + rand(-21, 21))
            tint = pick([(113, 144, 62), (98, 135, 60), (134, 151, 61), (107, 143, 80)])
            blade(256, y, dx, dy, rand(6.2, 9.8), shade(tint, rand(.78, 1.18)), side * rand(-18, 9))
    for i in [-1, 0, 1]:
        blade(256, 95, i*14, -82, 5, (153, 170, 77))
    shape([(247, 758), (265, 758), (257, 46), (255, 46)], (141, 125, 60))
    shape([(254, 758), (262, 758), (256, 44)], (195, 181, 81))
    line([(249, 750), (256, 109)], (79, 97, 37), 1.7)
    save(0, 0)


def bark():
    start()
    shape([(0, 0), (256, 0), (256, 256), (0, 256)], (81, 52, 31))
    # Alternating leaf-base scars with frayed edges and a recessed core.
    for row in range(-1, 10):
        for i in range(-1, 6):
            x = 51.2 * (i + .5 * (row % 2))
            y = row * 32
            pts = [(x-24, y-9), (x+rand(-6, 6), y-24), (x+24, y-8),
                   (x+19, y+8), (x+rand(-6, 6), y+23), (x-19, y+8)]
            col = shade((153, 109, 71), rand(.74, 1.18))
            shape(pts, col)
            shape(pts[:3] + [(x, y-7)], shade(col, 1.36))
            shape(pts[2:5] + [(x, y+8)], shade(col, .57))
            line(pts[:3], (217, 171, 100), 2)
            line(pts[3:] + [pts[0]], (66, 44, 29), 3)
            for j in range(45):
                x0, y0 = x+rand(-24, 24), y+rand(-18, 21)
                line([(x0, y0), (x0 + rand(-7, 7), y0 - rand(1, 18))], shade(col, rand(.43, 1.47)), rand(.36, 1.4))
    save(0, 768)


def dates():
    start(128, 256)
    for i in range(23):
        line([(62 + rand(-3, 3), 6), (66, 34), (64+rand(-47, 47), 111)], shade((222, 147, 37), rand(.6, 1.08)), 2)
    for i in range(265):
        y = rand(63, 232)
        radius = math.sqrt(max(0, 1 - ((y - 143) / 90)**2))
        x = 65 + rand(-49, 49) * radius
        c = shade(pick([(203, 76, 17), (240, 158, 20), (179, 57, 13)]), rand(.68, 1.23))
        dot(x, y, 6, 11, shade(c, .58))
        dot(x-1, y-2, 5, 9, c)
        dot(x-2, y-4, 1.7, 3, shade(c, 1.68))
    save(256, 768)


def tree():
    start(512, 384)
    colors = [(121, 143, 46), (106, 123, 48), (141, 152, 61), (120, 156, 67)]
    groups = []
    for j in range(22):
        x, y = rand(53, 459), rand(55, 189)
        y += 46 * (abs(x - 256)/203)**2
        pivot = (x * .39 + 156, 270 + rand(-34, 28))
        line([(256, 378), pivot, (x, y)], (76, 55, 29), 5)
        for _ in range(6):
            u, v = x + rand(-36, 36), y + rand(-29, 53)
            line([pivot, (u, v)], (104, 78, 45), 2.5)
            groups.append((u, v, shade(pick(colors), rand(.71, 1.13))))
    for x, y, col in sorted(groups, key=lambda it: -it[1]):
        for j in range(64):
            u, v = rand(-18, 18), rand(-16, 16)
            blade(x+u, y+v, rand(-13, 11), rand(-14, 4), rand(1.8, 4.7), shade(col, rand(.72, 1.15)-v*.009))
    save(512, 0)


def scrub(x0, reed):
    start()
    for _ in range(82 if reed else 45):
        a = rand(-1.05, 1.05)
        h = rand(59, min(199, 89 / max(.1, abs(math.sin(a)))))
        dx, dy = math.sin(a)*h, -math.cos(a)*h
        x = 128 + rand(-8, 8)
        line([(x, 248), (x+dx*.42, 248+dy*.66), (x+dx, 248+dy)], (125, 105, 49), 2)
        for j in range(12 if reed else 20):
            t = rand(.18, 1.03)
            u, v = x+dx*t, 248+dy*t
            dr = a + rand(-1.25, 1.25)
            length = rand(6, 30)
            tint = pick([(122, 150, 77), (163, 169, 76), (86, 138, 81)]) if reed else pick([(138, 132, 71), (119, 128, 75), (169, 159, 83)])
            blade(u, v, math.sin(dr)*length, -math.cos(dr)*length, 2 if reed else 5, shade(tint, .4 + t*.63 + rand(-.1, .1)))
    save(x0, 384)


def grass(x0, y0, variety):
    narrow = x0 == 384
    w, h = (128, 256) if narrow else (256, 192)
    start(w, h)
    for j in range(105 if variety == 1 else 62):
        u = rand(-1, 1)
        x = w*.5 + u*w*.14
        y = h - rand(4, 18)
        dx = u*w*rand(.07, .33)
        dy = -h*rand(.22, .87)*(1-.51*abs(u))
        tint = [(102, 149, 56), (94, 153, 40), (198, 163, 78), (103, 135, 40), (119, 141, 66)][variety]
        blade(x, y, dx, dy, rand(2, 5.4), shade(tint, rand(.59, 1.48)), u*rand(2, 16))
    for i in range(29):
        x = w*.5 + rand(-w*.39, w*.39)
        y = rand(17, h*.55)
        col = (203, 179, 101) if variety == 2 else (118, 143, 61)
        line([(w*.5, h-12), ((x+w*.5)*.5, .43*(h+y)), (x, y)], shade(col, rand(.69, 1.3)), 1.4)
        if variety >= 3:
            color = (255, 181, 12) if variety == 3 else (222, 123, 214)
            for k in range(6):
                angle = math.pi/3*k
                dot(x + math.sin(angle)*5, y + math.cos(angle)*4, 3.5, 3, shade(color, rand(.84, 1.25)))
            dot(x, y, 3, 2, (153, 63, 24) if variety == 3 else (255, 229, 123))
        else:
            blade(x, y+8, rand(-8, 8), -20, 3, shade((245, 193, 97), rand(.74, 1.12)))
    save(x0, y0)


if __name__ == "__main__":
    frond()
    bark()
    dates()
    tree()
    scrub(512, True)
    scrub(768, False)
    grass(384, 768, 0)
    grass(512, 640, 1)
    grass(768, 640, 2)
    grass(512, 832, 3)
    grass(768, 832, 4)
    atlas.save(Path(__file__).resolve().parents[2] / "assets/textures/frontier_flora.png")
