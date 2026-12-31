# Changelog

## 2026-12-31 realism loop batch 14: procedural audio layers
- Sound is layered now, all generated in code (no binary assets):
  the existing 55+110 Hz engine loop, a 3 s wind-noise loop, and
  three 2 s tyre-noise loops. Noise is white noise through a
  one-pole lowpass in generation (coeff sets tone), 16-bit
  22050 Hz, peak-normalised, head crossfaded from the tail so
  loops have no click.
- Wind: dark whoosh with a slow baked swell, silent below
  ~22 km/h, volume and pitch climb faster than linear with speed.
- Tyres crossfade by the batch 9 surface weights (road/deep/ice
  now returned by _surface_at): packed road low rumble, deep snow
  louder soft crunch (brighter + grain modulation), ice quiet
  smooth hiss. Shoulder blends road/deep naturally; drift lateral
  slip adds scrub on road/ice. Tyre pitch rises with speed.
- Engine pitch is no longer linear in speed: idle 0.70, pedal load
  revs it at low speed (launch feel), road speed takes over on a
  pow-1.35 curve to ~1.85 at top speed; volume swells slightly
  with pedal. All volume/pitch changes are exp-smoothed per frame
  (no zipper/clicks), plain math, no allocations in the update.
  Five AudioStreamPlayers total; no draw calls, negligible CPU.
- Startup prints verify the mix numerically (audio_loop RMS per
  layer, audio_check volume/pitch at known speed/surface points).
  Verified: Godot 4.3 headless exit 0, 0 script errors. Actual
  loudness/tone is unverified by ear on this VM; gains are named
  constants (_WIND_GAIN, _TYRE_*_GAIN) for one-line tuning after
  Ilyan listens.

## 2026-12-31 realism loop batch 13: HUD speedo dial + styled panels
- New scripts/speedo.gd: proper arc speedometer bottom-right
  replacing the plain speed/surface text stack. Flat solid dark
  disc, thin gold rim, ivory ticks every 10 and numbers every 20
  (0-200, redline segment from 160), gold progress arc, needle
  that eases toward real speed, digital km/h and the batch 9
  surface name on the dial. No gradients/glow.
- Redraw discipline for Intel UHD: set_state() is called per frame
  but queue_redraw fires at most ~15 Hz and only when the shown
  speed or surface changed; parked car = zero redraws. One canvas
  item replaces two labels, so HUD draw cost does not grow.
- FPS counter restyled as a small dark chip above the dial; title,
  clock, challenge and prompt labels get flat dark backing chips
  (StyleBoxFlat, hug the text). Prompt chip hides when the prompt
  is empty; clock moved below the minimap so its chip clears it,
  garage text shifted down to match. Minimap untouched, all keys
  and HUD behaviour otherwise identical.
- Test hook: --speedo=87 holds the needle for screenshots.
- Verified: Godot 4.3 headless exit 0, 0 script errors (pre-existing
  dummy-renderer 'm null' errors unchanged) + software-render frame
  at --speedo=87 (shot-batch13-hud.png): dial, gold arc, needle,
  digital, surface and chips all legible, no overlaps after a
  270->240 degree sweep fix for the 0/200 numbers. FPS gate is
  Ilyan's run (Intel UHD).

## 2026-12-31 realism loop batch 12: light/time coherence
- One sun path drives everything: solar elevation for the hour
  (sunrise 06:48, sunset 18:42, peak 52 degrees) now derives sun
  direction/energy/colour, sky gradient, fog colour (= horizon
  colour, so ridges melt into the sky at dusk too), ambient,
  exposure, glow threshold, saturation, lamp and headlight levels.
  Replaces five separate hour-key tables that could disagree; the
  old sun-yaw table also snapped 240 degrees at midnight.
- Night is moonlight: the directional light crosses the opposite
  arc blue and soft (0.17 energy, capped shadow opacity), lamps
  fade in from late afternoon by elevation, windows/lamps bloom
  more at night, colours desaturate after dark.
- The static Passendorf HDRI panorama no longer overrides the sky:
  it froze a baked noon (sun, mountain horizon, ambient) in place
  while the clock cycled, and doubled the horizon against the
  batch 10 ridge mesh. Procedural sky is always visible now, sky
  radiance dropped to 128 so time-of-day updates stay cheap, and
  lighting re-applies at 10 Hz instead of every frame.
- Test hook: --hour=18.6 sets the clock for screenshots; startup
  sun_check prints verify elevation/yaw/energy across the day.
- Verified: Godot 4.3 headless (sun_check continuity incl. midnight)
  + software-render dawn/noon/dusk/night frames, 0 script errors.
  No new draw calls; FPS gate is Ilyan's run (Intel UHD).

