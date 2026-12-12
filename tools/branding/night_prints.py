"""Six original Junkyard Heat epilogues. CC0 1.0.
Run python3 tools/branding/night_prints.py [hero raider scrap desert police toxic]
with Inkscape, Pillow and NumPy. No fonts, source images or network required.
The left side of each print recedes behind the driver's story panel.
"""

from contextlib import contextmanager
from io import BytesIO
from math import cos, sin
from pathlib import Path
import random
import subprocess
import sys

import numpy as np
from PIL import Image

DEST = Path(__file__).resolve().parents[2] / "assets/night"
INK, PAPER, GOLD, FIRE = "12172e", "fff4ca", "ffbd47", "f04c2b"
shapes = []
rng = random.Random()
pick, between, dice = rng.choice, rng.uniform, rng.randint


def color(c):
    return c if c.startswith(("none", "url")) else "#" + c


def paint(c, stroke, width, a):
    return (f'fill="{color(c)}" stroke="{color(stroke) if width else "none"}" '
            f'stroke-width="{width}" opacity="{a}"')


@contextmanager
def group(x=0, y=0, size=1, tilt=0, mirror=1):
    shapes.append(f'<g transform="translate({x} {y}) rotate({tilt}) scale({size*mirror} {size})">')
    yield
    shapes.append('</g>')


def path(d, c, stroke=INK, w=0, a=1):
    shapes.append(f'<path d="{d}" {paint(c, stroke, w, a)}/>')


def line(d, c, w=1, a=1):
    path(d, "none", c, w, a)


def rect(x, y, w, h, c, a=1):
    shapes.append(f'<rect x="{x}" y="{y}" width="{w}" height="{h}" fill="{color(c)}" opacity="{a}"/>')


def oval(x, y, rx, ry, c, stroke=INK, w=0, a=1):
    shapes.append(f'<ellipse cx="{x}" cy="{y}" rx="{rx}" ry="{ry}" {paint(c, stroke, w, a)}/>')


def dot(x, y, r, c, stroke=INK, w=0, a=1):
    oval(x, y, r, r, c, stroke, w, a)


def gradient(*colors, vertical=True):
    name = f"tone{len(shapes)}"
    x, y = (0, 1) if vertical else (1, 0)
    shapes.append(f'<linearGradient id="{name}" x2="{x}" y2="{y}">')
    for i, c in enumerate(colors):
        shapes.append(f'<stop offset="{i/(len(colors)-1)}" stop-color="#{c}"/>')
    shapes.append('</linearGradient>')
    return f"url(#{name})"


def glow(x, y, r, c=GOLD, a=.45):
    name = f'light{len(shapes)}'
    shapes.append(f'<radialGradient id="{name}"><stop stop-color="#{c}"/>'
                  f'<stop offset="1" stop-color="#{c}" stop-opacity="0"/></radialGradient>')
    dot(x, y, r, f'url(#{name})', a=a)


def shine(x, y, s, c=PAPER):
    with group(x, y, s):
        path("M0-18L2-2L23 0L2 2L0 18L-2 2L-23 0L-2-2Z", c)
        dot(0, 0, 3, PAPER)


def sky(tones, horizon, sun, night=False):
    rect(0, 0, 1280, horizon + 5, gradient(*tones))
    if night:
        for _ in range(155):
            x, y = dice(0, 1280), dice(0, int(horizon*.78))
            dot(x, y, between(.3, 1.65), PAPER, a=between(.2, .96))
        for _ in range(9):
            shine(dice(0, 1280), dice(16, int(horizon*.52)), between(.15, .4))
    x, y, r = sun
    c = "b5fffd" if night else "ffdd89"
    glow(x, y, r*3, c, .47)
    dot(x, y, r, PAPER)
    for size in (1.08, 1.38, 1.43, 1.7):
        dot(x, y, r*size, "none", c, 1.4, .34)
    for _ in range(29):
        with group(dice(-100, 1260), dice(0, horizon), between(.4, 1.7), -3):
            path("M-115 9L-12 3L37-6L77-5L114-12L148-10L206-16L158-5L91 1L45 0Z",
                 pick([tones[1], tones[-1], PAPER]), a=between(.06, .26))
            line("M-5 10L75 3 M120-1L242-17", PAPER, 1, .28)


def birds(x, y, n, c=INK):
    for _ in range(n):
        with group(x + dice(-93, 83), y + dice(-38, 45), between(.45, 1.15), dice(-26, 25)):
            path("M-15-6Q-5-5 0 0Q6-7 17-5Q5-3 0 4Q-6-3-15-6", c)


def town(y, c, lamps=False):
    for x in range(-33, 1280, 38):
        top = y - dice(17, 76)
        w = dice(43, 91)
        rect(x, top, w, y - top, c)
        rect(x+7, top-8, 18, 9, c)
        if dice(0, 3) == 0:
            line(f'M{x+16} {top}v-31m-7 5h14', c, 1.7)
        for i in range(3, w, 10):
            if lamps and dice(0, 3) == 0:
                rect(x+i, top+8, 5, 7, pick([GOLD, PAPER, "56e6f6"]), .8)


def palm(x, y, scale, c, light):
    with group(x, y, scale, dice(-8, 8)):
        path("M-10 0Q5-97 -9-197L5-198Q22-107 9 0Z", c)
        for i in range(13):
            path(f'M{-3+i%4} {-i*14}l10-9 7 12-8-5Z', light, a=.35)
        for side in (-1, 1):
            for i in range(6):
                with group(0, -194, between(.75, 1.15), (-70+i*24+dice(-7, 7))*side, side):
                    path("M0 3Q38-55 107-2Q49-27 0 3", c)
                    for j in range(13):
                        u = j/12
                        with group(6+94*u, -7-72*u*(1-u), 1, 62*u-18):
                            path(f'M0 0L6 -5Q19 6 22 {dice(16, 28)}Z', c)
                    path("M6-5Q51-41 102-5Q49-37 6-5", light, a=.6)


def water(y, colors, x):
    rect(0, y, 1280, 725-y, gradient(*colors))
    for _ in range(370):
        t = between(.03, 1)
        u = dice(-76, 1290)
        c = pick([colors[0], PAPER, colors[-1], INK])
        with group(u, y+t*(720-y), .27+t):
            path("M0 0L41-2L55 0L92 1L37 3L46 1Z", c, a=between(.04, .45))
    for _ in range(97):
        t = between(.04, 1)
        u = x + between(-100, 100)*(.51+t)
        oval(u, y+t*(720-y), between(3, 56)*(.4+t), between(.5, 2.7), PAPER, a=between(.17, .92))


def rope(d, c, edge, w):
    line(d, INK, w+4)
    line(d, c, w)
    shapes.append(f'<path d="{d}" fill="none" stroke="#{edge}" stroke-width="{w}" '
                  f'stroke-dasharray="1 {w*.87}" stroke-linecap="butt"/>')


def wheel(x, y, scale, hub):
    with group(x, y, scale):
        dot(0, 0, 65, "141529", INK, 6)
        dot(0, 0, 57, "20263a", "3e4051", 3)
        for i in range(32):
            with group(tilt=i*11.25):
                path("M-3-64L4-64L10-55L-4-61Z", "353549")
        dot(0, 0, 42, hub, INK, 6)
        dot(0, 0, 32, "333644", PAPER, 2)
        for i in range(8):
            with group(tilt=i*45):
                path("M-4-12L-9-29H4L3-13Z", hub)
                dot(0, -17, 2.4, PAPER)
        dot(0, 0, 11, hub, INK, 3)
        line("M-44-43Q-12-76 34-53", PAPER, 1.7)


