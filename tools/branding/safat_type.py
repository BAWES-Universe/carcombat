"""Safat, original CC0 lettering for Junkyard Heat. Run with Python, fontTools and Shapely 2.

The paths below are the complete stroke drawings. Coordinates are in a
12-unit cap grid with ascenders at 12 and descenders at -4. Integer corner
cuts echo the airfield runway paint. Two grades share the same skeleton.
"""
from pathlib import Path

from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen
from shapely import LineString, Polygon, unary_union
from shapely.affinity import scale
from shapely.geometry.polygon import orient

DEST = Path(__file__).resolve().parents[2] / "assets/fonts"
# Each / starts a new pen stroke. Numbers are x,y pairs in bottom-up order.
PATHS = {
    "A": "0 0  2.9 12  4.1 12  7 0 / 1 3.9  6 3.9",
    "B": "0 0  0 12  4.4 12  5.8 10.6  5.8 7.7  4.4 6.3  0 6.3 / 4.4 6.3  6 4.7  6 1.5  4.5 0  0 0",
    "C": "6 9.4  6 10.3  4.3 12  1.7 12  0 10.3  0 1.7  1.7 0  4.3 0  6 1.7  6 2.6",
    "D": "0 0  0 12  4.2 12  6 10.2  6 1.8  4.2 0  0 0",
    "E": "5.2 12  0 12  0 0  5.2 0 / 0 6.2  4.1 6.2",
    "F": "5.2 12  0 12  0 0 / 0 6.3  4.1 6.3",
    "G": "6 9.5  6 10.3  4.3 12  1.7 12  0 10.3  0 1.7  1.7 0  4.4 0  6 1.6  6 5.6  3.7 5.6",
    "H": "0 0  0 12 / 6 0  6 12 / 0 6.2  6 6.2",
    "I": "0 0  0 12",
    "J": "0 2.6  0 1.6  1.6 0  3.7 0  5.3 1.6  5.3 12 / 2.8 12  5.3 12",
    "K": "0 0  0 12 / 6 12  0 4.2 / 2.6 7.2  6.1 0",
    "L": "0 12  0 0  5.1 0",
    "M": "0 0  0 12  0.6 12  4.3 4.6  8 12  8.6 12  8.6 0",
    "N": "0 0  0 12  0.4 12  6.1 0  6.5 0  6.5 12",
    "O": "0 1.7  0 10.3  1.7 12  4.5 12  6.2 10.3  6.2 1.7  4.5 0  1.7 0  0 1.7",
    "P": "0 0  0 12  4.4 12  6 10.4  6 6.8  4.4 5.2  0 5.2",
    "Q": "0 1.7  0 10.3  1.7 12  4.5 12  6.2 10.3  6.2 1.7  4.5 0  1.7 0  0 1.7 / 4 2.4  6.6 -0.9",
    "R": "0 0  0 12  4.3 12  5.9 10.4  5.9 7.2  4.3 5.6  0 5.6 / 3.3 5.6  6.1 0",
    "S": "5.8 9.9  5.8 10.5  4.3 12  1.5 12  0 10.5  0 8.3  1.2 7.1  4.8 5.1  6 3.9  6 1.5  4.5 0  1.5 0  0 1.5  0 2.3",
    "T": "0 12  6.2 12 / 3.1 12  3.1 0",
    "U": "0 12  0 1.7  1.7 0  4.3 0  6 1.7  6 12",
    "V": "0 12  2.9 0  4.1 0  7 12",
    "W": "0 12  1.8 0  2.7 0  5.1 8.5  7.5 0  8.4 0  10.2 12",
    "X": "0 12  6.4 0 / 6.4 12  0 0",
    "Y": "0 12  3.5 5.5  7 12 / 3.5 5.5  3.5 0",
    "Z": "0 12  5.8 12  5.8 11  0 1  0 0  5.8 0",
    "0": "0 1.6  0 10.4  1.6 12  4.1 12  5.7 10.4  5.7 1.6  4.1 0  1.6 0  0 1.6",
    "1": "0 10.2  2.5 12  3 12  3 0 / 0.3 0  5.5 0",
    "2": "0 9.6  0 10.5  1.5 12  4.2 12  5.7 10.5  5.7 8.3  0 1.3  0 0  5.7 0",
    "3": "0 10.1  0 10.5  1.5 12  4.2 12  5.7 10.5  5.7 7.6  4.3 6.2  2.6 6.2 / 4.3 6.2  5.7 4.8  5.7 1.5  4.2 0  1.5 0  0 1.5  0 2",
    "4": "4.9 0  4.9 12  4.2 12  0 4.7  0 3.6  6.4 3.6",
    "5": "5.6 12  0.2 12  0 6.6  4.2 6.6  5.7 5.1  5.7 1.5  4.2 0  1.5 0  0 1.5  0 2",
    "6": "5.2 12  1.9 12  0 10.1  0 1.5  1.5 0  4.2 0  5.7 1.5  5.7 4.9  4.2 6.4  1.6 6.4  0 5.3",
    "7": "0 10  0 12  5.7 12  5.7 11  1.5 0",
    "8": "1.5 6.1  0 7.6  0 10.5  1.5 12  4.2 12  5.7 10.5  5.7 7.6  4.2 6.1  1.5 6.1  0 4.6  0 1.5  1.5 0  4.2 0  5.7 1.5  5.7 4.6  4.2 6.1",
    "9": "0.6 0  3.8 0  5.7 1.9  5.7 10.5  4.2 12  1.5 12  0 10.5  0 7.1  1.5 5.6  4.1 5.6  5.7 6.7",
}
BOWL = "0 1.5  0 7  1.5 8.5  3.9 8.5  5.4 7  5.4 1.5  3.9 0  1.5 0  0 1.5"
PATHS.update({
    "a": "0.5 8.5  3.9 8.5  5.4 7  5.4 0 / 5.4 4.6  1.4 4.6  0 3.2  0 1.4  1.4 0  3.7 0  5.4 1.4",
    "b": BOWL + " / 0 0  0 12",
    "c": "5.1 6.7  5.1 7  3.6 8.5  1.5 8.5  0 7  0 1.5  1.5 0  3.6 0  5.1 1.5  5.1 1.7",
    "d": BOWL + " / 5.4 0  5.4 12",
    "e": "4.7 0  1.5 0  0 1.5  0 7  1.5 8.5  3.9 8.5  5.4 7  5.4 4.3  0 4.3",
    "f": "1.5 0  1.5 10.6  2.9 12  4 12 / 0 8.4  3.8 8.4",
    "g": BOWL + " / 5.4 8.5  5.4 -2.2  3.8 -3.8  0.6 -3.8",
    "h": "0 12  0 0 / 0 6.7  1.8 8.5  3.9 8.5  5.4 7  5.4 0",
    "i": "0 0  0 8.5 / 0 11.9  0 12",
    "j": "-1.8 -3.8  -1.4 -3.8  0 -2.4  0 8.5 / 0 11.9  0 12",
    "k": "0 12  0 0 / 5.1 8.5  0 3.1 / 2.3 5.5  5.2 0",
    "l": "0 12  0 1  1 0",
    "m": "0 0  0 8.5 / 0 7  1.5 8.5  3.2 8.5  4.7 7  4.7 0 / 4.7 7  6.2 8.5  7.9 8.5  9.4 7  9.4 0",
    "n": "0 8.5  0 0 / 0 6.7  1.8 8.5  3.9 8.5  5.4 7  5.4 0",
    "o": BOWL, "p": BOWL + " / 0 8.5  0 -3.8", "q": BOWL + " / 5.4 8.5  5.4 -3.8",
    "r": "0 0  0 8.5 / 0 6.5  2 8.5  3.3 8.5",
    "s": "4.8 8.5  1.3 8.5  0 7.2  0 6  1 5  4.1 3.7  5 2.8  5 1.3  3.7 0  0 0",
    "t": "1.5 11  1.5 1.5  3 0  3.8 0 / 0 8.4  3.7 8.4",
    "u": "0 8.5  0 1.5  1.5 0  3.6 0  5.4 1.8 / 5.4 0  5.4 8.5",
    "v": "0 8.5  2.7 0  3.3 0  6 8.5",
    "w": "0 8.5  1.7 0  2.2 0  4.6 6.1  7 0  7.5 0  9.2 8.5",
    "x": "0 8.5  5.4 0 / 0 0  5.4 8.5", "y": "0 8.5  3 0 / 6 8.5  2.1 -2.6  1 -3.7  0 -3.7",
    "z": "0 8.5  5.1 8.5  0 0  5.1 0",
    ".": "0 0  0 0.2", ",": "0 -1.8  0.6 0.2", ":": "0 0.9  0 1.1 / 0 7  0 7.2",
    ";": "0 -1.8  0.6 0.2 / 0.6 7  0.6 7.2", "'": "0 12  0 10", '"': "0 12  0 10 / 3.1 12  3.1 10",
    "-": "0 5.1  4 5.1", "_": "0 -2  6 -2", "·": "0 5.4  0 5.6", "–": "0 5.1  6.4 5.1",
    "—": "0 5.1  10 5.1", "/": "0 -0.4  5.3 12.4", "+": "0 5.5  5.7 5.5 / 2.85 2.6  2.85 8.4",
    "=": "0 3.5  5.7 3.5 / 0 7.5  5.7 7.5", "|": "0 -1  0 13",
    "!": "0 0  0 0.1 / 0 4  0 12", "?": "0 9.7  0 10.6  1.4 12  4 12  5.4 10.6  5.4 8.5  2.7 5.8  2.7 4 / 2.7 0  2.7 .1",
    "(": "2 12  0 10  0 1  2 -1", ")": "0 12  2 10  2 1  0 -1",
    "[": "2 12  0 12  0 -1  2 -1", "]": "0 12  2 12  2 -1  0 -1",
    ">": "0 9  4 5.5  0 2", "<": "4 9  0 5.5  4 2", "×": "0 3  5 8 / 5 3  0 8",
    "#": "2.3 0  3.8 12 / 6.2 0  7.7 12 / 0 4  8.8 4 / 1.2 8  10 8",
    "%": "0 0  8.4 12 / 0 9.1  0 12  2.6 12  2.6 9.1  0 9.1 / 5.8 0  5.8 2.9  8.4 2.9  8.4 0  5.8 0",
    "°": "0 9  0 12  3 12  3 9  0 9", "*": "0 10  5 7 / 0 7  5 10 / 2.5 6  2.5 11",
    "&": "7 0  0.6 8.9  0.6 10.6  2 12  3.8 12  5 10.8  5 9  0 4.3  0 1.6  1.6 0  3.5 0  7 5",
    " ": "", "’": "0 9.9  0.6 12",
})


