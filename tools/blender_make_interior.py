"""Snow Rally driver interior generator (own model, fictional SUV).

Run headless:
  blender -b --python tools/blender_make_interior.py -- \
      --out assets/models/interior.glb --render /tmp/interior.png

Coordinates: built in Blender (x right, y back, z up) so glTF export
lands in Godot car-local space with front = +Z, matching main.gd
(dash z~0.78, seats x +-0.48, roof y~2.0). Driver sits at x=-0.48
(right-hand drive, Pakistan). The steering wheel is one object named
SteeringWheel with its origin at the hub centre so Godot can rotate
it around local Z with steer input. Render-only helpers (snow plane,
lights, camera) are excluded from the export.
"""
import bpy
import math
import os
import sys
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = argv[argv.index("--out") + 1] if "--out" in argv else "assets/models/interior.glb"
RENDER = argv[argv.index("--render") + 1] if "--render" in argv else ""

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene

MATS = {}


def mat(name, color, rough=0.85, metallic=0.0, emission=None, e_strength=1.0):
    if name in MATS:
        return MATS[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metallic
    if emission:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        bsdf.inputs["Emission Strength"].default_value = e_strength
    MATS[name] = m
    return m


CHARCOAL = mat("charcoal", (0.016, 0.017, 0.019), 0.82)
SOFT = mat("dash_soft", (0.028, 0.029, 0.033), 0.92)
LEATHER = mat("seat_leather", (0.045, 0.032, 0.024), 0.72)
LEATHER2 = mat("seat_insert", (0.075, 0.052, 0.036), 0.78)
STITCH = mat("stitch_tan", (0.55, 0.38, 0.20), 0.8)
CHROME = mat("chrome", (0.75, 0.77, 0.79), 0.18, 1.0)
BLACK = mat("black_trim", (0.02, 0.02, 0.022), 0.6)
CARPET = mat("carpet", (0.012, 0.012, 0.014), 0.98)
SCREEN = mat("screen", (0.01, 0.04, 0.055), 0.25, 0.0, (0.02, 0.10, 0.13), 0.7)
DIAL = mat("dial_glow", (0.02, 0.03, 0.04), 0.4, 0.0, (0.55, 0.68, 0.82), 1.15)
AMBER = mat("amber_glow", (0.05, 0.02, 0.0), 0.4, 0.0, (1.0, 0.55, 0.12), 2.0)
MIRROR = mat("mirror", (0.55, 0.62, 0.68), 0.05, 1.0)

interior = bpy.data.collections.new("Interior")
scene.collection.children.link(interior)
helpers = bpy.data.collections.new("RenderOnly")
scene.collection.children.link(helpers)


def finish(obj, material, collection=interior, bevel=0.0, smooth=False):
    if material:
        obj.data.materials.append(material)
    if bevel > 0:
        mod = obj.modifiers.new("bev", "BEVEL")
        mod.width = bevel
        mod.segments = 2
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.modifier_apply(modifier=mod.name)
    if smooth:
        for p in obj.data.polygons:
            p.use_smooth = True
    for c in list(obj.users_collection):
        c.objects.unlink(obj)
    collection.objects.link(obj)
    return obj


def box(name, loc, dims, material, rot=(0, 0, 0), bevel=0.02):
    """loc/dims in Godot car space (x, y_up, z_front); converted here."""
    bpy.ops.mesh.primitive_cube_add(location=(loc[0], -loc[2], loc[1]))
    o = bpy.context.active_object
    o.name = name
    o.dimensions = (dims[0], dims[2], dims[1])
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    # Godot rot x (pitch about x) flips sign in Blender; rot z -> rot y.
    o.rotation_euler = (-rot[0], rot[2], -rot[1])
    return finish(o, material, bevel=min(bevel, min(dims) * 0.45))


def cyl(name, loc, radius, depth, material, rot=(0, 0, 0), verts=24):
    bpy.ops.mesh.primitive_cylinder_add(
        vertices=verts, radius=radius, depth=depth,
        location=(loc[0], -loc[2], loc[1]))
    o = bpy.context.active_object
    o.name = name
    o.rotation_euler = (math.pi / 2 - rot[0], rot[2], -rot[1])
    return finish(o, material, smooth=True)


def torus(name, loc, major, minor, material, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_torus_add(
        major_radius=major, minor_radius=minor, major_segments=36,
        minor_segments=10, location=(loc[0], -loc[2], loc[1]))
    o = bpy.context.active_object
    o.name = name
    o.rotation_euler = (math.pi / 2 - rot[0], rot[2], -rot[1])
    return finish(o, material, smooth=True)


def sphere(name, loc, scale, material):
    bpy.ops.mesh.primitive_uv_sphere_add(
        segments=20, ring_count=12, location=(loc[0], -loc[2], loc[1]))
    o = bpy.context.active_object
    o.name = name
    o.scale = (scale[0], scale[2], scale[1])
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return finish(o, material, smooth=True)


# --- floor, headliner, pillars -------------------------------------------
box("Floor", (0, 0.42, -0.1), (1.86, 0.08, 2.5), CARPET, bevel=0.03)
box("Headliner", (0, 2.0, -0.55), (1.8, 0.07, 2.6), SOFT, bevel=0.03)
for sx in (-1, 1):
    # A-pillar raked with the windshield, B-pillar, door card + trim.
    box("APillar", (sx * 0.94, 1.62, 0.78), (0.055, 0.85, 0.09), SOFT,
        rot=(0.62, 0, sx * 0.10), bevel=0.035)
    box("BPillar", (sx * 0.92, 1.55, -0.28), (0.08, 0.95, 0.12), SOFT, bevel=0.03)
    box("DoorCard", (sx * 0.93, 0.95, 0.05), (0.07, 0.78, 1.55), CHARCOAL, bevel=0.03)
    box("DoorArmrest", (sx * 0.87, 1.02, 0.02), (0.13, 0.09, 0.85), LEATHER, bevel=0.04)
    box("DoorHandle", (sx * 0.88, 1.22, -0.18), (0.05, 0.045, 0.30), CHROME, bevel=0.02)
    cyl("Speaker", (sx * 0.89, 0.68, 0.55), 0.11, 0.03, BLACK,
        rot=(0, 0, math.pi / 2))
    box("SunVisor", (sx * 0.46, 1.94, 0.60), (0.58, 0.025, 0.17), SOFT,
        rot=(0.35, 0, 0), bevel=0.015)

# --- dashboard -------------------------------------------------------------
box("DashMain", (0, 1.10, 0.80), (1.78, 0.36, 0.44), CHARCOAL, bevel=0.07)
box("DashTopPad", (0, 1.29, 0.82), (1.78, 0.09, 0.40), SOFT,
    rot=(0.10, 0, 0), bevel=0.045)
box("DashStitchLine", (0, 1.24, 0.60), (1.70, 0.018, 0.018), STITCH, bevel=0.008)
box("Glovebox", (0.52, 0.92, 0.60), (0.72, 0.30, 0.06), SOFT, bevel=0.03)
box("CenterStack", (0, 1.02, 0.62), (0.46, 0.62, 0.10), BLACK, bevel=0.04)
box("Screen", (0, 1.21, 0.565), (0.34, 0.20, 0.02), SCREEN, bevel=0.01)
# Screen UI bars (map route + readouts), emissive.
for i, (w, y) in enumerate([(0.30, 1.28), (0.22, 1.21), (0.26, 1.14)]):
    box("ScreenBar", (-0.02, y, 0.552), (w, 0.018, 0.006),
        AMBER if i == 0 else DIAL, bevel=0.003)
for i in range(3):  # climate knobs
    cyl("ClimateKnob", (-0.14 + i * 0.14, 0.90, 0.56), 0.038, 0.035, CHROME)
for sx in (-0.78, -0.30, 0.30, 0.78):  # vents with slats
    box("Vent", (sx, 1.22, 0.585), (0.20, 0.09, 0.03), BLACK, bevel=0.015)
    for j in range(3):
        box("VentSlat", (sx, 1.195 + j * 0.025, 0.568), (0.17, 0.008, 0.008),
            CHROME, bevel=0.003)
# Instrument cluster in front of driver (x=-0.48).
box("ClusterHood", (-0.48, 1.31, 0.70), (0.50, 0.06, 0.20), SOFT,
    rot=(0.18, 0, 0), bevel=0.03)
box("ClusterFace", (-0.48, 1.20, 0.60), (0.48, 0.22, 0.04), BLACK,
    rot=(-0.25, 0, 0), bevel=0.02)
for dx in (-0.12, 0.12):
    torus("DialRing", (-0.48 + dx, 1.21, 0.575), 0.072, 0.008, DIAL,
          rot=(-0.25, 0, 0))
    box("DialNeedle", (-0.48 + dx + 0.02, 1.23, 0.568), (0.008, 0.055, 0.006),
        AMBER, rot=(-0.25, 0, 0.7), bevel=0.002)
box("ClusterInfo", (-0.48, 1.13, 0.572), (0.14, 0.035, 0.008), SCREEN, bevel=0.004)

# --- steering wheel (single pivot object, hub origin) ----------------------
wheel_parts = []
wheel_parts.append(torus("WheelRim", (-0.48, 1.18, 0.40), 0.185, 0.027, LEATHER,
                         rot=(-0.42, 0, 0)))
wheel_parts.append(cyl("WheelHub", (-0.48, 1.18, 0.40), 0.062, 0.07, CHARCOAL,
                       rot=(-0.42, 0, 0)))
for ang in (math.pi / 2, math.pi / 2 + 2.35, math.pi / 2 - 2.35):
    # Spokes in the tilted wheel plane.
    cx = -0.48 + math.cos(ang) * 0.115
    cy = 1.18 + math.sin(ang) * 0.115 * math.cos(0.42)
    cz = 0.40 + math.sin(ang) * 0.115 * math.sin(0.42)
    wheel_parts.append(box("WheelSpoke", (cx, cy, cz), (0.17, 0.034, 0.032),
                           CHARCOAL, rot=(-0.42, 0, ang), bevel=0.018))
wheel_parts.append(cyl("WheelBadge", (-0.48, 1.185, 0.368), 0.028, 0.012,
                       CHROME, rot=(-0.42, 0, 0)))
bpy.ops.object.select_all(action="DESELECT")
for o in wheel_parts:
    o.select_set(True)
bpy.context.view_layer.objects.active = wheel_parts[0]
bpy.ops.object.join()
wheel = bpy.context.active_object
wheel.name = "SteeringWheel"
# Origin at hub centre, axes aligned to car space so Godot rotation.z spins it.
bpy.context.scene.cursor.location = (-0.48, -0.40, 1.18)
bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
wheel.rotation_euler = (0, 0, 0)
cyl("SteeringColumn", (-0.48, 1.13, 0.52), 0.035, 0.30, BLACK, rot=(-0.42, 0, 0))
for sx in (-1, 1):  # stalks
    box("Stalk", (-0.48 + sx * 0.13, 1.16, 0.47), (0.16, 0.025, 0.03), BLACK,
        bevel=0.01)

# --- seats, console, pedals -------------------------------------------------
for sx in (-0.48, 0.48):
    box("SeatCushion", (sx, 0.66, -0.02), (0.58, 0.16, 0.58), LEATHER, bevel=0.07)
    box("SeatInsert", (sx, 0.745, -0.02), (0.40, 0.03, 0.46), LEATHER2, bevel=0.015)
    box("SeatBack", (sx, 1.12, -0.34), (0.58, 0.82, 0.17), LEATHER,
        rot=(-0.16, 0, 0), bevel=0.08)
    box("SeatBackInsert", (sx, 1.13, -0.245), (0.38, 0.62, 0.03), LEATHER2,
        rot=(-0.16, 0, 0), bevel=0.015)
    for bx in (-0.27, 0.27):
        sphere("Bolster", (sx + bx, 0.72, -0.02), (0.09, 0.13, 0.30), LEATHER)
        sphere("BackBolster", (sx + bx, 1.12, -0.30), (0.09, 0.36, 0.11), LEATHER)
    box("Headrest", (sx, 1.66, -0.42), (0.30, 0.20, 0.13), LEATHER,
        rot=(-0.16, 0, 0), bevel=0.06)
    box("SeatStitch", (sx, 0.76, 0.24), (0.44, 0.014, 0.014), STITCH, bevel=0.006)
box("Console", (0, 0.72, 0.12), (0.34, 0.34, 0.95), CHARCOAL, bevel=0.06)
box("Armrest", (0, 0.92, -0.22), (0.32, 0.09, 0.42), LEATHER, bevel=0.04)
cyl("GearLever", (0, 0.94, 0.38), 0.018, 0.20, CHROME, rot=(0.25, 0, 0))
sphere("GearKnob", (0, 1.04, 0.405), (0.045, 0.05, 0.045), BLACK)
for dx in (-0.08, 0.08):
    cyl("Cupholder", (dx, 0.895, 0.05), 0.045, 0.02, BLACK)
box("PedalBrake", (-0.40, 0.58, 0.62), (0.13, 0.20, 0.03), BLACK,
    rot=(-0.5, 0, 0), bevel=0.015)
box("PedalGas", (-0.60, 0.56, 0.64), (0.09, 0.24, 0.03), BLACK,
    rot=(-0.5, 0, 0), bevel=0.015)
box("RearBench", (0, 0.72, -1.15), (1.55, 0.55, 0.55), LEATHER, bevel=0.09)

# Rearview mirror.
box("MirrorStem", (0, 1.93, 0.66), (0.04, 0.10, 0.04), BLACK, bevel=0.015)
box("MirrorHousing", (0, 1.84, 0.64), (0.30, 0.10, 0.035), BLACK, bevel=0.02)
box("MirrorGlass", (0, 1.84, 0.618), (0.27, 0.08, 0.008), MIRROR, bevel=0.004)

# Join static parts by material: ~87 objects -> ~12 draw calls in Godot.
# SteeringWheel stays its own pivot object.
from collections import defaultdict
groups = defaultdict(list)
for o in list(interior.objects):
    if o.name != "SteeringWheel" and o.type == "MESH":
        groups[o.data.materials[0].name if o.data.materials else "none"].append(o)
for mname, objs in groups.items():
    if len(objs) < 2:
        continue
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    bpy.context.active_object.name = "Interior_" + mname

# --- export ------------------------------------------------------------------
bpy.ops.object.select_all(action="DESELECT")
for o in interior.objects:
    o.select_set(True)
os.makedirs(os.path.dirname(os.path.abspath(OUT)), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=os.path.abspath(OUT), export_format="GLB",
                          use_selection=True, export_apply=True)
tris = sum(len(o.data.polygons) for o in interior.objects if o.type == "MESH")
print(f"INTERIOR_EXPORTED {OUT} objects={len(interior.objects)} polys={tris}")

# --- optional driver-POV render ----------------------------------------------
if RENDER:
    bpy.ops.mesh.primitive_plane_add(size=80, location=(0, -14, 0))
    ground = bpy.context.active_object
    finish(ground, mat("snow_render", (0.82, 0.86, 0.92), 0.75),
           collection=helpers)
    for i, (x, y, h) in enumerate([(-6, -18, 7), (5, -22, 9), (-2, -30, 11),
                                   (9, -16, 6), (-11, -26, 10)]):
        bpy.ops.mesh.primitive_cone_add(vertices=10, radius1=h * 0.32,
                                        radius2=0.1, depth=h,
                                        location=(x, y, h / 2))
        finish(bpy.context.active_object,
               mat("pine_render", (0.05, 0.14, 0.09), 0.9), collection=helpers)
    sun_data = bpy.data.lights.new("Sun", "SUN")
    sun_data.energy = 3.2
    sun = bpy.data.objects.new("Sun", sun_data)
    sun.rotation_euler = (math.radians(55), 0, math.radians(30))
    helpers.objects.link(sun)
    world = bpy.data.worlds.new("W")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.55, 0.68, 0.85, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.7
    scene.world = world
    cam_data = bpy.data.cameras.new("Cam")
    cam_data.lens = 20
    cam_data.clip_start = 0.03
    cam = bpy.data.objects.new("Cam", cam_data)
    helpers.objects.link(cam)
    cam.location = (-0.48, 0.18, 1.52)  # driver eye, Godot z=-0.18
    target = Vector((-0.48, -12, 1.30))
    cam.rotation_euler = (target - Vector(cam.location)).to_track_quat("-Z", "Y").to_euler()
    scene.camera = cam
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 24
    scene.cycles.device = "CPU"
    scene.render.resolution_x = 960
    scene.render.resolution_y = 540
    scene.render.filepath = os.path.abspath(RENDER)
    bpy.ops.render.render(write_still=True)
    print(f"INTERIOR_RENDERED {RENDER}")
