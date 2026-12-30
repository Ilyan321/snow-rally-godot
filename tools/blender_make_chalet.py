"""Snow Rally chalet generator (own model, no licence issue).

Run: blender -b --python tools/blender_make_chalet.py
Exports assets/models/chalet.glb (binary cannot travel via text push;
generate locally, game loads it if present in a later batch).

Design: alpine chalet ~9 x 11 m footprint, stone base, timber walls with
corner posts, balcony with rails, deep-eave pitched roof with snow slab,
chimney, warm emissive windows, door + porch. Bevelled edges + smooth
shading so light flows instead of flat box faces. Principled PBR numbers
match docs/REALISM_NUMBERS.md (wood rough 0.70, snow rough 0.72,
stone rough 0.95, glass rough 0.08).
"""
import bpy
import math
import os

# --- clean scene ---
bpy.ops.wm.read_factory_settings(use_empty=True)


def material(name, color, roughness=0.85, metallic=0.0, emission=None, emission_strength=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    lin = tuple(c ** 2.2 for c in color)  # author colours are sRGB
    bsdf.inputs["Base Color"].default_value = (*lin, 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if emission is not None:
        bsdf.inputs["Emission Color"].default_value = (*(c ** 2.2 for c in emission), 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    return m


STONE = material("stone", (0.62, 0.61, 0.58), 0.95)
TIMBER = material("timber", (0.58, 0.42, 0.29), 0.70)
TIMBER_DARK = material("timber_dark", (0.40, 0.28, 0.19), 0.72)
TRIM = material("trim", (0.88, 0.85, 0.78), 0.85)
ROOF = material("roof", (0.44, 0.35, 0.28), 0.90)
SNOW = material("snow", (0.86, 0.90, 0.96), 0.72)
GLASS = material("window_warm", (1.0, 0.72, 0.38), 0.08,
                 emission=(1.0, 0.58, 0.22), emission_strength=2.2)
DOOR = material("door", (0.30, 0.21, 0.15), 0.80)


def box(name, size, loc, mat, bevel=0.03, rot_z=0.0):
    bpy.ops.mesh.primitive_cube_add(location=loc)
    ob = bpy.context.active_object
    ob.name = name
    ob.dimensions = size
    ob.rotation_euler.z = rot_z
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if bevel > 0:
        mod = ob.modifiers.new("bev", "BEVEL")
        mod.width = bevel
        mod.segments = 2
        bpy.ops.object.modifier_apply(modifier=mod.name)
    ob.data.materials.append(mat)
    return ob


def prism_roof(name, width, depth, height, loc, mat):
    """Pitched roof prism, ridge along Y."""
    x, y = width / 2, depth / 2
    verts = [(-x, -y, 0), (x, -y, 0), (x, y, 0), (-x, y, 0),
             (0, -y, height), (0, y, height)]
    faces = [(0, 1, 5, 4), (1, 2, 5), (2, 3, 4, 5), (3, 0, 4),
             (0, 3, 2, 1), (1, 0, 4, 5), (3, 2, 5, 4)]
    # keep only real surfaces: two slopes, two gables, underside
    faces = [(0, 4, 5, 3), (1, 2, 5, 4), (0, 1, 4), (3, 5, 2), (0, 3, 2, 1)]
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    ob = bpy.data.objects.new(name, mesh)
    ob.location = loc
    bpy.context.collection.objects.link(ob)
    mesh.materials.append(mat)
    return ob


# --- structure ---
box("stone_base", (9.4, 11.4, 1.1), (0, 0, 0.55), STONE, 0.05)
box("walls", (9.0, 11.0, 5.6), (0, 0, 3.9), TIMBER, 0.04)
box("floor_band", (9.3, 11.3, 0.3), (0, 0, 6.55), TRIM, 0.02)
for sx in (-4.42, 4.42):
    for sy in (-5.42, 5.42):
        box("corner_post", (0.34, 0.34, 5.6), (sx, sy, 3.9), TIMBER_DARK, 0.02)
# horizontal log lines on front/back
for i in range(6):
    z = 1.7 + i * 0.85
    box("log_line_f", (9.06, 0.1, 0.14), (0, 5.52, z), TIMBER_DARK, 0.01)
    box("log_line_b", (9.06, 0.1, 0.14), (0, -5.52, z), TIMBER_DARK, 0.01)

# balcony (front, +Y)
box("balcony_deck", (7.2, 1.7, 0.22), (0, 6.3, 4.35), TIMBER_DARK, 0.02)
for i in range(13):
    x = -3.4 + i * (6.8 / 12)
    box("baluster", (0.09, 0.09, 0.9), (x, 7.05, 4.9), TIMBER_DARK, 0.01)
box("balcony_rail", (7.2, 0.12, 0.12), (0, 7.05, 5.38), TIMBER_DARK, 0.01)
for sx in (-3.2, 3.2):
    box("balcony_post", (0.2, 0.2, 4.3), (sx, 7.0, 2.15), TIMBER_DARK, 0.02)

# roof: deep eaves + snow slab following slopes
prism_roof("roof", 11.0, 13.0, 3.4, (0, 0, 6.7), ROOF)
slope = math.atan2(3.4, 5.5)
slope_len = math.hypot(5.5, 3.4) + 0.3
for side in (-1, 1):
    slab = box("roof_snow", (slope_len, 13.1, 0.22),
               (side * 2.72, 0, 8.52), SNOW, 0.06)
    slab.rotation_euler.y = side * slope
box("ridge_snow", (1.5, 13.1, 0.35), (0, 0, 10.18), SNOW, 0.08)
box("chimney", (0.9, 0.9, 2.4), (2.6, -2.5, 9.6), STONE, 0.03)
box("chimney_cap", (1.15, 1.15, 0.22), (2.6, -2.5, 10.85), SNOW, 0.03)

# door + porch + windows
box("door", (1.35, 0.14, 2.7), (0, 5.56, 1.95), DOOR, 0.02)
box("porch_roof", (4.6, 2.3, 0.22), (0, 6.5, 3.35), ROOF, 0.02)
box("porch_snow", (4.7, 2.4, 0.16), (0, 6.5, 3.52), SNOW, 0.04)
for wx in (-3.1, -1.6, 1.6, 3.1):
    box("win_frame", (1.24, 0.1, 1.44), (wx, 5.54, 3.7), TRIM, 0.01)
    box("win_glass", (1.02, 0.12, 1.22), (wx, 5.56, 3.7), GLASS, 0.01)
    box("win_mullion", (0.08, 0.13, 1.22), (wx, 5.57, 3.7), TIMBER_DARK, 0.005)
    box("win_sill_snow", (1.34, 0.22, 0.12), (wx, 5.6, 2.92), SNOW, 0.02)
for wx in (-2.4, 0.0, 2.4):
    box("win_upper", (1.02, 0.12, 1.22), (wx, 5.56, 5.75), GLASS, 0.01)
for sy in (-3.2, 0.0, 3.2):
    for sx in (-4.54, 4.54):
        box("win_side", (0.12, 1.02, 1.22), (sx, sy, 3.9), GLASS, 0.01)

# firewood stack against side wall
for row in range(3):
    for i in range(6):
        bpy.ops.mesh.primitive_cylinder_add(
            radius=0.16, depth=1.1, vertices=9,
            location=(4.95, -2.2 + i * 0.36, 0.35 + row * 0.33),
            rotation=(math.pi / 2, 0, 0))
        log = bpy.context.active_object
        log.name = "firewood"
        log.data.materials.append(TIMBER_DARK)

# --- export ---
out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..",
                   "assets", "models", "chalet.glb")
os.makedirs(os.path.dirname(out), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=os.path.abspath(out), export_format="GLB")
tris = sum(len(o.data.polygons) for o in bpy.data.objects if o.type == "MESH")
print(f"CHALET_EXPORTED {os.path.abspath(out)} objects={len(bpy.data.objects)} polys={tris}")