def draw(ch, body):
    thick = 0.86 if body else 1.19
    if ch.islower():
        thick *= .87
    if ch in "%#°+<>×*–—/=()[]|":
        thick *= .72
    strokes = []
    for path in PATHS.get(ch, "").split("/"):
        numbers = [float(n) for n in path.split()]
        if numbers:
            line = LineString(list(zip(numbers[::2], numbers[1::2])))
            strokes.append(line.buffer(thick, cap_style="square", join_style="mitre", mitre_limit=1.24))
    pen = TTGlyphPen(None)
    if not strokes:
        return pen.glyph(), (200, 0)
    form = unary_union(strokes)
    # Tight rounding on ink corners, not on counters.
    form = form.buffer(-.16, quad_segs=2).buffer(.16, quad_segs=2).simplify(.038)
    form = scale(form, 56 if body else 47, 51, origin=(0, 0))
    lsb = 47 if body else 33
    x0, _, x1, _ = form.bounds
    advance = round(x1 - x0 + 2 * lsb)
    if ch.isdigit():
        width = 527 if body else 461
        lsb += (width - advance) // 2
        advance = width
    for shape in ([form] if isinstance(form, Polygon) else form.geoms):
        shape = orient(shape, sign=-1.0)
        for loop in [shape.exterior, *shape.interiors]:
            points = [(round(x-x0)+lsb, round(y+thick*51)) for x,y in loop.coords[:-1]]
            pen.moveTo(points[0])
            for point in points[1:]:
                pen.lineTo(point)
            pen.closePath()
    return pen.glyph(), (advance, lsb)


