"""Tileable section through a weathered Kuwaiti escarpment. Original, CC0.

R is sky access and raking light, G is iron staining, B is chalk content.
The two minerals can cross bedding planes. No source imagery. Regenerate
from the repo root with Python, NumPy, SciPy and Pillow.
"""
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, map_coordinates

size = 1024
v, u = np.mgrid[:size, :size].astype("f") / size
rng = np.random.default_rng(1961)


def noise(width, height, x=u, y=v):
    """One octave on a wrapping grid, also used to advect other fields."""
    lattice = rng.normal(size=(height, width)).astype("f")
    return map_coordinates(lattice, [height * y, width * x], mode="grid-wrap")


def saturate(x):
    return x.clip(0, 1)


def seam(x):
    """Distance to the nearest crack in a continuous family of joints."""
    return abs(x - np.rint(x))


# The vertical section is roughly 74 m high. Compacted sandstone, sandy
# shale, thin pale carbonate lenses and the occasional rusty hardground.
edges = np.array([0, .089, .11, .141, .29, .304, .363, .42, .53, .67,
                  .702, .714, .753, .79, .935, .97, 1], "f")
sand = np.array([.3, .8, .68, .2, .75, .48, .1, .86, .62, .1,
                 .84, .26, .42, .3, .55, .32], "f")
lime = np.array([.12, .45, .04, .26, .8, .74, .4, .25, .15, .6,
                 .05, .8, .22, .06, .16, .18], "f")
rust = np.array([.36, .13, .47, .22, .06, .1, .08, .26, .5, .11,
                 .68, .15, .39, .65, .31, .37], "f")

# First lay down beds of uneven thickness. Break and displace them along
# oblique joints. Narrow beds pinch out where the two surfaces meet.
grit = noise(435, 452) * .0008 + noise(179, 146) * .0012
x = u + noise(6, 4) * .01 + noise(18, 12) * .004 + noise(64, 61) * .001 + grit * .38
rake = 7 * x + 2 * v + .27 * noise(8, 4)
joint = seam(rake)
offset = np.tanh(38 * np.sin(2 * np.pi * rake))
y = (v + noise(4, 4) * .019 + noise(10, 8) * .005 + noise(31, 23) * .002
     + .0024 * offset + grit * .71) % 1
bed = np.searchsorted(edges, y, side="right") - 1
thickness = np.diff(edges)[bed]
frac = (y - edges[bed]) / thickness
lip = saturate(1 - (1 - frac) * thickness * 215)
cleft = saturate(1 - joint * 24)
cross = 27 * x - v * 4 + .24 * noise(15, 11) + .46 * sand[bed]
fissure = saturate(1 - seam(cross) * 8)

# Deep runoff channels cut through cemented blocks. Less durable layers
# below each shelf are scoured away by wind and rain. Break long seams up
# with local slabs, sub-horizontal laminations and very fine salt pitting.
gully = noise(27, 4, x, v) + .5 * noise(80, 15, x, v) + .18 * noise(176, 36, x, y)
weather = saturate(.54 + .38 * noise(7, 6, x, y) + .27 * gully)
hard = sand[bed] * (.35 + .65 * weather)
facets = noise(18, 16, x, y) + .57 * noise(44, 39, x, y)
lamina = noise(12, 135, x, y) + .6 * noise(78, 300, x, y)
chips = noise(146, 91, x, y) + .6 * noise(341, 260, x, y)
height = (.22 * hard + .036 * facets + .048 * gully + .008 * chips
          + .02 * lamina * (.22 + hard) + 2.1 * grit)
height -= ((.12 * cleft + .084 * fissure) * (.26 + .9 * hard)
           + .067 * lip * hard + .05 * saturate(-gully - .36))

# Bake contact shadow, open sky and grazing highlights at several scales.
shade = np.full_like(height, .713)
for radius, weight in [(1, 1.26), (3, 1.45), (8, .78), (19, .43)]:
    avg = gaussian_filter(height, radius, mode="wrap")
    dx = np.roll(avg, -radius, 1) - np.roll(avg, radius, 1)
    dy = np.roll(avg, -radius, 0) - np.roll(avg, radius, 0)
    shade += weight * (.18 * dx + .45 * dy - .95 * np.maximum(avg - height, 0))
iron = (rust[bed] * (.47 + .72 * weather) + .134 * gully
        + .09 * facets + .065 * lamina + .012 * chips)
chalk = lime[bed] * (.39 + .72 * weather) - .16 * gully + .06 * facets + .04 * lamina
tile = np.stack([shade, iron, chalk], axis=-1)
Image.fromarray((saturate(tile) * 255).round().astype("uint8")).save(
    Path(__file__).resolve().parents[2] / "assets/frontier/shale.png")
