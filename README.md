# Snow Rally (Godot)

Open-world snow valley rally. Godot 4.3, Forward+, runs on integrated graphics.

## Run
Download Godot 4.3 Linux binary, then:
`~/Godot_v4.3-stable_linux.x86_64 --path ~/snow-rally-godot`
Press Play / F5.

## Controls
- WASD / arrows drive, Space handbrake, R reset
- E start challenge at gold flag
- M full map, Esc close map
- G garage panel, B buy Kestrel Hatch R, P paint cycle
- 1/2/3 quality Balanced/High/Ultra

## Content
1.2 km valley, village, frozen lake, pine forest, mountain pass, quarry.
10 challenges, levels, medals, credits/XP save, home/garage, minimap + GPS line.
12 graphics keywords: procedural noise, normal maps, roughness, SSAO/SSIL,
HDRI sky + reflection probes, soft shadows, lake reflection, snow SSS,
particles, volumetric fog, speed FOV, ACES colour grade.

Web version: https://snow-rally.vercel.app

## HDRI (CC0 Poly Haven Passendorf Snow)
```bash
mkdir -p assets/hdri && curl -L -o assets/hdri/passendorf_snow_1k.exr https://dl.polyhaven.org/file/ph-assets/HDRIs/exr/1k/passendorf_snow_1k.exr
```
Then run game, real winter sky reflections load automatically.

## CC0 textures (Poly Haven)
```bash
mkdir -p assets/textures
cd assets/textures
for f in snow_02_diff_1k snow_02_nor_gl_1k snow_02_rough_1k; do curl -L -o $f.jpg https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/snow_02/$f.jpg; done
curl -L -o asphalt_snow_diff_1k.jpg https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/asphalt_snow/asphalt_snow_diff_1k.jpg
cd ../..
```

## Hero SUV model (CC0 Mint White SUV)
```bash
mkdir -p assets/models && curl -L -o assets/models/hero_suv.glb https://mint.gg/free-3d-models/download/white-suv.glb
```
Then run game, realistic hero SUV loads automatically.
