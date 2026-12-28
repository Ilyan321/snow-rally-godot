# Realism numbers (researched 2026-12-28)

## Light / environment
- Sun low winter ~30 deg elevation, warm colour (1.0, 0.86, 0.70), energy 2.6
- Ambient sky energy 0.6, shadows blue from sky, never black
- Tonemap AgX/ACES, exposure ~1.12, contrast ~1.1-1.3
- Fog density <=0.01 clear, volumetric subtle, sky affect low
- Shadow blur 0.1 noon sharp to 0.8-2.4 soft winter, PSSM splits 0.06/0.16/0.38

## Materials PBR exact ranges
- Fresh snow albedo linear 0.80-0.90, sRGB 240-250, never pure white, roughness 0.55-0.85
- Ice IOR 1.31, F0 0.018, roughness 0.05-0.15
- Concrete/stone albedo linear 0.30-0.40, roughness 0.60-0.90
- Wood unfinished roughness 0.59-0.78 (150-200/255), metallic 0
- Car metallic paint: metallic 0.78-0.92, base roughness 0.26-0.40,
  clearcoat 1.0, clearcoat roughness 0.03-0.07, flake normal tiled 40-80x subtle
- Solid paint: metallic 0, roughness 0.2-0.4, clearcoat 1.0 / 0.04
- Tyre rubber #1F2124, metallic 0, roughness 0.62-0.78, never pure black
- Alloy rim aluminium, metallic 1.0, roughness 0.14-0.24
- Chrome trim metallic 1.0, roughness 0.03-0.06
- Glass IOR 1.5, F0 0.04, roughness 0.02-0.08
- Metallic is binary: 0 dielectric, 1 metal. Mid values only flake paint.
- Albedo legal range sRGB 30-240, linear 0.02-0.90

## Keywords numbers
1 Procedural noise: macro 30-80m, detail 2-8m, sparkle fade 18-65m
2 Normal maps: snow sastrugi anisotropy, normal scale 0.4-0.6, fade 35-180m
3 Roughness maps: variation +-0.15, packed road 0.35-0.45, tyre polish 0.18-0.25
4 AO: SSAO radius 1.5-2.5m, intensity 1.5-2.5, contact discs opacity 0.25-0.35
5 HDRI sky: 12K captured in Forza, ours procedural + probes intensity 0.8-0.9
6 Soft shadows: 4096 map, PSSM 4 splits, max distance 250-350m
7 Planar reflection: lake roughness 0.08-0.12, probe max distance 400m
8 SSS: fresnel power 2.5-3, cyan tint, crest mask, strength 0.10-0.18
9 Particles: spray size 0.05-0.09m, alpha 0.15-0.25, lifetime 0.6-0.9s
10 Volumetric: density 0.001-0.004, anisotropy 0.6-0.8, near field clear
11 Motion: FOV 62 base, +6-10 deg at speed, camera lag, no centre smear
12 Grade: ACES/AgX, saturation 1.05-1.22, glow threshold >=1.0

## Why Forza looks real
12K HDR sky capture rig, months filming, photogrammetry roads/trees/walls,
scanned cars, PBR calibration. Content scale, not one shader.
Our target: same numbers/ratios, indie content density.
