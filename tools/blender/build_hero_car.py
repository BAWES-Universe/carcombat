# Procedural hero car for Junkyard Heat. Run headless:
#   blender -b --factory-startup -P tools/blender/build_hero_car.py -- <out_dir>
# Produces <out_dir>/car_hero_body.glb and <out_dir>/car_hero_wheel.glb.
# Blender axes: X right, Y forward, Z up (glTF export maps +Y -> Godot -Z = car forward).
# Godot materials are swapped by name at runtime (Paint, Trim, Chrome, Rubber, Rim, Glass,
# LightHead, LightTail, Gunmetal, Armor), so the colours here are only a fallback.
import bpy, bmesh, math, sys, os
from mathutils import Vector, Matrix

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = argv[0] if argv else "/tmp"

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene

MATS = {}
def mat(name, color, metal=0.0, rough=0.5, emit=None):
    if name in MATS:
        return MATS[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1.0)
    b.inputs["Metallic"].default_value = metal
    b.inputs["Roughness"].default_value = rough
    if emit:
        b.inputs["Emission Color"].default_value = (*emit, 1.0)
        b.inputs["Emission Strength"].default_value = 4.0
    MATS[name] = m
    return m

PAINT = mat("Paint", (0.55, 0.12, 0.05), 0.3, 0.45)
TRIM = mat("Trim", (0.05, 0.05, 0.055), 0.2, 0.7)
CHROME = mat("Chrome", (0.9, 0.9, 0.9), 1.0, 0.15)
RUBBER = mat("Rubber", (0.03, 0.03, 0.03), 0.0, 0.9)
RIM = mat("Rim", (0.35, 0.35, 0.36), 0.9, 0.35)
GLASS = mat("Glass", (0.02, 0.025, 0.03), 0.4, 0.08)
HEAD = mat("LightHead", (1.0, 0.95, 0.8), 0.0, 0.2, (1.0, 0.92, 0.75))
TAIL = mat("LightTail", (0.8, 0.02, 0.01), 0.0, 0.3, (1.0, 0.05, 0.02))
GUN = mat("Gunmetal", (0.12, 0.12, 0.13), 0.85, 0.4)
ARMOR = mat("Armor", (0.3, 0.27, 0.24), 0.8, 0.6)

def new_obj(name, bm, material):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    scene.collection.objects.link(ob)
    me.materials.append(material)
    return ob

def apply_mods(ob):
    bpy.context.view_layer.objects.active = ob
    for o in bpy.context.selected_objects:
        o.select_set(False)
    ob.select_set(True)
    for m in list(ob.modifiers):
        bpy.ops.object.modifier_apply(modifier=m.name)

def shade_smooth(ob, angle=40):
    for p in ob.data.polygons:
        p.use_smooth = True
    try:
        bpy.context.view_layer.objects.active = ob
        bpy.ops.object.shade_smooth_by_angle(angle=math.radians(angle))
    except Exception:
        pass

def loft(name, stations, ring_fn, material, cap=True):
    """stations: list of params; ring_fn(params) -> list of (x,y,z) for one closed ring."""
    bm = bmesh.new()
    rings = []
    for s in stations:
        rings.append([bm.verts.new(p) for p in ring_fn(s)])
    n = len(rings[0])
    for a, b in zip(rings[:-1], rings[1:]):
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new((a[i], a[j], b[j], b[i]))
    if cap:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return new_obj(name, bm, material)

def box(name, size, loc, material, bevel=0.0, rot=(0, 0, 0), segs=1):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=size, verts=bm.verts)
    ob = new_obj(name, bm, material)
    ob.location = loc
    ob.rotation_euler = rot
    if bevel > 0:
        md = ob.modifiers.new("bev", "BEVEL")
        md.width = bevel
        md.segments = segs
        md.limit_method = "ANGLE"
    return ob

def cyl(name, r, depth, loc, material, axis="X", verts=10, r2=None, rot=None):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=verts,
                          radius1=r, radius2=r if r2 is None else r2, depth=depth)
    ob = new_obj(name, bm, material)
    ob.location = loc
    if rot is not None:
        ob.rotation_euler = rot
    elif axis == "X":
        ob.rotation_euler = (0, math.pi / 2, 0)
    elif axis == "Y":
        ob.rotation_euler = (math.pi / 2, 0, 0)
    shade_smooth(ob)
    return ob

