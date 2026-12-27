# Snow Rally feature parity: Vercel web vs Godot

Web main.ts alone is 2084 lines plus modules. Godot main.gd is 366 lines.
That gap is why web looks better today. Port in this order.

## The 12 graphics keywords (web status / Godot status)
1. Procedural noise - web: seeded noise textures, terrain fBm, vertex colours / Godot: FastNoiseLite terrain only
2. Normal maps - web: Sobel snow+road normals / Godot: none yet
3. Roughness maps - web: snow+road roughness, polished tyre bands / Godot: flat roughness values
4. Ambient occlusion - web: GTAO Ultra + contact AO discs / Godot: none yet (SSAO available Forward+)
5. HDRI sky - web: procedural sky shader + PMREM env / Godot: ProceduralSkyMaterial + ambient sky
6. Soft shadows - web: PCFSoft follow frustum / Godot: directional soft shadows
7. Planar reflection - web: lake Reflector Ultra / Godot: none yet
8. Subsurface scattering - web: fresnel cyan snow injection / Godot: none yet
9. Particles - web: falling snow, tyre spray, tracks, exhaust, chimney smoke / Godot: falling snow only
10. Volumetric light - web: sun shafts, headlight cones, fog / Godot: fog only (volumetric fog available)
11. Motion blur - web: speed afterimage Ultra / Godot: none yet
12. Colour grade - web: ACES, split-tone, bloom, vignette / Godot: ACES, glow, contrast/saturation

## World (web has, Godot partial)
- 1.2 km valley: village, frozen lake, pine forest, mountain pass switchbacks, quarry, river+bridge, south straight
- Road network as data: ring road 3.6 km, village streets, lake shore, forest road, cabin track, pass, quarry track, bridge
- 6 surfaces with grip: packed snow 1.0, loose 0.82, gravel 0.86, bridge wood 0.72, deep snow 0.68, lake ice 0.36
- Chalets pitched roofs chimneys lamps fences snowbanks signs church spire market square
- Instanced pines/rocks/lamps/fences/signs/snowbanks, contact AO
- Zone toasts, gold challenge flags, viewpoints, 12 golden flags, barn find cabin

## Car (web has, Godot partial)
- Alpen G Offroad detailed: clearcoat paint, glasshouse pillars, grille slats, round headlights+spotlights, fog lamps, spare cover, arches, tread wheels 5-spoke rims, suspension, brake/reverse lights, exhaust vapour, interior seats
- 7 cars: Kestrel Hatch R, Vostok Sedan, Nomad Pickup, Alpine Coupe GT, Titan Raid Truck, 78 Forest Coupe barn find
- Physics 120 Hz: smooth steering rack, speed-sensitive steer, drift counter-steer, handbrake, slope gravity, surface grip
- Garage: buy/drive/modify engine brakes weight, tyres snow/ice/studded/allterrain, paint, expansion 2-4-6 slots

## Game systems (web has, Godot none yet)
- Name input, home chalet, garage roller door proximity, nameplate, sleep day/dusk/night
- Save localStorage: name level XP credits cars mods tyres medals collectibles, export/import backup
- 10 challenges: checkpoint rush, forest sprint, speed trap, ice drift, forest drift, quarry climb, hill climb, pass descent, quarry air, valley tour
- Levels 1-10 XP thresholds, medals bronze/silver/gold, rewards, briefing countdown HUD pacenotes results
- Minimap top-left, full map pan/zoom, A* GPS route gold line, beacon, ETA, fast travel
- Audio WebAudio: engine, wind, drift, gate/medal/click/door stingers, mute
- Quality tiers Ultra/High/Balanced, dynamic resolution, FPS badge, touch controls

## Godot today
Terrain, village boxes+prism roofs+windows, cone pines, roads+poles, lamps, falling snow,
box SUV with spare/tail lights, VehicleBody physics, chase camera, speed HUD.
