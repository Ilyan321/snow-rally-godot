# Snow Rally Godot: detailed realism + feature plan

Goal: match then pass web version, then push toward concept pic.
Rule: one phase at a time, push after every edit, Ilyan pulls + Play + screenshot.
No placeholder survives final v1. Perfect v1 rule applies.

## Phase 0 Done
Godot 4.3 binary, repo, terrain, village, forest, roads, lamps, snow, SUV, physics, camera, HUD speed.

## Phase 1 Light and colour (fix whiteout/blue shadow)
- ProceduralSkyMaterial tuned: deep blue top, warm horizon, sun disc energy
- DirectionalLight warm, shadow opacity/blur, PSSM splits, max distance 220
- Environment: ACES exposure, contrast/saturation, glow threshold, fog colour = horizon, aerial perspective
- SSAO on, SSIL if fps allows, volumetric fog subtle (never whiteout)
- Ambient sky energy balanced so shadows are blue, not neon blue blocks
Gate: spawn screenshot, sky blue, snow ivory, shadows soft.

## Phase 2 Terrain and roads realism
- Heightmap terrain with splat: snow / packed road / rock slope / gravel / ice
- CC0 PBR sets (Poly Haven, ambientCG): snow, rock, gravel, ice, wood, roof at 1024
- Normal + roughness maps, triplanar rock on steep slopes, detail fade distance
- Road ribbons following splines: ring, village, lake, forest, pass, quarry, bridge
- Snowbanks geometry along road edges, snow poles, signs readable both sides
- Frozen lake: ice material, cracks texture, reflection probe, low grip area
- Mountain rock/snow slope blend, distant ridge ring, aerial layering
Gate: drive ring road, no flat white field in frame.

## Phase 3 Vegetation and village content
- Pine alpha-card branches, snow-dusted tops, per-instance tint, wind sway shader, 3 LODs
- MultiMesh instancing chunked for culling, rocks, logs, fences, barriers, tyre stacks
- Chalets: wood PBR, pitched roofs snow slabs, chimneys + smoke particles, warm windows, doors, porches
- Church spire landmark, market square, home chalet + garage roller door proximity, nameplate
- Props density near road every few metres: poles, signs, rocks, drifts against walls
Gate: village screenshot close to concept pic composition.

## Phase 4 Hero car
- Alpen G Offroad detailed mesh in code/Blender-exported glTF: bevelled panels, glasshouse pillars,
  grille slats, round headlights + SpotLight3D, fog lamps, mirrors, handles, arches,
  tread wheels, rims, brake discs, spare cover, interior seats/dashboard
- Paint: clearcoat-like StandardMaterial, metallic flake normal, orange peel, env reflection probe
- Glass tinted reflective, rear wiper, defroster lines, tail/brake/reverse lights emissive
- Snow/slush accumulation lower body, exhaust vapour, tyre spray particles, track decals
- 6 more cars with distinct bodies, stats, prices, levels, barn find restore
Gate: rear three-quarter screenshot, car reads real, not box.

## Phase 5 Physics and feel
- VehicleBody tuning: smooth steering rack, speed-sensitive steer, drift, handbrake, AWD torque split
- Surface grip zones: packed, loose, gravel, wood, deep snow, ice; deep snow drag
- Slope gravity, collision, reset R, chase camera lag/FOV kick/vibration, speed sensation
- Engine/wind/drift audio synthesized or CC0, stingers, mute
Gate: Ilyan handling approval, A left D right, no snapping, no flipping.

## Phase 6 HUD, map, GPS
- Minimap top-left (click/M full map), speedometer bottom-right, challenge HUD top-centre
- Full map pan/zoom, zone labels, compass, scale, POI list, click pin
- A* GPS over road graph, gold route map+minimap, beacon in world, distance/ETA, recalc, fast travel
- Zone toasts, prompt system E, pause states
Gate: GPS to every challenge marker works.

## Phase 7 Home, garage, save, name
- Title: Continue/New Game, name input, export/import backup
- Save user:// JSON: name level XP credits cars mods tyres medals collectibles settings
- Garage panel: buy/drive/modify/tyres/paint/expansion/sell/test drive, sleep day/dusk/night, manual save
Gate: quit, reopen, Continue spawns at home with everything kept.

## Phase 8 Challenges and levels
- 10 challenges same as web, briefing/countdown/HUD/pacenotes/results, medals tuned from real runs
- Levels 1-10, XP/credits economy, golden flags, viewpoints, barn find
- Night/reverse/Pro replay layers after base balance
Gate: full playthrough, medal targets proven by timed runs.

## Phase 9 The 12 keywords in Godot form
1 Procedural noise: FastNoiseLite terrain/textures, sparkle shader
2 Normal maps: CC0 PBR + generated snow sastrugi
3 Roughness maps: packed road polish, ice, paint
4 Ambient occlusion: SSAO + baked AO on houses/rocks
5 HDRI sky: PanoramaSky CC0 winter HDRI + reflection probes
6 Soft shadows: PSSM, blur, contact grounding
7 Planar reflection: lake reflection probe / planar approx
8 Subsurface scattering: snow shader wrap/cyan translucency
9 Particles: snow, spray, exhaust, smoke, roostertail
10 Volumetric light: volumetric fog + light shafts + headlight cones, subtle
11 Motion blur: speed peripheral shader or skip if fps cost
12 Colour grade: ACES, adjustment, glow, vignette shader
Gate: screenshot comparison vs concept, fps stable on Ilyan laptop.

## Phase 10 Performance and export
- Quality tiers Ultra/High/Balanced, render scale, MSAA, shadow distance, particle counts
- MultiMesh, LOD, texture compression, draw call audit
- Export Linux + Windows + Web (itch.io), README, screenshots, launch draft approval
Gate: 60 fps target desktop, stable on integrated graphics, export builds run.

## Risks
- Integrated graphics: Forward+ SSAO/volumetric cost, gate by tier, profile first
- Content time: car/house/tree detail is the long pole, not engine settings
- No photoreal AAA promise: target convincing indie production, concept pic composition