def tube(name, pts, r, material, verts=7):
    """Chain of cylinders between points (roll cage / bull bar)."""
    parts = []
    for a, b in zip(pts[:-1], pts[1:]):
        a, b = Vector(a), Vector(b)
        d = b - a
        ob = cyl(name, r, d.length, (a + b) / 2, material, verts=verts, rot=(0, 0, 0))
        ob.rotation_mode = "QUATERNION"
        ob.rotation_quaternion = Vector((0, 0, 1)).rotation_difference(d.normalized())
        parts.append(ob)
        # joint sphere
        bm = bmesh.new()
        bmesh.ops.create_uvsphere(bm, u_segments=6, v_segments=4, radius=r * 1.05)
        j = new_obj(name + "_j", bm, material)
        j.location = b
        shade_smooth(j)
        parts.append(j)
    return parts

# ---------------------------------------------------------------- body shell
WHEEL_Z = -0.16
FRONT_Y, REAR_Y = 1.38, -1.42
# (y, half_width, bottom_z, top_z, crown)
ST = [
    (-2.24, 0.80, -0.14, 0.34, 0.00),
    (-2.16, 0.92, -0.24, 0.47, 0.01),
    (-1.90, 0.97, -0.26, 0.52, 0.02),
    (-1.20, 0.99, -0.27, 0.54, 0.02),
    (-0.60, 0.98, -0.27, 0.56, 0.02),
    (0.30, 0.97, -0.27, 0.56, 0.03),
    (1.00, 0.97, -0.27, 0.52, 0.04),
    (1.70, 0.95, -0.26, 0.45, 0.03),
    (2.08, 0.90, -0.24, 0.36, 0.02),
    (2.22, 0.82, -0.14, 0.24, 0.00),
]
def body_ring(s):
    y, w, zb, zt, cr = s
    belt = zt - 0.07
    half = [
        (w - 0.10, zb), (w, zb + 0.10), (w + 0.02, (zb + belt) * 0.5),
        (w, belt), (w - 0.10, zt), (w * 0.45, zt + cr * 0.8),
    ]
    pts = [(0.0, y, zb - 0.01)]
    pts += [(x, y, z) for x, z in half]
    pts += [(0.0, y, zt + cr)]
    pts += [(-x, y, z) for x, z in reversed(half)]
    return pts
body = loft("Body", ST, body_ring, PAINT)
# Crease the shoulder line, rocker and the nose/tail caps so subdivision keeps a hard
# character line instead of a soap-bar blob.
ring_n = len(body_ring(ST[0]))
crease_idx = {2, 4, 5, ring_n - 2, ring_n - 4, ring_n - 5}
cl = body.data.attributes.new("crease_edge", "FLOAT", "EDGE")
for e in body.data.edges:
    a, b = e.vertices
    ra, ia = divmod(a, ring_n)
    rb, ib = divmod(b, ring_n)
    if ia == ib and ia in crease_idx:
        cl.data[e.index].value = 0.85
    elif ra == rb and ra in (0, len(ST) - 1):
        cl.data[e.index].value = 0.6
sub = body.modifiers.new("sub", "SUBSURF"); sub.levels = 2; sub.render_levels = 2
apply_mods(body)
# wheel arches: boolean out a cylinder per axle
for i, y in enumerate((FRONT_Y, REAR_Y)):
    c = cyl("cut%d" % i, 0.50, 3.0, (0, y, WHEEL_Z + 0.02), TRIM, verts=24)
    md = body.modifiers.new("arch%d" % i, "BOOLEAN"); md.object = c; md.operation = "DIFFERENCE"
    md.solver = "EXACT"
    apply_mods(body)
    bpy.data.objects.remove(c)
# Budget: issue #1 allows ~+10k tris for the whole car, so thin the smooth shell.
dec = body.modifiers.new("dec", "DECIMATE"); dec.ratio = 0.5
apply_mods(body)
shade_smooth(body, 35)