def print_card(fn, n):
    rng.seed(96500+n)
    shapes.clear()
    shapes.append('<svg xmlns="http://www.w3.org/2000/svg" width="1280" height="720" '
                  'stroke-linecap="round" stroke-linejoin="round">')
    fn()
    shapes.append('</svg>')
    png = subprocess.run(["inkscape", "--pipe", "--export-type=png", "--export-filename=-",
                          "--export-width=2560"], input="".join(shapes).encode(), stdout=subprocess.PIPE,
                         check=True).stdout
    art = Image.open(BytesIO(png)).convert("RGB").resize((1280, 720), Image.Resampling.LANCZOS)
    # A two-angle halftone screen, irregular paper grain and faded corners.
    pixels = np.asarray(art, dtype=np.float32)
    grain = np.random.default_rng(96500+n)
    y, x = np.mgrid[:720, :1280].astype(np.float32)
    tone = np.sin(1.4*x+.56*y)*np.cos(1.4*y-.56*x)
    grain_layer = grain.normal(0, 5.3, (720, 1280)).astype(np.float32)
    grain_layer += tone * (5+6*np.sin(np.pi*pixels[:, :, 0]/255))
    pixels += grain_layer[:, :, None]
    fade = np.clip(((x-810)/840)**2+((y-315)/540)**2-.3, 0, 1)
    pixels *= (1-.31*fade[:, :, None])
    finished = Image.fromarray(np.uint8(np.clip(pixels, 0, 255)))
    DEST.mkdir(parents=True, exist_ok=True)
    finished.save(DEST / (fn.__name__ + ".webp"), quality=90, method=6)


def hero():
    sky(("9c3554", "ff6640", "ffac43", "ffe292"), 467, (710, 221, 112))
    town(437, "d96a39")
    birds(570, 217, 8, "86352d")
    for x, s in [(28, 1.5), (376, .71), (467, .55), (997, .81), (1150, 1.1), (1250, .92)]:
        palm(x, 429, s, "a64631", "fb943c")
    # The low clay walls of Jahra's Red Palace, visible behind the bench.
    path("M0 353L632 309L1134 345L1280 336V474H0Z", "c3442d")
    path("M632 309L1134 345L1280 336V474H632Z", "862937")
    path("M0 353L632 309L1134 345L632 320L0 364Z", "f9903d")
    for i in range(58):
        x = i*21
        y = 309 + abs(632-x)*.072
        path(f'M{x} {y+4}l3-13h9l3 13Z', "d45331" if x < 632 else "a2392e")
        if i%2:
            rect(x, y+31, 4, 10, "652635")
    for x, y in ((214, 305), (653, 279), (1090, 310)):
        with group(x, y):
            path('M-32 149L-28 0L-17-9H17L29 0L33 149Z', "b23d2c")
            path("M-32 149L-28 0L-17-9H-7L-16 2L-18 149Z", "f27637")
            path("M-2 0H29L33 149H1Z", "752835")
            line("M-27 12L-14 14H28M-29 18L-15 20H29", "feb049", 3)
            for i in (-15, -3, 11, 21):
                rect(i, 28, 4, 10, "412134")
                rect(i+1, 83, 4, 10, "412134")
            for i in (-26, -9, 8, 23):
                path(f'M{i} 1l1-13 7-3 2 16Z', "d55730")
    line("M649 271V196", "593330", 3)
    path("M650 198C674 192 703 218 732 204L727 211L734 231C706 243 675 219 650 226Z", PAPER)
    path("M650 198C674 192 703 218 732 204L727 214C699 227 676 202 650 208Z", "007958")
    path("M650 216C674 210 703 235 731 222L734 231C706 243 675 219 650 226Z", "c91d34")
    path("M650 198L669 207V218L650 226Z", INK)
    path("M452 441V339L467 327H552L562 337V441Z", "983032")
    path("M471 436V375Q506 331 543 374V436Z", "4f2031", "f78039", 3)
    for i in range(477, 543, 9):
        rect(i, 377, 2, 58, "7b3533")
    rect(0, 432, 1280, 92, "f98437")
    path("M0 423H573L610 441L877 431L991 423L1280 439V515H0Z", "993233")
    # Workshop door and compressed layers of rolling shutters.
    path("M0 0H1280V77L0 148Z", INK)
    for i in (16, 39, 62, 85):
        line(f"M0 {i+43}L1280 {i-33}", "532035", 6)
    path("M0 0H345L297 492H0ZM1157 0H1280V596H1180Z", "25182e")
    path("M1163 75L1188 507H1168L1142 74Z", "8e332c")
    for i, y in enumerate((124, 214, 317, 390)):
        rect(1172, y, 108, 7, "52213a")
        for x in (1193, 1233, 1273):
            length = dice(39, 80)
            line(f"M{x} {y-10}v{length}", "735060", 8)
            dot(x, y+length, 10, "none", "96616a", 5)
            dot(x, y-10, 5, INK)
    for n in range(3):
        line(f"M260 10Q292 {420-n*52} 606 50", INK, 5+n*2)
    with group(425, 225):
        line("M0-220V-72", INK, 7)
        path("M-16-68Q0-86 16-68L22-35L70 4H-70L-21-35Z", INK)
        path("M-19-33H20L57-3L17-10Z", "b14132")
        oval(0, 5, 72, 11, GOLD, INK, 5)
        dot(0, 9, 16, PAPER)
        glow(0, 18, 112, "ff9439", .6)
    # Wooden worktop, trade tools and a red shop cloth.
    path("M0 500L1280 430V720H0Z", gradient("672737", "321d2e"))
    for i in range(12):
        line(f"M0 {494+i*23}L1280 {430+i*19}", "d14f35" if i%2 else "211728", 3)
    for i in range(127):
        x = dice(0, 1280)
        line(f"M{x} {dice(503, 720)}l{dice(20, 100)} -3", pick([FIRE, INK, GOLD]), 1.3, .4)
    path("M499 511L856 469L1088 497L1200 616L982 686L764 632L591 667Z", "a5282f", INK, 6)
    path("M507 509L785 505L608 531L722 590L567 567ZM782 638L993 593L1088 500L1198 613L981 620Z", FIRE)
    path("M849 644L1058 594L948 637L1025 656L898 660Z", "611327")
    with group(549, 630, 1, -23):
        path("M-10-22Q14-19 20-9L147-8Q169-37 194-17L167-10L163 8L194 15Q170 37 147 7H19Q-3 31-23 10L-4 8L4-3Z",
             "9f7080", INK, 5)
        path("M-10-22Q14-19 20-9L147-8L164-21L173-19L148-3H21Z", PAPER)
        line("M30 1H139", "432238", 5)
    for x, y, h in ((1089, 528, 51), (1141, 545, 67), (1195, 509, 39), (1274, 575, 92)):
        rect(x-22, y-h, 44, h, gradient("341f34", "9c5661", "382139", vertical=False))
        oval(x, y-h, 22, 8, INK, "ef8850", 4)
        line(f"M{x-12} {y-h+8}v{h-13}", GOLD, 4)
    # The blackened first piston is now a trophy. Brass rim against iron.
    with group(914, 315, 1.08):
        oval(28, 228, 154, 19, INK, a=.79)
        path("M-129 193L-93 158H96L131 193V220H-129Z", INK, INK, 5)
        path("M-127 192L-96 162H95L126 192Z", "733143")
        path("M-126 193H123L92 199H-125Z", GOLD)
        rect(-68, 201, 136, 15, "d0733a")
        rect(-57, 201, 39, 15, GOLD)
        for i in (-58, 58):
            dot(i, 208, 3, INK)
        # Rod, big-end bearing and stepped presentation mount.
        path("M-60 179L-46 115L-26 49L-37-20H32L20 47L45 112L58 179Z",
             "362b43", INK, 7)
        path("M-49 170L-27 63L-30-15H-13L-15 72L-25 128Z", GOLD)
        path("M-9 95L-8 37H4L20 104Z", INK)
        dot(0, 136, 46, "37293e", INK, 7)
        dot(0, 136, 38, "9c5c42", GOLD, 4)
        dot(0, 136, 28, INK)
        path("M-22 133L-6 131L0 114L6 130L22 133L10 142L13 157L0 148L-14 157L-10 141Z", GOLD)
        for i in (-54, 54):
            rect(i-8, 150, 16, 27, GOLD)
            rect(i-11, 149, 22, 8, INK)
        with group(0, -33, 1, -11):
            path("M-115-99V62Q-106 83-56 91Q0 39 61 91Q113 82 115 60V-99Z",
                 gradient("a15342", "49405a", "1a1d32", "372133", vertical=False), INK, 8)
            path("M-110-77L-82-62L-70 85L-105 72L-110 53Z", "db8149")
            path("M-106-80L-94-70L-91 65L-103 56Z", PAPER)
            path("M34-55L52 80L81 85L68-69ZM90-78L100 71L108 56V-80Z", INK, a=.72)
            for j in range(3):
                y=-90+j*14
                line(f"M-115 {y}C-108 {y+29} 104 {y+29} 115 {y}", "100d22", 9)
                line(f"M-115 {y-4}C-108 {y+25} 104 {y+25} 115 {y-4}", GOLD, 2)
            oval(0, -101, 115, 23, "381f2e", INK, 8)
            oval(0, -104, 104, 17, "171729", "b55930", 3)
            for _ in range(28):
                oval(dice(-84, 84), dice(-111, -99), dice(1, 9), between(.6, 1.8), "885044", a=.7)
            line("M-111-105Q-98-126-6-126", PAPER, 4)
            dot(0, 21, 42, INK, "ed7840", 5)
            dot(0, 21, 30, "703339", "342739", 6)
            dot(-5, 17, 25, INK)
            path("M-21 2Q10-20 22 17Q6-3-21 2", GOLD)
            for _ in range(30):
                x=pick([-1, 1])*dice(50, 89)
                line(f"M{x} {dice(-12, 64)}l{dice(3, 9)} -4", "ffac61", 1.6, .55)
            shine(-85, -115, 1.45)
            shine(106, -70, .91)
        for side in (-1, 1):
            with group(0, 0, 1, 0, side):
                line("M49 160Q147 138 147 4", GOLD, 4)
                for i in range(8):
                    t=i/7*1.35
                    with group(143-98*(1-cos(t)), 19+135*sin(t), 1, 42-63*t):
                        path("M0 0Q-11-23 0-40Q16-17 0 0", "ffbc46", "8e3c2b", 1.2)
                        path("M0 0L0-39Q16-17 0 0", "ffed9c")
    for _ in range(28):
        dot(dice(430, 1156), dice(55, 551), between(.6, 2.3), PAPER, a=between(.25, .95))


