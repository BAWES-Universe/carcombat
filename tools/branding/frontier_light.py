"""Bake sky occlusion, directional shade and broad weathering into a linear RGB texture.
Run tools/frontier_survey.gd first. No photos or external data are used.
Python 3, NumPy, SciPy and Pillow. Angles match the two GulfLight profiles.
"""
import math
from pathlib import Path
import sys

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, map_coordinates

OUT = Path(__file__).resolve().parents[2] / "assets/frontier"
N = 1536
Z, X = np.mgrid[:N, :N].astype(np.float32)


def bake(name, width, azimuth, altitude):
    raw = np.fromfile(Path(sys.argv[1]) / (name + ".bin"), "<f4")
    terrain = raw[:width * width].reshape(width, width) * 8
    top = raw[width * width:].reshape(N, N)
    # Each cell's two planar triangles follow HeightMapShape3D's anti-diagonal.
    u = (X - N / 2) * .25 + width // 2
    v = (Z - N / 2) * .25 + width // 2
    x, z = u.astype(int).clip(0, width - 2), v.astype(int).clip(0, width - 2)
    dx, dz = (u - x).clip(0, 1), (v - z).clip(0, 1)
    ground = (terrain[z, x] * (1 - dx - dz).clip(0)
              + terrain[z, x+1] * np.minimum(dx, 1-dz)
              + terrain[z+1, x] * np.minimum(1-dx, dz)
              + terrain[z+1, x+1] * (dx + dz - 1).clip(0)).astype('f')
    surface = np.maximum(ground, top)
    # March to the sun offline. Softening increases with distance to caster.
    shade = np.zeros_like(ground)
    slope = math.tan(math.radians(altitude))
    a = math.radians(azimuth)
    for step in list(range(1, 36)) + list(range(36, 93, 3)) + list(range(95, 235, 7)):
        sx, sz = round(step * math.sin(a)), round(-step * math.cos(a))
        above = np.roll(surface, (-sz, -sx), axis=(0, 1)) - ground - 2 * slope * step
        exposure = ((above - .6) / (1.2 + .058 * step)).clip(0, 1)
        shade = np.maximum(shade, exposure)
    shade = gaussian_filter(shade, .85)
    # Contact against the feet of buildings and rocks, then wider basins.
    occlusion = (surface - ground).clip(0, 2) * .27
    for radius, strength in [(1.4, .26), (4, .08), (12, .038), (31, .014)]:
        occlusion += ((gaussian_filter(surface, radius) - ground) * strength).clip(0, .38)
    shade *= (np.hypot(X-N/2, Z-N/2) < (715 if name == 'jal' else 540))
    rng = np.random.default_rng(width)
    weather = np.full_like(shade, .5)
    for freq, gain in [(9,.146), (19,.11), (45,.064), (102,.046), (234,.036), (444,.02)]:
        seed = rng.normal(size=(freq, freq)).astype('f')
        weather += gain * map_coordinates(seed, [Z*freq/N, X*freq/N], mode="reflect")
    raw = np.stack([gaussian_filter(occlusion, .7), shade, weather], axis=-1)
    mask = (raw.clip(0, 1) * 255).round().astype('uint8')
    Image.fromarray(mask).save(OUT / (name + "_light.png"))
    print(name, "baked", mask.shape, flush=True)


bake('jal', 361, -69, 18)
bake('wafra', 273, 115, 31)
