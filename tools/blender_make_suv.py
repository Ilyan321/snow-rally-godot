# Alpen G Offroad - smooth SUV modelled in Blender, exported glTF for Godot.
# Run: blender -b --python tools/blender_make_suv.py
# G-Class inspired boxy luxury off-roader shape. NO badge/logo/name.
# Blender: -Y front, Z up, metres. glTF export converts to Godot -Z forward, Y up.
# Materials: Principled BSDF with researched PBR numbers (docs/REALISM_NUMBERS.md).
import bpy, math, os
from mathutils import Vector

bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.delete()

def mat(name, color, metallic=0.0, rough=0.5, clearcoat=0.0, cc_rough=0.05, emission=None):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = rough
    if "Coat Weight" in bsdf.inputs:
        bsdf.inputs["Coat Weight"].default_value = clearcoat
        bsdf.inputs["Coat Roughness"].default_value = cc_rough
    if emission:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        bsdf.inputs["Emission Strength"].default_value = 2.0
    return m

PAINT = mat("PaintWhite", (0.92, 0.91, 0.89), 0.80, 0.30, 1.0, 0.05)
GLASS = mat("Glass", (0.03, 0.06, 0.08), 0.0, 0.05, 1.0, 0.04)
BLACK = mat("BlackTrim", (0.08, 0.09, 0.10), 0.0, 0.80)
TYRE  = mat("Tyre", (0.12, 0.13, 0.14), 0.0, 0.70)          # #1F2124
RIM   = mat("RimAlloy", (0.84, 0.85, 0.87), 1.0, 0.20)
CHROME= mat("Chrome", (0.91, 0.93, 0.94), 1.0, 0.05)
HEAD  = mat("Headlamp", (1.0, 0.94, 0.82), 0.0, 0.25, emission=(1.0, 0.88, 0.62))
TAIL  = mat("TailLamp", (0.75, 0.08, 0.08), 0.0, 0.35, emission=(0.9, 0.1, 0.1))
SEAT  = mat("Interior", (0.16, 0.13, 0.11), 0.0, 0.95)

def bevel_smooth(obj, width=0.045, segments=3, subdiv=1):
    bev = obj.modifiers.new("Bevel", 'BEVEL')
    bev.width = width
    bev.segments = segments
    bev.limit_method = 'ANGLE'
    if subdiv:
        sub = obj.modifiers.new("Subdiv", 'SUBSURF')
        sub.levels = subdiv
        sub.render_levels = subdiv
    for p in obj.data.polygons:
        p.use_smooth = True
    return obj