def raider():
    sky(("151229", "2a2766", "1c5296", "bc589b"), 433, (963, 140, 61), True)
    dot(978, 121, 60, "282761")
    town(405, "26326e", True)
    # Mushroom water towers. Blue-white banding catches blue shop lights.
    for x, y, s in ((286, 194, .72), (463, 144, .89), (781, 205, .7), (1080, 223, .62),
                  (1177, 145, .88), (728, 118, .98), (572, 85, 1.12)):
        with group(x, y, s):
            path("M-9 310V99Q-9 75-80 58L-102 11H102L80 58Q9 76 9 99V310Z", "141f51")
            path("M-9 310V99Q-9 75-80 58L-44 66Q4 84 1 104V310Z", "3268aa")
            path("M-9 310V99Q-9 75-80 58Q-4 74-6 99V310Z", "54c1ef")
            path("M-104 7Q0-8 104 7L84 58Q0 68-84 58Z",
                 gradient("62ebfd", "4687ca", "19316e", "121136", vertical=False), "10173c", 3)
            for n in (18, 31, 43):
                w = 98-(n-18)*.4
                line(f"M{-w} {n}Q0 {n+(n-30)*.57} {w} {n}", "74c3ec", 3, a=.74)
            for n in range(-6, 7):
                line(f'M{n*15} 10L{n*12} 54', "12214c", 1, a=.43)
            path("M-106 5Q0-9 106 5L105 11Q0-3-105 11Z", "91e7fe")
            for n in range(-4, 5):
                dot(n*21, 1.5+n*n*.35, 2.4, PAPER)
            dot(0, -5, 3, FIRE)
            glow(0, -6, 15, FIRE, .93)
    for x in (160, 295, 398, 833, 889, 1280):
        palm(x, 424, between(.41, .88), "151d45", "4e88cd")
    town(433, "181837", True)
    for x in (563, 1030, 449, 1210):
        with group(x, 399):
            path("M-2 10L-1-94L30-110H40L2-89V10Z", "181735")
            rect(23, -109, 24, 3, "88ffff")
            glow(40, -102, 51, "7beeff", .8)
    rect(0, 412, 1280, 121, "211633")
    for _ in range(160):
        x=dice(45, 1280)
        line(f'M{x} {dice(416, 505)}h{dice(5, 65)}', pick(["ea68ac", "1aa6d0", "e69a6d"]), 2, .6)
    # String lights and a closed storefront receding at left.
    path("M0 40L305 100L349 519L0 600Z", "120e2a")
    for i in range(34):
        line(f'M0 {134+i*11}L276 {159+i*9}', "3f2560", 3)
    path("M0 55L302 111L365 179L0 117Z", "733374")
    for x in range(0, 300, 51):
        path(f'M{x} {55+x*.18}l24 5 56 66-24-5Z', "f65070")
    line("M0 121L367 185", "fa708f", 7)
    line("M699 -48Q982 77 1323 13 M189 19Q402 123 681-33", INK, 4)
    for start, end, height in ((701, 1323, 0), (189, 681, 1)):
        for i in range(12):
            t = (i+.28)/12
            x = start + (end-start)*t
            y = -48*(1-t)**2+154*t*(1-t)+13*t*t
            if height:
                y = 19*(1-t)**2+246*t*(1-t)-33*t*t
            with group(x, y, 1, dice(-15, 15)):
                rect(-4, -1, 8, 15, INK)
                dot(0, 19, 6, PAPER)
                glow(0, 19, 29, GOLD, .8)
    # Indigo fender, safety stripe, and gold reflection on paint.
    path("M0 586L249 507Q680 432 1280 453V720H0Z",
         gradient("93477c", "462150", "171430"), "100c22", 6)
    path("M0 598L335 491L614 470L230 651ZM462 720L892 460L955 457L710 720Z", "ff9435")
    path("M0 598L335 491L614 470L465 521L0 619ZM892 460L959 456L905 506L733 558Z", GOLD)
    path("M113 720L702 464L747 462L279 720Z", "1a1534")
    line("M476 720L891 460L1051 457 M1154 457L1210 720", "f68fa5", 3)
    path("M1112 463L1270 451L1242 541L1216 480ZM413 481L656 452L998 452L638 461Z", "86d6f7")
    for i in range(3):
        path(f'M{1029+i*56} 682l14-59 22-9 11 68Z', INK)
    # The scratched enamel of his mother's thermos.
    with group(1203, 476, .86):
        oval(-8, 3, 83, 10, INK)
        path("M42-227Q127-232 109-141L76-62L51-69L88-176Q99-211 52-198Z",
             "dd5b48", INK, 6)
        path("M-65-223L-43-265H42L67-221V-8Q15 12-65-8Z",
             gradient("331e42", "de433e", "fc8c59", "672346", vertical=False), INK, 6)
        path("M-63-228L-104-240L-89-207L-64-183Z", "ad5358", INK, 4)
        path("M-65-252L-55-266H60L66-244L48-237L-52-237Z", "ffad68", INK, 5)
        path("M-65-179Q0-165 66-179V-93Q0-84-65-93Z", "ffd485")
        for n in range(-2, 3):
            with group(n*23, -130-2*n*n):
                path("M0-23L11 0L0 22L-11 0Z", "ef5945")
                path("M0-11L5 0L0 10L-5 0Z", INK)
        line("M-65-187Q0-174 66-187M-65-83Q0-71 66-83", PAPER, 3)
        line("M-43-217V-55 M-43-39V-28", PAPER, 7, .67)
        shine(51, -259, .6)
    for x, y, s in ((780, 524, .92), (1015, 548, 1.04)):
        with group(x, y, s):
            # Saucer and faceted glass, illustrated from rim to foot.
            oval(31, 9, 148, 30, INK, a=.8)
            oval(0, 0, 142, 24, "ab666a", INK, 7)
            oval(0, -7, 143, 25, "fff3bb", INK, 4)
            oval(0, -7, 124, 20, "ca5871")
            oval(0, -7, 119, 17, "693756")
            oval(0, -8, 108, 13, "efa77b")
            path("M-80-185Q-44-104-62-20Q-71 4 0 5Q72 5 62-20Q44-104 80-185Z",
                 gradient("ffc38f", "eba386", "6b3a68", "c78791", vertical=False), INK, 7)
            path("M-74-174Q-48-89-57-26Q0-10 57-26Q48-89 74-174Z",
                 gradient("ffcc67", "f17732", "9e3b34", "451a38", vertical=False), INK, 3)
            path("M-36-146L-15-151L-8-25L-30-30ZM43-145L51-143L43-31L34-29Z", "fabe73", a=.54)
            oval(0, -183, 81, 17, "683149", INK, 6)
            oval(0, -180, 75, 13, "ffdc7d", PAPER, 2)
            oval(2, -177, 65, 10, "db762c")
            oval(-3, -178, 62, 8, "fead47")
            for _ in range(30):
                u=dice(-60, 60)
                oval(u, -178+dice(-3, 4), between(.5, 3.1), between(.4, 1.7), pick([PAPER, GOLD, "b14e22"]))
            path("M-61-161L-43-155L-33-85L-45-91ZM-46-81L-35-76L-36-52L-43-54Z", PAPER)
            path("M52-159L65-162L51-115Z M-52-9Q-17 4 42-9L10-3L-47-3Z", "fffde4")
            line("M-60-25Q0-11 60-25M-79-184Q-54-201 32-198", PAPER, 3)
            glow(-21, -90, 102, "ff8029", .27)
            shine(-73, -182, 1.1)
            # Ink ribbons of steam.
            path("M-10-194C-83-235 59-263-7-314Q-40-341 10-368Q-13-347 14-321C85-259-57-248-10-194",
                 PAPER, a=.55)
            path("M12-205Q76-259 44-291Q90-258 12-205M-29-242Q-53-267-17-308Q-28-280-29-242", PAPER, a=.32)
    with group(628, 587, 1, -20):
        oval(5, 6, 68, 21, INK)
        path("M23-7H223Q241 5 220 11L21 4Q-22 28-58 0Q-28-26 23-7", "84667e", INK, 4)
        path("M-59-2Q-20-24 24-7L218-9L221-4H13Q-27-15-59-2", PAPER)
        shine(202, -7, .85)
    for x, y in [(509, 607), (554, 624), (500, 645)]:
        with group(x, y, 1, dice(-34, 35)):
            oval(0, 0, 29, 14, "782534", INK, 4)
            path("M-23-6Q-9-15 22-5L10-3L-12-6Z", "f28433")
            line("M-15 4L12 3 M-19 7L5 9", "471434", 2)


