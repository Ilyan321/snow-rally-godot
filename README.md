# Snow Rally (Godot)

Open-world snow valley rally. Godot 4.3, Forward+, runs on integrated graphics.

## Run
Download Godot 4.3 Linux binary, then:
`~/Godot_v4.3-stable_linux.x86_64 --path ~/snow-rally-godot`
Press Play / F5.

## Controls
- WASD / arrows drive, Space handbrake, R reset to nearest road
- T cycle tyres (snow/ice/studded/all-terrain): grip differs on packed
  road, deep snow and ice; surface shown on the speedo dial
- H hazard lights
- C camera: chase -> hood -> driver (first-person interior, wheel turns with steering)
- E start challenge at gold flag
- M full map (labels, home/challenge/viewpoint icons), Esc close map
- N jump time: morning -> noon -> dusk -> night (auto cycle ~6 min, HUD clock)
- Home/garage: east of spawn, gold beacon + HOME sign, driveway from main road at z=232, G near home
- G garage panel, B buy Kestrel Hatch R, P paint cycle
- 1/2/3 quality Balanced/High/Ultra

## HUD (batch 13)
Arc speedometer bottom-right (scripts/speedo.gd): needle, gold
progress arc, ticks/numbers 0-200 with redline from 160, digital
km/h and current surface on the dial; redraws throttled to ~15 Hz
and only when the shown speed/surface changes. FPS counter is a
small dark chip above the dial; title, clock, challenge and prompt
text sit on flat dark backing chips. Minimap unchanged.

## Audio (batch 14)
All procedural, generated in code, no audio files. Engine loop with
an idle/load pitch curve (revs with pedal at low speed, road speed
takes over), wind noise rising in volume/pitch with speed, and tyre
noise crossfaded by surface: packed-road rumble, deep-snow crunch,
quiet ice hiss, plus drift scrub. Layer gains are constants at the
top of the audio section in scripts/main.gd if levels need tuning.

## Content
1.2 km playable valley + MultiMesh backdrop forest/mountain ring to ~1.2 km radius,
village roadside chalets, frozen lake, pine forest, mountain pass, quarry, zone signs.
10 challenges, levels, medals, credits/XP save, home/garage, minimap + GPS line.
12 graphics keywords: procedural noise, normal maps, roughness, SSAO/SSIL,
procedural sky synced to the sun/moon path, soft shadows, lake ice shader,
particles, volumetric fog, speed FOV, ACES colour grade.

Web version: https://snow-rally.vercel.app

## Sky / time of day
Procedural sky driven by one sun path (batch 12): sunrise 06:48,
sunset 18:42, moonlight at night; sky, fog, ambient, exposure,
lamps and headlights all derive from solar elevation. The old
Passendorf HDRI panorama is no longer loaded (it froze the sky at
noon while the clock cycled); the file may still sit in assets/hdri.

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

## Driver interior (Blender, own model)
Driver view works out of the box (code-built fallback interior). For the
Blender-modelled interior, generate the glb once, then open the project
in the Godot editor once so it imports (or run Godot with --import):
```bash
blender -b --python tools/blender_make_interior.py -- --out assets/models/interior.glb
```
