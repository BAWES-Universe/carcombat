"""Alternate silhouette kits on the common hero chassis, generated with Blender 4.3.
At the project root run this for each of raider, scrap, desert, police and toxic:
blender -b --factory-startup -P tools/blender/build_hero_car.py -- assets/models/car_hero raider
Only the named body changes. All wheel, exhaust and gameplay anchor coordinates are shared.
"""
import bpy
import math


def build(style, car):
    parts = car['parts']
    paint, trim, metal, glass, head, tail, rim, chrome, rubber, plate = (
        car[k] for k in ('PAINT', 'TRIM', 'GUN', 'GLASS', 'HEAD', 'TAIL', 'RIM', 'CHROME', 'RUBBER', 'ARMOR')
    )
    accent = car['mat']('Livery', (0.94, 0.6, 0.2), 0.3, 0.28)
    glow = car['mat']('Beacon', (0.08, 0.82, 0.92), emit=(0.08, 0.82, 0.92))

    def box(at, size, material, bevel=0.01, pitch=0, roll=0, yaw=0):
        rotation = tuple(map(math.radians, (pitch, roll, yaw)))
        parts.append(car['box']('Kit', size, at, material, bevel=bevel, rot=rotation))

    def drum(at, radius, depth, material, axis='Y', segments=12):
        opts = {'axis': axis, 'verts': segments}
        if axis == 'Z':
            opts['rot'] = (0, 0, 0)
        parts.append(car['cyl']('Drum', radius, depth, at, material, **opts))

    def rail(*points, material=metal, radius=0.04):
        parts.extend(car['tube']('TubeKit', points, radius, material, 8))

    def delete(names):
        for obj in list(parts):
            if obj.name.split('.')[0].split('_')[0] in names:
                parts.remove(obj)
                bpy.data.objects.remove(obj, do_unlink=True)

    # The wing, spare and rack provide the hero's silhouette. Each sibling
    # has different equipment visible both head-on and from the chase camera.
    delete({'Wing', 'WingEnd', 'WingStrut', 'Spare', 'SpareHub', 'Strap', 'Spike'})
    if style != 'scrap':
        delete({'BullBar', 'RamPlate', 'Blower', 'BlowerBase', 'BlowerRib', 'Scoop', 'ScoopMouth'})
    if style in ('raider', 'police', 'toxic'):
        delete({'Cage'})
    if style == 'raider':
        # Circuit car. Vented fastback, slotted rear diffuser and twin-plane aero.
        box((0, 2.22, -0.17), (1.97, 0.47, 0.065), accent)
        box((0, 2.23, -0.078), (1.81, 0.12, 0.12), metal)
        box((0, -1.98, 1.09), (2.12, 0.37, 0.066), paint, pitch=-10)
        box((0, -2.14, 1.22), (2.11, 0.18, 0.045), accent, pitch=-23)
        for k in range(8):
            box((0, -0.53 - k * 0.115, 1.01 - k * 0.064), (1.16 + k * 0.055, 0.16, 0.036),
                metal, pitch=13)
        for side in (-1, 1):
            box((0.62 * side, -1.84, 0.81), (0.055, 0.18, 0.67), metal, pitch=21)
            box((1.05 * side, -2.06, 1.13), (0.062, 0.56, 0.32), accent, 0.025, -13)
            box((side, -0.02, -0.225), (0.19, 1.69, 0.079), accent)
            for k in range(5):
                box((side * 0.47, 0.97 + k * 0.14, 0.573 - 0.018 * k), (0.345, 0.103, 0.04), trim, pitch=9)
            for k in range(3):
                box((side * (0.085 + k * 0.18), -2.25, -0.19), (0.03, 0.50, 0.19), metal, pitch=-11)
        box((0, -2.25, 0.35), (1.44, 0.024, 0.03), tail)
    elif style == 'scrap':
        # Port recovery truck. Broad jaw, folded hoist and coiled tow drum.
        box((0, -0.80, 0.87), (1.34, 0.9, 0.75), paint, 0.09)
        box((0, -1.25, 0.95), (1.10, 0.035, 0.29), glass)
        box((0, -1.85, 0.79), (1.78, 0.16, 0.14), accent)
        box((0, 2.56, 0.07), (1.95, 0.14, 0.56), plate, 0.035, -16)
        for side in (-1, 1):
            x = side * 0.79
            box((x, -1.8, 0.7), (0.25, 1.0, 0.38), metal, 0.03)
            box((x, -1.95, 0.78), (0.26, 0.55, 0.087), accent)
            box((side * 0.39, -1.9, 1.10), (0.14, 1.19, 0.16), accent, pitch=31)
            drum((x, -0.83, 1.07), 0.098, 1.17, metal, 'Z')
            drum((x, -0.83, 1.58), 0.108, 0.11, chrome, 'Z')
            drum((x, -0.83, 1.66), 0.077, 0.012, trim, 'Z')
            rail((x, -1.15, 1.22), (side * 0.38, -2.22, 0.92), radius=0.032)
            for j in range(3):
                box((side * (0.19 + j * 0.27), 2.65, 0.056), (0.115, 0.025, 0.52), accent, 0, -16, side * 20)
        drum((0, -2.33, 0.87), 0.17, 0.76, trim, 'X')
        for k in range(8):
            drum((-0.25 + k * 0.07, -2.33, 0.87), 0.175, 0.029, chrome, 'X')
        box((0, -2.43, 0.53), (0.14, 0.12, 0.22), tail)
        box((0, -0.72, 1.31), (1.18, 0.13, 0.08), glow)
    elif style == 'desert':
        # Rally raid. Exposed tubular space frame and two vertically slung spares.
        box((0, -1.79, 0.65), (1.55, 0.77, 0.20), trim, 0.06)
        box((0, 1.1, 0.52), (0.62, 0.83, 0.12), paint, 0.045, -6)
        box((0, 1.53, 0.51), (0.46, 0.06, 0.063), trim)
        rail((-0.89, 2.0, -0.22), (-0.87, 2.27, 0.27), (0.87, 2.27, 0.27), (0.89, 2.0, -0.22))
        for side in (-1, 1):
            x = side * 0.375
            drum((x, -1.85, 0.96), 0.36, 0.25, rubber, segments=21)
            drum((x, -1.87, 0.96), 0.224, 0.25, accent, segments=16)
            drum((x, -1.89, 0.96), 0.148, 0.25, trim)
            drum((x, -1.90, 0.96), 0.093, 0.26, metal)
            box((x, -2.03, 0.97), (0.052, 0.039, 0.78), chrome, roll=side * 29)
            rail((side * 0.86, 0.63, 0.47), (side * 0.62, 0.05, 1.06),
                 (side * 0.66, -1.07, 1.25), (side * 0.83, -1.95, 0.55), material=accent)
            box((side * 1.0, -1.91, -0.16), (0.27, 0.038, 0.31), trim, pitch=9)
            for j in range(2):
                drum((side * (0.14 + j * 0.29), 2.25, 0.37), 0.141, 0.23, metal, segments=16)
                drum((side * (0.14 + j * 0.29), 2.369, 0.37), 0.114, 0.03, head, segments=16)
        rail((0.64, -1.14, 1.16), (0.79, -1.32, 1.97), radius=0.013)
        box((0.80, -1.44, 1.91), (0.03, 0.27, 0.14), accent, pitch=8)
    elif style == 'police':
        # Closed pursuit wagon, long canopy and split ice-blue roof beacon.
        box((0, -1.10, 0.78), (1.46, 1.57, 0.56), glass, 0.15)
        box((0, -1.07, 1.04), (1.34, 1.47, 0.078), accent, 0.035)
        box((0, -1.05, 1.16), (1.49, 0.225, 0.092), metal, 0.027)
        box((0, 2.23, 0.01), (1.72, 0.22, 0.075), metal)
        box((0, 2.30, 0.29), (1.02, 0.08, 0.05), metal)
        for side in (-1, 1):
            box((side * 0.405, -1.05, 1.22), (0.62, 0.185, 0.107), glow if side > 0 else head, 0.029)
            box((side * 0.68, -1.015, 0.78), (0.12, 0.093, 0.56), accent, pitch=7)
            box((side * 0.67, -1.75, 0.78), (0.117, 0.15, 0.51), paint, pitch=11)
            box((side * 0.417, 2.27, 0.153), (0.07, 0.21, 0.43), metal, 0.025)
            box((side * 0.43, -1.894, 0.95), (0.23, 0.02, 0.041), glow)
            for k in range(3):
                box((side * 0.73, -1.19 - k * 0.16, 0.77), (0.045, 0.072, 0.39), trim, pitch=21)
    elif style == 'toxic':
        # Twin recovery tanks, baffled cap and glowing inspection windows.
        box((0, -1.49, 0.63), (1.64, 1.15, 0.29), trim, 0.05)
        box((0, 2.23, -0.12), (1.74, 0.23, 0.12), metal, 0.025)
        for side in (-1, 1):
            x = side * 0.47
            drum((x, -1.47, 0.93), 0.325, 1.24, accent, segments=16)
            for y in (-0.92, -1.30, -1.79, -2.09):
                drum((x, y, 0.93), 0.337, 0.072, metal, segments=16)
            drum((x, -2.145, 0.93), 0.216, 0.058, glow, segments=16)
            drum((x, -2.173, 0.93), 0.148, 0.081, trim, segments=12)
            drum((x, -2.208, 0.93), 0.062, 0.048, chrome, segments=10)
            rail((x, -1.0, 1.19), (x, -1.0, 1.36), (x * 0.52, -1.43, 1.37),
                 (x * 0.52, -2.08, 1.07), material=chrome, radius=0.034)
            for k in range(4):
                drum((side * (0.34 - k * 0.029), 0.95 + k * 0.19, 0.57), 0.064, 0.33, metal, 'Z')
                drum((side * (0.34 - k * 0.029), 0.95 + k * 0.19, 0.736), 0.041, 0.015, glow, 'Z')
    else:
        raise ValueError('Unknown variant: ' + style)