def crane(x, y, s, color, light):
    with group(x, y, s):
        path("M-72 0L-26-138L-23-243H35L41-130L84 0H58L9-124L-49 0Z", color)
        path("M-20-194L-3-189L-5-140L-24-136ZM21-200L32-176L34-138H19Z", light)
        path("M-84-159H193V-138H-84Z", color)
        for i in range(11):
            a = -81+24*i
            path(f"M{a} -156l10 14 11-14z", light)
        rect(-81, -185, 51, 35, color)
        rect(31, -142, 32, 24, color)
        rect(52, -139, 10, 9, PAPER)
        line("M-74-166L-21-242L148-161M30-241L191-158M-18-239L70-161", color, 3)
        line("M120-143V-72H148V-143M134-143V-69", color, 2)
        rect(116, -73, 36, 4, color)
        dot(6, -248, 3, FIRE)


def dhow(x, y, s):
    with group(x, y, s):
        path("M-103-42Q5-3 113-49L88-3Q1 9-78-3Z", "522840", INK, 3)
        line("M-102-38Q-7-2 107-43", "e6803a", 5)
        path("M-77-15Q-16 0 91-19L83-6L-73-5Z", "963845")
        path("M38-29V-62H90V-36Z", "aa4836", INK, 3)
        line("M29-66H98M-24-22L-5-194M-109-44L-11-172L87-66M27-23L42-114", INK, 3)
        line("M-107-188L49-81M-32-126L96-75", INK, 5)
        path("M-108-187L45-84L-78-56Q-60-108-108-187", "fff7c2", "66323d", 2)
        path("M-76-160L39-86L-74-61L-29-91Z", "ffb96e")
        path("M-24-119L96-74L21-68Z", "ffeda6")
        path("M-8-190L35-182L-8-174Z", FIRE)


def scrap():
    sky(("4a7f90", "ff9481", "ffc387", "ffe896"), 354, (893, 232, 124))
    town(365, "c06a60")
    birds(986, 119, 11, "68404c")
    for x, s in ((186, .92), (701, 1.05), (412, 1.38), (212, 1.63)):
        crane(x, 357, s, "733855" if s>1.15 else "ae5056", "f58566")
    # The port's grain silos stand behind the stacks of containers.
    for x in range(426, 583, 21):
        rect(x, 211, 22, 131, gradient("f69d65", "ae5451", "6c3a58", vertical=False))
        oval(x+11, 210, 11, 4, "ffae77")
    rect(427, 199, 176, 13, "833958")
    rect(426, 198, 177, 3, "ffc065")
    rect(463, 187, 35, 19, "833958")
    for i in range(14):
        rect(431+i*12, 203, 4, 6, "ffd485")
    for x in range(-47, 812, 69):
        for i in range(1, dice(3, 5)):
            y=362-i*30
            rect(x, y, 68, 29, pick(["8d3f49", "6d3552", "3b4863", "4d374c"]))
            for j in range(3, 68, 7):
                rect(x+j, y+1, 2, 27, GOLD, .33)
            rect(x, y, 65, 2, "feb166")
    rect(0, 359, 828, 12, "522941")
    water(368, ("fba37a", "287587", "223f54"), 868)
    dhow(1130, 374, .89)
    for i in range(33):
        oval(dice(1040, 1260), dice(378, 412), dice(5, 30), 1.25, "643341", a=.51)
    path("M0 538L1280 452V720H0Z", gradient("b76959", "573746", "342339"))
    path("M0 549L1280 459V487L0 612Z", "fa895b")
    for i in range(20):
        path(f'M{i*76} {549-i*5.35}l43-3 -41 52 -36 4Z', INK)
    path("M-50 688L1280 521L1280 563L0 720Z", "8a4148")
    path("M583 679L1280 558V585L707 685Z", "d2704e")
    for _ in range(82):
        x=dice(0, 1280)
        y=dice(581, 720)
        line(f'M{x} {y}l{dice(2, 38)} -3', pick(["ff8750", INK]), between(1, 4), .55)
    # Tow truck tail to the left, worn red cab to the right.
    with group(966, 484, .99, -5):
        path("M-307 79L-171 20L248 24L355 92L39 120Z", INK, a=.87)
        path("M-301-65H218V35H-297Z", "151e30", INK, 7)
        rect(-262, -12, 456, 25, "463447")
        path("M-233-82L-116-126L-64-99L-30-73Z", INK)
        # Lifting boom, ram and cable drum.
        line("M-228-72L-158-190M-160-197L-102-78", INK, 19)
        line("M-228-72L-158-190", "b4ccd0", 10)
        line("M-227-75L-187-139", GOLD, 17)
        line("M-85-146L-351-264M-83-99L-94-185L-101-185", INK, 4)
        path("M-89-62L-352-235L-343-259L-35-92Z", "8a3235", INK, 7)
        path("M-58-93L-342-252L-348-239L-114-99Z", FIRE)
        path("M-59-93L-338-254L-312-247Z", GOLD)
        dot(-347, -247, 18, GOLD, INK, 6)
        dot(-347, -247, 7, INK)
        line("M-362-247V-162M-348-239V-162", INK, 4)
        path("M-374-165H-335L-349-133H-361Z", FIRE, INK, 5)
        line("M-355-139V-123Q-386-89-342-92L-329-110", INK, 14)
        line("M-355-139V-123Q-386-89-342-92L-329-110", FIRE, 9)
        line("M-354-135V-120Q-380-97-348-90", PAPER, 2)
        for x in (-119, -80):
            dot(x, -110, 38, "455261", INK, 7)
            dot(x, -110, 25, GOLD, INK, 6)
            dot(x, -110, 18, "882f36", INK, 6)
        # Body and rear light rack.
        path("M-315-95H-23L-26 1H-313Z", "a92235", INK, 6)
        path("M-311-90H-24V-48H-311Z", FIRE)
        path("M-312-66H-26V-55H-312Z", PAPER)
        for i in range(9):
            path(f'M{-312+i*32} -65l10 0 12 10h-10Z', GOLD)
        rect(-328, -31, 43, 44, INK)
        rect(-326, -30, 31, 7, GOLD)
        rect(-314, -51, 13, 16, "ff552b")
        path("M-33-27L-49-55V-189Q-49-222-12-227H91Q114-228 132-198L170-130L247-109L278-86L292 6L118 19H-27Z",
             "b91e32", INK, 8)
        path("M-45-191Q-50-219-13-224H94Q122-225 151-157L165-130H-45Z", "f5d29e")
        path("M-32-211H70L99-122H-30ZM84-211H113L155-129H108Z", INK, INK, 5)
        path("M-26-205H62L88-130H-25Z", gradient("357187", "222443"))
        path("M-26-205H31L-21-134H-26ZM36-204H53L0-131H-14Z", "8fd2c8", a=.86)
        path("M96-205H112L150-132H122Z", "537f90")
        path("M-45-118H165L235-109L198-61L-43-70Z", "f24929")
        path("M-45-89H129L217-110L239-100L132-75H-45Z", "ffdf9a")
        path("M119-26L122-81L133-130L251-106L278-85L144-80Z", "ff8640")
        path("M154-126L251-106L212-100L107-118Z", PAPER)
        path("M216-85L279-79L287-19L191-22Z", INK)
        for i in range(5):
            line(f'M219 {-68+i*10}l61 5', "ae5a54", 4)
        path("M-36-111H107L121-39L103-7H-35Z", "none", "692038", 4)
        rect(-28, -104, 35, 7, INK)
        dot(43, -59, 40, PAPER, INK, 5)
        dot(43, -59, 32, FIRE)
        with group(43, -60, 1, -34):
            path("M-9-23Q-23-9-8-1V21H7V-1Q24-9 8-23L8-10L-9-10Z", PAPER)
            dot(0, 14, 3, INK)
        line("M97-105L104-130V-171", INK, 5)
        path("M86-178H107V-146H86Z", "8cc2c1", INK, 4)
        path("M-28-227V-239H70V-227Z", INK, INK, 4)
        rect(-23, -253, 40, 17, "ff9d27")
        rect(24, -253, 40, 17, "ffcf55")
        line("M-17-250H9M33-250H58", PAPER, 5)
        glow(0, -245, 52, GOLD, .74)
        shine(-11, -249, 1)
        # Fenders, lamps, wheels and dangling tow chain.
        for x in (-191, 176):
            with group(x):
                path("M-92 2Q-62-103 44-75Q84-52 89 8H-85Z", FIRE, INK, 7)
                line("M-80-16Q-38-97 41-67", "ffb05a", 5)
                wheel(0, 0, 1, "d8af8d")
        dot(249, -50, 22, PAPER, INK, 6)
        dot(249, -50, 15, "ffcd65")
        dot(248, -50, 11, PAPER)
        glow(248, -50, 83, GOLD, .72)
        shine(249, -53, .94)
        path("M235-12L303-11V13L231 19Z", "699598", INK, 5)
        line("M234-10H299", PAPER, 5)
        rect(-91, 4, 171, 18, INK)
        rect(-91, 1, 171, 5, "efc28e")
        for i in range(19):
            t=i/18
            oval(-307+93*t, 14+117*t*(1-t), 5, 6, "none", INK, 3)
        for _ in range(19):
            x=pick([-1, 1])*dice(19, 79)
            line(f'M{x} {dice(-43, -11)}l{dice(2, 14)} -3', INK, 1.6, .75)
    # Framing dock bollards.
    for x, y, s in ((451, 591, .69), (1227, 687, .91)):
        with group(x, y, s):
            oval(0, 8, 82, 18, INK)
            rect(-46, -110, 92, 117, INK)
            rect(-40, -105, 12, 103, "ab4d38")
            oval(0, -102, 69, 24, INK)
            oval(0, -110, 68, 17, "853341")
            line("M-62-115Q-44-130 12-124", "ff9850", 4)
    rope("M440 530Q356 595-108 579", "683345", "d8885a", 17)
    rope("M1204 644Q1127 686 991 752", "4a2b42", "e88557", 18)