parts = [body]
# chassis tub hides the see-through gap between the wheel wells
parts.append(box("Tub", (1.24, 3.9, 0.36), (0, 0, -0.08), TRIM))
# wheel-well liners (half tubes) + fender flares
def arch(name, y, r_in, r_out, x0, x1, material, segs=12):
    bm = bmesh.new()
    rings = []
    for k in range(segs + 1):
        a = math.pi * k / segs
        ca, sa = math.cos(a), math.sin(a)
        ring = []
        for (x, r) in ((x0, r_in), (x1, r_in), (x1, r_out), (x0, r_out)):
            ring.append(bm.verts.new((x, y + ca * r, WHEEL_Z + 0.02 + sa * r)))
        rings.append(ring)
    for a, b in zip(rings[:-1], rings[1:]):
        for i in range(4):
            j = (i + 1) % 4
            bm.faces.new((a[i], a[j], b[j], b[i]))
    bm.faces.new(rings[0]); bm.faces.new(list(reversed(rings[-1])))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return new_obj(name, bm, material)
for y in (FRONT_Y, REAR_Y):
    for sx in (-1, 1):
        x0, x1 = (0.60, 0.97) if sx > 0 else (-0.97, -0.60)
        parts.append(arch("Liner", y, 0.49, 0.52, x0, x1, TRIM))
        fx0, fx1 = (0.95, 1.08) if sx > 0 else (-1.08, -0.95)
        fl = arch("Flare", y, 0.50, 0.60, fx0, fx1, TRIM, 14)
        parts.append(fl)
        # bolts on the flare
        for k in range(1, 6):
            a = math.pi * k / 6
            parts.append(cyl("Bolt", 0.022, 0.03, (1.085 * sx, y + math.cos(a) * 0.555,
                         WHEEL_Z + 0.02 + math.sin(a) * 0.555), CHROME, verts=5))

# ---------------------------------------------------------------- greenhouse
GS = [
    (-1.00, 0.84, 0.50, 0.53),
    (-0.42, 0.72, 0.50, 1.00),
    (0.06, 0.72, 0.50, 1.01),
    (0.66, 0.86, 0.50, 0.52),
]
def glass_ring(s):
    y, w, zb, zt = s
    half = [(w, zb), (w - 0.10, zt - 0.03), (w - 0.18, zt)]
    pts = [(x, y, z) for x, z in half] + [(0, y, zt + 0.01)] + [(-x, y, z) for x, z in reversed(half)]
    return pts
gh = loft("Glass", GS, glass_ring, GLASS)
gs = gh.modifiers.new("sub", "SUBSURF"); gs.levels = 1
apply_mods(gh); shade_smooth(gh, 50)
parts.append(gh)
roof = box("Roof", (1.16, 0.60, 0.05), (0, -0.18, 1.02), PAINT, bevel=0.02)
parts.append(roof)
# A/C pillars as tubes over the glass edges (paint colour) and window armour bars
for sx in (-1, 1):
    parts += tube("Pillar", [(0.80 * sx, 0.60, 0.53), (0.58 * sx, 0.08, 1.00)], 0.035, PAINT)
    parts += tube("Pillar", [(0.58 * sx, -0.43, 1.00), (0.80 * sx, -0.98, 0.53)], 0.035, PAINT)
for k in range(3):
    t = (k + 1) / 4.0
    y = 0.62 + (0.08 - 0.62) * t
    z = 0.53 + (1.00 - 0.53) * t + 0.03
    w = 0.80 + (0.58 - 0.80) * t
    parts.append(cyl("ArmorBar", 0.018, w * 2.0, (0, y, z), ARMOR, verts=6))
# side window mesh plates (riveted armour)
for sx in (-1, 1):
    pl = box("SidePlate", (0.02, 0.62, 0.22), (0.735 * sx, -0.17, 0.72), ARMOR, bevel=0.01,
             rot=(0, -0.22 * sx, 0))
    parts.append(pl)

# ---------------------------------------------------------------- hood blower
parts.append(box("BlowerBase", (0.46, 0.62, 0.10), (0, 1.15, 0.58), CHROME, bevel=0.02))
parts.append(box("Blower", (0.38, 0.52, 0.16), (0, 1.15, 0.70), GUN, bevel=0.03))
for k in range(6):
    parts.append(box("BlowerRib", (0.40, 0.025, 0.17), (0, 0.93 + k * 0.088, 0.70), CHROME))