def build(body):
    face = "Safat Text" if body else "Safat Display"
    name = face.replace(" ", "")
    cmap = {ord(c): "uni%04X" % ord(c) for c in sorted(PATHS)}
    fb = FontBuilder(1000, isTTF=True)
    fb.font.recalcTimestamp = False
    fb.font["head"].created = fb.font["head"].modified = 3800000000
    fb.setupGlyphOrder([".notdef", *cmap.values()])
    fb.setupCharacterMap(cmap)
    glyphs = {g: draw(chr(n), body) for n, g in cmap.items()}
    glyphs[".notdef"] = draw(" ", body)
    fb.setupGlyf({g: data[0] for g, data in glyphs.items()})
    fb.setupHorizontalMetrics({g: data[1] for g, data in glyphs.items()})
    fb.setupHorizontalHeader(ascent=930, descent=-240)
    fb.setupNameTable({"familyName":face, "styleName":"Regular", "fullName":face,
                       "psName":name, "uniqueFontIdentifier":name+"-1.0", "licenseDescription":"CC0 1.0 Universal"})
    fb.setupOS2(sTypoAscender=930, sTypoDescender=-240, usWinAscent=930,
                usWinDescent=240, usWeightClass=600 if body else 750)
    fb.setupPost()
    fb.save(DEST / (name+".ttf"))


if __name__ == "__main__":
    build(False)
    build(True)
