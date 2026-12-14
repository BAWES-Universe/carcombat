"""CC0. Build a tile of fissured sandstone from warped joints and tilted beds.

The channels store baked sky access, side lighting and upward-facing lips.
No source imagery. Uses Python, NumPy, SciPy and Pillow.
"""
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, map_coordinates

size = 768
v, u = np.mgrid[:size, :size].astype('f') / size
rng = np.random.default_rng(1958)


def noise(width, height, x=u, y=v):
    lattice = rng.normal(size=(height, width)).astype('f')
    return map_coordinates(lattice, [height*y, width*x], mode='grid-wrap')


def split(n):
    return np.abs((n + .5) % 1 - .5)


def slip(n):
    return ((n % 1) - .5) * (split(n) * 13).clip(0, 1)


# Broken faces. Vertical cleavage varies with bedding depth, so cracks
# merge and stop. A second slanted set breaks the broad faces into scales.
grain = noise(196, 216)*.005 + noise(511, 339)*.002
drift = noise(4, 3)*.022 + noise(13, 11)*.007 + noise(35, 22)*.0023
x = u + drift + noise(18, 35)*.002 + grain*.24
y = v + noise(4, 6)*.011 + noise(15, 26)*.004 + grain*.18
cross = x*10 + y*3 + .27*noise(6, 4)
bed = y*7 + noise(5, 5) * .33 + .25*slip(cross)
fault = x*19 - y*4 + .35*noise(16, 5) + .38*slip(bed)
height = .28*slip(cross) - .45*slip(bed) + .23*slip(fault)
height += noise(14, 11, x, y)*.082 + noise(33, 23, x, y)*.031 + grain
height += .14 * np.minimum(1., np.minimum(split(fault)*14., split(bed)*26.))
height += .081 * np.minimum(1., split(cross)*28.)
height += .09 * slip(y*38 + x*2 + drift*9 + slip(fault)*.36)

normals = []
sky = np.zeros_like(height)
for radius, strength in [(1, .023), (3, .018), (8, .015), (18, .01)]:
    avg = gaussian_filter(height, radius, mode='wrap')
    sky += (avg - height).clip(0, .25)*strength*50
    normals.append(np.stack([np.roll(avg,-radius,i)-np.roll(avg,radius,i) for i in (1, 0)]))
dx, dy = np.mean(normals, axis=0)
rock = np.stack([1. - sky, .5 - np.tanh(4*dx)*.5, .5 - np.tanh(4*dy)*.5], axis=-1)
Image.fromarray((rock.clip(0, 1)*255).round().astype('uint8')).save(
    Path(__file__).resolve().parents[2] / 'assets/frontier/shale.png')