scoop = box("Scoop", (0.42, 0.30, 0.16), (0, 1.17, 0.86), CHROME, bevel=0.025)
parts.append(scoop)
parts.append(box("ScoopMouth", (0.36, 0.02, 0.11), (0, 1.325, 0.86), TRIM))

# ---------------------------------------------------------------- front: grille, lights, ram
parts.append(box("Grille", (1.30, 0.06, 0.20), (0, 2.215, 0.06), TRIM, bevel=0.01))
for k in range(5):
    parts.append(box("GrilleBar", (1.30, 0.03, 0.018), (0, 2.25, -0.02 + k * 0.04), CHROME))
for sx in (-1, 1):
    for k, x in enumerate((0.58, 0.77)):
        parts.append(cyl("HeadRing", 0.075, 0.05, (x * sx, 2.17, 0.17), CHROME, axis="Y", verts=14))
        parts.append(cyl("HeadLamp", 0.06, 0.06, (x * sx, 2.18, 0.17), HEAD, axis="Y", verts=14))
# bull bar + ram plate with spikes
bar_pts_l = [(-0.86, 2.20, -0.18), (-0.86, 2.48, -0.05), (-0.70, 2.52, 0.34)]
for sx in (-1, 1):
    parts += tube("BullBar", [(p[0] * sx, p[1], p[2]) for p in bar_pts_l], 0.045, GUN)
parts += tube("BullBar", [(-0.70, 2.52, 0.34), (0.70, 2.52, 0.34)], 0.045, GUN)
parts += tube("BullBar", [(-0.86, 2.48, -0.05), (0.86, 2.48, -0.05)], 0.05, GUN)
ram = box("RamPlate", (1.60, 0.06, 0.30), (0, 2.54, 0.10), ARMOR, bevel=0.015, rot=(math.radians(-14), 0, 0))
parts.append(ram)
for x in (-0.55, 0.0, 0.55):
    parts.append(cyl("Spike", 0.07, 0.30, (x, 2.70, 0.08), CHROME, verts=10, r2=0.0,
                     rot=(math.radians(-90), 0, 0)))

# ---------------------------------------------------------------- rear: lights, exhaust, spare
parts.append(box("RearPanel", (1.40, 0.04, 0.16), (0, -2.235, 0.22), TRIM, bevel=0.01))
for sx in (-1, 1):
    parts.append(box("TailLamp", (0.44, 0.03, 0.08), (0.55 * sx, -2.255, 0.24), TAIL, bevel=0.01))
    for k in (0, 1):
        parts.append(cyl("Exhaust", 0.055, 0.40, ((0.38 + k * 0.14) * sx, -2.28, -0.20), CHROME,
                         axis="Y", verts=12))
        parts.append(cyl("ExhaustHole", 0.042, 0.02, ((0.38 + k * 0.14) * sx, -2.48, -0.20), TRIM,
                         axis="Y", verts=12))
parts.append(box("RearBumper", (1.70, 0.18, 0.14), (0, -2.30, -0.08), GUN, bevel=0.03))
# spare tyre strapped to the deck
spare = cyl("Spare", 0.30, 0.16, (0, -1.62, 0.60), RUBBER, rot=(0, 0, 0), verts=18)
parts.append(spare)
parts.append(cyl("SpareHub", 0.17, 0.17, (0, -1.62, 0.61), RIM, rot=(0, 0, 0), verts=12))
parts.append(box("Strap", (0.06, 0.64, 0.17), (0, -1.62, 0.61), TRIM))
# roll cage hoop behind cabin
for sx in (-1, 1):
    parts += tube("Cage", [(0.74 * sx, -1.05, 0.52), (0.62 * sx, -1.05, 1.08), (0.0, -1.05, 1.10)], 0.04, GUN)
    parts += tube("Cage", [(0.62 * sx, -1.05, 1.08), (0.70 * sx, -1.95, 0.53)], 0.035, GUN)
# rear wing on struts
parts.append(box("Wing", (1.70, 0.34, 0.035), (0, -2.02, 0.92), PAINT, bevel=0.012,
                 rot=(math.radians(8), 0, 0)))
