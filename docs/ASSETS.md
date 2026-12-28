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

## CC0 cars evaluated (2026-12-28)
- kayquer/rally-cars-low-poly-3d-models: CC0-1.0 LICENSE file in repo,
  fictional brands/liveries, low-poly retro glb (~200KB, ~3-4.5k tris).
  Used for parked cars: rally_hatchback_agata, rally_pickup_chapadao,
  rally_sedan_candeia. Credit welcome: Kayque Rotondo. NOT realistic hero.
- Kenney Car Kit: CC0, stylised low-poly. Quaternius vehicles: CC0 per pack
  (check each pack, some QAL). Poly Haven: CC0 HDRI/PBR maps only.
- Realistic branded car glbs on GitHub: trademark/no licence, NOT used.
- Maps: no whole-map downloads; Poly Haven/ambientCG PBR + HDRI only.
Download parked glbs:
```bash
mkdir -p assets/models && cd assets/models && for f in rally_hatchback_agata rally_pickup_chapadao rally_sedan_candeia; do curl -L -o $f.glb https://raw.githubusercontent.com/kayquer/rally-cars-low-poly-3d-models/main/models/$f.glb; done && cd ../..
```
