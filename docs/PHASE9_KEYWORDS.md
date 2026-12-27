# Phase 9 expanded: 12 keywords, one sub-phase each

Rule: one keyword per loop. Implement, push, Ilyan pulls + screenshot, tune, next.
Never all 12 in one go. Each gate must pass before next.

## 9.1 Procedural noise
Terrain fBm detail, snow sparkle cells, macro colour variation 30-80m, wind ridges direction.
Godot: FastNoiseLite textures, terrain shader noise, sparkle hash faded by distance.
Gate: snow not flat, no visible tiling, no static shimmer.

## 9.2 Normal maps
Snow sastrugi anisotropic normals, road packed tracks, wood grain, roof, rock, tyre tread, paint orange peel.
Godot: NoiseTexture2D as normal, CC0 PBR normal sets, triplanar rock.
Gate: low sun shows surface relief, grazing angle not smeared.

## 9.3 Roughness maps
Snow fresh vs packed vs ice, road polished tyre bands, paint clearcoat variation, glass, metal rims.
Gate: sun glint travels on road/ice, snow stays matte, car paint reflects sky.

## 9.4 Ambient occlusion
SSAO radius/intensity tuned, contact grounding under car/houses/trees, baked AO props.
Gate: objects sit in snow, no floating look, corners not black blobs.

## 9.5 HDRI sky
CC0 winter HDRI PanoramaSky or tuned procedural sky, reflection probes village/lake/forest,
sky colour = fog colour = reflection colour consistency.
Gate: car glass/paint reflect blue sky + dark tree band + bright snow bounce.

## 9.6 Soft shadows
PSSM splits, shadow blur, max distance, bias, sun angle low winter, shadow opacity blue-grey.
Gate: long soft shadows, no acne, no peter-panning, fps stable.

## 9.7 Planar reflection
Lake reflection probe / planar approx, ice roughness variation, cracks, snow patches on ice.
Gate: lake reflects sky/mountains, not mirror chrome, fps cost gated.

## 9.8 Subsurface scattering
Snow shader wrap lighting, cyan translucency backlit drifts, fresnel rim, mask crests/banks/roofs.
Gate: drift edges glow pale cyan against sun, flat field not washed.

## 9.9 Particles
Falling snow wind, tyre spray/roostertail, exhaust vapour, chimney smoke, track decals.
Gate: spray follows wheels/speed/surface, smoke columns village, fps stable.

## 9.10 Volumetric light
Volumetric fog subtle, forest sun shafts, headlight cones dusk, god-ray approx, height fog.
Gate: atmosphere depth, near field clear, never whiteout fog complaint again.

## 9.11 Motion blur
Peripheral speed blur shader, FOV kick, camera lag/vibration, no centre/car smear.
Gate: speed feels fast, HUD/car sharp, no ghosting.

## 9.12 Colour grade
ACES exposure, contrast/saturation, glow threshold, vignette, split-tone ivory/gold HUD match.
Gate: screenshot vs concept pic, snow ivory not blown, sky blue, houses warm.