def box(name, loc, scale, material, bevel=0.045, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(location=loc, rotation=rot)
    o = bpy.context.active_object
    o.name = name
    o.dimensions = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    o.data.materials.append(material)
    return bevel_smooth(o, bevel)

def cyl(name, loc, radius, depth, material, rot=(0, 0, 0), verts=32):
    bpy.ops.mesh.primitive_cylinder_add(location=loc, rotation=rot,
                                        radius=radius, depth=depth, vertices=verts)
    o = bpy.context.active_object
    o.name = name
    o.data.materials.append(material)
    return bevel_smooth(o, 0.015, 2, 0)

def torus(name, loc, major, minor, material, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_torus_add(location=loc, rotation=rot,
                                     major_radius=major, minor_radius=minor,
                                     major_segments=32, minor_segments=10)
    o = bpy.context.active_object
    o.name = name
    o.data.materials.append(material)
    for p in o.data.polygons:
        p.use_smooth = True
    return o

# --- Body: lower shell, cabin glass, roof (real scale 4.6 x 1.9 x 1.95 m) ---
box("BodyLower", (0, 0, 0.62), (1.92, 4.60, 1.05), PAINT, 0.09)
box("Hood", (0, -1.78, 1.12), (1.84, 1.15, 0.16), PAINT, 0.06, rot=(math.radians(4), 0, 0))
box("CabinGlass", (0, 0.55, 1.50), (1.80, 2.95, 0.92), GLASS, 0.08)
box("Windshield", (0, -0.98, 1.52), (1.72, 0.08, 1.00), GLASS, 0.03, rot=(math.radians(-32), 0, 0))
box("RearGlass", (0, 2.02, 1.55), (1.72, 0.08, 0.85), GLASS, 0.03, rot=(math.radians(24), 0, 0))
box("Roof", (0, 0.55, 2.00), (1.86, 3.05, 0.14), PAINT, 0.06)
for sx in (-0.88, 0.88):
    box("Pillar", (sx, -0.90, 1.50), (0.10, 0.14, 0.92), PAINT, 0.03)
    box("PillarB", (sx, 0.35, 1.50), (0.10, 0.14, 0.92), PAINT, 0.03)
    box("PillarC", (sx, 1.95, 1.50), (0.10, 0.16, 0.92), PAINT, 0.03)
    box("RoofRail", (sx * 0.82, 0.55, 2.12), (0.08, 2.70, 0.08), BLACK, 0.03)
    box("Mirror", (sx * 1.08, -0.85, 1.42), (0.16, 0.26, 0.30), PAINT, 0.05)
    box("RunningBoard", (sx * 1.02, 0.05, 0.16), (0.28, 2.40, 0.09), BLACK, 0.03)
    for hz in (-0.45, 0.85):
        box("DoorHandle", (sx * 0.98, hz, 1.02), (0.05, 0.34, 0.07), BLACK, 0.02)
    box("ChromeWaist", (sx * 0.97, 0.55, 1.10), (0.04, 2.95, 0.06), CHROME, 0.015)

# --- Front/rear: bumpers, grille, round headlights, tail, spare ---
box("BumperFront", (0, -2.34, 0.38), (1.98, 0.30, 0.46), BLACK, 0.08)
box("BumperRear", (0, 2.34, 0.38), (1.98, 0.30, 0.46), BLACK, 0.08)
box("Grille", (0, -2.32, 0.82), (1.45, 0.10, 0.58), BLACK, 0.04)
for gx in (-0.52, -0.18, 0.18, 0.52):
    box("GrilleSlat", (gx, -2.38, 0.82), (0.09, 0.05, 0.50), CHROME, 0.015)
for sx in (-0.74, 0.74):
    cyl("Headlight", (sx, -2.38, 0.88), 0.20, 0.09, HEAD, rot=(math.radians(90), 0, 0))
    torus("HeadlightRing", (sx, -2.43, 0.88), 0.23, 0.035, CHROME, rot=(0, 0, 0))
    box("TailLight", (sx * 0.88, 2.36, 0.80), (0.52, 0.08, 0.18), TAIL, 0.03)
    cyl("Exhaust", (sx * 0.92, 2.48, 0.14), 0.07, 0.28, CHROME, rot=(math.radians(90), 0, 0))
cyl("SpareWheel", (0, 2.46, 1.02), 0.50, 0.28, TYRE, rot=(math.radians(90), 0, 0))
cyl("SpareCover", (0, 2.52, 1.02), 0.43, 0.30, PAINT, rot=(math.radians(90), 0, 0))

# --- Interior (seen through glass) ---
for sx in (-0.46, 0.46):
    box("Seat", (sx, 0.15, 1.05), (0.60, 0.20, 0.80), SEAT, 0.06)
    box("Headrest", (sx, 0.22, 1.62), (0.34, 0.16, 0.26), SEAT, 0.05)
box("Dashboard", (0, -0.72, 1.22), (1.60, 0.40, 0.34), SEAT, 0.06)

# --- Wheels: tyre torus-ish cylinder, rim, 5 spokes, tread blocks, arches ---
for sx in (-0.86, 0.86):
    for wy in (-1.50, 1.50):
        cyl("Tyre", (sx, wy, 0.42), 0.42, 0.34, TYRE, rot=(0, math.radians(90), 0))
        cyl("Rim", (sx, wy, 0.42), 0.24, 0.36, RIM, rot=(0, math.radians(90), 0), verts=24)
        for i in range(5):
            a = i * math.tau / 5
            box("Spoke", (sx * 1.01, wy + math.cos(a) * 0.13, 0.42 + math.sin(a) * 0.13),
                (0.38, 0.09, 0.30), RIM, 0.02, rot=(a, 0, 0))
        for i in range(16):
            a = i * math.tau / 16
            box("Tread", (sx, wy + math.cos(a) * 0.43, 0.42 + math.sin(a) * 0.43),
                (0.36, 0.13, 0.07), TYRE, 0.015, rot=(-a, 0, 0))
        torus("WheelArch", (sx * 1.10, wy, 0.46), 0.52, 0.07, BLACK, rot=(0, math.radians(90), 0))

# Apply modifiers so glTF carries final smooth geometry.
bpy.ops.object.select_all(action='SELECT')
for o in bpy.context.selected_objects:
    bpy.context.view_layer.objects.active = o
    for m in list(o.modifiers):
        try:
            bpy.ops.object.modifier_apply(modifier=m.name)
        except Exception as e:
            print("modifier apply skipped", o.name, e)

tris = sum(len(o.data.polygons) for o in bpy.data.objects if o.type == 'MESH')
out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "models", "alpen_g.glb")
os.makedirs(os.path.dirname(out), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=os.path.normpath(out), export_format='GLB',
                          export_apply=True, export_yup=True)
print(f"ALPEN_G_EXPORTED polys={tris} path={os.path.normpath(out)} size={os.path.getsize(os.path.normpath(out))}")