## 2026-12-31 realism loop batch 11: lake ice shader
- New shaders/ice.gdshader replaces the flat ice disc material and
  the 42 separate crack box meshes (-42 draw calls, 1 shader draw).
  World-space procedural: domain-warped two-scale voronoi pressure
  cracks (frosted white edge, dark wet core), wind-stretched snow
  drifts lying on the ice, deep-to-pale blue macro variation,
  trapped-bubble speckle near camera, polished-ice roughness
  (0.10-0.22) vs matte snow (0.85), fresnel sky sheen at grazing
  angles, and a snowy shoreline blend at the disc rim so the lake
  melts into the terrain instead of ending in a hard circle.
- Verified: Godot 4.3 headless (lake_ice shader=true) + software-
  render lake screenshot after a domain-warp pass (first cut read
  like bathroom tiles), 0 shader/script errors. FPS gate is Ilyan's
  run (Intel UHD); shader cost is per-pixel on one disc only.

## 2026-12-31 realism loop batch 9: surface physics
- Grip is per wheel by surface now: packed road (within 7 m of a road
  centre), shoulder blend out to 24 m, deep snow beyond, lake ice
  (r<170, fading to the shoreline) and river ice. Weights blend with
  smoothstep and friction eases over time, so crossing an edge never
  pops; a car straddling the road edge has two wheels biting and two
  skating. Road wins where the west road crosses the lake circle.
- Tyres (T) modify grip per surface, road values unchanged from
  batch 2: snow 2.6/2.05/1.05, ice 2.85/1.55/1.85, studded
  3.05/1.85/2.45, all-terrain 2.45/1.90/1.25 (road/deep/ice). Ice is
  properly slippery on snow tyres; studded own the ice, snow tyres
  own the powder. Handbrake now multiplies rear grip (x0.44) so it
  still drops grip on ice instead of raising it.
- Deep snow bogs the car: drag opposing horizontal velocity scaled
  by how many wheels are in deep snow, capped and faded at crawl
  speed so it can always climb back out. No drag on road or ice.
- R resets to the nearest road (was: teleport to spawn every frame
  held), upright, heading along the road the way you were pointing.
  Small surface readout under the speedo (Packed road / Shoulder /
  Deep snow / Lake ice / River ice); spray factor now comes from the
  same blended classification as grip.
- Verified: Godot 4.3 headless (surface_check prints at road/
  shoulder/deep/lake/river points) + software-render lake screenshot,
  0 script errors. No new draw calls; ~30 segment-distance checks per
  physics tick. FPS gate is Ilyan's run (Intel UHD).

## 2026-12-31 realism loop batch 8: spray, exhaust, smoke look
- Particles stop being hard square quads: one shared procedural soft
  sprite (radial falloff, hash-broken edge) for spray, exhaust,
  chimney smoke and snowfall, with colour-ramp fade in/out, growth
  curve and slow tumble so puffs read as vapour.
- Snow rooster tails from all four contact patches, thrown
  backward/up/outward (rear pair carries the cloud, front finer),
  world-space trails instead of riding with the car.
- Spray is gated by driving, not just speed: drift slip and launch
  wheelspin throw snow too, and surface scales it (packed road least,
  deep snow most, lake/river ice barely any).
- Exhaust vapour puffs with pedal work and rises buoyantly; chimney
  smoke drifts with the wind. --spray hook forces full spray for
  screenshots. +2 draw calls (front spray pair), ~500 particles total.
- Verified: Godot 4.3 headless + software-render screenshot, 0 script
  errors. FPS gate is Ilyan's run (Intel UHD).

## 2026-12-31 realism loop batch 7: hero wheels + lights
- Wheels finally move: detailed overlay wheels (lathe-profile tyre with
  curved sidewalls, 40 chevron tread blocks, 5-spoke rim, hub, lug nuts,
  brake disc, dark barrel) parented to the VehicleWheel3D nodes, so they
  spin, steer and follow suspension over the hero glb's baked static
  wheels, aligned to its arches (screenshot-verified, --cam=side hook).
  Merged meshes: 4 draw calls per wheel instead of 21 for the old code
  wheels (which were hidden entirely when the glb was present).
- Brake lights flare with pedal force (and handbrake), reverse lamps
  light when rolling backwards, H toggles blinking hazard markers.
  Overlays show on both the glb and the code fallback body.
- Wheel radius 0.43 to match the model; fallback arches/flares aligned
  to the same wheelbase.
