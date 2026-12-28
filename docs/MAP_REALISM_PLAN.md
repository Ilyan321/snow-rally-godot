# Map Realism Plan

Short phases, one loop at a time, screenshot + FPS gate each.
Target: convincing indie production, 30+ FPS Intel UHD, no boxes hero assets.

1. CC0 PBR textures 1k (Poly Haven/ambientCG): snow, road, wood wall,
   stone, roof. Albedo+normal+roughness, load-if-present, README curl.
2. Blender modelled chalets/church/props glb, bevel/subdiv/smooth.
   Binary cannot text-push: ArrayMesh/GDScript text fallback in repo,
   glb download command for PC, Blender script in tools/.
3. Alpha-card pine trees (alphaTest, snow dusting, jitter) + MultiMesh
   forest/village pines for perf, trunk collision kept.
4. Terrain sculpt/height detail, road banks/ditches, packed road edges,
   lake ice cracks, mountain slope snow/rock blend.
5. Density: props/signs/lamps/parked CC0 cars every few metres near road,
   collision on all solid objects, contact AO.
6. HDRI sky, strong soft shadows, SSAO/SSIL/SDFGI quality tiers 1/2/3,
   Balanced default, FPS HUD, 30+ FPS target Intel UHD.

Rules: CC0 only, no branded models/maps, batch pushes, honest screenshot
verdict, steering A left/D right, minimap top-left.