def grass(x, y, s, c, light):
    with group(x, y, s):
        for i in range(19):
            with group(tilt=dice(-77, 77)):
                tip = dice(11, 38)
                path(f'M0 0Q-5 {-tip//2} 6 {-tip}Q4 {-tip//2} 3 0Z', c)
                if i%3 == 0:
                    path(f'M0 0L5 {-tip+7}L5 {-tip//2}Z', light)


def desert():
    sky(("101532", "25346a", "944578", "ff8543", "ffcf76"), 285, (654, 176, 46), True)
    # A broken diagonal band of stars points back toward the escarpment.
    for _ in range(760):
        x = dice(119, 1190)
        y = (1121-x)*.29 + rng.gauss(0, 22)
        if y < 222:
            dot(x, y, between(.3, 1.25), PAPER, a=between(.22, .76))
    for x, y in ((495, 52), (712, 86), (848, 143), (902, 31), (583, 116)):
        shine(x, y, between(.2, .47))
    path("M0 248L224 250L305 235L373 237L422 257L704 262L782 243L916 235L1040 211L1280 221V321H0Z", "b75150")
    path("M0 134L238 139L332 163L397 161L418 177L480 177L495 212L557 240L610 256L854 299L1280 273V507H0Z",
         "6e365e")
    path("M0 141L236 151L279 171L312 229L341 259L4 273L0 219L173 221L66 205Z", "423255")
    path("M243 148L330 162L399 162L449 236L352 214L319 174L283 170L334 220ZM442 180L480 177L495 212L586 251L478 228Z",
         "f26942")
    for i in range(14):
        y = dice(170, 232)
        line(f'M{dice(160, 304)} {y}l{dice(31, 141)} {dice(-2, 9)}', "f78056", 2, .39)
    path("M690 267L780 226L918 196L1057 186L1125 146L1272 120L1300 332L765 308Z", "68375c")
    path("M772 232L926 200L779 243L812 244L721 260Z", "ca5851")
    # Serpentine track, tire ruts and pools of light.
    path("M0 293Q395 260 500 273Q844 298 1280 278V720H0Z", gradient("b65558", "68345a", "2c2549"))
    path("M758 279Q410 297 682 324Q917 350 882 417Q834 469 309 559L580 602Q1004 463 945 384Q902 333 688 314Q496 299 758 279",
         gradient("ff9a54", "f37b50", "934264"))
    path("M563 298Q564 320 707 325Q910 349 899 395Q861 465 369 556L433 567Q962 455 917 377Q901 344 688 318Q562 309 609 297Z",
         "5c3058", a=.75)
    for _ in range(120):
        x = dice(0, 1280)
        y = dice(279, 528)
        w = dice(3, 24)
        line(f'M{x} {y}l{w} -1', pick(["253150", "f58549", "552c50"]), 1.5, .55)
    for x, y, s in [(701, 282, .1), (644, 284, .12), (601, 287, .16), (566, 294, .19), (553, 302, .21),
                  (578, 318, .24), (636, 327, .3), (705, 338, .35), (751, 349, .41), (786, 366, .49),
                  (800, 387, .59), (785, 414, .66), (745, 441, .74), (685, 465, .85), (585, 496, 1.06)]:
        with group(x, y, s):
            oval(0, 1, 64, 5, GOLD, a=.5)
            rect(-4, -55, 8, 55, INK)
            path("M-9-76H9V-50H-9Z", "ffad29", INK, 3)
            path("M-13-75L0-87L13-75Z", INK)
            glow(0, -64, 67, "ffac2b", .94)
            dot(0, -64, 7, PAPER)
    # Bedouin tent, guy ropes and distant campfires.
    with group(1090, 303):
        path("M-106 13L-44-52L9-70L104-64L164-51L209 10Z", INK)
        line("M-111 12L-47-48L9-65L107-56L162-46L211 8", "b7473d", 4)
        line("M-106 22L-106-18L-100-18V15M10 9V-77 M104 7V-70 M-183 9L-44-53", INK, 3)
        path("M-18 9L-15-20L65-22L68 8Z", "ef702f")
        glow(9, -6, 66)
    for x, y in ((244, 283), (118, 290), (368, 299), (433, 311), (983, 308), (871, 307)):
        glow(x, y, 22, "ff8b29", .73)
        dot(x, y, 2.5, PAPER)
    path("M0 350L398 411L598 572L904 467L1199 405L1280 349V720H0Z", "28203f")
    for x, y, s in ((88, 358, 3), (351, 429, 2), (568, 550, 1.24), (520, 488, 1.36), (1191, 370, 1.95),
                  (1124, 397, .95), (226, 302, .46), (741, 466, .72), (1230, 334, .76)):
        grass(x, y, s, "221936", "c35d4c")
    for i in range(73):
        x=dice(53, 1265)
        y=dice(528, 719)
        path(f'M{x} {y}l14-9 22 6-4 9Z', pick([INK, "48305b", "7e3654"]))
    # Striped and diamond woven Sadu. A curled edge over stone.
    with group(927, 571, 1, -8):
        for i in range(107):
            x=-420+i*8
            line(f'M{x} 97l{dice(-12, 13)} {dice(31, 69)}', pick([PAPER, INK, "a6293c"]), 3)
        rect(-421, -72, 862, 192, "aa2239")
        for i in (-69, -49, -33, 37, 52, 73, 106):
            rect(-421, i, 862, 8, INK)
            rect(-421, i+9, 862, 2, PAPER)
        rect(-421, -15, 862, 43, INK)
        for x in range(-413, 432, 48):
            with group(x):
                path("M0 5L24-14L48 5L24 26Z", "de5039")
                path("M10 5L24-8L38 5L24 19Z", PAPER)
                path("M15 5L24-4L33 5L24 14Z", INK)
                for j in range(3):
                    path(f'M{16*j} 88l7-7 8 7-8 8Z', GOLD)
                path("M0-53L7-64L14-53ZM22-53L30-64L38-53Z", PAPER)
        for x in range(-420, 430, 4):
            line(f'M{x}-72v188', INK, 1.5, .22)
    # Lantern with a brass bail, wire guard and blown glass mantle.
    with group(986, 331, 1.03, 4):
        oval(-4, 214, 140, 21, INK, a=.86)
        glow(0, 11, 280, "ffb926", .53)
        line("M-118-56Q-149-223 0-226Q149-223 118-56", INK, 11)
        line("M-118-60Q-140-219 0-223Q149-223 118-60", "f79842", 3)
        brass = gradient("962c2c", "ffba44", "fff4a9", "e17c28", "6e2c35", "ff9c30", vertical=False)
        for side in (-1, 1):
            with group(mirror=side):
                line("M77 165Q124 143 124 115V-57Q124-103 61-112", INK, 31)
                line("M77 165Q124 143 124 115V-57Q124-103 61-112", "aa4d27", 21)
                line("M77 159Q116 143 116 111V-64Q116-92 61-109", GOLD, 7)
                line("M115-64V18", PAPER, 3)
                dot(121, -56, 15, brass, INK, 4)
                dot(121, -56, 7, INK)
        path("M-106 210L-94 161L-64 136H64L101 163L111 210Q5 236-106 210Z", brass, INK, 7)
        oval(0, 158, 94, 14, "a3442a", INK, 5)
        oval(0, 139, 80, 16, brass, INK, 4)
        oval(0, 206, 111, 14, brass, INK, 5)
        line("M-98 184Q-33 202 103 181", "722c2b", 5)
        path("M-73-54Q-61-8-90 59Q-107 134 0 137Q108 134 90 59Q61-8 73-54Z", gradient("fa781d", "ffdf5d", "e14f2a"), INK, 6)
        path("M-37 118Q-125 81-63-27L-59 15Q-89 68-37 118M47-16Q92 59 74 95L68 56Z", PAPER)
        glow(0, 76, 135, "fff160", 1)
        path("M0 113Q-56 97-21 48Q2 13-16-17Q36 31 26 63L45 41Q51 106 0 113Z", PAPER)
        path("M-45 128Q-32 105-18 108H18Q33 110 48 128Z", INK)
        path("M-50-51L-6-161H10L53-54Z", brass, INK, 6)
        rect(-45, -149, 90, 71, brass)
        path("M-62-147L-25-169H24L62-147Z", brass, INK, 6)
        for i in range(-35, 43, 14):
            rect(i, -137, 7, 24, INK)
        path("M-105-59L-57-94H57L105-59Z", brass, INK, 6)
        oval(0, -61, 105, 12, "62273a", INK, 6)
        line("M-97-64Q-23-79 89-62", PAPER, 4)
        line("M-95-57Q35-33 87 107M96-57Q-35-33-87 107", "782c1d", 4)
        glow(0, 40, 189, "ffb536", .52)
        shine(-73, -65, 1.25)
        shine(-33, 187, .9)
    for _ in range(28):
        x, y = dice(508, 1280), dice(231, 589)
        dot(x, y, between(.4, 2.3), GOLD)