- Verified: Godot 4.3 headless + software-render chase/side screenshots,
  0 script errors. FPS gate is Ilyan's run (Intel UHD).

## 2026-12-31 realism loop batch 6: terrain truth
- True terrain normals + tangents computed from the height grid (was
  PlaneMesh up-normals everywhere: slopes shaded flat, snow shader had
  no tangent frame for its sastrugi perturbation).
- Road corridors graded into _height: terrain under every road
  centreline now sits at ribbon height (verified at startup,
  road_grade_max_abs_h=0; south road terrain was up to ~18 m above its
  ribbon). Feather widens with cut/fill depth so banks are gentle
  slopes, not canyon walls. Main-street corridor extends north to the
  pass sign and south past the roadside chalets; home driveway graded.
- Quarry is now a terraced bowl (3.2 m benches, noise-jittered rings,
  -12 m floor); frozen river channel carved SE with pale-ice vertex
  colour, fading out on high ground so it never trenches the rim.
- Slope-based rock: vertex-colour alpha carries the rock factor, snow
  shader gives rock coarse grain, full roughness, no sparkle/SSS.
  Curvature shading darkens hollows, lifts crests.
- One cached FastNoiseLite (was a new allocation per _height call,
  ~78k at startup). New --at=x,z,heading test hook for screenshots.
- Verified: Godot 4.3 headless + software-render screenshots (spawn,
  south road, quarry), 0 script errors. No new draw calls; terrain is
  still one mesh. FPS gate is Ilyan's run (Intel UHD).

## 2026-12-31 realism loop batch 5: driver view + Blender interior
- C cycles camera chase -> hood -> driver, persisted in save. Driver
  view is first-person from the right-hand seat with look-into-turn,
  subtle head bob, body roll through the rigid mount, reduced speed
  blur. Hood cam sits on the bonnet line with fenders in frame.
- Blender-modelled interior (tools/blender_make_interior.py, own
  fictional model): dash, emissive cluster dials + needles, screen,
  vents, seats with bolsters/stitching, console, gear lever, door
  cards, A-pillars, mirror, pedals. Static parts joined by material:
  13 objects / ~7.3k polys, visible only in driver view so chase and
  hood pay zero draw calls. Steering wheel is its own hub-pivot object
  and rotates about the column axis with steer input.
- interior.glb is load-if-present (binaries cannot travel in the text
  snapshot push); a code-built fallback interior with the same layout
  ships in main.gd so driver view works from a bare clone. Generate
  the glb with the command in README, then import once in the editor.
- Fixed hero SUV orientation: model PI flip put the grille at the rear
  (chase cam faced the front of the car). Grille now at +Z local.
- Verified: Blender Cycles driver-POV render, Godot 4.3 software-render
  screenshots of chase/hood/driver (glb + fallback, wheel turned via
  --wheel test hook), 0 script errors. FPS gate is Ilyan's run.

## 2026-12-31 realism loop batch 4: dynamic resolution + quality tiers
- Dynamic resolution: frame-time EMA controller holds ~30 FPS on Intel
  UHD. Balanced scales 0.50-0.75, High 0.60-0.90 (FSR upscale on
  Forward+, bilinear fallback), Ultra fixed native. Steps 0.05 with
  1.5 s cooldown and 27/40 FPS hysteresis so it never oscillates.
  HUD shows live render scale next to FPS/quality.
- Soft shadow filter quality per tier (low/medium/high), shadow blur
  per tier. Quality choice now persists in save and restores on start.
- project.godot: removed duplicated [rendering] section.
- Verified Godot 4.3 headless + software-render frame: 0 script errors.
  Real FPS/scale behaviour gate is Ilyan's run (Intel UHD).

## 2026-12-31 realism loop batch 3: roadside density
- Delineator posts (orange, white band, emissive amber reflector facing
  the road, snow cap) every 12 m on main street, 15 m on other roads,
  both sides: 261 posts. Dashed edge lines every 8 m: 464 dashes.
  Wooden guard fence with snow-capped rails on lake side of west road
  and outer side of south road: 96 segments, 16 m access gap every
  64 m, shared collider body. Posts breakaway (no collider).
- All MultiMesh merged vertex-colour geometry: 4 draw calls total, no
  shadow casting. Bases follow terrain/lake-ice height; intersections
  and home driveway kept clear. Replaces sparse orange poles.
- Fixed MultiMesh frustum culling (custom_aabb) for roadside, pines
  and backdrop: near-camera instances could vanish.
- Verified Godot 4.3 headless + software-render frame: 0 script errors,
  counts printed at startup. FPS gate is Ilyan's run (Intel UHD).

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
