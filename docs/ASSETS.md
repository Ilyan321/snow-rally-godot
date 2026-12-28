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

## Hero car: Mint White SUV (CC0)
- Source: https://mint.gg/free-3d-models/white-suv
- Licence: CC0 1.0 Universal, commercial use, no credit required.
  Mint generated the model (AI-generated origin) and applied CC0.
  Unbranded/generic SUV, no badge in name/page. Trademark note on page:
  recognizable vehicle as logo could still raise trademark questions.
- File: white-suv.glb, 19,136 tris, 2.1 MB, 1 mesh, 3 embedded textures,
  bounds 0.906 x 0.798 x 1.892 m, static wheels (no separate wheel nodes).
- Also evaluated: rally-raid-suv 19,978 tris, lifted-suv 19,484 tris.
- In game as assets/models/hero_suv.glb, scale 2.48 (~4.7 m long),
  rotation.y = PI (front +Z local, verify by screenshot).
Download:
```bash
mkdir -p assets/models && curl -L -o assets/models/hero_suv.glb https://mint.gg/free-3d-models/download/white-suv.glb
```