def towers(x, y, s):
    with group(x, y, s):
        for offset, height, width, levels in ((102, 232, 7, []), (66, 298, 14, [(151, 37)]),
                                            (-28, 356, 16, [(174, 46), (266, 24)])):
            with group(offset):
                path(f"M{-width} 0L-2 {-height}H2L{width} 0Z", PAPER, "527c9f", 1.6)
                path(f"M0 0L2 {-height}L{width} 0Z", "678da1")
                rect(-1, -height-4, 2, 26, "423b5b")
                dot(0, -height-5, 2, FIRE)
                for elevation, radius in levels:
                    with group(0, -elevation, radius/40):
                        dot(0, 0, 40, "144c73", "2c4b6e", 2)
                        for i in range(-5, 6):
                            for j in range(-6, 7):
                                u = i*6
                                v = j*6 + 3*(i%2)
                                if u*u+v*v<35**2:
                                    path(f'M{u} {v-5}l3 5-3 5-3-5Z',
                                         pick(["5398a1", "2ab6af", "254773", "63869d", "258798"]))
                        path("M-29-27Q-52 10-16 35Q-35 7-19-33Z", "0e3864", a=.68)
                        path("M-39-9Q0-16 39-9V-3Q0-10-39-3Z", PAPER)
                        path("M-40-6Q0-12 40-6V1Q0-5-40 1Z", "174676")
                        line("M-39 3Q0-4 39 3", PAPER, 2)
                        for k in range(-34, 35, 6):
                            rect(k, -8+abs(k)*.084, 1.5, 5, "fabb6c")
                        line("M23-30Q35-24 39-10", PAPER, 3)
        path("M-55-7H101L119 0H-71Z", "236689")
        path("M-55-7L-34-11H47L101-7Z", PAPER)


def fishing_rod(x, y, s, tilt, c):
    with group(x, y, s, tilt):
        path("M-20-5Q314-59 617 22Q287-39-20 9Z", INK)
        path("M-9-4Q308-56 610 21Q258-50-8-1Z", c)
        path("M-63-6L66-14L71 2L-61 10Z", "452a31", INK, 4)
        line("M-51-2L58-11", GOLD, 2)
        line("M-48 26L119-6L256-9L425-1L610 26", INK, 1.4)
        for n in (85, 93, 115, 205, 254, 330, 426, 523, 604):
            with group(n, -21+(n-237)**2*.00030, 1, (n-237)*.032):
                rect(-4, -5, 8, 12, c)
                if n not in (85, 93, 205, 330):
                    dot(0, 9, 4, "none", INK, 2)
        with group(7, 28):
            path("M-12-30H1L13-9L34-7V12H-18Z", INK)
            dot(0, 0, 30, INK, c, 3)
            dot(0, 0, 21, c)
            for i in range(9):
                with group(tilt=i*40):
                    dot(0, 14, 3, INK)
            line("M0 0L19 24", INK, 5)
            dot(19, 24, 6, GOLD)


