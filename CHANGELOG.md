# Changelog

## 2026-12-30 realism loop batch 2: caches, shadow discipline, bug fixes
- Shared caches for materials, box meshes, noise textures, collision shapes
  and contact-AO discs; mutated materials take private copies.
- Thin/small props no longer render into shadow map; small props cull past
  230 m, medium past 460 m. Lamp omni lights off by day and beyond 260 m.
- Snowfall follows the car (world-space flakes); wheel spray gated by
  speed; minimap redraw throttled to 15 Hz (30 Hz full map).
- Fixes: drift challenges run their full 60 s (were finishing instantly),
  buying Kestrel Hatch R no longer drains credits twice, paint index loads
  from save and applies live, tyre choice (T) now changes grip.
- Verified Godot 4.3 headless + software-render frame: exit 0, 0 script
  errors. FPS gate is Ilyan's run (Intel UHD).

## 2026-12-30 realism loop batch 1: pine system + density
- Merged-geometry pine (5 drooping jittered layers, vertex-colour snow
  dusting, 3 variants) instanced with MultiMesh: forest 700->950 trees,
  village pines 64->110, tree draw calls ~7,600 -> 6. Trunk collision kept.
- tools/blender_make_chalet.py: own chalet model generator for next batch.
- Verified Godot 4.3 headless: exit 0, 0 script errors. FPS/screenshot
  gate is Ilyan's run (Intel UHD).

- Phases 0-8: world, village, forest, roads, lamps, snow, SUV, physics, minimap, challenges, home/garage/save
- Phase 9.1-9.12: procedural noise, normals, roughness, SSAO/SSIL, HDRI probes, soft shadows, lake ice, SSS, particles, volumetric, motion feel, colour grade
- Surgical: house palette/trim/balcony, church, sign, car detail, textures, village pines, engine audio, full map, export presets, quality keys, paint switching

## 2026-12-28 evening realism loops (Ilyan away)
1. Light/sky: saturated blue fallback sky, HDRI energy 1.15, sun 2.35 warm,
   shadow opacity 0.84 blur 1.35, blue ambient, SDFGI bounce, exposure 0.74.
2. Car: fender flare torus arches, chrome window/headlight/spare trim,
   tyre tread blocks, mudflaps, wipers, exhaust tips, skid plate, fin.
3. Trees: fixed cream-yellow snow cap colour bug, dark green 4-layer
   cones + branch discs, small snow caps only, rotation jitter.
4. Village: crates/barrels/log piles along road, side windows, ridge snow,
   house contact AO.
5. Road: rounded snowbank mounds (was slabs), darker packed road,
   centre dashes, blue snow shader.
6. CC0 Poly Haven snow_02 PBR + asphalt_snow wired load-if-present,
   docs/ASSETS.md, README download commands.
7. HUD: label shadows, minimap gold border.
8. Mountain backdrop ring with snow caps, 10 parked cars with snow roofs.
Validated: Godot 4.3 headless parse check both scripts, --import exit 0,
smoke run --quit-after exit 0 (dummy renderer warnings only, no script errors).

## Smooth car + perf (2026-12-28 evening)
- Lofted ArrayMesh SUV body/cabin/roof with smooth normals replaces main boxes.
- Blender model script tools/blender_make_suv.py -> assets/models/alpen_g.glb.
- Default quality Balanced (0.75 scale, SDFGI/SSIL/SSAO/volumetric off,
  MSAA off, shadow 2048). Keys 1/2/3 toggle all effects. FPS counter HUD.

## Surroundings upgrade (2026-12-28 night)
- Home/garage discoverable: driveway through fence gap, west roller door,
  HOME/name sign, gold beacon, porch/driveway lights, yard fence/pines/props,
  collision, HUD home prompt + distance.
- Time system: auto day/noon/dusk/night/dawn ~6 min cycle, sun/sky/fog/
  ambient/exposure keyframes, lamps+headlights brighten at night, HUD clock,
  N jumps morning/noon/dusk/night.
- Minimap redesign: zones, ring+village+lake+forest+pass+quarry+south roads,
  home house icon, gold challenge flags, viewpoint diamonds, heading arrow,
  north badge, full-map M labels. No cross/circles.
- Map feels bigger: MultiMesh backdrop forest ring (650) + mountain ring (40,
  3 draw calls, shadows off), roadside chalets, zone signs with collision.
