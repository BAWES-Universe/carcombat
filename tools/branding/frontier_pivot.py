"""Original CC0 Wafra irrigation survey. No source images.

Run from the repository root with Python 3, NumPy, SciPy and Pillow.
The 128 m square covers one pivot at 25 cm/texel. The near leaf fans and
this distant stubble share the same harvest cuts and tyre spacing.
"""
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

ROOT = Path(__file__).resolve().parents[2]
rng = np.random.default_rng(119)
z, x = np.mgrid[:512, :512].astype("f") * .25 + .125 - 64


def noise(sx, sz):
    n = gaussian_filter(rng.normal(size=x.shape), [sz, sx], mode="reflect")
    return np.clip(n / n.std(), -2.4, 2.4)


def ramp(a, b, v):
    f = np.clip((v-a)/(b-a), 0, 1)
    return f * f * (3 - 2*f)


def blend(a, b, weight):
    return np.asarray(a) + (np.asarray(b)-a) * weight[..., None]


# Sandy texture, clumps of foliage, moist patches from the travelling
# sprayer. Sun dries the exposed stubble before the uncut lucerne.
r = np.hypot(x, z)
grain = noise(.44, .50)
clumps = noise(3, 2)
bands = noise(35, 2)
damp = noise(28, 16)
loam = .53 + .17*damp + .11*clumps + .07*grain + .07*bands
earth = blend([166, 134, 99], [92, 74, 59], ramp(.18, 1.03, loam))
row = np.floor((z+2.)*.25)
across = abs(z-4*row + .11*bands + .07*clumps)
wheel = abs(r - np.rint(r/20.)*20.)
inside = (1-ramp(56, 60, r)) * ramp(.52, 1.35, wheel)
# Cut hay in three broad strips. The northernmost one is halfway done.
harvest = ((row >= -10) & (row <= -8)) | ((row >= -2) & (row <= 1))
harvest |= (row >= 8) & (row <= 12) & (x < 8.)
wet = ramp(-1.23, 1.02, .51*damp + .63*bands + .34*clumps)
# Traces of the planter survive among the leaves. Ribs lie along the
# direction of travel, intersecting two concentric wheel tracks.
rib = np.cos(z*7.5 + bands*.76 + .35*grain)
extent = across + .16*clumps + .11*grain + .06*rib
cover = 1-ramp(.97, 1.82, extent)
leaves = blend([112, 111, 68], [55, 80, 48], wet)
stubble = blend([175, 145, 91], [112, 104, 59], wet)
windrow = 1-ramp(.24, .69, extent)
stubble += windrow[..., None]*[22, 21, 9]
crop = blend(leaves, stubble, harvest)
soil = blend(earth, crop, cover*inside)
# The two sides of each furrow catch different amounts of sun. Faint
# tyre edges and churned silt pick out the circles even on Performance.
rut = abs(wheel-.71 + grain*.03)
surface = 1 + grain*.064 + clumps*.08 + bands*.031 + rib*.044
surface -= .19*(1-ramp(.11, .27, rut))
surface -= .11*(1-ramp(.13, .34, 2.-across))
surface += .081*(1-ramp(.08, .3, abs(wheel-1.06)))
rgb = np.clip(np.rint(soil*surface[..., None]), 0, 255).astype(np.uint8)
Image.fromarray(rgb).save(ROOT / "assets/frontier/wafra_pivot.png")