for sx in (-1, 1):
    parts.append(box("WingEnd", (0.03, 0.40, 0.16), (0.86 * sx, -2.03, 0.90), TRIM, bevel=0.008))
    parts.append(box("WingStrut", (0.04, 0.10, 0.36), (0.46 * sx, -2.0, 0.72), GUN))

# ---------------------------------------------------------------- weapons
# roof turret: ring + twin MG
parts.append(cyl("TurretRing", 0.30, 0.08, (0, -0.12, 1.08), GUN, rot=(0, 0, 0), verts=20))
parts.append(box("TurretBody", (0.44, 0.52, 0.20), (0, -0.05, 1.21), GUN, bevel=0.03))
parts.append(box("TurretShield", (0.62, 0.06, 0.26), (0, 0.24, 1.25), ARMOR, bevel=0.015,
                 rot=(math.radians(-12), 0, 0)))
for sx in (-1, 1):
    x = 0.12 * sx
    parts.append(cyl("MGJacket", 0.045, 0.55, (x, 0.48, 1.23), TRIM, axis="Y", verts=10))
    parts.append(cyl("MGBarrel", 0.022, 0.30, (x, 0.88, 1.23), GUN, axis="Y", verts=8))
    parts.append(cyl("MGFlash", 0.035, 0.08, (x, 1.04, 1.23), GUN, axis="Y", verts=8))
    parts.append(box("AmmoBox", (0.12, 0.20, 0.14), (0.30 * sx, -0.05, 1.21), ARMOR, bevel=0.01))
# side rocket pods on stubs, flanking the cabin
for sx in (-1, 1):
    x = 0.98 * sx
    parts.append(box("PodArm", (0.22, 0.10, 0.05), (0.88 * sx, -0.20, 0.60), GUN))
    parts.append(box("Pod", (0.26, 0.70, 0.24), (x, -0.15, 0.72), PAINT, bevel=0.03))
    parts.append(cyl("PodNose", 0.13, 0.12, (x, 0.24, 0.72), GUN, axis="Y", verts=12, r2=0.10))
    for ix in (-1, 1):
        for iz in (-1, 1):
            parts.append(cyl("Tube", 0.042, 0.04, (x + ix * 0.06, 0.30, 0.72 + iz * 0.055),
                             TRIM, axis="Y", verts=8))
            parts.append(cyl("RocketTip", 0.03, 0.06, (x + ix * 0.06, 0.29, 0.72 + iz * 0.055),
                             TAIL, axis="Y", verts=8, r2=0.0, rot=(-math.pi / 2, 0, 0)))
# roof light bar
parts.append(box("LightBar", (0.90, 0.07, 0.07), (0, 0.15, 1.085), GUN, bevel=0.01))
for k in range(4):
    parts.append(cyl("BarLamp", 0.03, 0.02, (-0.33 + k * 0.22, 0.19, 1.085), HEAD, axis="Y", verts=10))
# side exhaust stacks (zoomies) and rivets along the rocker
for sx in (-1, 1):
    parts.append(box("Rocker", (0.06, 1.70, 0.10), (1.00 * sx, -0.02, -0.14), GUN, bevel=0.015))
    for k in range(3):
        y = 0.55 - k * 0.12
        parts.append(cyl("Zoomie", 0.035, 0.30, (1.0 * sx, y, -0.02), CHROME, verts=8,
                         rot=(math.radians(30), math.radians(70) * sx, 0)))

# markers (empties) the game can use for muzzles / pods
def empty(name, loc):
    e = bpy.data.objects.new(name, None)
    e.location = loc
    scene.collection.objects.link(e)
for sx, side in ((-1, "L"), (1, "R")):
    empty("Muzzle_MG_" + side, (0.12 * sx, 1.08, 1.23))
    empty("Muzzle_Rocket_" + side, (0.98 * sx, 0.36, 0.72))
empty("Exhaust_L", (-0.45, -2.5, -0.20))
empty("Exhaust_R", (0.45, -2.5, -0.20))

# Optional alternate body kits keep the same anchor points and wheel mesh.
style = argv[1] if len(argv) > 1 else "hero"
if style != "hero":
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    import crown_bodykits
    crown_bodykits.build(style, globals())

