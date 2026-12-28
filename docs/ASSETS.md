# CC0 assets (Poly Haven, CC0, no attribution required)
- HDRI: Passendorf Snow 1k EXR - assets/hdri/passendorf_snow_1k.exr
  https://polyhaven.com/a/passendorf_snow
- Snow PBR: snow_02 diffuse/normal/roughness 1k JPG - assets/textures/
  https://polyhaven.com/a/snow_02
- Road: asphalt_snow diffuse 1k JPG - assets/textures/
  https://polyhaven.com/a/asphalt_snow
Binaries cannot push via text snapshot tool; download on PC with README commands.
Game loads them if present, procedural fallback otherwise.

## Blender SUV (own model, no licence issue)
`tools/blender_make_suv.py` models Alpen G Offroad in Blender (bevel+subdiv,
smooth shading, Principled PBR numbers) and exports `assets/models/alpen_g.glb`.
Run on any PC with Blender: `blender -b --python tools/blender_make_suv.py`
Binary .glb cannot travel via text push; in-game smooth body is the GDScript
loft in scripts/main.gd (`_loft_mesh`), same proportions/materials.
CC0 materials/maps only: Poly Haven HDRI + snow/asphalt PBR (above).