def pomfret():
    # A local silver pomfret with a broad body, scythe fins and forked tail.
    with group(913, 487, .97, -12):
        path("M-166 33Q-73 159 110 68L220 92L188 13L232-51L108-19Q-116-135-166 33Z", INK, a=.8)
        path("M-79-76Q-4-131 113-133L70-107L103-63ZM-58 82Q1 138 132 108L86 87L80 61Z",
             "547dad", INK, 5)
        path("M-52-86L53-119L8-93ZM-11 97L115 107L56 92Z", PAPER)
        for i in range(20):
            x= -43+i*6
            line(f'M{x} -87l{dice(7, 18)} {-dice(17, 25)} M{x} 79l{dice(9, 16)} {dice(12, 23)}', INK, 1.6, .65)
        path("M-174-6Q-130-92-51-101Q14-117 95-67L148-12Q177-30 242-85Q228-32 192-1Q242 64 243 95L150 15L89 72Q-51 163-161 37L-178 13L-158 8Z",
             gradient("245080", "48b6c6", "cbf8ee", "ffe4b6", "a184ac"), INK, 7)
        path("M149-13Q217-64 240-77L188-2L238 85L151 15Z", "295279")
        path("M170-8L221-56L178-1L216 52Z", "5091a6")
        path("M-160-12Q-50-131 68-71L141-11L73-39L-36-52Z", "154271", a=.71)
        path("M-83-37Q-24-79 105-36Q8-39-84-18Z", "bce3e3")
        for i in range(-9, 21):
            for j in range(-10, 8):
                x = 7*i+3*(j%2)
                y = 8*j
                if ((x-20)/112)**2 + (y/91)**2 < .85:
                    line(f"M{x} {y}q7 4 0 7", pick([PAPER, "31628e", "eee8c5"]), 1.3, .44)
        path("M-91 54Q-33 5-97-54Q-53 4-100 40Z", "23567b")
        path("M-71 12L18-24L-16 16Z", "446782", INK, 3)
        path("M-67 15L5-15L-9-1Z", PAPER)
        dot(-124, -18, 16, "fff5c9", INK, 3)
        dot(-121, -18, 12, INK)
        dot(-127, -22, 4, "fff8e8")
        line("M-164 12L-140 18", INK, 3)
        path("M-140 30Q-57 122 70 64Q-61 136-140 30", "fbf9db")
        shine(34, -56, 1.45)
        shine(112, -23, .75)
        shine(-42, 82, .8)


def police():
    sky(("397598", "73baba", "ffd193", "fff2c3"), 360, (988, 239, 82))
    birds(852, 178, 10, "254466")
    # A distant, hazy silhouette of Kuwait City past the headland.
    town(347, "9a8993")
    for i in range(19):
        x=dice(92, 532)
        h=dice(60, 147)
        rect(x, 354-h, dice(15, 28), h, "746682", .83)
        line(f'M{x+15} {355-h}v-26', "524676", 1.8)
    path("M408 341L413 113L459 135L457 346Z", "597098")
    path("M413 113L459 135L446 223L419 287L422 149Z", "facf91")
    path("M391 349L417 271L426 226L431 197L442 271L453 349Z", "5d7693")
    towers(662, 353, .83)
    path("M0 346Q421 358 650 343L777 352L831 362H0Z", "264364")
    for x in range(34, 794, 37):
        if 567<x<754:
            continue
        palm(x, 355, between(.12, .32), "2e5365", "db9268")
    water(361, ("65d6c8", "19769b", "24517a", "102637"), 983)
    for x, y, s in ((1109, 377, .47), (490, 394, .33)):
        dhow(x, y, s)
    for _ in range(22):
        shine(dice(428, 1252), dice(373, 462), between(.17, .52))
    # Planks and knots lead the eye along the pier.
    path("M0 555L1280 395V720H0Z", gradient("ed984e", "b65636", "522539"))
    for j in range(14):
        x=j*115
        y=558-x*.125
        path(f'M{x} {y}l113-14 182 333-96 58Z', pick(["ce6540", "523047", "823041", "de7840"]), a=.66)
        line(f'M{x} {y}l232 387', INK, 4)
        line(f'M{x+5} {y}l232 381', GOLD, 2, .76)
        for _ in range(24):
            t = between(0, 1)
            a = x+dice(12, 99)+226*t
            line(f"M{a} {y+373*t}l{dice(8, 26)} 29", pick(["47233f", PAPER]), 1.4, .45)
        dot(x+37, y+34, 5, INK)
    fishing_rod(572, 496, 1, -43, "ff663b")
    fishing_rod(487, 501, 1.12, -18, "ffb743")
    line("M1037 93Q1046 231 1121 386M1148 316L1153 411", INK, 1.4)
    # Wicker creel resting at near end of the pier.
    with group(1241, 579, .96, -8):
        oval(0, 25, 154, 32, INK, a=.76)
        path("M-143-112L-112 26Q0 67 112 26L143-112Z", "723637", INK, 5)
        for i in range(-7, 8):
            x = i*18
            line(f'M{x} -98l{-3*i} {130-abs(i)*1.5}', "b57345", 8)
        for i in range(12):
            y = -95+i*10
            w = 135-i*2.2
            line(f'M{-w} {y}Q0 {y+36} {w} {y}', GOLD, 4, .86)
        oval(0, -113, 145, 34, "472135", INK, 9)
        oval(0, -113, 140, 32, "none", "f5ad56", 9)
        line("M-108-90Q-129-304 31-242Q114-212 98-93", INK, 16)
        line("M-108-90Q-129-304 31-242Q114-212 98-93", GOLD, 7)
        line("M-105-91Q-126-298 36-238Q114-211 101-94", PAPER, 1.5)
    pomfret()
    rope("M507 723Q618 586 718 657Q765 710 631 739", "944c3f", "fcce89", 16)
    with group(644, 556, 1, 45):
        line("M0-46V52", INK, 4)
        oval(0, 0, 17, 29, PAPER, INK, 4)
        path("M-15 0Q-15-26 0-27Q15-26 15 0Z", FIRE)
        line("M-14 3H14", INK, 3)
        dot(-8, -13, 4, PAPER)


def stack(x, y, s):
    with group(x, y, s):
        path("M-17 0L-8-204H8L17 0Z", INK)
        path("M-13-8L-7-204H-2L-6-8Z", "486171")
        for j in range(4):
            line(f'M{-10-j} {-200+25*j}h{21+2*j}', "dc5335", 12)
            line(f'M{-10-j} {-202+25*j}h7', "ff9e58", 8)
        line("M15-184H27V-3M21-184V-3 M-24-185H22M-24-177H22", INK, 3)
        for i in range(21):
            rect(17, -176+i*8, 10, 2, INK)
            if i%4==0:
                dot(24, -175+i*8, 3, GOLD)
        path("M-11-206Q-35-237 4-276Q-2-252 13-250Q11-272 41-287Q15-259 25-249Q47-267 65-254Q30-250 23-225L10-206Z",
             FIRE)
        path("M-7-206Q-22-229 2-254Q1-236 14-231Q21-246 43-249Q26-243 10-212Z", GOLD)
        path("M-6-206Q-6-227 4-232Q4-216 19-232L6-206Z", PAPER)
        glow(0, -228, 126, "ff6321", .76)
        glow(0, -208, 59, GOLD, .72)


def drum(x, y, s, c):
    with group(x, y, s):
        path("M-66-167H66V0Q0 23-66 0Z", gradient(INK, c, "40415a", INK, vertical=False), INK, 5)
        for h in (0, -57, -110):
            path(f"M-68 {h}q62 19 136 0v7q-60 20-136 0Z", INK)
            line(f"M-66 {h}q62 19 132 0", "779b96", 3)
        line("M-62-159V-29", "59dad3", 3)
        oval(0, -166, 72, 14, INK, "7898a2", 4)
        oval(-35, -164, 12, 6, "408f90")
        for n in range(8):
            line(f"M{dice(-37, 12)} {dice(-150, -40)}l{dice(4, 17)} -4", INK, 2)
        path("M-22-32L-5-48L16-31L-3-13Z", GOLD)