# ---------------------------------------------------------------- join + export body
from collections import Counter
cnt = Counter()
for ob in parts:
    if ob.name not in bpy.data.objects:
        continue
    if ob.modifiers:
        apply_mods(ob)
    cnt[ob.name.split(".")[0].split("_")[0]] += sum(len(p.vertices) - 2 for p in ob.data.polygons)
print("PART_TRIS", cnt.most_common(12))
bpy.ops.object.select_all(action="DESELECT")
meshes = [o for o in scene.objects if o.type == "MESH"]
for o in meshes:
    o.select_set(True)
    if o.rotation_mode == "QUATERNION":
        pass
bpy.context.view_layer.objects.active = body
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
bpy.ops.object.join()
body.name = "CarBody"
tris = sum(len(p.vertices) - 2 for p in body.data.polygons)
print("BODY_TRIS", tris)
bpy.ops.object.select_all(action="SELECT")
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, f"car_{style}_body.glb"), export_format="GLB",
                          use_selection=True, export_apply=True, export_yup=True)

if style != "hero":
    print("EXPORTED_BODY", style)
    sys.exit(0)

# ---------------------------------------------------------------- wheel (one, instanced x4)
for o in list(scene.objects):
    bpy.data.objects.remove(o)
R, W = 0.38, 0.30
SEG = 18
bm = bmesh.new()
# lathe profile in (radial, axial) for the tyre, x is the axle
prof = [(0.25, -W/2), (0.31, -W/2 - 0.005), (R - 0.03, -W/2), (R, -W/2 + 0.04),
        (R, W/2 - 0.04), (R - 0.03, W/2), (0.31, W/2 + 0.005), (0.25, W/2)]
rings = []
for k in range(SEG):
    a = 2 * math.pi * k / SEG
    rings.append([bm.verts.new((ax, math.cos(a) * r, math.sin(a) * r)) for r, ax in prof])
tread_faces = []
for k in range(SEG):
    a, b = rings[k], rings[(k + 1) % SEG]
    for i in range(len(prof) - 1):
        f = bm.faces.new((a[i], a[i + 1], b[i + 1], b[i]))
        if i == 3 and k % 2 == 0:
            tread_faces.append(f)
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
# chunky off-road tread blocks
for f in tread_faces:
    r = bmesh.ops.extrude_discrete_faces(bm, faces=[f])
    nf = r["faces"][0]
    n = nf.normal.copy()
    bmesh.ops.translate(bm, vec=n * 0.022, verts=nf.verts)
tyre = new_obj("Tyre", bm, RUBBER)
shade_smooth(tyre, 30)
# rim: dished disc + 6 spokes + hub + lug nuts (both faces identical so one mesh serves both sides)
rim = cyl("Rim", 0.25, W - 0.02, (0, 0, 0), RIM, axis="X", verts=SEG)
dish = cyl("Dish", 0.20, W + 0.01, (0, 0, 0), GUN, axis="X", verts=SEG)
hub = cyl("Hub", 0.075, W + 0.06, (0, 0, 0), CHROME, axis="X", verts=12)
spokes = []
for k in range(6):
    a = 2 * math.pi * k / 6
    for sx in (-1, 1):
        sp = box("Spoke", (0.02, 0.045, 0.2), (sx * (W / 2 + 0.008), math.cos(a) * 0.12, math.sin(a) * 0.12),
                 RIM, rot=(a - math.pi / 2, 0, 0))
        spokes.append(sp)
        nut = cyl("Lug", 0.014, 0.03, (sx * (W / 2 + 0.02), math.cos(a + 0.5) * 0.10, math.sin(a + 0.5) * 0.10),
                  CHROME, axis="X", verts=6)
        spokes.append(nut)
objs = [tyre, rim, dish, hub] + spokes
for o in objs:
    if o.modifiers:
        apply_mods(o)
bpy.ops.object.select_all(action="DESELECT")
for o in objs:
    o.select_set(True)
bpy.context.view_layer.objects.active = tyre
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
bpy.ops.object.join()
tyre.name = "Wheel"
print("WHEEL_TRIS", sum(len(p.vertices) - 2 for p in tyre.data.polygons))
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "car_hero_wheel.glb"), export_format="GLB",
                          use_selection=True, export_apply=True, export_yup=True)
print("EXPORT_DONE", OUT)