def toxic():
    lime, glow_green, teal = "b7ef22", "edff72", "2cc5b1"
    sky(("0b1429", "11616b", "358e8b", "f99e56"), 370, (307, 243, 86), True)
    path("M0 327L0 296Q149 201 347 247Q477 287 663 228Q855 145 1126 218L1280 185V394H0Z",
         "265b61", a=.68)
    town(368, "194858", True)
    for x, y, s in ((370, 335, 1.14), (1164, 360, 1.03), (707, 342, .86), (540, 377, .63)):
        stack(x, y, s)
    # Catwalks, fractional distillation towers and heat exchangers.
    for x in (65, 151, 236, 481, 807, 907, 1084):
        h = dice(122, 217)
        for j in range(3):
            line(f'M{x-81-j*13} 362v-74q0-18 21-18h58v{-h+121}', INK, 11)
            line(f'M{x-81-j*13} 358v-76q0-16 21-15h60', "559a99", 2)
        rect(x-28, 358-h, 56, h, INK)
        oval(x, 358-h, 28, 13, INK)
        rect(x-25, 360-h, 12, h, "2d606c")
        rect(x-25, 359-h, 2, h, "84b4a1")
        for i in range(4):
            y = 366-h+29*i
            rect(x-37, y, 74, 6, INK)
            rect(x-37, y-10, 74, 2, INK)
            for n in range(-35, 38, 10):
                rect(x+n, y-9, 2, 9, INK)
            for n in [-34, 33]:
                dot(x+n, y-7, 2, PAPER)
                glow(x+n, y-7, 11, GOLD, .7)
        rect(x-10, 321-h, 21, 33, INK)
        dot(x, 319-h, 3, "ff4242")
    for y in (262, 301, 340):
        line(f'M0 {y}L1280 {y-26}', INK, 6)
        line(f'M0 {y-15}L1280 {y-41}', INK, 3)
        for i in range(55):
            x=i*24
            rect(x, y-15-x*.02, 2, 16, INK)
            if i%2:
                rect(x, y+1-x*.02, 4, 6, pick([PAPER, GOLD, "25eaf3"]))
    # Workshop roof and weathered tarmac.
    path("M0 0H1280V26L23 140ZM221 104H332L287 602H192Z", INK)
    path("M169 106L764 52L509 74L234 124Z", teal)
    line("M65 18Q79 167 293 301M119 24Q390 203 695 29", INK, 9)
    line("M810 19Q1002 168 1242 4 M811 11Q1004 199 1212 1", INK, 4)
    rect(0, 364, 1280, 356, gradient("1c3451", "17132c", "2c2740"))
    for _ in range(300):
        x=dice(-20, 1280)
        y=dice(370, 715)
        c=pick(["48cab9", "e66c38", INK, "073550"])
        line(f'M{x} {y}l{dice(5, 170)} {-dice(1, 11)}', c, dice(1, 4), .42)
    for x, y, s in ((1150, 435, .82), (1238, 507, .96), (340, 519, 1.16), (462, 486, 1), (527, 532, .9)):
        drum(x, y, s, "355d74")
    # Dyno platform, glow under the rocker panels.
    path("M447 500L950 408L1272 451L1253 529L602 652L458 610Z", INK)
    path("M441 510L976 403L1272 436L1264 481L590 610L446 582Z", "177273")
    path("M651 636L1230 527L1223 543L699 646Z", "088889")
    path("M582 613L1261 481L1107 519L571 625Z", teal)
    glow(851, 477, 240, "baff23", .59)
    glow(854, 525, 107, "baff23", .47)
    # Lime prototype with a salvage-built electric pack.
    with group(866, 453, 1, -6):
        oval(27, 78, 312, 43, INK, a=.94)
        path("M-290 50L271 41L225 79L-217 110Z", INK)
        path("M-6 53L192 47L178 61L19 75Z", lime)
        wheel(-216, 38, .98, "46665d")
        wheel(209, 5, 1.08, lime)
        path("M-318 5L-286-50L-274-79L-152-111L-83-191Q-3-222 98-189L179-146L283-142L302-92L306-42L283 3L271-52Q243-117 181-58Q154-30 158 13L44 46L-68 66L-298 64Z",
             gradient("efff6d", lime, "60b526", "19733c"), INK, 8)
        # Right-hand door and passenger windows, cyan light in the glass.
        path("M165-144L114-197L24-207L21-192L29-120L108-125Z", INK, INK, 4)
        path("M140-148L97-183L49-192L55-134Z", "286562")
        path("M55-188L118-157L67-172L103-140L65-138Z", "5aa0a0")
        path("M21-200L-56-195L-132-119L38-123Z", INK)
        path("M10-192L-54-188L-113-128L25-129Z", "194154")
        path("M-53-185L-17-187L-86-131L-109-131ZM-10-187L5-189L-62-130L-75-130Z", "3e9088")
        path("M-66-202Q-29-218 72-201L109-190L54-194L-67-191Z", glow_green)
        line("M35-113L46 21L145 6L159-117Z", "145545", 3)
        path("M51-69L145-92L92-44L134-45L62 18L82-28H58L110-73Z", INK)
        rect(113, -116, 28, 6, INK)
        path("M49-113L58-133L86-133L81-116Z", "7fb31c", INK, 4)
        path("M-276-74L-136-115L25-114L-102-65Z", glow_green)
        path("M-264-64L-161-58L-209-49L-270-52Z", "2c6754")
        # Reclaimed battery cylinders strapped across the hood.
        for i in range(4):
            with group(-170+i*26, -112-i*2, .9, -14):
                path("M-45-15L45-15L45 16L-45 16Z", gradient("5c6967", "91bfa2", "30445a"), INK, 5)
                oval(-45, 0, 11, 16, INK, teal, 3)
                rect(-25, -15, 6, 32, INK)
                rect(12, -15, 6, 32, INK)
                oval(-45, 0, 6, 11, lime)
                line("M-33-10H34", PAPER, 2)
        line("M-141-103Q-111-57-43-100", INK, 10)
        line("M-141-103Q-111-57-43-100", FIRE, 5)
        # Front bumper recessed under two long lamps.
        path("M-298-37L-89-34L-44 28L-80 58L-322 46Z", INK)
        path("M-299-41L-108-35L-24-60L-58-24L-107-5H-271Z", "20545f")
        path("M-298-37L-243-33L-262-16L-287-20ZM-163-31L-105-28L-61-43L-82-24L-120-11L-151-15Z",
             PAPER)
        line("M-288 36L-74 51", lime, 7)
        rect(-243, 4, 77, 18, "36846f")
        for i in range(5):
            rect(-289+i*36, 3, 7, 30, "37605d")
        shine(-100, -22, 1.2)
        glow(-123, -25, 69, lime, .7)
        glow(-278, -27, 53, lime, .52)
        path("M-322 44L-53 64L-89 84L-338 59Z", INK)
        path("M-321 54L-102 74L-129 77Z", "b3f741")
        # Wide front arch and asymmetrical rear wing.
        path("M-115 55Q-112-47-46-56Q23-74 41 31L160 6L166 33L16 68L-64 65Z", "417e3b", INK, 6)
        path("M-125 27Q-107-40-65-53L-13-57L5-39L-52-42Z", glow_green)
        wheel(-40, 45, 1.17, lime)
        line("M-96 74Q-48 145 20 81", lime, 4)
        path("M269-136L246-194H271L299-138Z", INK)
        path("M163-192L316-208L332-182L184-169Z", lime, INK, 7)
        line("M206-183L314-195", INK, 4)
        rect(268, -105, 29, 33, INK)
        rect(273, -100, 19, 19, FIRE)
        path("M158-113L261-121L197-106L175-92Z", PAPER)
        for i in range(7):
            dot(52+15*i, -4-2*i, 2.3, INK)
        dot(188, -114, 16, INK)
        dot(188, -114, 10, teal)
        line("M188-114C190-168 293-107 326-5C372 80 295 88 307 143", INK, 15)
        line("M188-114C190-168 293-107 326-5C372 80 295 88 307 143", "f87828", 6)
        shine(109, -199, .87)
    drum(1205, 708, .89, "366e72")
    path("M1176 534L1197 556L1181 571L1160 542Z", INK, INK, 4)
    path("M1175 542L1191 556L1183 565L1168 549Z", teal)
    drum(420, 693, 1.19, "963d40")
    for _ in range(91):
        x, y=dice(320, 1280), dice(14, 602)
        line(f'M{x} {y}l{dice(1, 6)} -6', pick([GOLD, PAPER, FIRE]), between(1, 3), .83)


if __name__ == "__main__":
    for index, drawing in enumerate((hero, raider, scrap, desert, police, toxic)):
        if len(sys.argv) == 1 or drawing.__name__ in sys.argv[1:]:
            print_card(drawing, index)
