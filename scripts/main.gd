extends Node3D
# Snow Rally Godot: builds valley, village, pines, car, camera in code.
# Same layout as web/Unity versions. Press Play, WASD drive, Space handbrake.

var car: VehicleBody3D
var camera: Camera3D
var steer := 0.0
var throttle_smooth := 0.0
var brake_smooth := 0.0
# Batch 2 caches: identical materials/meshes/textures/shapes are shared
# instead of rebuilt per box/house. Callers that mutate a material after
# _mat() take .duplicate() so the shared copy stays clean.
var _mat_cache := {}
var _box_mesh_cache := {}
var _noise_cache := {}
var _shape_cache := {}
var _contact_cache := {}
var _phys_mat: PhysicsMaterial
var snow_particles: GPUParticles3D
var spray_emitters: Array = []
var exhaust_emitter: GPUParticles3D
var car_paint_mat: StandardMaterial3D
var _minimap_accum := 1.0
var _minimap_was_full := false
# Batch 4 dynamic resolution: render scale adapts to hold ~30 FPS on
# Intel UHD. Ceiling/floor per quality tier; Ultra stays fixed 1.0.
var _dyn_scale := 0.75
var _dyn_ceiling := 0.75
var _dyn_floor := 0.5
var _frame_ema := 1.0 / 30.0
var _dyn_timer := 0.0
var _dyn_cooldown := 0.0
var _dyn_warmup := 2.5
# Batch 5 camera modes: 0 chase, 1 hood, 2 driver (C cycles, persisted).
# Interior (Blender glb if present, else code fallback) shows only in
# driver view, so chase/hood pay zero draw calls for it.
var camera_mode := 0
var interior_root: Node3D
var steering_wheel: Node3D
var interior_source := "none"
var _wheel_test_deg := -999.0
# Batch 6 terrain: one cached noise (was a new FastNoiseLite per _height
# call, ~78k allocations at startup).
var _terrain_noise: FastNoiseLite
# Batch 7 hero wheels/lights: overlay wheels spin+steer with the physics
# wheels over the glb's baked static wheels; brake/reverse/hazard mats
# are driven from pedal state in _process.
var brake_light_mat: StandardMaterial3D
var reverse_light_mat: StandardMaterial3D
var hazard_light_mat: StandardMaterial3D
var hazards_on := false
var _side_test := false
# Batch 8 spray/smoke look: one shared soft sprite for every particle
# system (was hard square quads), colour-ramp fade + scale-curve growth.
var _soft_sprite: ImageTexture
var _spray_test := false
# Batch 9 surface physics: per-wheel grip by surface (packed road /
# shoulder / deep snow / lake+river ice), tyre choice modifies it,
# deep snow drags, R resets to the nearest road. State below is the
# car-centre surface for HUD/spray plus the mean deep-snow factor
# across the four wheels for drag; no new draw calls.
var _surface_name := "Packed road"
var _spray_surface := 0.45
var _deep_factor := 0.0
# Batch 14 audio: centre surface weights (road/deep/ice) crossfade
# the three tyre-noise loops, so tone follows the same blended
# classification as grip and spray.
var _surf_road_w := 1.0
var _surf_deep_w := 0.0
var _surf_ice_w := 0.0
var wind_player: AudioStreamPlayer
var tyre_road_player: AudioStreamPlayer
var tyre_deep_player: AudioStreamPlayer
var tyre_ice_player: AudioStreamPlayer
var _engine_db := -22.0
var _engine_pitch_state := 0.70
var _wind_db := -60.0
var _wind_pitch_state := 0.75
var _tyre_road_db := -60.0
var _tyre_deep_db := -60.0
var _tyre_ice_db := -60.0

func _ready() -> void:
	_build_environment()
	_build_terrain()
	_build_village()
	_build_forest()
	_build_roads()
	_build_roadside()
	_build_props()
	_build_landmarks()
	_build_village_pines()
	_build_mountains()
	_build_backdrop()
	_build_zone_signs()
	_build_parked_cars()
	_build_collectibles()
	beacon = MeshInstance3D.new()
	var beacon_mesh := CylinderMesh.new()
	beacon_mesh.top_radius = 1.6
	beacon_mesh.bottom_radius = 2.4
	beacon_mesh.height = 34.0
	beacon.mesh = beacon_mesh
	var beacon_mat := StandardMaterial3D.new()
	beacon_mat.albedo_color = Color(0.85, 0.68, 0.28, 0.20)
	beacon_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beacon_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beacon.material_override = beacon_mat
	beacon.visible = false
	add_child(beacon)
	_contact_ao(self, Vector3(82, 0.05, 232), 9.0, 0.28)
	_build_lamps()
	_build_snow()
	_build_hud()
	_build_challenges()
	_load_save()
	_apply_quality(clampi(int(save_data.get("quality", 1)), 1, 3))
	_build_home()
	_build_reflection_probes()
	for hx in [-90.0, -35.0, 75.0, 120.0]:
		make_particles(self, Vector3(hx, 9.6, hx * 0.45), 55, 4.2, Color(0.78, 0.80, 0.82, 0.26), 1.15, 1.6, 0.42, Vector3(0.45, 1.0, 0.15), 10.0, 2.8, 0.25)
	car = _build_car()
	# Batch 8: rooster tails from all four contact patches, thrown
	# backward/up/outward; rear pair carries the cloud, front pair is
	# finer. local_coords off in make_particles, so spray hangs in the
	# world as a trail instead of riding rigidly with the car.
	for sx in [-1.0, 1.0]:
		spray_emitters.append(make_particles(car, Vector3(0.85 * sx, 0.16, -1.72), 170, 0.95, Color(0.95, 0.96, 0.97, 0.34), 0.42, 6.0, -3.4, Vector3(0.38 * sx, 0.62, -1.0), 24.0, 2.6, 1.4))
		spray_emitters.append(make_particles(car, Vector3(0.85 * sx, 0.14, 1.32), 80, 0.7, Color(0.95, 0.96, 0.97, 0.24), 0.30, 4.6, -3.4, Vector3(0.30 * sx, 0.5, -1.0), 22.0, 2.2, 1.4))
	# Cold exhaust vapour: drifts back, buoyantly rises, puffs grow.
	exhaust_emitter = make_particles(car, Vector3(-0.62, 0.32, -2.62), 90, 1.5, Color(0.90, 0.92, 0.94, 0.22), 0.24, 2.4, 0.65, Vector3(0.0, 0.25, -1.0), 14.0, 3.2, 0.9)
	_build_audio()
	camera_mode = clampi(int(save_data.get("camera", 0)), 0, 2)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--cam="):
			camera_mode = {"chase": 0, "hood": 1, "driver": 2}.get(arg.trim_prefix("--cam="), camera_mode)
			_side_test = arg == "--cam=side"
		elif arg == "--spray":
			_spray_test = true
		elif arg.begins_with("--speedo="):
			# Screenshot/test hook: --speedo=87 holds the dial needle.
			if speedo:
				speedo.test_kmh = float(arg.trim_prefix("--speedo="))
		elif arg.begins_with("--hour="):
			# Screenshot/test hook: --hour=18.6 sets the clock.
			day_time = clampf(float(arg.trim_prefix("--hour=")) / 24.0, 0.0, 0.999)
		elif arg.begins_with("--wheel="):
			_wheel_test_deg = float(arg.trim_prefix("--wheel="))
		elif arg.begins_with("--at="):
			# Screenshot/test hook: --at=x,z,heading_deg teleports the car.
			var parts := arg.trim_prefix("--at=").split(",")
			if parts.size() >= 2:
				var ax := float(parts[0])
				var az := float(parts[1])
				car.global_position = Vector3(ax, _height(ax, az) + 2.0, az)
				car.linear_velocity = Vector3.ZERO
				car.angular_velocity = Vector3.ZERO
				if parts.size() >= 3:
					car.rotation.y = deg_to_rad(float(parts[2]))
	camera = Camera3D.new()
	camera.fov = 62.0
	camera.near = 0.04
	camera.far = 2500.0
	camera.global_position = Vector3(40, 4.2, 216)
	add_child(camera)
	print("Snow Rally camera mode ", camera_mode, " interior ", interior_source)
	# Batch 12: verify the sun path numerically across the day
	# (continuity at midnight and twilight is the point).
	for check_hour in [0.0, 5.0, 6.8, 8.64, 13.0, 18.6, 19.5, 22.0, 23.9]:
		var st := _sun_state(check_hour)
		print("sun_check hour=", check_hour, " elev=", snappedf(float(st["elev"]), 0.1), " yaw=", snappedf(float(st["yaw"]), 0.1), " energy=", snappedf(float(st["energy"]), 0.01), " night=", snappedf(float(st["night"]), 0.01), " lamp=", snappedf(float(st["lamp"]), 0.01))
	# Batch 9: verify surface classification numerically at known
	# points (like batch 6 road_grade), grip for the saved tyre.
	var check_tyre := str(save_data.get("tyres", "snow"))
	for check in [["road_centre", Vector2(40, 205)], ["shoulder", Vector2(54, 205)], ["deep_snow", Vector2(140, 300)], ["lake_ice", Vector2(-370, 60)], ["river_ice", Vector2(410, 395)]]:
		var s := _surface_at(check[1], check_tyre)
		print("surface_check ", check[0], " tyre=", check_tyre, " name=", s["name"], " grip=", snappedf(float(s["grip"]), 0.01), " deep=", snappedf(float(s["deep"]), 0.01), " spray=", snappedf(float(s["spray"]), 0.01))

# Batch 14 procedural audio layers: engine (existing 55+110 Hz loop,
# now with an idle/load pitch curve), wind noise that rises with
# speed, and three tyre-noise loops crossfaded by surface weight
# (packed road low rumble, deep snow soft crunch, ice quiet hiss).
# All generated in code, no binary assets. Volumes/pitch are smoothed
# every frame with plain math, no allocations in the update.
const _WIND_GAIN := 0.20
const _TYRE_ROAD_GAIN := 0.14
const _TYRE_DEEP_GAIN := 0.22
const _TYRE_ICE_GAIN := 0.06
func _noise_loop(seconds: float, coeff: float, bright: float, grain: float, seed_value: int, swell_cycles: float = 0.0) -> AudioStreamWAV:
	# White noise through a one-pole lowpass in generation; coeff sets
	# the tone (small = dark rumble, large = bright hiss), bright adds
	# raw white on top, grain amplitude-modulates for snow crunch.
	# The head is crossfaded from the tail continuation so the loop
	# point has no click. 16-bit, 22050 Hz, peak-normalised.
	var rate := 22050
	var count := int(seconds * float(rate))
	var fade := rate / 4
	var raw := PackedFloat32Array()
	raw.resize(count + fade)
	var state := seed_value
	var y := 0.0
	var peak := 0.001
	for i in count + fade:
		state = (state * 1103515245 + 12345) & 0x7fffffff
		var white := float(state) / 1073741824.0 - 1.0
		y += coeff * (white - y)
		var v := (y + bright * white) * (1.0 + grain * (absf(white) - 0.5))
		raw[i] = v
		peak = maxf(peak, absf(v))
	var data := PackedByteArray()
	data.resize(count * 2)
	var norm := 0.82 / peak
	var sum_sq := 0.0
	for i in count:
		var v := raw[i]
		if i < fade:
			v = lerpf(raw[count + i], raw[i], float(i) / float(fade))
		if swell_cycles > 0.0:
			v *= 0.78 + 0.22 * sin(TAU * swell_cycles * float(i) / float(count))
		v = clampf(v * norm, -1.0, 1.0)
		sum_sq += v * v
		data.encode_s16(i * 2, int(v * 32767.0))
	print("audio_loop coeff=", coeff, " seconds=", seconds, " rms_db=", snappedf(linear_to_db(sqrt(sum_sq / float(count))), 0.1))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = count
	return wav


func _audio_player(stream: AudioStream, volume_db: float) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = volume_db
	add_child(player)
	player.play()
	return player


func _build_audio() -> void:
	engine_player = AudioStreamPlayer.new()
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_8_BITS
	wav.mix_rate = 22050
	var data := PackedByteArray()
	for i in 22050:
		data.append(128 + int(52.0 * sin(TAU * 55.0 * float(i) / 22050.0) + 24.0 * sin(TAU * 110.0 * float(i) / 22050.0)))
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = 22050
	engine_player.stream = wav
	engine_player.volume_db = _engine_db
	engine_player.pitch_scale = _engine_pitch_state
	add_child(engine_player)
	engine_player.play()
	# Wind: dark whoosh with a slow baked swell, silent at low speed.
	wind_player = _audio_player(_noise_loop(3.0, 0.12, 0.02, 0.0, 1234567, 2.0), -60.0)
	# Tyre surfaces: road rumble, deep-snow crunch, ice hiss.
	tyre_road_player = _audio_player(_noise_loop(2.0, 0.05, 0.01, 0.15, 7654321), -60.0)
	tyre_deep_player = _audio_player(_noise_loop(2.0, 0.30, 0.16, 0.9, 24681357), -60.0)
	tyre_ice_player = _audio_player(_noise_loop(2.0, 0.65, 0.22, 0.0, 13579246), -60.0)
	print("audio layers engine=55hz wind=3.0s tyre_road/deep/ice=2.0s mix_rate=22050 players=5")
	# Verify the mix curves numerically at known speed/surface points
	# (like sun_check/surface_check); actual loudness needs Ilyan ears.
	for check in [[0.0, 1.0, 0.0, 0.0], [14.0, 1.0, 0.0, 0.0], [28.0, 1.0, 0.0, 0.0], [14.0, 0.0, 1.0, 0.0], [14.0, 0.0, 0.0, 1.0], [42.0, 1.0, 0.0, 0.0]]:
		var spd := float(check[0])
		print("audio_check speed_ms=", spd, " wind_db=", snappedf(_amp_db(_wind_amp(spd)), 0.1), " tyre_road_db=", snappedf(_amp_db(_tyre_amp(spd, _TYRE_ROAD_GAIN, float(check[1]))), 0.1), " tyre_deep_db=", snappedf(_amp_db(_tyre_amp(spd, _TYRE_DEEP_GAIN, float(check[2]))), 0.1), " tyre_ice_db=", snappedf(_amp_db(_tyre_amp(spd, _TYRE_ICE_GAIN, float(check[3]))), 0.1), " engine_pitch_cruise=", snappedf(_engine_pitch(spd, 0.4), 0.01), " engine_pitch_load=", snappedf(_engine_pitch(spd, 1.0), 0.01))


func _amp_db(amp: float) -> float:
	return -60.0 if amp <= 0.001 else maxf(linear_to_db(amp), -60.0)


func _wind_amp(speed_ms: float) -> float:
	# Nothing below ~22 km/h, then rises faster than linear.
	return pow(clampf((speed_ms - 6.0) / 36.0, 0.0, 1.0), 1.5) * _WIND_GAIN


func _tyre_amp(speed_ms: float, gain: float, weight: float) -> float:
	return clampf(speed_ms / 16.0, 0.0, 1.0) * gain * weight


func _engine_pitch(speed_ms: float, throttle: float) -> float:
	# Idle 0.70, revs rise with pedal load at low speed (launch feel),
	# road speed takes over with a steeper-than-linear curve.
	var rpm := clampf(speed_ms / 46.0, 0.0, 1.0)
	return clampf(0.70 + 1.15 * pow(rpm, 1.35) + 0.28 * absf(throttle) * (1.0 - rpm * 0.6), 0.70, 2.10)


func _update_audio(delta: float, speed_ms: float, lateral: float) -> void:
	if not engine_player:
		return
	var k_vol := 1.0 - exp(-5.0 * delta)
	var k_pitch := 1.0 - exp(-7.0 * delta)
	var sf := clampf(speed_ms / 45.0, 0.0, 1.0)
	# Engine: pitch by load curve, volume swells a little with pedal.
	_engine_pitch_state = lerpf(_engine_pitch_state, _engine_pitch(speed_ms, throttle_smooth), k_pitch)
	_engine_db = lerpf(_engine_db, -22.0 + 4.0 * absf(throttle_smooth) + 2.0 * sf, k_vol)
	engine_player.pitch_scale = _engine_pitch_state
	engine_player.volume_db = _engine_db
	# Wind: volume and pitch both climb with speed.
	_wind_db = lerpf(_wind_db, _amp_db(_wind_amp(speed_ms)), k_vol)
	_wind_pitch_state = lerpf(_wind_pitch_state, 0.75 + 0.85 * sf, k_pitch)
	if wind_player:
		wind_player.volume_db = _wind_db
		wind_player.pitch_scale = _wind_pitch_state
	# Tyres: crossfade by surface weight; drift scrub lifts road/ice.
	var scrub := 1.0 + 0.6 * clampf(lateral / 9.0, 0.0, 1.0)
	_tyre_road_db = lerpf(_tyre_road_db, _amp_db(_tyre_amp(speed_ms, _TYRE_ROAD_GAIN, _surf_road_w) * scrub), k_vol)
	_tyre_deep_db = lerpf(_tyre_deep_db, _amp_db(_tyre_amp(speed_ms, _TYRE_DEEP_GAIN, _surf_deep_w)), k_vol)
	_tyre_ice_db = lerpf(_tyre_ice_db, _amp_db(_tyre_amp(speed_ms, _TYRE_ICE_GAIN, _surf_ice_w) * scrub), k_vol)
	if tyre_road_player:
		tyre_road_player.volume_db = _tyre_road_db
		tyre_road_player.pitch_scale = clampf(0.70 + speed_ms / 28.0, 0.70, 1.90)
	if tyre_deep_player:
		tyre_deep_player.volume_db = _tyre_deep_db
		tyre_deep_player.pitch_scale = clampf(0.65 + speed_ms / 34.0, 0.65, 1.70)
	if tyre_ice_player:
		tyre_ice_player.volume_db = _tyre_ice_db
		tyre_ice_player.pitch_scale = clampf(0.90 + speed_ms / 30.0, 0.90, 2.00)


func _noise_texture(freq: float, contrast: float = 0.55) -> NoiseTexture2D:
	var key := "%.4f|%.3f" % [freq, contrast]
	if _noise_cache.has(key):
		return _noise_cache[key]
	var tex := NoiseTexture2D.new()
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	var noise := FastNoiseLite.new()
	noise.frequency = freq
	noise.fractal_octaves = 4
	tex.noise = noise
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0 - contrast, 1.0 - contrast, 1.0 - contrast))
	ramp.set_color(1, Color(1, 1, 1))
	tex.color_ramp = ramp
	_noise_cache[key] = tex
	return tex

func _tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path)
	return null

func _mat(color: Color, roughness := 0.9, metallic := 0.0) -> StandardMaterial3D:
	var key := "%s|%.3f|%.3f" % [color.to_html(), roughness, metallic]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	_mat_cache[key] = m
	return m

func _build_environment() -> void:
	var sun := DirectionalLight3D.new()
	sun_ref = sun
	sun.rotation_degrees = Vector3(-38, -35, 0)
	sun.light_energy = 2.35
	sun.light_color = Color(1.0, 0.88, 0.72)
	sun.shadow_enabled = true
	sun.shadow_blur = 1.35
	sun.directional_shadow_max_distance = 320.0
	sun.shadow_opacity = 0.84
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_split_1 = 0.06
	sun.directional_shadow_split_2 = 0.16
	sun.directional_shadow_split_3 = 0.38
	sun.directional_shadow_blend_splits = true
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 0.9
	sun.light_angular_distance = 0.7
	sun.light_volumetric_fog_energy = 1.25
	add_child(sun)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.02, 0.22, 0.62)
	sky_mat.sky_horizon_color = Color(0.45, 0.68, 0.92)
	sky_mat.sky_energy_multiplier = 1.25
	sky_mat.sun_angle_max = 18.0
	sky_mat.sun_curve = 0.08
	sky_mat.energy_multiplier = 1.1
	sky_mat.ground_bottom_color = Color(0.38, 0.48, 0.62)
	sky_mat.ground_horizon_color = Color(0.78, 0.84, 0.92)
	sky_mat_ref = sky_mat
	sky.sky_material = sky_mat
	# Batch 12 light/time coherence: the procedural sky is always the
	# visible sky. The Passendorf HDRI used to override it whenever the
	# file existed, so the baked daytime panorama (and its sun and
	# mountain horizon) stayed put while the directional sun, fog and
	# clock cycled through dusk and night around it, and ambient light
	# came from that frozen noon image. The ridge mesh (batch 10) is
	# the horizon now; the HDRI file stays in assets/ unused.
	# Radiance 128: sky colours change with time of day, and a smaller
	# radiance map makes those updates cheap on Intel UHD. Ambient from
	# a snow sky is soft either way.
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_sky_contribution = 0.85
	e.fog_enabled = true
	e.fog_light_color = Color(0.62, 0.76, 0.92)
	# Batch 10 aerial fog: 0.00038 hazes the 900 m+ ridge layers into
	# depth (was 0.00012, backdrop read as flat cut-outs at full contrast).
	e.fog_density = 0.00038
	e.fog_sky_affect = 0.35
	e.tonemap_exposure = 0.74
	e.ambient_light_energy = 0.55
	e.ambient_light_color = Color(0.62, 0.76, 1.0)
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.adjustment_enabled = true
	e.adjustment_brightness = 0.98
	e.adjustment_contrast = 1.16
	e.adjustment_saturation = 1.14
	e.glow_intensity = 0.55
	e.glow_strength = 0.85
	e.glow_bloom = 0.08
	e.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	e.glow_hdr_threshold = 1.05
	e.glow_hdr_scale = 1.6
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.glow_enabled = true
	e.ssao_enabled = true
	e.ssao_radius = 2.2
	e.ssao_intensity = 2.4
	e.ssao_power = 1.35
	e.ssao_detail = 0.6
	e.ssao_horizon = 0.06
	e.ssao_sharpness = 0.98
	e.ssil_enabled = true
	e.ssil_radius = 5.0
	e.ssil_intensity = 0.85
	e.sdfgi_enabled = true
	e.sdfgi_use_occlusion = true
	e.sdfgi_bounce_feedback = 0.55
	e.sdfgi_cascades = 4
	e.sdfgi_min_cell_size = 0.35
	e.volumetric_fog_enabled = true
	e.volumetric_fog_density = 0.0016
	e.volumetric_fog_albedo = Color(0.82, 0.87, 0.90)
	e.volumetric_fog_emission = Color(0.10, 0.13, 0.16)
	e.volumetric_fog_anisotropy = 0.72
	e.volumetric_fog_length = 180.0
	e.volumetric_fog_detail_spread = 2.0
	e.fog_sun_scatter = 0.28
	e.fog_height = 26.0
	e.fog_height_density = 0.012
	env.environment = e
	env_ref = e
	add_child(env)
	_apply_quality(1)  # Balanced default: Intel UHD friendly

func _apply_quality(level: int) -> void:
	quality_level = level
	var vp := get_viewport()
	if level == 1:  # Balanced: dynamic 0.50-0.75, FSR upscale
		_dyn_ceiling = 0.75
		_dyn_floor = 0.5
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if RenderingServer.get_rendering_device() != null else Viewport.SCALING_3D_MODE_BILINEAR
		vp.msaa_3d = Viewport.MSAA_DISABLED
		if env_ref:
			env_ref.sdfgi_enabled = false
			env_ref.ssil_enabled = false
			env_ref.ssao_enabled = false
			env_ref.volumetric_fog_enabled = false
		RenderingServer.directional_shadow_atlas_set_size(2048, true)
		RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_LOW)
		RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_LOW)
		if sun_ref:
			sun_ref.directional_shadow_max_distance = 220.0
			sun_ref.shadow_blur = 1.0
	elif level == 2:  # High: dynamic 0.60-0.90, FSR upscale
		_dyn_ceiling = 0.9
		_dyn_floor = 0.6
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if RenderingServer.get_rendering_device() != null else Viewport.SCALING_3D_MODE_BILINEAR
		vp.msaa_3d = Viewport.MSAA_2X
		if env_ref:
			env_ref.sdfgi_enabled = false
			env_ref.ssil_enabled = false
			env_ref.ssao_enabled = true
			env_ref.volumetric_fog_enabled = true
		RenderingServer.directional_shadow_atlas_set_size(4096, true)
		RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM)
		RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM)
		if sun_ref:
			sun_ref.directional_shadow_max_distance = 280.0
			sun_ref.shadow_blur = 1.2
	else:  # Ultra: fixed native, visuals unchanged
		_dyn_ceiling = 1.0
		_dyn_floor = 1.0
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		vp.msaa_3d = Viewport.MSAA_2X
		if env_ref:
			env_ref.sdfgi_enabled = true
			env_ref.ssil_enabled = true
			env_ref.ssao_enabled = true
			env_ref.volumetric_fog_enabled = true
		RenderingServer.directional_shadow_atlas_set_size(4096, true)
		RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_HIGH)
		RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_HIGH)
		if sun_ref:
			sun_ref.directional_shadow_max_distance = 320.0
			sun_ref.shadow_blur = 1.35
	# Start each tier at its ceiling; dynamic pass steps down only if the
	# frame-time EMA says the GPU cannot hold ~30 FPS there.
	_dyn_scale = _dyn_ceiling
	vp.scaling_3d_scale = _dyn_scale
	_frame_ema = 1.0 / 30.0
	_dyn_timer = 0.0
	_dyn_cooldown = 0.0
	_dyn_warmup = 2.5
	if garage_label:
		garage_label.text = "Quality %s (1 Balanced 2 High 3 Ultra)" % ["", "Balanced", "High", "Ultra"][level]

# Dynamic resolution controller. Frame-time EMA (not instantaneous FPS,
# which jitters with physics hitches), evaluated twice a second, one
# 0.05 step at a time with a 1.5 s cooldown and a wide hysteresis band
# (down below ~27 FPS, up only above ~40 FPS) so scale never oscillates.
# Balanced floor 0.50 = quarter pixel count, the big Intel UHD lever.
func _update_dynamic_resolution(delta: float) -> void:
	if quality_level >= 3:
		return
	if _dyn_warmup > 0.0:
		_dyn_warmup -= delta
		return
	if delta > 0.0 and delta < 0.25:  # ignore tab-out / load hitches
		_frame_ema = lerpf(_frame_ema, delta, 0.04)
	_dyn_timer += delta
	_dyn_cooldown = maxf(_dyn_cooldown - delta, 0.0)
	if _dyn_timer < 0.5 or _dyn_cooldown > 0.0:
		return
	_dyn_timer = 0.0
	var fps_ema := 1.0 / maxf(_frame_ema, 0.001)
	var next := _dyn_scale
	if fps_ema < 27.0 and _dyn_scale > _dyn_floor:
		next = maxf(_dyn_scale - 0.05, _dyn_floor)
	elif fps_ema > 40.0 and _dyn_scale < _dyn_ceiling:
		next = minf(_dyn_scale + 0.05, _dyn_ceiling)
	if next != _dyn_scale:
		_dyn_scale = next
		get_viewport().scaling_3d_scale = _dyn_scale
		_dyn_cooldown = 1.5
		_frame_ema = 1.0 / 30.0  # re-measure at the new scale

# Batch 6 terrain truth. _height is the single source for mesh, collision
# and every prop base, so sculpting here grounds everything at once:
# quarry terraces NW, frozen river channel SE, and road corridors graded
# to y=0 so the flat road ribbons stop burying/floating past the village
# flat (south road terrain was up to ~18 m above its ribbon). Corridor
# feather 6.5-30 m makes cut/fill banks; slope rock colour sells them.
const _ROAD_CORRIDORS := [
	[Vector2(40, -320), Vector2(40, 410)],    # main street + pass/south track
	[Vector2(-210, 0), Vector2(210, 0)],      # cross street
	[Vector2(-210, -200), Vector2(-210, 320)], # west / lake road
	[Vector2(-260, 430), Vector2(260, 430)],  # south shore road
	[Vector2(40, 232), Vector2(90, 232)],     # home driveway
]
const _RIVER_A := Vector2(240, 570)
const _RIVER_B := Vector2(580, 220)
# Batch 9 tyre grip by surface. Road column keeps the batch 2 values
# exactly so packed-road feel does not regress; off-road the choice
# matters: snow tyres bite deepest in powder, studded own the ice,
# ice tyres are second on ice but helpless in deep snow, all-terrain
# is the compromise everywhere and best nowhere.
const _TYRE_GRIP := {
	"snow": {"road": 2.6, "deep": 2.05, "ice": 1.05},
	"ice": {"road": 2.85, "deep": 1.55, "ice": 1.85},
	"studded": {"road": 3.05, "deep": 1.85, "ice": 2.45},
	"allterrain": {"road": 2.45, "deep": 1.90, "ice": 1.25},
}

func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return p.distance_to(a + ab * t)

# Classify a ground point into blended surface weights so grip never
# pops at an edge: packed road full within 7 m of a corridor centre,
# shoulder blend out to 24 m, deep snow beyond; lake ice inside
# r=170 fading to the r=190 shoreline, river ice within 9 m fading
# to 16 m. Road wins over ice where a corridor crosses the lake
# circle (west road), ice only takes the non-road share. Returns the
# blended grip for the tyre, deep-snow factor (drag), spray factor
# (batch 8 values, now blended) and the HUD name.
func _surface_at(p: Vector2, tyre: String) -> Dictionary:
	var road_d := 1e9
	for seg in _ROAD_CORRIDORS:
		road_d = minf(road_d, _seg_dist(p, seg[0], seg[1]))
	var lake_w := 1.0 - smoothstep(170.0, 190.0, p.distance_to(Vector2(-370, 60)))
	var river_w := 1.0 - smoothstep(9.0, 16.0, _seg_dist(p, _RIVER_A, _RIVER_B))
	var road_w := 1.0 - smoothstep(7.0, 24.0, road_d)
	var rest := 1.0 - road_w
	var ice_w := rest * maxf(lake_w, river_w)
	var deep_w := rest - ice_w
	var table: Dictionary = _TYRE_GRIP.get(tyre, _TYRE_GRIP["snow"])
	var grip := road_w * float(table["road"]) + deep_w * float(table["deep"]) + ice_w * float(table["ice"])
	var surf_name := "Deep snow"
	if ice_w >= road_w and ice_w >= deep_w and ice_w > 0.0:
		surf_name = "Lake ice" if lake_w >= river_w else "River ice"
	elif road_w >= 0.75:
		surf_name = "Packed road"
	elif road_w >= 0.2:
		surf_name = "Shoulder"
	return {
		"grip": grip,
		"deep": deep_w,
		"road": road_w,
		"ice": ice_w,
		"spray": road_w * 0.45 + deep_w * 1.0 + ice_w * 0.18,
		"name": surf_name,
	}

func _height(x: float, z: float) -> float:
	if _terrain_noise == null:
		_terrain_noise = FastNoiseLite.new()
		_terrain_noise.frequency = 0.004
	var n := _terrain_noise
	var h := n.get_noise_2d(x + 2500.0, z + 2500.0) * 7.0 + 7.0
	var edge := maxf(absf(x), absf(z)) / 600.0
	h += pow(clampf((edge - 0.55) / 0.45, 0.0, 1.0), 2.0) * 130.0
	var lake := Vector2(x, z).distance_to(Vector2(-370, 60))
	h = lerpf(-4.0, h, clampf((lake - 190.0) / 90.0, 0.0, 1.0))
	var village := Vector2(x, z).length()
	h = lerpf(0.0, h, clampf((village - 150.0) / 90.0, 0.0, 1.0))
	# Quarry: terraced bowl, ring radius jittered by noise so benches are
	# not perfect circles. 3.2 m benches every ~28 m down to a -12 m floor.
	var quarry := Vector2(x, z).distance_to(Vector2(-390, -360))
	if quarry < 185.0:
		var qd := quarry + n.get_noise_2d(x * 2.5 + 900.0, z * 2.5 - 700.0) * 11.0
		var bench := -12.0 + floorf(maxf(qd, 0.0) / 28.0) * 3.2
		var qw := 1.0 - smoothstep(120.0, 185.0, quarry)
		h = lerpf(h, bench, qw)
	# Frozen river channel SE: shallow carved line, pale ice in vertex colour.
	var river := _seg_dist(Vector2(x, z), _RIVER_A, _RIVER_B)
	if river < 46.0:
		var rw := 1.0 - smoothstep(13.0, 46.0, river)
		# Fade out on high ground so the channel never trenches the rim.
		h = lerpf(h, minf(h, -2.6), rw * 0.9 * (1.0 - smoothstep(6.0, 14.0, h)))
	# Road corridors last: grade wins over lake/quarry/river so ribbons,
	# roadside chalets, signs and the driveway sit on the ground.
	var p := Vector2(x, z)
	for seg in _ROAD_CORRIDORS:
		var d := _seg_dist(p, seg[0], seg[1])
		# Feather widens with cut/fill depth so an 18 m bank spreads over
		# ~70 m of gentle slope instead of a 24 m canyon wall.
		var feather := 30.0 + minf(absf(h) * 2.4, 58.0)
		if d < feather:
			h = lerpf(h, 0.0, 1.0 - smoothstep(6.5, feather, d))
	return h

func _build_terrain() -> void:
	# Batch 6: true normals + tangents from the height grid (was PlaneMesh
	# up-normals everywhere, so slopes shaded flat and the snow shader had
	# no tangent frame), slope-based rock in vertex colour (alpha = rock
	# factor for the shader), curvature shading to ground hollows/crests.
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(1200, 1200)
	mesh.subdivide_width = 160
	mesh.subdivide_depth = 160
	var arrays := mesh.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var side := int(round(sqrt(float(verts.size()))))  # PlaneMesh: subdivide+2 per side
	var step := 1200.0 / float(side - 1)
	var grid := {}
	for i in verts.size():
		var h := _height(verts[i].x, verts[i].z)
		verts[i].y = h
		grid[Vector2i(roundi((verts[i].x + 600.0) / step), roundi((verts[i].z + 600.0) / step))] = h
	var colors := PackedColorArray()
	colors.resize(verts.size())
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	var tangents := PackedFloat32Array()
	tangents.resize(verts.size() * 4)
	var max_slope := 0.0
	for i in verts.size():
		var x := verts[i].x
		var z := verts[i].z
		var h := verts[i].y
		var gx := Vector2i(roundi((x + 600.0) / step), roundi((z + 600.0) / step))
		var hl: float = grid.get(gx + Vector2i(-1, 0), h)
		var hr: float = grid.get(gx + Vector2i(1, 0), h)
		var hu: float = grid.get(gx + Vector2i(0, -1), h)
		var hd: float = grid.get(gx + Vector2i(0, 1), h)
		var dhdx := (hr - hl) / (2.0 * step)
		var dhdz := (hd - hu) / (2.0 * step)
		var normal := Vector3(-dhdx, 1.0, -dhdz).normalized()
		normals[i] = normal
		var tangent := Vector3(1.0, dhdx, 0.0).normalized()
		tangents[i * 4] = tangent.x
		tangents[i * 4 + 1] = tangent.y
		tangents[i * 4 + 2] = tangent.z
		tangents[i * 4 + 3] = 1.0
		var grad := sqrt(dhdx * dhdx + dhdz * dhdz)
		max_slope = maxf(max_slope, grad)
		var c := Color(0.82, 0.86, 0.90)
		if Vector2(x, z).distance_to(Vector2(390, 170)) < 235.0:
			c = c.lerp(Color(0.72, 0.78, 0.74), 0.45)
		var quarry_d := Vector2(x, z).distance_to(Vector2(-390, -360))
		var quarry_w := 1.0 - smoothstep(95.0, 165.0, quarry_d)
		c = c.lerp(Color(0.53, 0.50, 0.45), quarry_w * 0.65)
		var river_d := _seg_dist(Vector2(x, z), _RIVER_A, _RIVER_B)
		c = c.lerp(Color(0.62, 0.76, 0.86), (1.0 - smoothstep(9.0, 26.0, river_d)) * 0.8)
		# Snow holds on gentle ground, sheds off steep faces: rock by true
		# gradient, earlier at altitude where wind strips it.
		var rock := smoothstep(0.58, 1.30, grad)
		rock = maxf(rock, smoothstep(0.48, 1.00, grad) * smoothstep(70.0, 115.0, h))
		rock = maxf(rock, quarry_w * 0.48)
		c = c.lerp(Color(0.37, 0.36, 0.35), rock)
		c = c.lerp(Color(0.68, 0.73, 0.80), clampf((h - 55.0) / 90.0, 0.0, 0.40) * (1.0 - rock))
		# Curvature: hollows collect blue shadow, crests catch light.
		var lap := clampf((hl + hr + hu + hd - 4.0 * h) * 0.10, -0.10, 0.14)
		c = Color(clampf(c.r - lap * 0.7, 0.0, 1.0), clampf(c.g - lap * 0.55, 0.0, 1.0), clampf(c.b - lap * 0.25, 0.0, 1.0), rock)
		colors[i] = c
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_COLOR] = colors
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var body := StaticBody3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = am
	var terrain_mat := ShaderMaterial.new()
	terrain_mat.shader = load("res://shaders/snow.gdshader")
	mi.material_override = terrain_mat
	body.add_child(mi)
	var col := CollisionShape3D.new()
	col.shape = am.create_trimesh_shape()
	body.add_child(col)
	add_child(body)
	# Safety ground plane so the car can never fall through terrain.
	var ground := StaticBody3D.new()
	var gcol := CollisionShape3D.new()
	gcol.shape = WorldBoundaryShape3D.new()
	ground.add_child(gcol)
	add_child(ground)
	# Verify the corridor grade numerically: terrain under every road
	# centreline must sit at ribbon height (was up to ~18 m off).
	var worst := 0.0
	for seg in _ROAD_CORRIDORS:
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var samples := int(a.distance_to(b) / 10.0)
		for k in samples + 1:
			var p := a.lerp(b, float(k) / maxf(float(samples), 1.0))
			worst = maxf(worst, absf(_height(p.x, p.y)))
	print("terrain: verts=", verts.size(), " max_slope=", snappedf(max_slope, 0.01), " road_grade_max_abs_h=", snappedf(worst, 0.001))

func _box(parent: Node, size: Vector3, pos: Vector3, mat: Material, rot_y := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var key := "%.3f,%.3f,%.3f" % [size.x, size.y, size.z]
	if not _box_mesh_cache.has(key):
		var b := BoxMesh.new()
		b.size = size
		_box_mesh_cache[key] = b
	mi.mesh = _box_mesh_cache[key]
	mi.position = pos
	mi.rotation.y = rot_y
	mi.material_override = mat
	# Shadow discipline: thin/small trim never renders into the 4-split
	# shadow map (balusters, frames, posts, dashes, cracks).
	var thin := minf(size.x, minf(size.y, size.z))
	var longest := maxf(size.x, maxf(size.y, size.z))
	if thin < 0.35 or longest < 0.6:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Cull small props far away; buildings/landmarks stay visible.
	if longest < 1.6:
		mi.visibility_range_end = 230.0
		mi.visibility_range_end_margin = 30.0
	elif longest < 4.5:
		mi.visibility_range_end = 460.0
		mi.visibility_range_end_margin = 60.0
	parent.add_child(mi)
	return mi

func _shared_phys_mat() -> PhysicsMaterial:
	if _phys_mat == null:
		_phys_mat = PhysicsMaterial.new()
		_phys_mat.friction = 0.9
		_phys_mat.bounce = 0.05
	return _phys_mat

func _solid(parent: Node, size: Vector3, pos: Vector3, rot_y := 0.0) -> void:
	var body := StaticBody3D.new()
	body.physics_material_override = _shared_phys_mat()
	var col := CollisionShape3D.new()
	var key := "box:%.3f,%.3f,%.3f" % [size.x, size.y, size.z]
	if not _shape_cache.has(key):
		var shape := BoxShape3D.new()
		shape.size = size
		_shape_cache[key] = shape
	col.shape = _shape_cache[key]
	col.position = pos
	col.rotation.y = rot_y
	body.add_child(col)
	parent.add_child(body)

func _solid_cyl(parent: Node, radius: float, height: float, pos: Vector3) -> void:
	var body := StaticBody3D.new()
	body.physics_material_override = _shared_phys_mat()
	var col := CollisionShape3D.new()
	var key := "cyl:%.3f,%.3f" % [radius, height]
	if not _shape_cache.has(key):
		var shape := CylinderShape3D.new()
		shape.radius = radius
		shape.height = height
		_shape_cache[key] = shape
	col.shape = _shape_cache[key]
	col.position = pos
	body.add_child(col)
	parent.add_child(body)

func _build_village() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var wood := _mat(Color(0.36, 0.25, 0.17), 0.70).duplicate() as StandardMaterial3D
	var roof := _mat(Color(0.92, 0.91, 0.89), 0.72)
	var window_mat := _mat(Color(1, 0.79, 0.47), 0.4).duplicate() as StandardMaterial3D
	window_mat.emission_enabled = true
	window_mat.emission = Color(1, 0.62, 0.24)
	window_mat.emission_energy_multiplier = 1.8
	for i in 28:
		var angle := rng.randf() * TAU
		var radius := 45.0 + rng.randf() * 130.0
		var pos := Vector3(cos(angle) * radius, 0, sin(angle) * radius)
		var house := Node3D.new()
		house.position = pos
		house.rotation.y = rng.randf() * PI
		add_child(house)
		var palette := [Color(0.42, 0.30, 0.20), Color(0.55, 0.42, 0.30), Color(0.38, 0.30, 0.24), Color(0.62, 0.52, 0.40), Color(0.34, 0.26, 0.20)]
		var wall := _mat(palette[i % palette.size()], 0.70).duplicate() as StandardMaterial3D
		wall.albedo_texture = load("res://assets/textures/wood_wall_diff_1k.jpg") if ResourceLoader.exists("res://assets/textures/wood_wall_diff_1k.jpg") else _noise_texture(0.045, 0.38)
		wall.uv1_scale = Vector3(2.5, 1.6, 1)
		wall.normal_enabled = true
		wall.normal_texture = _noise_texture(0.09, 0.5)
		wall.normal_scale = 0.55
		_box(house, Vector3(9.3, 1.1, 11.3), Vector3(0, 0.55, 0), _mat(Color(0.45, 0.44, 0.42), 1.0))
		_box(house, Vector3(9, 6, 11), Vector3(0, 3.4, 0), wall)
		_box(house, Vector3(9.25, 0.28, 11.25), Vector3(0, 6.35, 0), _mat(Color(0.92, 0.90, 0.85), 0.9))
		for cx in [-4.45, 4.45]:
			_box(house, Vector3(0.32, 6.0, 0.32), Vector3(cx, 3.4, 5.45), _mat(Color(0.92, 0.90, 0.85), 0.9))
			_box(house, Vector3(0.32, 6.0, 0.32), Vector3(cx, 3.4, -5.45), _mat(Color(0.92, 0.90, 0.85), 0.9))
		_box(house, Vector3(6.5, 0.22, 1.5), Vector3(0, 4.55, 6.1), _mat(Color(0.30, 0.21, 0.14), 0.70))
		for bx in range(-3, 4):
			_box(house, Vector3(0.1, 0.85, 0.1), Vector3(bx, 5.05, 6.8), _mat(Color(0.30, 0.21, 0.14), 0.70))
		var roof_mi := MeshInstance3D.new()
		var prism := PrismMesh.new()
		prism.size = Vector3(10, 3.2, 12)
		roof_mi.mesh = prism
		roof_mi.position = Vector3(0, 7.6, 0)
		var roof_mat := _mat(Color(0.30, 0.23, 0.18), 0.95).duplicate() as StandardMaterial3D
		roof_mat.albedo_texture = _noise_texture(0.08, 0.42)
		roof_mat.uv1_scale = Vector3(3, 2, 1)
		roof_mi.material_override = roof_mat
		house.add_child(roof_mi)
		_box(house, Vector3(10.2, 0.35, 12.2), Vector3(0, 6.55, 0), roof)
		_box(house, Vector3(8.6, 0.28, 10.6), Vector3(0, 8.55, 0), roof)
		_box(house, Vector3(0.9, 2.2, 0.9), Vector3(2.6, 8.2, -2.5), _mat(Color(0.48, 0.42, 0.38), 1.0))
		_box(house, Vector3(1.3, 2.6, 0.12), Vector3(0, 1.3, 5.56), _mat(Color(0.16, 0.11, 0.08), 0.9))
		_box(house, Vector3(4.5, 0.25, 2.2), Vector3(0, 2.9, 6.4), _mat(Color(0.30, 0.21, 0.14), 0.70))
		for w in 4:
			_box(house, Vector3(1.22, 1.42, 0.08), Vector3(-3 + w * 2, 3.55, 5.54), _mat(Color(0.92, 0.90, 0.85), 0.85))
			_box(house, Vector3(1, 1.2, 0.1), Vector3(-3 + w * 2, 3.55, 5.58), window_mat)
			_box(house, Vector3(0.08, 1.2, 0.11), Vector3(-3 + w * 2, 3.55, 5.59), _mat(Color(0.25, 0.18, 0.12), 0.9))
		_box(house, Vector3(1.4, 0.3, 11.6), Vector3(0, 9.15, 0), roof)
		for wz in [-3.0, 1.0]:
			_box(house, Vector3(0.1, 1.2, 1.0), Vector3(4.55, 3.8, wz), window_mat)
			_box(house, Vector3(0.1, 1.2, 1.0), Vector3(-4.55, 3.8, wz), window_mat)
		_contact_ao(house, Vector3(0, 0.06, 0), 7.5, 0.30)
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(9, 6, 11)
		col.shape = shape
		col.position = Vector3(0, 3, 0)
		var body := StaticBody3D.new()
		body.add_child(col)
		house.add_child(body)


# --- Pine system (loop batch 1): one merged ArrayMesh per variant, vertex
# colours for bark/foliage/snow, instanced with MultiMesh. Replaces ~10
# MeshInstances per tree (700 forest + 64 village) with 3 draw calls total,
# which is the single biggest FPS win available on Intel UHD and lets us
# raise density instead of cutting it.
func _pine_mesh(seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var bark := Color(0.23, 0.16, 0.11)
	var bark_dark := Color(0.15, 0.10, 0.07)
	var needle_dark := Color(0.03, 0.10, 0.07)
	var needle := Color(0.06, 0.19, 0.12)
	var needle_tip := Color(0.12, 0.28, 0.17)
	var snow := Color(0.84, 0.88, 0.94)
	# Trunk: tapered 7-sided prism with slight lean.
	var lean := rng.randf_range(-0.12, 0.12)
	var seg := 7
	for i in seg:
		var a0 := TAU * float(i) / seg
		var a1 := TAU * float(i + 1) / seg
		var b0 := Vector3(cos(a0) * 0.42, 0.0, sin(a0) * 0.42)
		var b1 := Vector3(cos(a1) * 0.42, 0.0, sin(a1) * 0.42)
		var t0 := Vector3(cos(a0) * 0.16 + lean, 4.6, sin(a0) * 0.16)
		var t1 := Vector3(cos(a1) * 0.16 + lean, 4.6, sin(a1) * 0.16)
		var n: Vector3 = (b1 - b0).cross(t0 - b0).normalized()
		for v in [b0, b1, t1, b0, t1, t0]:
			verts.append(v)
			normals.append(n)
			colors.append(bark if i % 2 == 0 else bark_dark)
			uvs.append(Vector2(v.x, v.y * 0.25))
	# Foliage: 5 drooping skirt layers. Each layer is a jittered cone frustum;
	# rim vertices sag and vary in radius so silhouette is irregular, top
	# vertices get snow-dusted vertex colour, underside stays near-black green.
	var layers := 5
	for layer in layers:
		var f := float(layer) / float(layers - 1)
		var y_base := 2.6 + layer * 1.85
		var r_base := lerpf(3.1, 0.85, pow(f, 0.8))
		var y_top := y_base + lerpf(2.6, 1.7, f)
		var r_top := r_base * 0.34
		var radial := 13
		var phase := rng.randf() * TAU
		var rim: Array = []
		var top: Array = []
		for i in radial + 1:
			var a := phase + TAU * float(i % radial) / radial
			var jitter := 1.0 + rng.randf_range(-0.16, 0.16)
			var sag := rng.randf_range(0.0, 0.55)
			rim.append(Vector3(cos(a) * r_base * jitter + lean * f, y_base - sag, sin(a) * r_base * jitter))
			top.append(Vector3(cos(a) * r_top + lean * f, y_top, sin(a) * r_top))
		for i in radial:
			var quad := [rim[i], rim[i + 1], top[i + 1], rim[i], top[i + 1], top[i]]
			var n2: Vector3 = (rim[i + 1] - rim[i]).cross(top[i] - rim[i]).normalized()
			var snow_amt := clampf(rng.randf_range(-0.25, 0.75) + f * 0.35, 0.0, 0.8)
			var cols := [needle_dark, needle_dark, needle_tip.lerp(snow, snow_amt), needle_dark, needle_tip.lerp(snow, snow_amt), needle.lerp(snow, snow_amt * 0.7)]
			for k in 6:
				verts.append(quad[k])
				normals.append(n2)
				colors.append(cols[k])
				uvs.append(Vector2(float(i) / radial * 3.0, f * 2.0))
	# Snowy tip spike.
	var tip_y := 2.6 + 4 * 1.85 + 2.3
	for i in 9:
		var a0 := TAU * float(i) / 9.0
		var a1 := TAU * float(i + 1) / 9.0
		var b0 := Vector3(cos(a0) * 0.55 + lean, tip_y - 1.5, sin(a0) * 0.55)
		var b1 := Vector3(cos(a1) * 0.55 + lean, tip_y - 1.5, sin(a1) * 0.55)
		var apex := Vector3(lean, tip_y, 0)
		var n3: Vector3 = (b1 - b0).cross(apex - b0).normalized()
		for v in [b0, b1, apex]:
			verts.append(v)
			normals.append(n3)
			colors.append(needle_tip.lerp(snow, 0.55))
			uvs.append(Vector2(0.5, 1.0))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func _pine_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _noise_texture(0.16, 0.35)
	m.roughness = 0.92
	m.metallic = 0.0
	return m

# Scatter pines as 3 MultiMesh variants. transforms: Array of Transform3D.
# One shared StaticBody holds all trunk colliders.
func _scatter_pines(transforms: Array, collide: bool) -> void:
	var mat := _pine_material()
	var variants := 3
	var buckets: Array = [[], [], []]
	for i in transforms.size():
		buckets[i % variants].append(transforms[i])
	for v in variants:
		var list: Array = buckets[v]
		if list.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		var mesh := _pine_mesh(1000 + v * 137)
		mesh.surface_set_material(0, mat)
		mm.mesh = mesh
		mm.instance_count = list.size()
		var rng := RandomNumberGenerator.new()
		rng.seed = 500 + v
		for i in list.size():
			mm.set_instance_transform(i, list[i])
			var tint := rng.randf_range(0.82, 1.08)
			mm.set_instance_color(i, Color(tint, tint * rng.randf_range(0.95, 1.05), tint * rng.randf_range(0.9, 1.02)))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		mmi.custom_aabb = AABB(Vector3(-650, -60, -650), Vector3(1300, 260, 1300))
		add_child(mmi)
	if collide:
		var body := StaticBody3D.new()
		body.physics_material_override = PhysicsMaterial.new()
		body.physics_material_override.friction = 0.9
		body.physics_material_override.bounce = 0.05
		for t in transforms:
			var col := CollisionShape3D.new()
			var shape := CylinderShape3D.new()
			var sc: float = t.basis.get_scale().x
			shape.radius = 0.45 * sc
			shape.height = 3.6 * sc
			col.shape = shape
			col.position = t.origin + Vector3(0, 1.8 * sc, 0)
			body.add_child(col)
		add_child(body)

func _pine_transform(pos: Vector3, sc: float, rot_y: float, squash := 1.0) -> Transform3D:
	var basis := Basis(Vector3.UP, rot_y).scaled(Vector3(sc, sc * squash, sc))
	return Transform3D(basis, pos)

func _build_forest() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var transforms: Array = []
	# 950 forest pines (was 700 individual trees): MultiMesh makes density
	# nearly free, so the forest reads as a forest, not scattered cones.
	for i in 950:
		var angle := rng.randf() * TAU
		var radius := sqrt(rng.randf()) * 235.0
		var x := 390.0 + cos(angle) * radius
		var z := 170.0 + sin(angle) * radius
		var s := rng.randf_range(0.8, 1.9)
		transforms.append(_pine_transform(Vector3(x, _height(x, z) - 0.15, z), s, rng.randf() * TAU, rng.randf_range(0.85, 1.25)))
	_scatter_pines(transforms, true)

# Smooth lofted body: superellipse cross-sections swept along Z, averaged
# vertex normals so light flows (no flat box faces). Station = [z, half_w, y_bot, y_top]
func _loft_mesh(stations: Array, radial: int = 28) -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	for si in stations.size():
		var st: Array = stations[si]
		var cy: float = (st[2] + st[3]) * 0.5
		var hh: float = (st[3] - st[2]) * 0.5
		for ri in radial:
			var a := TAU * float(ri) / float(radial)
			var c := cos(a)
			var sn := sin(a)
			# Superellipse exponent <1 in pow form = boxy with rounded corners.
			var x: float = st[1] * signf(c) * pow(absf(c), 0.55)
			var y: float = cy + hh * signf(sn) * pow(absf(sn), 0.55)
			verts.append(Vector3(x, y, st[0]))
			normals.append(Vector3.ZERO)
			uvs.append(Vector2(float(ri) / radial * 4.0, float(si)))
	for si in stations.size() - 1:
		for ri in radial:
			var r2 := (ri + 1) % radial
			var a0 := si * radial + ri
			var b0 := si * radial + r2
			var c0 := (si + 1) * radial + ri
			var d0 := (si + 1) * radial + r2
			idx.append_array([a0, c0, b0, b0, c0, d0])
	# End caps as fans to station centres.
	for end_i in [0, stations.size() - 1]:
		var st2: Array = stations[end_i]
		var centre := verts.size()
		verts.append(Vector3(0, (st2[2] + st2[3]) * 0.5, st2[0]))
		normals.append(Vector3.ZERO)
		uvs.append(Vector2(0.5, 0.5))
		for ri in radial:
			var r2 := (ri + 1) % radial
			if end_i == 0:
				idx.append_array([centre, end_i * radial + r2, end_i * radial + ri])
			else:
				idx.append_array([centre, end_i * radial + ri, end_i * radial + r2])
	for t in range(0, idx.size(), 3):
		var va := verts[idx[t]]
		var vb := verts[idx[t + 1]]
		var vc := verts[idx[t + 2]]
		var n := (vb - va).cross(vc - va)
		for k in 3:
			normals[idx[t + k]] += n
	for i in normals.size():
		normals[i] = normals[i].normalized()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func _loft_part(parent: Node3D, stations: Array, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _loft_mesh(stations)
	mi.material_override = mat
	parent.add_child(mi)
	return mi


# Merge primitive/ArrayMesh parts ([mesh, Transform3D]) into one
# ArrayMesh surface so a whole wheel is 3 draw calls, not 21.
func _merged_mesh(parts: Array) -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	for part in parts:
		var mesh: Mesh = part[0]
		var xf: Transform3D = part[1]
		var arrays: Array = mesh.surface_get_arrays(0)
		var base := verts.size()
		var pv: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var pn: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var pu: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		for i in pv.size():
			verts.append(xf * pv[i])
			normals.append((xf.basis * pn[i]).normalized())
			uvs.append(pu[i] if pu.size() == pv.size() else Vector2.ZERO)
		var pi: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		if pi.size() > 0:
			for i in pi:
				idx.append(base + i)
		else:
			for i in pv.size():
				idx.append(base + i)
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = verts
	out[Mesh.ARRAY_NORMAL] = normals
	out[Mesh.ARRAY_TEX_UV] = uvs
	out[Mesh.ARRAY_INDEX] = idx
	var merged := ArrayMesh.new()
	merged.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	return merged

# Tyre carcass: lathe profile (x offset, radius) revolved about the X
# axle, so sidewalls curve into the tread instead of a flat cylinder.
func _tyre_mesh() -> ArrayMesh:
	var profile := [[-0.155, 0.285], [-0.170, 0.345], [-0.165, 0.400], [-0.120, 0.432], [0.0, 0.442], [0.120, 0.432], [0.165, 0.400], [0.170, 0.345], [0.155, 0.285]]
	var seg := 30
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	for i in seg + 1:
		var ang := TAU * float(i) / float(seg)
		var dir := Vector3(0, sin(ang), cos(ang))
		for j in profile.size():
			var px: float = profile[j][0]
			var pr: float = profile[j][1]
			verts.append(Vector3(px, dir.y * pr, dir.z * pr))
			# Profile slope tilts the normal on the sidewalls.
			var j0 := maxi(j - 1, 0)
			var j1 := mini(j + 1, profile.size() - 1)
			var slope := (float(profile[j1][1]) - float(profile[j0][1])) / maxf(absf(float(profile[j1][0]) - float(profile[j0][0])), 0.001)
			normals.append(Vector3(-slope, dir.y, dir.z).normalized())
			uvs.append(Vector2(float(i) / float(seg) * 6.0, float(j) / float(profile.size() - 1)))
	for i in seg:
		for j in profile.size() - 1:
			var a := i * profile.size() + j
			var b := a + profile.size()
			idx.append_array([a, b, a + 1, b, b + 1, a + 1])
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = verts
	out[Mesh.ARRAY_NORMAL] = normals
	out[Mesh.ARRAY_TEX_UV] = uvs
	out[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	return mesh

# One detailed wheel as 3 merged meshes (tyre+tread, rim+spokes+hub,
# brake disc). Child of VehicleWheel3D, so Godot's own wheel transform
# gives spin, steering and suspension travel for free. side = +/-1 x.
func _build_wheel_visual(wheel: VehicleWheel3D, side: float) -> void:
	var root := Node3D.new()
	root.name = "WheelVisual"
	root.position.y = 0.45
	wheel.add_child(root)
	var tread_parts: Array = [[_tyre_mesh(), Transform3D.IDENTITY]]
	for t in 20:
		var ang := TAU * float(t) / 20.0
		for half in [-1.0, 1.0]:
			var block := BoxMesh.new()
			block.size = Vector3(0.130, 0.022, 0.090)
			var pos := Vector3(half * 0.082, sin(ang) * 0.435, cos(ang) * 0.435)
			var basis := Basis(Vector3.RIGHT, -ang) * Basis(Vector3.UP, half * 0.38)
			tread_parts.append([block, Transform3D(basis, pos)])
	var tyre := MeshInstance3D.new()
	tyre.name = "WheelTyre"
	tyre.mesh = _merged_mesh(tread_parts)
	tyre.material_override = _mat(Color(0.10, 0.105, 0.11), 0.74)
	root.add_child(tyre)
	var rim_parts: Array = []
	var lip := TorusMesh.new()
	lip.inner_radius = 0.245
	lip.outer_radius = 0.295
	lip.rings = 26
	lip.ring_segments = 8
	rim_parts.append([lip, Transform3D(Basis(Vector3.BACK, PI / 2.0), Vector3(side * 0.115, 0, 0))])
	var barrel := CylinderMesh.new()
	barrel.top_radius = 0.285
	barrel.bottom_radius = 0.285
	barrel.height = 0.20
	barrel.radial_segments = 26
	var barrel_mi := MeshInstance3D.new()
	barrel_mi.name = "WheelBarrel"
	barrel_mi.mesh = barrel
	barrel_mi.rotation.z = PI / 2.0
	barrel_mi.position = Vector3(side * 0.01, 0, 0)
	barrel_mi.material_override = _mat(Color(0.16, 0.17, 0.18), 0.55, 0.6)
	root.add_child(barrel_mi)
	for spoke in 5:
		var ang := TAU * float(spoke) / 5.0
		var sp := BoxMesh.new()
		sp.size = Vector3(0.055, 0.30, 0.085)
		var pos := Vector3(side * 0.115, sin(ang) * 0.145, cos(ang) * 0.145)
		rim_parts.append([sp, Transform3D(Basis(Vector3.RIGHT, -ang + PI / 2.0), pos)])
	var hub := CylinderMesh.new()
	hub.top_radius = 0.075
	hub.bottom_radius = 0.075
	hub.height = 0.07
	hub.radial_segments = 16
	rim_parts.append([hub, Transform3D(Basis(Vector3.BACK, PI / 2.0), Vector3(side * 0.125, 0, 0))])
	for lug in 5:
		var ang := TAU * float(lug) / 5.0 + 0.31
		var nut := CylinderMesh.new()
		nut.top_radius = 0.016
		nut.bottom_radius = 0.016
		nut.height = 0.03
		nut.radial_segments = 6
		rim_parts.append([nut, Transform3D(Basis(Vector3.BACK, PI / 2.0), Vector3(side * 0.16, sin(ang) * 0.045, cos(ang) * 0.045))])
	var rim := MeshInstance3D.new()
	rim.name = "WheelRim"
	rim.mesh = _merged_mesh(rim_parts)
	rim.material_override = _mat(Color(0.62, 0.64, 0.67), 0.28, 1.0)
	root.add_child(rim)
	var disc := CylinderMesh.new()
	disc.top_radius = 0.185
	disc.bottom_radius = 0.185
	disc.height = 0.035
	disc.radial_segments = 24
	var disc_mi := MeshInstance3D.new()
	disc_mi.name = "WheelDisc"
	disc_mi.mesh = disc
	disc_mi.rotation.z = PI / 2.0
	disc_mi.position = Vector3(side * 0.045, 0, 0)
	disc_mi.material_override = _mat(Color(0.42, 0.43, 0.45), 0.42, 1.0)
	root.add_child(disc_mi)

func _build_car() -> VehicleBody3D:
	var body := VehicleBody3D.new()
	body.position = Vector3(40, 2.0, 205)
	body.rotation.y = PI
	body.mass = 2450.0
	body.inertia = Vector3(2600, 3200, 1400)
	body.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	body.center_of_mass = Vector3(0, -0.55, 0)
	body.angular_damp = 3.2
	body.linear_damp = 0.05
	add_child(body)
	var paint := _mat(paint_colors[int(save_data.get("paint", 0)) % paint_colors.size()], 0.30, 0.80).duplicate() as StandardMaterial3D
	paint.metallic_specular = 0.85
	paint.clearcoat_enabled = true
	paint.clearcoat = 1.0
	paint.clearcoat_roughness = 0.05
	paint.albedo_texture = _noise_texture(0.35, 0.10)
	paint.uv1_scale = Vector3(4, 4, 1)
	car_paint_mat = paint
	var glass := _mat(Color(0.03, 0.06, 0.08), 0.05, 0.0).duplicate() as StandardMaterial3D
	glass.metallic_specular = 1.0
	glass.clearcoat_enabled = true
	glass.clearcoat = 1.0
	glass.clearcoat_roughness = 0.04
	# Smooth lofted body/cabin/roof (replaces boxes). Front is +Z local.
	_loft_part(body, [[-2.38, 0.86, 0.24, 0.98], [-2.24, 0.99, 0.10, 1.10], [-1.55, 1.02, 0.06, 1.14], [0.0, 1.02, 0.06, 1.14], [1.55, 1.02, 0.06, 1.12], [2.12, 0.99, 0.12, 1.04], [2.36, 0.90, 0.26, 0.92], [2.44, 0.72, 0.40, 0.80]], paint)
	_loft_part(body, [[-2.10, 0.78, 1.08, 1.72], [-1.92, 0.90, 1.02, 1.93], [-0.62, 0.93, 1.02, 1.97], [0.52, 0.92, 1.02, 1.95], [0.94, 0.85, 1.06, 1.70], [1.28, 0.70, 1.10, 1.28]], glass)
	_loft_part(body, [[-1.98, 0.88, 1.88, 2.00], [-1.70, 0.95, 1.90, 2.05], [0.30, 0.95, 1.90, 2.05], [0.62, 0.88, 1.88, 1.99]], paint)
	var black := _mat(Color(0.08, 0.09, 0.10), 0.8)
	_box(body, Vector3(2.08, 0.44, 0.3), Vector3(0, 0.25, 2.42), black)
	_box(body, Vector3(2.08, 0.44, 0.3), Vector3(0, 0.25, -2.42), black)
	_box(body, Vector3(1.5, 0.62, 0.1), Vector3(0, 0.75, 2.38), black)
	var tail := _mat(Color(0.75, 0.08, 0.08), 0.35).duplicate() as StandardMaterial3D
	tail.emission_enabled = true
	tail.emission = Color(0.9, 0.1, 0.1)
	tail.emission_energy_multiplier = 1.4
	_box(body, Vector3(0.55, 0.18, 0.08), Vector3(-0.68, 0.72, -2.39), tail)
	_box(body, Vector3(0.55, 0.18, 0.08), Vector3(0.68, 0.72, -2.39), tail)
	var spare := MeshInstance3D.new()
	var spare_mesh := CylinderMesh.new()
	spare_mesh.top_radius = 0.52
	spare_mesh.bottom_radius = 0.52
	spare_mesh.height = 0.28
	spare.mesh = spare_mesh
	spare.rotation.x = PI / 2
	spare.position = Vector3(0, 0.95, -2.55)
	spare.material_override = black
	body.add_child(spare)
	var spare_cover := MeshInstance3D.new()
	var cover_mesh := CylinderMesh.new()
	cover_mesh.top_radius = 0.44
	cover_mesh.bottom_radius = 0.44
	cover_mesh.height = 0.3
	spare_cover.mesh = cover_mesh
	spare_cover.rotation.x = PI / 2
	spare_cover.position = Vector3(0, 0.95, -2.56)
	spare_cover.material_override = paint
	body.add_child(spare_cover)
	var head := _mat(Color(1, 0.94, 0.82), 0.25).duplicate() as StandardMaterial3D
	head.emission_enabled = true
	head.emission = Color(1, 0.88, 0.62)
	head.emission_energy_multiplier = 2.2
	for sx in [-0.78, 0.78]:
		var lamp := MeshInstance3D.new()
		var lamp_mesh := CylinderMesh.new()
		lamp_mesh.top_radius = 0.21
		lamp_mesh.bottom_radius = 0.21
		lamp_mesh.height = 0.08
		lamp.mesh = lamp_mesh
		lamp.rotation.x = PI / 2
		lamp.position = Vector3(sx, 0.82, 2.46)
		lamp.material_override = head
		body.add_child(lamp)
		var spot := SpotLight3D.new()
		spot.position = Vector3(sx, 0.82, 2.5)
		spot.rotation_degrees = Vector3(-4, 180, 0)
		spot.light_color = Color(1, 0.9, 0.74)
		spot.light_energy = 1.2
		spot.spot_range = 42.0
		spot.spot_angle = 24.0
		spot.light_volumetric_fog_energy = 1.6
		body.add_child(spot)
		headlights.append(spot)
	for sx in [-1.0, 1.0]:
		_box(body, Vector3(0.16, 0.34, 0.24), Vector3(sx * 1.18, 1.35, 0.82), paint)
		for pz in [0.78, -0.18, -1.18, -2.05]:
			_box(body, Vector3(0.07, 0.95, 0.14), Vector3(sx * 0.97, 1.45, pz), paint)
		_box(body, Vector3(0.09, 0.09, 2.8), Vector3(sx * 0.78, 2.12, -0.62), black)
		_box(body, Vector3(0.3, 0.09, 2.5), Vector3(sx * 1.08, 0.08, -0.1), black)
	# Hood slope, door seams, handles, arches, interior.
	for sx in [-1.0, 1.0]:
		for dz in [0.72, -0.42, -1.55]:
			_box(body, Vector3(0.03, 1.02, 0.045), Vector3(sx * 1.02, 0.58, dz), black)
		for hz in [0.45, -0.72]:
			_box(body, Vector3(0.05, 0.07, 0.34), Vector3(sx * 1.04, 0.92, hz), black)
		for wz in [1.52, -1.52]:
			_box(body, Vector3(0.14, 0.22, 1.18), Vector3(sx * 1.03, 0.52, wz), black)
		_box(body, Vector3(0.06, 0.10, 4.55), Vector3(sx * 1.02, 0.30, 0), black)
	var seat_mat := _mat(Color(0.16, 0.13, 0.11), 0.95)
	for sx in [-0.48, 0.48]:
		_box(body, Vector3(0.62, 0.78, 0.22), Vector3(sx, 1.28, -0.15), seat_mat)
		_box(body, Vector3(0.34, 0.26, 0.16), Vector3(sx, 1.78, -0.22), seat_mat)
	_box(body, Vector3(1.65, 0.34, 0.42), Vector3(0, 1.18, 0.72), seat_mat)
	for gx in [-0.55, -0.18, 0.18, 0.55]:
		_box(body, Vector3(0.09, 0.52, 0.06), Vector3(gx, 0.75, 2.44), _mat(Color(0.91, 0.93, 0.94), 0.05, 1.0))
	for sx in [-1.0, 1.0]:
		var chamfer := _box(body, Vector3(0.18, 1.08, 0.18), Vector3(sx * 0.98, 0.58, 2.30), paint)
		chamfer.rotation.y = sx * 0.65
		var rear_chamfer := _box(body, Vector3(0.18, 1.08, 0.18), Vector3(sx * 0.98, 0.58, -2.30), paint)
		rear_chamfer.rotation.y = -sx * 0.65
		_box(body, Vector3(0.08, 0.08, 3.18), Vector3(sx * 0.99, 1.94, -0.62), black)
	_box(body, Vector3(2.0, 0.10, 0.22), Vector3(0, 1.94, 0.70), paint)
	# Sloped windshield + rounded roof edges for smooth silhouette.
	for sx in [-0.94, 0.94]:
		var edge := MeshInstance3D.new()
		var edge_mesh := CylinderMesh.new()
		edge_mesh.top_radius = 0.09
		edge_mesh.bottom_radius = 0.09
		edge_mesh.height = 3.05
		edge_mesh.radial_segments = 12
		edge.mesh = edge_mesh
		edge.rotation.x = PI / 2
		edge.position = Vector3(sx, 1.98, -0.62)
		edge.material_override = paint
		body.add_child(edge)
	# Loop2 hero detail: flares, trim, lenses, wipers, exhaust, skid plate.
	var chrome := _mat(Color(0.91, 0.93, 0.94), 0.05, 1.0)
	for sx in [-1.0, 1.0]:
		for wz in [1.52, -1.52]:
			var flare := MeshInstance3D.new()
			var torus := TorusMesh.new()
			torus.inner_radius = 0.46
			torus.outer_radius = 0.58
			torus.rings = 20
			torus.ring_segments = 8
			flare.mesh = torus
			flare.rotation.y = PI / 2
			flare.position = Vector3(sx * 1.02, 0.18, wz)
			flare.material_override = black
			body.add_child(flare)
			_box(body, Vector3(0.06, 0.42, 0.5), Vector3(sx * 0.92, -0.18, wz - 0.62), black)
		_box(body, Vector3(0.05, 0.06, 3.0), Vector3(sx * 0.99, 1.02, -0.62), chrome)
		_box(body, Vector3(0.05, 0.05, 3.0), Vector3(sx * 0.99, 1.90, -0.62), chrome)
		var ring := MeshInstance3D.new()
		var ring_mesh := TorusMesh.new()
		ring_mesh.inner_radius = 0.20
		ring_mesh.outer_radius = 0.27
		ring_mesh.rings = 24
		ring_mesh.ring_segments = 8
		ring.mesh = ring_mesh
		ring.position = Vector3(sx * 0.78, 0.82, 2.50)
		ring.material_override = chrome
		body.add_child(ring)
		_box(body, Vector3(0.5, 0.06, 0.05), Vector3(sx * 0.68, 0.60, -2.44), chrome)
		var tip := MeshInstance3D.new()
		var tip_mesh := CylinderMesh.new()
		tip_mesh.top_radius = 0.07
		tip_mesh.bottom_radius = 0.08
		tip_mesh.height = 0.28
		tip.mesh = tip_mesh
		tip.rotation.x = PI / 2
		tip.position = Vector3(sx * 0.72, 0.02, -2.58)
		tip.material_override = chrome
		body.add_child(tip)
	var skid := _box(body, Vector3(1.5, 0.08, 0.7), Vector3(0, 0.02, 2.35), chrome)
	skid.rotation.x = 0.28
	for wx in [-0.45, 0.45]:
		var wiper := _box(body, Vector3(0.05, 0.03, 0.72), Vector3(wx, 1.42, 1.08), black)
		wiper.rotation.x = 0.62
		wiper.rotation.y = wx * 0.35
	var fin := _box(body, Vector3(0.07, 0.22, 0.42), Vector3(0, 2.16, -1.95), paint)
	fin.rotation.x = -0.25
	var spare_ring := MeshInstance3D.new()
	var spare_ring_mesh := TorusMesh.new()
	spare_ring_mesh.inner_radius = 0.40
	spare_ring_mesh.outer_radius = 0.48
	spare_ring_mesh.rings = 28
	spare_ring_mesh.ring_segments = 8
	spare_ring.mesh = spare_ring_mesh
	spare_ring.position = Vector3(0, 0.95, -2.73)
	spare_ring.material_override = chrome
	body.add_child(spare_ring)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.02, 1.6, 4.72)
	col.shape = shape
	col.position = Vector3(0, 0.8, 0)
	body.add_child(col)
	for pos in [Vector3(-0.86, 0.1, 1.52), Vector3(0.86, 0.1, 1.52), Vector3(-0.86, 0.1, -1.52), Vector3(0.86, 0.1, -1.52)]:
		var wheel := VehicleWheel3D.new()
		wheel.position = pos
		wheel.wheel_radius = 0.43
		wheel.wheel_friction_slip = 2.6
		wheel.suspension_travel = 0.24
		wheel.suspension_max_force = 9000.0
		wheel.damping_compression = 1.15
		wheel.damping_relaxation = 1.35
		wheel.suspension_stiffness = 72.0
		wheel.use_as_steering = pos.z > 0
		wheel.use_as_traction = true
		body.add_child(wheel)
		_build_wheel_visual(wheel, signf(pos.x))
	var model_path := ""
	if ResourceLoader.exists("res://assets/models/private_test.glb"):
		model_path = "res://assets/models/private_test.glb"
	elif ResourceLoader.exists("res://assets/models/hero_suv.glb"):
		model_path = "res://assets/models/hero_suv.glb"
	if model_path != "":
		for node in body.find_children("*", "MeshInstance3D", true, false):
			# Wheel visuals stay: they spin/steer over the glb's baked
			# static wheels, aligned to its measured wheel centres.
			if node.get_parent().get_parent() is VehicleWheel3D:
				continue
			node.visible = false
		var model_scene: PackedScene = load(model_path)
		var model_inst: Node3D = model_scene.instantiate()
		model_inst.name = "HeroModel"
		if model_path.ends_with("hero_suv.glb"):
			# Mint White SUV bounds 0.906x0.798x1.892, centre origin.
			model_inst.scale = Vector3.ONE * 2.48
			model_inst.position = Vector3(0, 0.99, 0)
			# Native front is +Z local like the code body; the old PI
			# flip put the grille at the rear (chase cam saw the front).
			model_inst.rotation.y = 0
		body.add_child(model_inst)
	# Brake / reverse / hazard light overlays: built after the model
	# swap so they show on both the glb and the code fallback body.
	brake_light_mat = _mat(Color(0.42, 0.04, 0.04), 0.3).duplicate() as StandardMaterial3D
	brake_light_mat.emission_enabled = true
	brake_light_mat.emission = Color(1.0, 0.08, 0.06)
	brake_light_mat.emission_energy_multiplier = 0.5
	reverse_light_mat = _mat(Color(0.75, 0.78, 0.80), 0.3).duplicate() as StandardMaterial3D
	reverse_light_mat.emission_enabled = true
	reverse_light_mat.emission = Color(1.0, 0.98, 0.92)
	reverse_light_mat.emission_energy_multiplier = 0.15
	hazard_light_mat = _mat(Color(0.65, 0.38, 0.05), 0.3).duplicate() as StandardMaterial3D
	hazard_light_mat.emission_enabled = true
	hazard_light_mat.emission = Color(1.0, 0.55, 0.08)
	hazard_light_mat.emission_energy_multiplier = 0.2
	for sx in [-1.0, 1.0]:
		_box(body, Vector3(0.38, 0.13, 0.06), Vector3(sx * 0.58, 0.98, -2.32), brake_light_mat)
		_box(body, Vector3(0.16, 0.09, 0.06), Vector3(sx * 0.22, 0.82, -2.34), reverse_light_mat)
		_box(body, Vector3(0.05, 0.09, 0.22), Vector3(sx * 0.98, 0.80, 2.05), hazard_light_mat)
		_box(body, Vector3(0.05, 0.09, 0.22), Vector3(sx * 0.98, 0.80, -2.05), hazard_light_mat)
	_build_interior(body)
	return body

# Driver interior: Blender-modelled glb (tools/blender_make_interior.py,
# ~13 draw calls joined by material) when present, else a code-built
# fallback with the same layout so driver view works from a bare clone.
# Driver at x=-0.48 (right-hand drive). SteeringWheel origin is the hub.
func _build_interior(body: VehicleBody3D) -> void:
	interior_root = Node3D.new()
	interior_root.name = "Interior"
	body.add_child(interior_root)
	if ResourceLoader.exists("res://assets/models/interior.glb"):
		var scene: PackedScene = load("res://assets/models/interior.glb")
		interior_root.add_child(scene.instantiate())
		interior_source = "blender glb"
	else:
		interior_source = "code fallback"
		var charcoal := _mat(Color(0.035, 0.035, 0.04), 0.85)
		var soft := _mat(Color(0.055, 0.055, 0.06), 0.92)
		var leather := _mat(Color(0.09, 0.065, 0.045), 0.75)
		var black := _mat(Color(0.03, 0.03, 0.03), 0.6)
		var chrome := _mat(Color(0.85, 0.86, 0.88), 0.2, 1.0)
		var screen := _mat(Color(0.02, 0.10, 0.13), 0.3).duplicate() as StandardMaterial3D
		screen.emission_enabled = true
		screen.emission = Color(0.05, 0.30, 0.38)
		screen.emission_energy_multiplier = 0.8
		var dial := _mat(Color(0.05, 0.08, 0.10), 0.4).duplicate() as StandardMaterial3D
		dial.emission_enabled = true
		dial.emission = Color(0.55, 0.68, 0.82)
		dial.emission_energy_multiplier = 1.1
		_box(interior_root, Vector3(1.78, 0.36, 0.44), Vector3(0, 1.10, 0.80), charcoal)
		_box(interior_root, Vector3(1.78, 0.09, 0.40), Vector3(0, 1.29, 0.82), soft)
		_box(interior_root, Vector3(0.46, 0.62, 0.10), Vector3(0, 1.02, 0.62), black)
		_box(interior_root, Vector3(0.34, 0.20, 0.02), Vector3(0, 1.21, 0.565), screen)
		_box(interior_root, Vector3(0.50, 0.06, 0.20), Vector3(0, 1.31, 0.70), soft)
		_box(interior_root, Vector3(0.48, 0.22, 0.04), Vector3(-0.48, 1.20, 0.60), black)
		for dx in [-0.12, 0.12]:
			var ring := MeshInstance3D.new()
			var tm := TorusMesh.new()
			tm.inner_radius = 0.064
			tm.outer_radius = 0.080
			tm.rings = 24
			tm.ring_segments = 6
			ring.mesh = tm
			ring.rotation.x = PI / 2
			ring.position = Vector3(-0.48 + dx, 1.21, 0.575)
			ring.material_override = dial
			interior_root.add_child(ring)
		for sx in [-0.78, -0.30, 0.30, 0.78]:
			_box(interior_root, Vector3(0.20, 0.09, 0.03), Vector3(sx, 1.22, 0.585), black)
		for sx in [-0.48, 0.48]:
			_box(interior_root, Vector3(0.58, 0.16, 0.58), Vector3(sx, 0.66, -0.02), leather)
			var back := _box(interior_root, Vector3(0.58, 0.82, 0.17), Vector3(sx, 1.12, -0.34), leather)
			back.rotation.x = -0.16
			_box(interior_root, Vector3(0.30, 0.20, 0.13), Vector3(sx, 1.66, -0.42), leather)
		_box(interior_root, Vector3(0.34, 0.34, 0.95), Vector3(0, 0.72, 0.12), charcoal)
		_box(interior_root, Vector3(0.32, 0.09, 0.42), Vector3(0, 0.92, -0.22), leather)
		for sx in [-1.0, 1.0]:
			var pillar := _box(interior_root, Vector3(0.07, 0.85, 0.11), Vector3(sx * 0.90, 1.62, 0.72), soft)
			pillar.rotation.x = 0.62
			_box(interior_root, Vector3(0.07, 0.78, 1.55), Vector3(sx * 0.93, 0.95, 0.05), charcoal)
		_box(interior_root, Vector3(1.80, 0.07, 2.60), Vector3(0, 2.0, -0.55), soft)
		_box(interior_root, Vector3(0.30, 0.10, 0.035), Vector3(0, 1.84, 0.64), black)
		_box(interior_root, Vector3(0.27, 0.08, 0.008), Vector3(0, 1.84, 0.618), _mat(Color(0.25, 0.32, 0.38), 0.1, 0.8))
		var pivot := Node3D.new()
		pivot.name = "SteeringWheel"
		pivot.position = Vector3(-0.48, 1.18, 0.40)
		interior_root.add_child(pivot)
		var tilt := Node3D.new()
		tilt.rotation.x = -0.42
		pivot.add_child(tilt)
		var rim := MeshInstance3D.new()
		var rim_mesh := TorusMesh.new()
		rim_mesh.inner_radius = 0.158
		rim_mesh.outer_radius = 0.212
		rim_mesh.rings = 32
		rim_mesh.ring_segments = 10
		rim.mesh = rim_mesh
		rim.rotation.x = PI / 2
		rim.material_override = leather
		tilt.add_child(rim)
		_box(tilt, Vector3(0.34, 0.04, 0.035), Vector3(0, -0.03, 0), charcoal)
		_box(tilt, Vector3(0.05, 0.20, 0.035), Vector3(0, -0.10, 0), charcoal)
		var hub := MeshInstance3D.new()
		var hub_mesh := CylinderMesh.new()
		hub_mesh.top_radius = 0.062
		hub_mesh.bottom_radius = 0.062
		hub_mesh.height = 0.07
		hub.mesh = hub_mesh
		hub.rotation.x = PI / 2
		hub.material_override = charcoal
		tilt.add_child(hub)
	steering_wheel = interior_root.find_child("SteeringWheel", true, false)
	interior_root.visible = false

func _physics_process(delta: float) -> void:
	if not car:
		return
	var throttle := Input.get_axis("ui_down", "ui_up") + (1.0 if Input.is_key_pressed(KEY_W) else 0.0) - (1.0 if Input.is_key_pressed(KEY_S) else 0.0)
	throttle = clampf(throttle, -1.0, 1.0)
	var steer_input := Input.get_axis("ui_right", "ui_left") + (1.0 if Input.is_key_pressed(KEY_A) else 0.0) - (1.0 if Input.is_key_pressed(KEY_D) else 0.0)
	steer_input = clampf(steer_input, -1.0, 1.0)
	var speed := car.linear_velocity.length()
	var forward_speed := car.global_transform.basis.z.dot(car.linear_velocity)
	# Heavy SUV: throttle/brake ramp like real pedals, no tap snap.
	throttle_smooth = move_toward(throttle_smooth, throttle, (1.6 if throttle > throttle_smooth else 3.2) * delta)
	var target := steer_input * (0.22 + 0.78 * clampf(1.0 - speed / 48.0, 0.0, 1.0))
	var steer_rate := lerpf(2.6, 0.85, clampf(speed / 42.0, 0.0, 1.0))
	if steer_input == 0.0:
		steer_rate *= 1.7
	steer = move_toward(steer, target, steer_rate * delta)
	car.steering = steer * 0.52
	var power := 5200.0 + float(save_data.get("engine_stage", 0)) * 850.0
	var engine := 0.0
	var brake_target := 0.0
	if throttle_smooth > 0.02:
		engine = throttle_smooth * power * clampf(1.15 - speed / 62.0, 0.25, 1.15)
	elif throttle_smooth < -0.02:
		if forward_speed > 1.2:
			brake_target = -throttle_smooth * 42.0
		else:
			engine = throttle_smooth * power * 0.42
	brake_smooth = move_toward(brake_smooth, brake_target, 55.0 * delta)
	car.engine_force = engine
	car.brake = brake_smooth + (38.0 if Input.is_key_pressed(KEY_SPACE) else 0.0)
	# Aero drag + downforce + rolling resistance: heavy, settles at speed.
	car.apply_central_force(-car.linear_velocity * speed * 2.6)
	car.apply_central_force(Vector3.DOWN * speed * speed * 2.4)
	if throttle == 0.0 and speed > 0.4:
		car.apply_central_force(-car.linear_velocity.normalized() * 2100.0)
	if throttle == 0.0 and speed > 2.0:
		car.brake = maxf(car.brake, clampf(speed * 0.55, 4.0, 18.0))
	# Batch 9 surface grip: each wheel classified at its own contact
	# XZ (mount XZ; suspension travel is vertical), so a car straddling
	# the road edge genuinely has two wheels biting and two skating.
	# Friction eases toward the surface target (no pop crossing an
	# edge); handbrake multiplies rear grip by 0.44 (the old absolute
	# 1.15 on snow tyres/road) so it still drops grip on ice instead
	# of raising it, and bites faster than a surface change.
	var tyre_name := str(save_data.get("tyres", "snow"))
	var handbrake := Input.is_key_pressed(KEY_SPACE)
	var deep_sum := 0.0
	var wheel_count := 0
	for wheel in car.get_children():
		if wheel is VehicleWheel3D:
			var surf := _surface_at(Vector2(wheel.global_position.x, wheel.global_position.z), tyre_name)
			deep_sum += float(surf["deep"])
			wheel_count += 1
			var rear: bool = wheel.position.z < 0.0
			var target_grip := float(surf["grip"])
			if rear and handbrake:
				target_grip *= 0.44
			var rate := 14.0 if (rear and handbrake) else 5.0
			wheel.wheel_friction_slip = lerpf(wheel.wheel_friction_slip, target_grip, 1.0 - exp(-rate * delta))
	_deep_factor = deep_sum / maxf(float(wheel_count), 1.0)
	var centre_surf := _surface_at(Vector2(car.global_position.x, car.global_position.z), tyre_name)
	_surface_name = str(centre_surf["name"])
	_spray_surface = float(centre_surf["spray"])
	_surf_road_w = float(centre_surf["road"])
	_surf_deep_w = float(centre_surf["deep"])
	_surf_ice_w = float(centre_surf["ice"])
	# Deep snow bogs the car: drag opposing horizontal velocity,
	# scaled by how much deep snow the wheels are in. Capped and
	# faded at crawl speed so it can always climb back to the road;
	# zero on road and ice.
	var hvel := Vector3(car.linear_velocity.x, 0.0, car.linear_velocity.z)
	var hspeed := hvel.length()
	if _deep_factor > 0.01 and hspeed > 0.1:
		var drag := _deep_factor * minf(900.0 + 240.0 * hspeed, 5200.0) * clampf(hspeed / 1.5, 0.0, 1.0)
		car.apply_central_force(-hvel / hspeed * drag)
	if Input.is_key_pressed(KEY_E) and challenge_time < 0.0:
		for def in challenge_defs():
			if car.global_position.distance_to(def["start"]) < 30.0:
				active_challenge = def
				checkpoints = def["points"]
				challenge_time = 0.0
				next_checkpoint = 0
				drift_score = 0.0
				best_speed = 0.0
				break
	if challenge_time >= 0.0:
		challenge_time += delta
		best_speed = maxf(best_speed, car.linear_velocity.length() * 3.6)
		var lateral := absf(car.global_transform.basis.x.dot(car.linear_velocity))
		if lateral > 3.0 and car.linear_velocity.length() > 8.0:
			drift_score += lateral * car.linear_velocity.length() * delta * 6.0
		var drift_running: bool = active_challenge.get("type", "") == "drift" and challenge_time < 60.0
		if drift_running:
			if challenge_label:
				challenge_label.text = "%s  Drift %d  %.0fs left" % [active_challenge.get("name", ""), int(drift_score), 60.0 - challenge_time]
		elif next_checkpoint < checkpoints.size():
			var checkpoint_target: Vector3 = checkpoints[next_checkpoint]
			if Vector2(car.global_position.x, car.global_position.z).distance_to(Vector2(checkpoint_target.x, checkpoint_target.z)) < 14.0:
				next_checkpoint += 1
			if challenge_label:
				challenge_label.text = "%s  Checkpoint %d/%d  %.1fs  Drift %d  Best %d km/h" % [active_challenge.get("name", ""), next_checkpoint, checkpoints.size(), challenge_time, int(drift_score), int(best_speed)]
		elif challenge_label:
			var score := challenge_time
			if active_challenge.get("type", "") == "drift":
				score = drift_score
			elif active_challenge.get("type", "") == "speed":
				score = best_speed
			var higher_better: bool = active_challenge.get("type", "") != "checkpoint"
			var medal := "FINISH"
			if higher_better:
				medal = "GOLD" if score >= float(active_challenge.get("gold", 0)) else ("SILVER" if score >= float(active_challenge.get("silver", 0)) else ("BRONZE" if score >= float(active_challenge.get("bronze", 0)) else "FINISH"))
			else:
				medal = "GOLD" if score <= float(active_challenge.get("gold", 9999)) else ("SILVER" if score <= float(active_challenge.get("silver", 9999)) else ("BRONZE" if score <= float(active_challenge.get("bronze", 9999)) else "FINISH"))
			var reward := int(active_challenge.get("reward", 1000)) if medal != "FINISH" else 250
			challenge_label.text = "%s %s  Score %.1f  +%d credits" % [active_challenge.get("name", ""), medal, score, reward]
			save_data["credits"] = int(save_data.get("credits", 2500)) + reward
			save_data["xp"] = int(save_data.get("xp", 0)) + 180
			var thresholds := [0, 300, 800, 1500, 2500, 3800, 5400, 7400, 9800, 12800]
			for li in thresholds.size():
				if int(save_data["xp"]) >= thresholds[li]:
					save_data["level"] = li + 1
			_persist()
			challenge_time = -2.0
	if Input.is_key_pressed(KEY_G) and garage_label:
		garage_label.text = "GARAGE  %s  Level %d  XP %d  Credits %d\nCars: Alpen G Offroad (owned)\nKestrel Hatch R 18000 Lv2 | Vostok Sedan 26000 Lv3\nPress G near home" % [save_data.get("name", "Ilyan"), int(save_data.get("level", 1)), int(save_data.get("xp", 0)), int(save_data.get("credits", 2500))]
	if key_tapped(KEY_U):
		var stage := int(save_data.get("engine_stage", 0))
		var cost := 1200 * (stage + 1)
		if stage < 3 and int(save_data.get("credits", 0)) >= cost:
			save_data["credits"] = int(save_data["credits"]) - cost
			save_data["engine_stage"] = stage + 1
			_persist()
			if garage_label:
				garage_label.text = "Engine stage %d" % (stage + 1)
	if key_tapped(KEY_T):
		var tyres := ["snow", "ice", "studded", "allterrain"]
		var idx := (tyres.find(str(save_data.get("tyres", "snow"))) + 1) % tyres.size()
		save_data["tyres"] = tyres[idx]
		_persist()
		if garage_label:
			garage_label.text = "Tyres: %s" % tyres[idx]
	if key_tapped(KEY_B):
		if str(save_data.get("car", "")) == "Kestrel Hatch R":
			if garage_label:
				garage_label.text = "Kestrel Hatch R already owned"
		elif int(save_data.get("credits", 0)) >= 18000 and int(save_data.get("level", 1)) >= 2:
			save_data["credits"] = int(save_data["credits"]) - 18000
			save_data["car"] = "Kestrel Hatch R"
			_persist()
			if garage_label:
				garage_label.text = "Bought Kestrel Hatch R"
	if key_tapped(KEY_R):
		_reset_to_road()

# R: back on the nearest road, upright, heading along the corridor
# whichever way the car was already pointing (no forced U-turn),
# velocities zeroed. Spawn is only a fallback if no corridor exists.
func _reset_to_road() -> void:
	var p := Vector2(car.global_position.x, car.global_position.z)
	var best_d := 1e18
	var best_point := Vector2.ZERO
	var best_dir := Vector2(0, 1)
	for seg in _ROAD_CORRIDORS:
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var ab := b - a
		var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		var point := a + ab * t
		var d := p.distance_squared_to(point)
		if d < best_d:
			best_d = d
			best_point = point
			best_dir = ab.normalized()
	if best_d >= 1e17:
		car.global_position = Vector3(40, 1.2, 205)
		car.rotation = Vector3.ZERO
	else:
		var forward_xz := Vector2(car.global_transform.basis.z.x, car.global_transform.basis.z.z)
		if best_dir.dot(forward_xz) < 0.0:
			best_dir = -best_dir
		car.global_position = Vector3(best_point.x, _height(best_point.x, best_point.y) + 1.2, best_point.y)
		# Car front is +Z; yaw theta gives forward (sin, 0, cos).
		car.rotation = Vector3(0.0, atan2(best_dir.x, best_dir.y), 0.0)
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	steer = 0.0
	throttle_smooth = 0.0
	if garage_label:
		garage_label.text = "Reset to road (R)"

func _process(delta: float) -> void:
	if not car or not camera:
		return
	var speed_ms := car.linear_velocity.length()
	if key_tapped(KEY_C):
		camera_mode = (camera_mode + 1) % 3
		save_data["camera"] = camera_mode
		_persist()
		if garage_label:
			garage_label.text = "Camera: %s (C)" % ["Chase", "Hood", "Driver"][camera_mode]
	if interior_root:
		interior_root.visible = camera_mode == 2
	if steering_wheel and camera_mode == 2:
		# Spin about the column axis (toward driver, tilted up); steer>0
		# is left, wheel top moves to the driver's left (+X local).
		var wheel_angle := steer * 2.4
		if _wheel_test_deg > -900.0:
			wheel_angle = deg_to_rad(_wheel_test_deg)
		steering_wheel.transform.basis = Basis(Vector3(0, 0.41, -0.91).normalized(), wheel_angle)
	# Brake lights flare with pedal force, reverse lamps light when
	# actually rolling backwards, H toggles hazards (amber blink).
	if brake_light_mat:
		var braking := clampf(brake_smooth / 30.0, 0.0, 1.0)
		if Input.is_key_pressed(KEY_SPACE):
			braking = maxf(braking, 0.85)
		brake_light_mat.emission_energy_multiplier = lerpf(0.5, 4.2, braking)
	if reverse_light_mat:
		var fwd := car.global_transform.basis.z.dot(car.linear_velocity)
		reverse_light_mat.emission_energy_multiplier = 3.2 if fwd < -0.4 else 0.15
	if key_tapped(KEY_H):
		hazards_on = not hazards_on
		if garage_label:
			garage_label.text = "Hazards %s (H)" % ("on" if hazards_on else "off")
	if hazard_light_mat:
		var blink := hazards_on and int(Time.get_ticks_msec() / 420) % 2 == 0
		hazard_light_mat.emission_energy_multiplier = 3.4 if blink else 0.2
	if _side_test:
		# Screenshot hook only (--cam=side): profile view for wheel/arch
		# alignment checks, not part of the C cycle.
		camera.global_position = car.global_position + car.global_transform.basis.x * 7.5 + Vector3.UP * 1.1
		camera.look_at(car.global_position + Vector3.UP * 0.7)
	elif camera_mode == 0:
		var desired := car.global_position - car.global_transform.basis.z * 8.0 + Vector3.UP * 3.0
		var cam_t := 1.0 - exp(-7.5 * delta)
		camera.global_position = camera.global_position.lerp(desired, cam_t)
		if camera.global_position.distance_to(desired) > 14.0:
			camera.global_position = desired
		camera.fov = lerpf(camera.fov, 62.0 + clampf((speed_ms - 16.0) * 0.10, 0.0, 3.0), 1.0 - exp(-2.5 * delta))
		camera.h_offset = sin(Time.get_ticks_msec() * 0.018) * clampf(speed_ms * 0.00045, 0.0, 0.018)
		camera.look_at(car.global_position + car.global_transform.basis.z * 4.5 + Vector3.UP * 1.35)
	else:
		# Hood/driver: rigidly mounted to the body so suspension and body
		# roll read through the camera; driver adds look-into-turn + bob.
		var eye := Vector3(0, 1.04, 1.12) if camera_mode == 1 else Vector3(-0.48, 1.55, -0.18)
		var look := Vector3(0, 0.80, 14.0) if camera_mode == 1 else Vector3(-0.48 + steer * 2.2, 1.30, 14.0)
		if camera_mode == 2:
			eye.y += sin(Time.get_ticks_msec() * 0.011) * 0.006 * clampf(speed_ms / 18.0, 0.0, 1.0)
		camera.global_position = car.global_transform * eye
		camera.h_offset = 0.0
		camera.fov = lerpf(camera.fov, 66.0 if camera_mode == 1 else 68.0, 1.0 - exp(-6.0 * delta))
		camera.look_at(car.global_transform * look)
	if speedo:
		speedo.set_state(car.linear_velocity.length() * 3.6, _surface_name, delta)
	if speed_blur:
		(speed_blur.material as ShaderMaterial).set_shader_parameter("strength", clampf((speed_ms - 15.0) / 18.0, 0.0, 1.0) * (0.35 if camera_mode == 2 else 1.0))
	_update_dynamic_resolution(delta)
	if fps_label:
		fps_label.text = "%d FPS  Q%d  %d%%" % [Engine.get_frames_per_second(), quality_level, int(round(_dyn_scale * 100.0))]
	for item in collectibles:
		if not item["taken"] and Vector2(car.global_position.x, car.global_position.z).distance_to(Vector2(item["pos"].x, item["pos"].z)) < 9.0:
			item["taken"] = true
			item["node"].visible = false
			save_data["credits"] = int(save_data.get("credits", 2500)) + 500
			save_data["xp"] = int(save_data.get("xp", 0)) + 40
			_persist()
			if challenge_label:
				challenge_label.text = "Golden flag +500 credits"
	if key_tapped(KEY_N):
		var jumps := [7.0, 13.0, 18.6, 22.0]
		var hour_now := day_time * 24.0
		var next_hour := 7.0
		for jh in jumps:
			if jh > hour_now + 0.2:
				next_hour = jh
				break
		day_time = next_hour / 24.0
		_update_time_of_day(0.0, true)
	_update_time_of_day(delta)
	if key_tapped(KEY_P):
		paint_index = (paint_index + 1) % paint_colors.size()
		save_data["paint"] = paint_index
		_persist()
		if car_paint_mat:
			car_paint_mat.albedo_color = paint_colors[paint_index]
		if garage_label:
			garage_label.text = "Paint changed. Index %d" % paint_index
	if key_tapped(KEY_1):
		_apply_quality(1)
		save_data["quality"] = 1
		_persist()
	if key_tapped(KEY_2):
		_apply_quality(2)
		save_data["quality"] = 2
		_persist()
	if key_tapped(KEY_3):
		_apply_quality(3)
		save_data["quality"] = 3
		_persist()
	if key_tapped(KEY_M):
		map_open = true
	if Input.is_key_pressed(KEY_ESCAPE):
		map_open = false
	if beacon:
		if challenge_time >= 0.0 and next_checkpoint < checkpoints.size():
			beacon.visible = true
			beacon.global_position = checkpoints[next_checkpoint] + Vector3(0, 17, 0)
		else:
			beacon.visible = false
	if snow_particles:
		snow_particles.global_position = car.global_position + Vector3(0, 30, 0)
	# Batch 8 spray gating: speed rooster tail + drift slip + launch
	# wheelspin, scaled by surface (packed road throws least, deep
	# snow most, lake/river ice barely any). Batch 9: the factor now
	# comes from the same blended classification as grip (_surface_at
	# at the car centre, computed in physics), so spray and grip
	# change together at an edge instead of disagreeing.
	var lateral := absf(car.global_transform.basis.x.dot(car.linear_velocity))
	var spray_ratio := clampf((speed_ms - 3.5) / 16.0, 0.0, 1.0)
	spray_ratio = maxf(spray_ratio, clampf((lateral - 2.0) / 7.0, 0.0, 1.0))
	if absf(throttle_smooth) > 0.75 and speed_ms < 7.0:
		spray_ratio = maxf(spray_ratio, 0.8)
	spray_ratio *= _spray_surface
	if _spray_test:
		spray_ratio = 1.0
	for emitter in spray_emitters:
		(emitter as GPUParticles3D).amount_ratio = spray_ratio
	if exhaust_emitter:
		# Vapour puffs with pedal work, not just road speed.
		exhaust_emitter.amount_ratio = clampf(0.30 + absf(throttle_smooth) * 0.55 + speed_ms / 45.0, 0.0, 1.0)
	_update_audio(delta, speed_ms, lateral)
	_minimap_accum += delta
	var minimap := get_node_or_null("CanvasLayer/Minimap")
	if minimap and (_minimap_accum >= (1.0 / 30.0 if map_open else 1.0 / 15.0) or map_open != _minimap_was_full):
		_minimap_accum = 0.0
		_minimap_was_full = map_open
		minimap.car_pos = car.global_position
		minimap.car_heading = car.rotation.y
		minimap.markers = checkpoints
		minimap.size = Vector2(620, 620) if map_open else Vector2(190, 190)
		minimap.full_map = map_open
		minimap.queue_redraw()
	if prompt_label:
		var home_dist := Vector2(car.global_position.x, car.global_position.z).distance_to(Vector2(82, 232))
		if home_dist < 42.0:
			prompt_label.text = "HOME  -  G garage   N time of day   M map"
		elif home_dist < 120.0:
			prompt_label.text = "Home %dm east - follow gold beacon" % int(home_dist)
		else:
			prompt_label.text = ""
		prompt_label.visible = prompt_label.text != ""


# Batch 13: arc speedo dial (scripts/speedo.gd) replaces the plain
# speed + surface labels; untyped like the minimap script handle.
var speedo
var save_data := {"name": "Ilyan", "level": 1, "xp": 0, "credits": 2500, "medals": {}}
var garage_label: Label
var engine_player: AudioStreamPlayer
var map_open := false
var paint_index := 0
var collectibles: Array = []
var beacon: MeshInstance3D
var sun_ref: DirectionalLight3D
var env_ref: Environment
var quality_level := 0
var fps_label: Label
var speed_blur: ColorRect
var time_index := 0
var day_time := 0.36
var clock_label: Label
var prompt_label: Label
var sky_mat_ref: ProceduralSkyMaterial
var _tod_timer := 1.0  # apply lighting on the first frame
var lamp_lights: Array = []
var headlights: Array = []
var home_beacon: MeshInstance3D
var key_was_down := {}
var paint_colors := [Color(0.92,0.91,0.88), Color(0.62,0.16,0.14), Color(0.14,0.28,0.42), Color(0.16,0.34,0.26), Color(0.85,0.62,0.20), Color(0.12,0.12,0.13)]
var challenge_label: Label
var challenge_time := -1.0
var checkpoints: Array = []
var active_challenge := {}
var drift_score := 0.0
var best_speed := 0.0
var next_checkpoint := 0

func _build_props() -> void:
	var fence := _mat(Color(0.32, 0.23, 0.15), 0.95)
	var rock := _mat(Color(0.42, 0.45, 0.48), 0.82)
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	for i in range(-190, 281, 14):
		_box(self, Vector3(0.14, 1.0, 0.14), Vector3(28.0, 0.5, i), fence)
		if i < 218 or i > 246:
			_box(self, Vector3(0.14, 1.0, 0.14), Vector3(52.0, 0.5, i), fence)
	_box(self, Vector3(0.1, 0.14, 470), Vector3(28.0, 0.85, 45), fence)
	_box(self, Vector3(0.1, 0.14, 414), Vector3(52.0, 0.85, 17), fence)
	_box(self, Vector3(0.1, 0.14, 40), Vector3(52.0, 0.85, 260), fence)
	_solid(self, Vector3(0.22, 1.05, 470), Vector3(28.0, 0.52, 45))
	_solid(self, Vector3(0.22, 1.05, 414), Vector3(52.0, 0.52, 17))
	_solid(self, Vector3(0.22, 1.05, 40), Vector3(52.0, 0.52, 260))
	var crate_mat := _mat(Color(0.45, 0.33, 0.20), 0.72).duplicate() as StandardMaterial3D
	crate_mat.albedo_texture = _noise_texture(0.10, 0.4)
	var barrel_mat := _mat(Color(0.30, 0.38, 0.44), 0.55, 0.65)
	var log_mat := _mat(Color(0.38, 0.27, 0.18), 0.78)
	for i in range(-170, 231, 23):
		var side_x := 31.5 if i % 46 == 0 else 48.5
		_box(self, Vector3(0.95, 0.95, 0.95), Vector3(side_x, 0.48, i), crate_mat, rng.randf() * 0.6)
		_box(self, Vector3(0.8, 0.8, 0.8), Vector3(side_x + 0.7, 0.4, i + 1.1), crate_mat, rng.randf() * 0.6)
		var barrel := MeshInstance3D.new()
		var barrel_mesh := CylinderMesh.new()
		barrel_mesh.top_radius = 0.36
		barrel_mesh.bottom_radius = 0.36
		barrel_mesh.height = 1.0
		barrel_mesh.radial_segments = 14
		barrel.mesh = barrel_mesh
		barrel.position = Vector3(side_x - 0.9, 0.5, i + 2.2)
		barrel.material_override = barrel_mat
		add_child(barrel)
		for log_i in 5:
			var log_mi := MeshInstance3D.new()
			var log_mesh := CylinderMesh.new()
			log_mesh.top_radius = 0.17
			log_mesh.bottom_radius = 0.17
			log_mesh.height = 2.3
			log_mesh.radial_segments = 9
			log_mi.mesh = log_mesh
			log_mi.rotation.z = PI / 2
			log_mi.position = Vector3(side_x + 1.8, 0.2 + (log_i / 3) * 0.34, i - 1.5 + (log_i % 3) * 0.37)
			log_mi.material_override = log_mat
			add_child(log_mi)
		_solid(self, Vector3(1.7, 1.0, 2.6), Vector3(side_x, 0.5, i + 0.6))
		_solid_cyl(self, 0.4, 1.05, Vector3(side_x - 0.9, 0.52, i + 2.2))
		_solid(self, Vector3(2.5, 0.75, 1.4), Vector3(side_x + 1.8, 0.38, i - 1.1))
		_contact_ao(self, Vector3(side_x, 0.05, i), 2.0, 0.26)
	for i in 90:
		var x := rng.randf_range(-520.0, 520.0)
		var z := rng.randf_range(-520.0, 520.0)
		if Vector2(x, z).length() < 210.0:
			continue
		var r := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		var sc := rng.randf_range(0.7, 2.6)
		sphere.radius = sc
		sphere.height = sc * 1.5
		sphere.radial_segments = 7
		sphere.rings = 5
		r.mesh = sphere
		r.position = Vector3(x, _height(x, z) + sc * 0.35, z)
		r.rotation = Vector3(rng.randf(), rng.randf() * TAU, rng.randf())
		r.material_override = rock
		add_child(r)
		_solid_cyl(self, sc * 0.85, sc * 1.3, Vector3(x, _height(x, z) + sc * 0.4, z))

func _contact_ao(parent: Node3D, pos: Vector3, radius: float, opacity: float = 0.34) -> void:
	var disc := MeshInstance3D.new()
	var key := "%.2f|%.2f" % [radius, opacity]
	if not _contact_cache.has(key):
		var mesh := CylinderMesh.new()
		mesh.top_radius = radius
		mesh.bottom_radius = radius
		mesh.height = 0.03
		mesh.radial_segments = 24
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.10, 0.14, 0.20, opacity)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_contact_cache[key] = [mesh, m]
	disc.mesh = _contact_cache[key][0]
	disc.position = pos
	disc.material_override = _contact_cache[key][1]
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(disc)

func _build_landmarks() -> void:
	var stone := _mat(Color(0.58, 0.54, 0.47), 0.78)
	var church := Node3D.new()
	church.position = Vector3(-52, 0, -38)
	add_child(church)
	_box(church, Vector3(12, 8, 20), Vector3(0, 4, 0), stone)
	_box(church, Vector3(5, 17, 5), Vector3(0, 8.5, 11), stone)
	var spire := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.08
	cone.bottom_radius = 3.4
	cone.height = 8.0
	cone.radial_segments = 4
	spire.mesh = cone
	spire.position = Vector3(0, 21, 11)
	spire.rotation.y = PI / 4
	spire.material_override = _mat(Color(0.20, 0.26, 0.30), 0.85)
	church.add_child(spire)
	var win := _mat(Color(1, 0.80, 0.48), 0.4).duplicate() as StandardMaterial3D
	win.emission_enabled = true
	win.emission = Color(1, 0.62, 0.24)
	win.emission_energy_multiplier = 1.7
	for wz in [-6.0, 0.0, 6.0]:
		_box(church, Vector3(0.12, 3.4, 1.3), Vector3(6.05, 4.4, wz), win)
		_box(church, Vector3(0.12, 3.4, 1.3), Vector3(-6.05, 4.4, wz), win)
	# Village sign, readable both sides.
	for rot in [0.0, PI]:
		var sign := Label3D.new()
		sign.text = "VILLAGE"
		sign.font_size = 128
		sign.modulate = Color(0.16, 0.14, 0.12)
		sign.outline_size = 10
		sign.outline_modulate = Color(0.94, 0.92, 0.86)
		sign.position = Vector3(31, 3.1, 178)
		sign.rotation.y = rot
		add_child(sign)
	_box(self, Vector3(0.18, 3.2, 0.18), Vector3(28.6, 1.6, 178), _mat(Color(0.30, 0.21, 0.14), 0.70))
	_box(self, Vector3(0.18, 3.2, 0.18), Vector3(33.4, 1.6, 178), _mat(Color(0.30, 0.21, 0.14), 0.70))

func _build_roads() -> void:
	var road_mat := _mat(Color(0.52, 0.58, 0.65), 0.42, 0.0).duplicate() as StandardMaterial3D
	road_mat.albedo_texture = _tex("res://assets/textures/asphalt_snow_diff_1k.jpg")
	if road_mat.albedo_texture == null:
		road_mat.albedo_texture = _noise_texture(0.06, 0.30)
	else:
		road_mat.albedo_color = Color(0.92, 0.94, 0.97)
	road_mat.uv1_scale = Vector3(1, 28, 1)
	road_mat.normal_enabled = true
	road_mat.normal_texture = _noise_texture(0.12, 0.45)
	road_mat.normal_scale = 0.4
	road_mat.metallic_specular = 0.65
	# Village main street + ring segments as flat ribbons slightly above snow.
	_box(self, Vector3(9, 0.08, 420), Vector3(40, 0.06, 0), road_mat)
	_box(self, Vector3(420, 0.08, 9), Vector3(0, 0.06, 0), road_mat)
	_box(self, Vector3(9, 0.08, 520), Vector3(-210, 0.06, 60), road_mat)
	_box(self, Vector3(520, 0.08, 9), Vector3(0, 0.06, 430), road_mat)
	var line_mat := _mat(Color(0.34, 0.40, 0.47), 0.22, 0.0).duplicate() as StandardMaterial3D
	line_mat.metallic_specular = 0.9
	_box(self, Vector3(1.1, 0.09, 420), Vector3(38.2, 0.07, 0), line_mat)
	_box(self, Vector3(1.1, 0.09, 420), Vector3(41.8, 0.07, 0), line_mat)
	var bank_mat := _mat(Color(0.82, 0.87, 0.94), 0.72).duplicate() as StandardMaterial3D
	bank_mat.albedo_texture = _tex("res://assets/textures/snow_02_diff_1k.jpg")
	if bank_mat.albedo_texture == null:
		bank_mat.albedo_texture = _noise_texture(0.08, 0.28)
	else:
		bank_mat.albedo_color = Color(0.96, 0.97, 1.0)
		bank_mat.normal_enabled = true
		bank_mat.normal_texture = _tex("res://assets/textures/snow_02_nor_gl_1k.jpg")
		bank_mat.normal_scale = 0.6
		bank_mat.roughness_texture = _tex("res://assets/textures/snow_02_rough_1k.jpg")
	for i in range(-204, 225, 12):
		for bx in [34.1, 45.9]:
			var bank := MeshInstance3D.new()
			var bank_mesh := SphereMesh.new()
			bank_mesh.radius = 1.0
			bank_mesh.height = 1.15
			bank_mesh.radial_segments = 14
			bank_mesh.rings = 8
			bank.mesh = bank_mesh
			bank.scale = Vector3(0.85, 0.55, 6.2)
			bank.position = Vector3(bx, 0.02, i)
			bank.material_override = bank_mat
			add_child(bank)
	var dash_mat := _mat(Color(0.92, 0.90, 0.82), 0.55)
	for i in range(-196, 221, 16):
		_box(self, Vector3(0.22, 0.10, 4.5), Vector3(40, 0.09, i), dash_mat)
	# Frozen lake ice disc.
	var ice := MeshInstance3D.new()
	var ice_mesh := CylinderMesh.new()
	ice_mesh.top_radius = 205.0
	ice_mesh.bottom_radius = 205.0
	ice_mesh.height = 0.25
	ice_mesh.radial_segments = 48
	ice.mesh = ice_mesh
	ice.position = Vector3(-370, -3.55, 60)
	ice.scale = Vector3(1.0, 1.0, 1.22)
	# Batch 11: procedural ice shader (voronoi cracks, snow drifts,
	# shoreline blend) replaces flat material + 42 crack boxes.
	var ice_shader := load("res://shaders/ice.gdshader") as Shader
	if ice_shader != null:
		var ice_mat := ShaderMaterial.new()
		ice_mat.shader = ice_shader
		ice.material_override = ice_mat
	else:
		var fallback := _mat(Color(0.58, 0.73, 0.82), 0.10, 0.0).duplicate() as StandardMaterial3D
		fallback.metallic_specular = 1.0
		ice.material_override = fallback
	ice.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ice)
	print("lake_ice shader=", ice_shader != null, " crack_boxes_removed=42")
	# Sparse orange poles replaced by the batch-3 delineator system.

# --- Roadside density (loop batch 3) ---
# Delineator posts with reflectors every 12-15 m on both sides of every
# road, dashed edge lines, and wooden guard fence on the lake/south outer
# edges. Near-road detail passing at speed is what sells velocity on weak
# GPUs: ~270 posts + ~430 edge dashes + ~100 fence segments in 4 draw
# calls total (MultiMesh, merged vertex-colour geometry), no shadow
# casting (thin props), posts are breakaway (no collider, by design),
# fence segments share one StaticBody. Bases follow terrain height (and
# lake ice level) so nothing floats where roads leave the village flat.

func _merged_box_mesh(parts: Array) -> ArrayMesh:
	# parts: [center: Vector3, size: Vector3, color: Color], axis-aligned.
	var faces := [
		[Vector3(1, 0, 0), [Vector3(1, -1, 1), Vector3(1, -1, -1), Vector3(1, 1, -1), Vector3(1, 1, 1)]],
		[Vector3(-1, 0, 0), [Vector3(-1, -1, -1), Vector3(-1, -1, 1), Vector3(-1, 1, 1), Vector3(-1, 1, -1)]],
		[Vector3(0, 1, 0), [Vector3(-1, 1, 1), Vector3(1, 1, 1), Vector3(1, 1, -1), Vector3(-1, 1, -1)]],
		[Vector3(0, -1, 0), [Vector3(-1, -1, -1), Vector3(1, -1, -1), Vector3(1, -1, 1), Vector3(-1, -1, 1)]],
		[Vector3(0, 0, 1), [Vector3(-1, -1, 1), Vector3(1, -1, 1), Vector3(1, 1, 1), Vector3(-1, 1, 1)]],
		[Vector3(0, 0, -1), [Vector3(1, -1, -1), Vector3(-1, -1, -1), Vector3(-1, 1, -1), Vector3(1, 1, -1)]],
	]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part in parts:
		var center: Vector3 = part[0]
		var size: Vector3 = part[1]
		var col: Color = part[2]
		for face in faces:
			var corners: Array = face[1]
			for idx in [0, 1, 2, 0, 2, 3]:
				var s: Vector3 = corners[idx]
				st.set_normal(face[0])
				st.set_color(col)
				st.add_vertex(center + Vector3(s.x * size.x, s.y * size.y, s.z * size.z) * 0.5)
	return st.commit()

func _multimesh(mesh: Mesh, transforms: Array, mat: Material) -> void:
	if transforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	if mat != null:
		mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Instances span the whole valley; without this the default mesh AABB
	# at the origin frustum-culls near-camera instances.
	mmi.custom_aabb = AABB(Vector3(-650, -60, -650), Vector3(1300, 260, 1300))
	add_child(mmi)

func _ground_y(x: float, z: float) -> float:
	var y := _height(x, z)
	# Frozen lake surface sits above the terrain dip; sit on the ice.
	if Vector2((x + 370.0) / 205.0, (z - 60.0) / 250.0).length() < 1.0:
		y = maxf(y, -3.42)
	return y

func _near_other_road(p: Vector2, roads: Array, skip: int) -> bool:
	for i in roads.size():
		if i == skip:
			continue
		var c: Vector2 = roads[i][0]
		var d: Vector2 = roads[i][1]
		var half: float = roads[i][2] * 0.5
		var a := c - d * half
		var b := c + d * half
		var t := clampf((p - a).dot(b - a) / (b - a).length_squared(), 0.0, 1.0)
		if p.distance_to(a + (b - a) * t) < 7.5:
			return true
	return false

func _build_roadside() -> void:
	# [center, direction, length, post spacing, post offset]
	var roads := [
		[Vector2(40, 0), Vector2(0, 1), 420.0, 12.0, 6.8],
		[Vector2(0, 0), Vector2(1, 0), 420.0, 15.0, 5.6],
		[Vector2(-210, 60), Vector2(0, 1), 520.0, 15.0, 5.6],
		[Vector2(0, 430), Vector2(1, 0), 520.0, 15.0, 5.6],
	]
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	var post_t: Array = []
	var edge_t: Array = []
	for r in roads.size():
		var center: Vector2 = roads[r][0]
		var dir: Vector2 = roads[r][1]
		var length: float = roads[r][2]
		var spacing: float = roads[r][3]
		var offset: float = roads[r][4]
		var perp := Vector2(-dir.y, dir.x)
		var steps := int(length / spacing)
		for s in steps + 1:
			var along := -length * 0.5 + s * spacing
			for side in [-1.0, 1.0]:
				var p: Vector2 = center + dir * along + perp * float(side) * offset
				if _near_other_road(p, roads, r):
					continue
				# Keep the home driveway (east side, z 218-248) clear.
				if r == 0 and side < 0.0 and p.y > 216.0 and p.y < 250.0:
					continue
				var to_road: Vector2 = -perp * float(side)
				var rot_y := atan2(-to_road.y, to_road.x)
				var sc := rng.randf_range(0.92, 1.08)
				var basis := Basis(Vector3.UP, rot_y).scaled(Vector3(1.0, sc, 1.0))
				post_t.append(Transform3D(basis, Vector3(p.x, _ground_y(p.x, p.y) - 0.12, p.y)))
		var edge_steps := int(length / 8.0)
		for s in edge_steps + 1:
			var along := -length * 0.5 + s * 8.0
			for side in [-1.0, 1.0]:
				var p: Vector2 = center + dir * along + perp * float(side) * 4.15
				if _near_other_road(p, roads, r):
					continue
				var rot_y := atan2(dir.x, dir.y)
				var y := maxf(0.10, _ground_y(p.x, p.y) + 0.05)
				edge_t.append(Transform3D(Basis(Vector3.UP, rot_y), Vector3(p.x, y, p.y)))
	# Guard fence: lake side of west road + outer side of south road,
	# 8 m segments with a 16 m access gap every 64 m.
	var fence_t: Array = []
	var fence_colliders: Array = []
	var fence_runs := [
		[Vector2(-210, 60), Vector2(0, 1), 520.0, 1.0, 2],
		[Vector2(0, 430), Vector2(1, 0), 520.0, 1.0, 3],
	]
	for run in fence_runs:
		var center: Vector2 = run[0]
		var dir: Vector2 = run[1]
		var length: float = run[2]
		var side: float = run[3]
		var perp := Vector2(-dir.y, dir.x)
		var rot_y := atan2(dir.x, dir.y)
		var steps := int(length / 8.0)
		for s in steps:
			var along := -length * 0.5 + s * 8.0 + 4.0
			if fposmod(along, 64.0) < 16.0:
				continue
			var p: Vector2 = center + dir * along + perp * side * 5.6
			if _near_other_road(p, roads, int(run[4])):
				continue
			var y := _ground_y(p.x, p.y) - 0.10
			fence_t.append(Transform3D(Basis(Vector3.UP, rot_y), Vector3(p.x, y, p.y)))
			fence_colliders.append([Vector3(p.x, y + 0.55, p.y), rot_y])
	# Delineator: white post, orange band, dark foot, snow cap; reflector
	# faces the road (local +X) as a separate emissive MultiMesh.
	var post_mesh := _merged_box_mesh([
		[Vector3(0, 0.67, 0), Vector3(0.16, 1.34, 0.16), Color(0.85, 0.32, 0.08)],
		[Vector3(0, 1.17, 0), Vector3(0.19, 0.30, 0.19), Color(0.94, 0.94, 0.92)],
		[Vector3(0, 0.12, 0), Vector3(0.20, 0.24, 0.20), Color(0.30, 0.28, 0.26)],
		[Vector3(0, 1.38, 0), Vector3(0.23, 0.07, 0.23), Color(0.95, 0.97, 1.0)],
	])
	var post_mat := StandardMaterial3D.new()
	post_mat.vertex_color_use_as_albedo = true
	post_mat.roughness = 0.6
	_multimesh(post_mesh, post_t, post_mat)
	var refl_mesh := _merged_box_mesh([
		[Vector3(0.11, 1.17, 0), Vector3(0.03, 0.20, 0.13), Color(1, 1, 1)],
	])
	var refl_mat := StandardMaterial3D.new()
	refl_mat.albedo_color = Color(1.0, 0.55, 0.15)
	refl_mat.emission_enabled = true
	refl_mat.emission = Color(1.0, 0.45, 0.10)
	refl_mat.emission_energy_multiplier = 1.4
	refl_mat.roughness = 0.3
	_multimesh(refl_mesh, post_t, refl_mat)
	var edge_mesh := _merged_box_mesh([
		[Vector3.ZERO, Vector3(0.24, 0.04, 3.5), Color(0.93, 0.92, 0.86)],
	])
	var edge_mat := StandardMaterial3D.new()
	edge_mat.vertex_color_use_as_albedo = true
	edge_mat.roughness = 0.5
	_multimesh(edge_mesh, edge_t, edge_mat)
	var fence_mesh := _merged_box_mesh([
		[Vector3(0, 0.57, -3.9), Vector3(0.16, 1.15, 0.16), Color(0.34, 0.24, 0.16)],
		[Vector3(0, 0.57, 0.0), Vector3(0.16, 1.15, 0.16), Color(0.38, 0.27, 0.18)],
		[Vector3(0, 0.95, 0), Vector3(0.08, 0.13, 8.05), Color(0.42, 0.30, 0.20)],
		[Vector3(0, 0.55, 0), Vector3(0.08, 0.13, 8.05), Color(0.36, 0.25, 0.17)],
		[Vector3(0, 1.18, -3.9), Vector3(0.22, 0.07, 0.22), Color(0.95, 0.97, 1.0)],
		[Vector3(0, 1.18, 0.0), Vector3(0.22, 0.07, 0.22), Color(0.95, 0.97, 1.0)],
		[Vector3(0, 1.04, 0), Vector3(0.14, 0.05, 8.05), Color(0.93, 0.95, 0.98)],
	])
	var fence_mat := StandardMaterial3D.new()
	fence_mat.vertex_color_use_as_albedo = true
	fence_mat.roughness = 0.9
	_multimesh(fence_mesh, fence_t, fence_mat)
	if not fence_colliders.is_empty():
		var body := StaticBody3D.new()
		body.physics_material_override = _shared_phys_mat()
		var shape := BoxShape3D.new()
		shape.size = Vector3(0.25, 1.10, 8.0)
		for entry in fence_colliders:
			var col := CollisionShape3D.new()
			col.shape = shape
			col.position = entry[0]
			col.rotation.y = entry[1]
			body.add_child(col)
		add_child(body)
	print("roadside: posts=", post_t.size(), " edge_dashes=", edge_t.size(), " fence_segments=", fence_t.size())

func _build_lamps() -> void:
	var pole := _mat(Color(0.12, 0.13, 0.14), 0.7, 0.4)
	var bulb := _mat(Color(1, 0.85, 0.58), 0.3).duplicate() as StandardMaterial3D
	bulb.emission_enabled = true
	bulb.emission = Color(1, 0.72, 0.36)
	bulb.emission_energy_multiplier = 2.6
	for i in range(-180, 221, 60):
		for sx in [34.0, 46.0]:
			var lamp := Node3D.new()
			lamp.position = Vector3(sx, 0, i)
			add_child(lamp)
			_box(lamp, Vector3(0.16, 5.2, 0.16), Vector3(0, 2.6, 0), pole)
			_solid_cyl(lamp, 0.22, 5.2, Vector3(0, 2.6, 0))
			var b := MeshInstance3D.new()
			var sphere := SphereMesh.new()
			sphere.radius = 0.34
			sphere.height = 0.68
			b.mesh = sphere
			b.position = Vector3(0, 5.35, 0)
			b.material_override = bulb
			lamp.add_child(b)
			var light := OmniLight3D.new()
			light.position = Vector3(0, 5.3, 0)
			light.light_color = Color(1, 0.76, 0.45)
			light.light_energy = 0.7
			light.omni_range = 16.0
			light.light_volumetric_fog_energy = 0.9
			lamp.add_child(light)
			lamp_lights.append(light)

func _build_snow() -> void:
	var particles := GPUParticles3D.new()
	particles.amount = 900
	particles.lifetime = 6.0
	particles.visibility_aabb = AABB(Vector3(-80, -10, -80), Vector3(160, 60, 160))
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0.25, -1, 0.1)
	pm.spread = 18.0
	pm.initial_velocity_min = 2.0
	pm.initial_velocity_max = 4.5
	pm.gravity = Vector3(0, -1.2, 0)
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(70, 25, 70)
	particles.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.075, 0.075)
	var qm := StandardMaterial3D.new()
	qm.albedo_color = Color(1, 1, 1, 0.55)
	qm.albedo_texture = _soft_particle_texture()
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	quad.material = qm
	particles.draw_pass_1 = quad
	particles.local_coords = false
	particles.position = Vector3(40, 34, 205)
	snow_particles = particles
	add_child(particles)

# Batch 13: flat dark backing chip behind a HUD label (solid colour,
# rounded corners, no gradient/glow). The label hugs its text, so the
# chip never shows as an empty box wider than the words.
func _hud_chip(label: Label, alpha: float = 0.62) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.09, 0.11, alpha)
	style.corner_radius_top_left = 6
	style.corner_radius_top_right = 6
	style.corner_radius_bottom_left = 6
	style.corner_radius_bottom_right = 6
	style.content_margin_left = 10.0
	style.content_margin_right = 10.0
	style.content_margin_top = 5.0
	style.content_margin_bottom = 5.0
	label.add_theme_stylebox_override("normal", style)


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	speed_blur = ColorRect.new()
	speed_blur.set_anchors_preset(Control.PRESET_FULL_RECT)
	speed_blur.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var blur_shader := Shader.new()
	blur_shader.code = "shader_type canvas_item; uniform float strength : hint_range(0.0, 1.0) = 0.0; void fragment() { vec2 c = UV - vec2(0.5); float d = length(c * vec2(1.25, 1.7)); float a = smoothstep(0.34, 0.78, d) * strength * 0.42; COLOR = vec4(vec3(0.92, 0.95, 1.0), a); }"
	var blur_mat := ShaderMaterial.new()
	blur_mat.shader = blur_shader
	speed_blur.material = blur_mat
	layer.add_child(speed_blur)
	# Batch 13: arc speedo dial bottom-right (needle, gold progress
	# arc, digital km/h, surface name on the dial). Redraw throttled
	# inside speedo.gd; replaces the old speed/surface text stack.
	speedo = Control.new()
	speedo.set_script(load("res://scripts/speedo.gd"))
	speedo.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	speedo.position = Vector2(-244, -244)
	speedo.size = Vector2(228, 228)
	speedo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(speedo)
	fps_label = Label.new()
	fps_label.text = "-- FPS  Q1"
	fps_label.add_theme_font_size_override("font_size", 16)
	fps_label.add_theme_color_override("font_color", Color(0.85, 0.68, 0.28))
	fps_label.add_theme_color_override("font_shadow_color", Color(0.05, 0.06, 0.08, 0.9))
	fps_label.add_theme_constant_override("shadow_offset_x", 2)
	fps_label.add_theme_constant_override("shadow_offset_y", 2)
	fps_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	fps_label.position = Vector2(-244, -282)
	_hud_chip(fps_label)
	layer.add_child(fps_label)
	var minimap := Control.new()
	minimap.set_script(load("res://scripts/minimap.gd"))
	minimap.position = Vector2(18, 52)
	minimap.size = Vector2(170, 170)
	minimap.name = "Minimap"
	layer.add_child(minimap)
	challenge_label = Label.new()
	challenge_label.text = "Drive to gold flag, press E: Village Checkpoint Rush"
	challenge_label.add_theme_font_size_override("font_size", 20)
	challenge_label.add_theme_color_override("font_color", Color(0.96, 0.94, 0.89))
	challenge_label.add_theme_color_override("font_shadow_color", Color(0.05, 0.06, 0.08, 0.9))
	challenge_label.add_theme_constant_override("shadow_offset_x", 2)
	challenge_label.add_theme_constant_override("shadow_offset_y", 2)
	challenge_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	challenge_label.position = Vector2(-270, 16)
	_hud_chip(challenge_label, 0.55)
	layer.add_child(challenge_label)
	garage_label = Label.new()
	garage_label.text = ""
	garage_label.add_theme_font_size_override("font_size", 20)
	garage_label.add_theme_color_override("font_color", Color(0.96, 0.94, 0.89))
	garage_label.add_theme_color_override("font_shadow_color", Color(0.05, 0.06, 0.08, 0.9))
	garage_label.add_theme_constant_override("shadow_offset_x", 2)
	garage_label.add_theme_constant_override("shadow_offset_y", 2)
	garage_label.position = Vector2(24, 292)
	layer.add_child(garage_label)
	var title := Label.new()
	title.text = "SNOW RALLY"
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color(0.96, 0.94, 0.89))
	title.add_theme_color_override("font_shadow_color", Color(0.05, 0.06, 0.08, 0.9))
	title.add_theme_constant_override("shadow_offset_x", 2)
	title.add_theme_constant_override("shadow_offset_y", 2)
	title.position = Vector2(18, 12)
	_hud_chip(title)
	layer.add_child(title)
	clock_label = Label.new()
	clock_label.text = "08:38  Morning"
	clock_label.add_theme_font_size_override("font_size", 19)
	clock_label.add_theme_color_override("font_color", Color(0.96,0.94,0.89))
	clock_label.add_theme_color_override("font_shadow_color", Color(0.05,0.06,0.08,0.9))
	clock_label.add_theme_constant_override("shadow_offset_x", 2)
	clock_label.add_theme_constant_override("shadow_offset_y", 2)
	clock_label.position = Vector2(18, 248)
	_hud_chip(clock_label)
	layer.add_child(clock_label)
	prompt_label = Label.new()
	prompt_label.text = ""
	prompt_label.add_theme_font_size_override("font_size", 21)
	prompt_label.add_theme_color_override("font_color", Color(0.96,0.94,0.89))
	prompt_label.add_theme_color_override("font_shadow_color", Color(0.05,0.06,0.08,0.9))
	prompt_label.add_theme_constant_override("shadow_offset_x", 2)
	prompt_label.add_theme_constant_override("shadow_offset_y", 2)
	prompt_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	prompt_label.position = Vector2(-220, -64)
	_hud_chip(prompt_label, 0.55)
	prompt_label.visible = false
	layer.add_child(prompt_label)


func _build_challenges() -> void:
	var gold := _mat(Color(1.0, 0.77, 0.34), 0.32, 1.0).duplicate() as StandardMaterial3D
	gold.emission_enabled = true
	gold.emission = Color(0.85, 0.62, 0.20)
	gold.emission_energy_multiplier = 0.9
	var starts := [Vector3(40, 0, 120), Vector3(390, 0, 60), Vector3(-210, 0, 60), Vector3(-370, 0, 60), Vector3(430, 0, 220), Vector3(-330, 0, -250), Vector3(0, 0, -330), Vector3(120, 0, -430), Vector3(-390, 0, -360), Vector3(40, 0, 430)]
	for pos in starts:
		_box(self, Vector3(0.22, 7.0, 0.22), pos + Vector3(0, 3.5, 0), gold)
		_box(self, Vector3(1.7, 0.72, 0.08), pos + Vector3(0.85, 6.3, 0), gold)
	checkpoints = [Vector3(40, 0, 40), Vector3(40, 0, -60), Vector3(-60, 0, -60), Vector3(-60, 0, 60), Vector3(40, 0, 120)]


func _load_save() -> void:
	if FileAccess.file_exists("user://save.json"):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string("user://save.json"))
		if parsed is Dictionary:
			save_data = parsed
	paint_index = int(save_data.get("paint", 0)) % paint_colors.size()

func _persist() -> void:
	var f := FileAccess.open("user://save.json", FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(save_data))

# Batch 12: one sun path drives everything. Before this, sun angle,
# energy, sky, fog and ambient were separate hour-key tables (and the
# sun yaw table snapped 240 degrees at midnight), while a static HDRI
# panorama hid the sky table entirely. Now solar elevation for the
# hour is the single input: sun/moon direction, energy and colour,
# sky gradient, fog colour, ambient, exposure, glow, saturation,
# lamps and headlights all derive from it, so they can never
# disagree. Winter day: sunrise 06:48, sunset 18:42, peak elevation
# 52 degrees. At night the same directional light becomes moonlight
# (blue, 0.17 energy, soft shadows) crossing the opposite arc; the
# direction flips at elevation -2 where both energies are near zero.
func _sun_state(hour: float) -> Dictionary:
	const SUNRISE := 6.8
	const SUNSET := 18.7
	var elev := 0.0
	var yaw := 0.0
	var pitch := -5.0
	var sun_energy := 0.0
	var moon_energy := 0.0
	if hour >= SUNRISE and hour <= SUNSET:
		var frac := (hour - SUNRISE) / (SUNSET - SUNRISE)
		elev = sin(PI * frac) * 52.0
		yaw = lerpf(-78.0, 78.0, frac)
		pitch = -maxf(elev, 5.0)
		sun_energy = 3.0 * pow(maxf(sin(deg_to_rad(elev)), 0.0), 0.5)
	else:
		var nh := hour - SUNSET if hour > SUNSET else hour + (24.0 - SUNSET)
		var nfrac := nh / (24.0 - (SUNSET - SUNRISE))
		elev = -sin(PI * nfrac) * 30.0
		moon_energy = 0.17 * sin(PI * nfrac)
		if elev > -2.0:
			# Twilight shoulder: keep the sun direction (extrapolated
			# yaw, clamped) until its energy is fully gone.
			yaw = clampf(lerpf(-78.0, 78.0, (hour - SUNRISE) / (SUNSET - SUNRISE)), -95.0, 95.0)
			pitch = -5.0
		else:
			yaw = lerpf(-96.0, 96.0, nfrac)
			pitch = -maxf(sin(PI * nfrac) * 38.0, 8.0)
	var energy := sun_energy + moon_energy
	var sun_color := Color(1.0, 0.52, 0.28).lerp(Color(1.0, 0.94, 0.85), clampf(elev / 32.0, 0.0, 1.0))
	var moon_share := moon_energy / maxf(energy, 0.001)
	var color := sun_color.lerp(Color(0.55, 0.65, 0.90), moon_share)
	return {
		"elev": elev, "yaw": yaw, "pitch": pitch, "energy": energy,
		"color": color, "moon_share": moon_share,
		"night": clampf((6.0 - elev) / 16.0, 0.0, 1.0),
		"lamp": clampf((10.0 - elev) / 14.0, 0.0, 1.0),
	}

func _update_time_of_day(delta: float, force := false) -> void:
	day_time = fmod(day_time + delta / 360.0, 1.0)
	# Lighting re-applies at 10 Hz, not every frame: sky material
	# changes trigger radiance updates, and the sun moves ~0.25
	# degrees per 0.1 s tick, so 10 Hz is smooth and cheaper.
	_tod_timer += delta
	if not force and _tod_timer < 0.1:
		return
	_tod_timer = 0.0
	var hour := day_time * 24.0
	var s := _sun_state(hour)
	var elev := float(s["elev"])
	var night := float(s["night"])
	var lamp := float(s["lamp"])
	if sun_ref:
		sun_ref.light_energy = float(s["energy"])
		sun_ref.rotation_degrees = Vector3(float(s["pitch"]), float(s["yaw"]), 0.0)
		sun_ref.light_color = s["color"]
		var shadow_cap := lerpf(0.86, 0.45, float(s["moon_share"]))
		sun_ref.shadow_opacity = clampf(0.30 + float(s["energy"]) * 0.24, 0.30, shadow_cap)
	# Sky gradient from elevation: night -> twilight band -> day.
	var t_day := clampf((elev - 2.0) / 22.0, 0.0, 1.0)
	var t_twilight := clampf(1.0 - absf(elev - 2.0) / 12.0, 0.0, 1.0)
	var sky_top := Color(0.01, 0.03, 0.10).lerp(Color(0.16, 0.30, 0.58), t_twilight).lerp(Color(0.03, 0.26, 0.68), t_day)
	var horizon := Color(0.07, 0.10, 0.19).lerp(Color(0.92, 0.62, 0.45), t_twilight).lerp(Color(0.52, 0.74, 0.94), t_day)
	if sky_mat_ref:
		sky_mat_ref.sky_top_color = sky_top
		sky_mat_ref.sky_horizon_color = horizon
		sky_mat_ref.ground_horizon_color = horizon.lerp(Color(0.85, 0.88, 0.94), 0.45 * t_day)
		sky_mat_ref.ground_bottom_color = sky_top.lerp(Color(0.38, 0.48, 0.62), t_day)
		sky_mat_ref.sky_energy_multiplier = lerpf(0.85, 0.32, night)
		sky_mat_ref.ground_energy_multiplier = lerpf(0.75, 0.28, night)
	if env_ref:
		env_ref.ambient_light_energy = lerpf(0.44, 0.20, night)
		env_ref.tonemap_exposure = lerpf(0.70, 0.92, night)
		# Fog colour IS the horizon colour (slightly deepened), so
		# ridges melt into the sky at every hour, dusk included.
		var fog := horizon.lerp(sky_top, 0.10)
		env_ref.fog_light_color = fog
		env_ref.fog_density = 0.00038 + night * 0.00014
		env_ref.volumetric_fog_albedo = fog.lerp(Color.WHITE, 0.25)
		env_ref.volumetric_fog_emission = fog * 0.18
		# Lamps and windows bloom at night; colours desaturate.
		env_ref.glow_hdr_threshold = lerpf(1.05, 0.72, night)
		env_ref.glow_intensity = lerpf(0.55, 0.80, night)
		env_ref.adjustment_saturation = lerpf(1.14, 0.90, night)
		env_ref.adjustment_contrast = lerpf(1.16, 1.08, night)
	for lamp_node in lamp_lights:
		var omni := lamp_node as OmniLight3D
		var near_car: bool = car != null and omni.global_position.distance_squared_to(car.global_position) < 260.0 * 260.0
		omni.visible = lamp > 0.03 and near_car
		omni.light_energy = 0.10 + lamp * 1.7
	for spot in headlights:
		(spot as SpotLight3D).light_energy = 0.65 + lamp * 2.6
	if home_beacon:
		home_beacon.visible = true
	if clock_label:
		var hh := int(hour)
		var mm := int((hour - hh) * 60.0)
		var phase := "Night"
		if hour >= 6.0 and hour < 10.0: phase = "Morning"
		elif hour >= 10.0 and hour < 15.0: phase = "Noon"
		elif hour >= 15.0 and hour < 18.0: phase = "Afternoon"
		elif hour >= 18.0 and hour < 20.0: phase = "Dusk"
		clock_label.text = "%02d:%02d  %s  (N)" % [hh, mm, phase]

func _build_backdrop() -> void:
	# Far forest ring via MultiMesh (mountains are the batch 10 ridge mesh).
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	var cone := CylinderMesh.new()
	cone.top_radius = 0.05
	cone.bottom_radius = 3.2
	cone.height = 15.0
	cone.radial_segments = 8
	cone.material = _mat(Color(0.06, 0.18, 0.12), 0.9)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = cone
	mm.instance_count = 650
	for i in 650:
		var a := rng.randf() * TAU
		# Batch 10 treeline: ring now hugs the ridge inner slope and each
		# cone base is planted on _ridge_y (was r 660-1020 at flat y, so
		# half the ring floated over the drop past the terrain rim).
		var r := rng.randf_range(680.0, 860.0)
		var sc := rng.randf_range(1.1, 2.2)
		var sy := sc * rng.randf_range(0.9, 1.5)
		var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sy, sc))
		var base_y := _ridge_y(a, r) - 4.0
		mm.set_instance_transform(i, Transform3D(basis, Vector3(cos(a) * r, base_y + 7.5 * sy, sin(a) * r)))
		mm.set_instance_color(i, Color(0.8, 0.95, 0.85).lerp(Color(0.45, 0.65, 0.55), rng.randf()))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.custom_aabb = AABB(Vector3(-1300, -100, -1300), Vector3(2600, 600, 2600))
	add_child(mmi)
	# Batch 10: backdrop peak/cap MultiMeshes deleted. They were the
	# floating white diagonal plane NE of spawn: the pair loop re-rolled
	# rng for the cap pass, so every snow cap landed at a different
	# angle/radius/scale than its peak and hung in the sky on its own.
	# The ridge mesh in _build_mountains replaces both cone systems.
	# Roadside chalets: density along main street, skip spawn/home sightline.
	var palette := [Color(0.42,0.30,0.20), Color(0.55,0.42,0.30), Color(0.38,0.30,0.24), Color(0.62,0.52,0.40)]
	var win := _mat(Color(1, 0.79, 0.47), 0.4).duplicate() as StandardMaterial3D
	win.emission_enabled = true
	win.emission = Color(1, 0.62, 0.24)
	win.emission_energy_multiplier = 1.7
	var idx := 0
	for z in range(-190, 391, 46):
		if z > 180 and z < 285:
			continue
		var side := -1.0 if idx % 2 == 0 else 1.0
		idx += 1
		var house := Node3D.new()
		house.position = Vector3(40.0 + side * 21.0, 0, float(z))
		house.rotation.y = -side * PI / 2.0
		add_child(house)
		var wall := _mat(palette[idx % palette.size()], 0.72).duplicate() as StandardMaterial3D
		var wood_tex := _tex("res://assets/textures/wood_wall_diff_1k.jpg")
		if wood_tex:
			wall.albedo_texture = wood_tex
			wall.albedo_color = Color(0.95, 0.92, 0.88)
		else:
			wall.albedo_texture = _noise_texture(0.045, 0.38)
		_box(house, Vector3(8.6, 1.0, 10.6), Vector3(0, 0.5, 0), _mat(Color(0.50,0.48,0.45), 0.82))
		_box(house, Vector3(8.2, 5.4, 10.2), Vector3(0, 3.2, 0), wall)
		var roof_mi := MeshInstance3D.new()
		var prism := PrismMesh.new()
		prism.size = Vector3(9.4, 3.0, 11.4)
		roof_mi.mesh = prism
		roof_mi.position = Vector3(0, 7.3, 0)
		roof_mi.material_override = _mat(Color(0.30,0.23,0.18), 0.9)
		house.add_child(roof_mi)
		_box(house, Vector3(9.6, 0.32, 11.6), Vector3(0, 6.05, 0), _mat(Color(0.88,0.91,0.96), 0.72))
		_box(house, Vector3(0.85, 2.0, 0.85), Vector3(2.4, 8.3, -2.4), _mat(Color(0.52,0.46,0.42), 0.85))
		for wx in [-2.6, 0.0, 2.6]:
			_box(house, Vector3(1.05, 1.25, 0.1), Vector3(wx, 3.6, 5.16), win)
		_box(house, Vector3(1.25, 2.4, 0.12), Vector3(0, 1.45, 5.16), _mat(Color(0.18,0.12,0.08), 0.75))
		_solid(house, Vector3(8.4, 5.8, 10.4), Vector3(0, 2.9, 0))
		_contact_ao(house, Vector3(0, 0.06, 0), 7.0, 0.28)

func _build_zone_signs() -> void:
	var signs := [["VILLAGE", Vector3(48, 0, 176)], ["HOME ->", Vector3(48, 0, 224)], ["FROZEN LAKE", Vector3(-196, 0, 44)], ["PINE FOREST", Vector3(250, 0, 44)], ["QUARRY", Vector3(-300, 0, -220)], ["MOUNTAIN PASS", Vector3(52, 0, -300)], ["SOUTH SHORE", Vector3(52, 0, 408)]]
	var post := _mat(Color(0.30, 0.21, 0.14), 0.75)
	var board := _mat(Color(0.16, 0.18, 0.20), 0.7)
	for item in signs:
		var pos: Vector3 = item[1]
		_box(self, Vector3(0.22, 3.4, 0.22), pos + Vector3(0, 1.7, 0), post)
		_box(self, Vector3(4.6, 1.15, 0.14), pos + Vector3(0, 3.15, 0), board)
		_solid_cyl(self, 0.3, 3.4, pos + Vector3(0, 1.7, 0))
		for flip in [0.0, PI]:
			var label := Label3D.new()
			label.text = item[0]
			label.font_size = 72
			label.modulate = Color(0.96, 0.94, 0.89)
			label.outline_size = 8
			label.outline_modulate = Color(0.05, 0.06, 0.08)
			label.position = pos + Vector3(0, 3.15, 0.10 if flip == 0.0 else -0.10)
			label.rotation.y = flip
			add_child(label)

func _build_home() -> void:
	var home := Node3D.new()
	home.position = Vector3(82, 0, 232)
	add_child(home)
	var wood := _mat(Color(0.42, 0.30, 0.20), 0.70).duplicate() as StandardMaterial3D
	var wood_tex := _tex("res://assets/textures/wood_wall_diff_1k.jpg")
	if wood_tex:
		wood.albedo_texture = wood_tex
		wood.albedo_color = Color(0.96, 0.93, 0.89)
	else:
		wood.albedo_texture = _noise_texture(0.045, 0.38)
	wood.uv1_scale = Vector3(2.5, 1.6, 1)
	var stone := _mat(Color(0.52, 0.50, 0.47), 0.82)
	var snow_mat := _mat(Color(0.88, 0.91, 0.96), 0.72)
	var win := _mat(Color(1, 0.79, 0.47), 0.4).duplicate() as StandardMaterial3D
	win.emission_enabled = true
	win.emission = Color(1, 0.62, 0.24)
	win.emission_energy_multiplier = 2.0
	# Driveway from main road (x=40) through fence gap to garage west door.
	var drive_mat := _mat(Color(0.50, 0.56, 0.63), 0.45).duplicate() as StandardMaterial3D
	drive_mat.albedo_texture = _tex("res://assets/textures/asphalt_snow_diff_1k.jpg")
	if drive_mat.albedo_texture == null:
		drive_mat.albedo_texture = _noise_texture(0.06, 0.30)
	else:
		drive_mat.albedo_color = Color(0.92, 0.94, 0.97)
	_box(home, Vector3(38, 0.09, 7.5), Vector3(-23, 0.07, 0), drive_mat)
	for bx in range(-40, -3, 6):
		for bz in [-4.4, 4.4]:
			var bank := MeshInstance3D.new()
			var bm := SphereMesh.new()
			bm.radius = 1.0
			bm.height = 1.1
			bm.radial_segments = 12
			bm.rings = 6
			bank.mesh = bm
			bank.scale = Vector3(3.0, 0.55, 0.8)
			bank.position = Vector3(float(bx), 0.02, bz)
			bank.material_override = snow_mat
			home.add_child(bank)
	# House: stone base, wood walls, snow roof, chimney, porch, warm windows.
	_box(home, Vector3(11.4, 1.1, 10.4), Vector3(0, 0.55, 0), stone)
	_box(home, Vector3(11, 6, 10), Vector3(0, 3.6, 0), wood)
	var roof_mi := MeshInstance3D.new()
	var prism := PrismMesh.new()
	prism.size = Vector3(12.4, 3.6, 11.4)
	roof_mi.mesh = prism
	roof_mi.position = Vector3(0, 8.4, 0)
	var roof_mat := _mat(Color(0.30, 0.23, 0.18), 0.9).duplicate() as StandardMaterial3D
	roof_mat.albedo_texture = _tex("res://assets/textures/roof_diff_1k.jpg")
	if roof_mat.albedo_texture == null:
		roof_mat.albedo_texture = _noise_texture(0.08, 0.42)
	roof_mat.uv1_scale = Vector3(3, 2, 1)
	roof_mi.material_override = roof_mat
	home.add_child(roof_mi)
	_box(home, Vector3(12.6, 0.34, 11.6), Vector3(0, 6.85, 0), snow_mat)
	_box(home, Vector3(1.5, 0.3, 11.8), Vector3(0, 10.15, 0), snow_mat)
	_box(home, Vector3(0.95, 2.4, 0.95), Vector3(3.0, 9.2, -2.6), stone)
	_box(home, Vector3(5.2, 0.28, 2.4), Vector3(-2.5, 3.15, -6.1), _mat(Color(0.30,0.21,0.14), 0.75))
	_box(home, Vector3(1.35, 2.7, 0.14), Vector3(-2.5, 1.65, -5.08), _mat(Color(0.18,0.12,0.08), 0.75))
	for wx in [-4.2, 0.8, 3.8]:
		_box(home, Vector3(1.25, 1.45, 0.12), Vector3(wx, 4.4, -5.08), win)
		_box(home, Vector3(1.25, 1.45, 0.12), Vector3(wx, 4.4, 5.08), win)
	for wz in [-2.8, 1.8]:
		_box(home, Vector3(0.12, 1.45, 1.25), Vector3(5.58, 4.4, wz), win)
	# Attached garage, roller door WEST facing driveway/road.
	_box(home, Vector3(7, 4.4, 8.6), Vector3(-8.7, 2.2, 0), _mat(Color(0.46, 0.39, 0.32), 0.85))
	_box(home, Vector3(7.6, 0.32, 9.2), Vector3(-8.7, 4.55, 0), snow_mat)
	_box(home, Vector3(0.2, 3.5, 5.6), Vector3(-12.28, 1.78, 0), _mat(Color(0.62, 0.64, 0.66), 0.5, 0.55))
	for i in 6:
		_box(home, Vector3(0.22, 0.09, 5.6), Vector3(-12.34, 0.45 + i * 0.58, 0), _mat(Color(0.30, 0.32, 0.34), 0.65, 0.4))
	_box(home, Vector3(0.24, 0.5, 6.0), Vector3(-12.3, 3.85, 0), _mat(Color(0.85, 0.68, 0.28), 0.45, 0.6))
	_solid(home, Vector3(11.2, 6.6, 10.2), Vector3(0, 3.3, 0))
	_solid(home, Vector3(7.2, 4.4, 8.8), Vector3(-8.7, 2.2, 0))
	# Nameplate + HOME sign readable from road, gold beacon column.
	var sign := Label3D.new()
	sign.text = "HOME\n" + str(save_data.get("name", "Ilyan")).to_upper()
	sign.font_size = 110
	sign.modulate = Color(0.96, 0.94, 0.89)
	sign.outline_size = 14
	sign.outline_modulate = Color(0.08, 0.09, 0.11)
	sign.position = Vector3(-13.5, 6.4, 0)
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	home.add_child(sign)
	home_beacon = MeshInstance3D.new()
	var beacon_mesh := CylinderMesh.new()
	beacon_mesh.top_radius = 1.1
	beacon_mesh.bottom_radius = 1.7
	beacon_mesh.height = 42.0
	beacon_mesh.radial_segments = 16
	home_beacon.mesh = beacon_mesh
	var beacon_mat := StandardMaterial3D.new()
	beacon_mat.albedo_color = Color(0.85, 0.68, 0.28, 0.16)
	beacon_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beacon_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beacon_mat.no_depth_test = false
	home_beacon.material_override = beacon_mat
	home_beacon.position = Vector3(-8.7, 21, 0)
	home_beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	home.add_child(home_beacon)
	# Porch + driveway warm lights (brighten at night via lamp registry).
	for lp in [Vector3(-6.2, 3.4, -5.6), Vector3(-13.2, 4.3, 0), Vector3(-30, 3.6, -4.8), Vector3(-30, 3.6, 4.8)]:
		var omni := OmniLight3D.new()
		omni.position = lp
		omni.light_color = Color(1, 0.72, 0.40)
		omni.light_energy = 0.8
		omni.omni_range = 18.0
		home.add_child(omni)
		lamp_lights.append(omni)
		_box(home, Vector3(0.34, 0.34, 0.34), lp, win)
	# Yard: fence, pines, crates, barrel, log pile, parked shape. All solid.
	var fence_mat := _mat(Color(0.32, 0.23, 0.15), 0.8)
	_box(home, Vector3(30, 0.14, 0.12), Vector3(-6, 0.9, -11), fence_mat)
	_box(home, Vector3(30, 0.14, 0.12), Vector3(-6, 0.9, 11), fence_mat)
	_solid(home, Vector3(30, 1.0, 0.22), Vector3(-6, 0.5, -11))
	_solid(home, Vector3(30, 1.0, 0.22), Vector3(-6, 0.5, 11))
	var pine_mat := _mat(Color(0.06, 0.18, 0.12), 0.9)
	var trunk_mat := _mat(Color(0.30, 0.21, 0.14), 0.85)
	for tp in [Vector3(9, 0, -9), Vector3(10, 0, 8), Vector3(-16, 0, -9.5), Vector3(-16, 0, 9.5), Vector3(7, 0, 12)]:
		_box(home, Vector3(0.55, 3.2, 0.55), tp + Vector3(0, 1.6, 0), trunk_mat)
		for layer in 3:
			var cone := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.05
			cm.bottom_radius = 2.5 - layer * 0.62
			cm.height = 4.0
			cm.radial_segments = 10
			cone.mesh = cm
			cone.position = tp + Vector3(0, 4.2 + layer * 1.9, 0)
			cone.material_override = pine_mat
			home.add_child(cone)
		_solid_cyl(home, 0.5, 3.4, tp + Vector3(0, 1.7, 0))
	_box(home, Vector3(1.0, 1.0, 1.0), Vector3(-13.8, 0.5, 5.6), _mat(Color(0.45,0.33,0.20), 0.72))
	_box(home, Vector3(0.85, 0.85, 0.85), Vector3(-12.8, 0.43, 6.4), _mat(Color(0.45,0.33,0.20), 0.72))
	_solid(home, Vector3(2.0, 1.05, 1.8), Vector3(-13.3, 0.52, 6.0))
	_contact_ao(home, Vector3(0, 0.06, 0), 9.0, 0.28)
	_contact_ao(home, Vector3(-23, 0.12, 0), 8.0, 0.18)


func challenge_defs() -> Array:
	return [
		{"name": "Village Checkpoint Rush", "start": Vector3(40, 0, 120), "type": "checkpoint", "points": [Vector3(40,0,40), Vector3(40,0,-60), Vector3(-60,0,-60), Vector3(-60,0,60), Vector3(40,0,120)], "gold": 54.0, "silver": 68.0, "bronze": 85.0, "reward": 1200},
		{"name": "Forest Sprint", "start": Vector3(390, 0, 60), "type": "checkpoint", "points": [Vector3(430,0,140), Vector3(390,0,240), Vector3(320,0,300), Vector3(390,0,60)], "gold": 95.0, "silver": 110.0, "bronze": 130.0, "reward": 1800},
		{"name": "Lake Speed Trap", "start": Vector3(-210, 0, 60), "type": "speed", "points": [Vector3(-370,0,60)], "gold": 185.0, "silver": 160.0, "bronze": 135.0, "reward": 1400},
		{"name": "Ice Drift", "start": Vector3(-370, 0, 60), "type": "drift", "points": [], "gold": 17000.0, "silver": 11000.0, "bronze": 6000.0, "reward": 1600},
		{"name": "Forest Drift Zone", "start": Vector3(430, 0, 220), "type": "drift", "points": [], "gold": 18000.0, "silver": 12000.0, "bronze": 7000.0, "reward": 1800},
		{"name": "Quarry Climb", "start": Vector3(-330, 0, -250), "type": "checkpoint", "points": [Vector3(-390,0,-320), Vector3(-430,0,-390), Vector3(-330,0,-250)], "gold": 62.0, "silver": 80.0, "bronze": 100.0, "reward": 2000},
		{"name": "Hill Climb", "start": Vector3(0, 0, -330), "type": "checkpoint", "points": [Vector3(80,0,-410), Vector3(-40,0,-470), Vector3(60,0,-520)], "gold": 115.0, "silver": 135.0, "bronze": 160.0, "reward": 2600},
		{"name": "Mountain Pass Descent", "start": Vector3(120, 0, -430), "type": "checkpoint", "points": [Vector3(0,0,-330), Vector3(40,0,-160), Vector3(40,0,0)], "gold": 108.0, "silver": 125.0, "bronze": 150.0, "reward": 2800},
		{"name": "Quarry Air", "start": Vector3(-390, 0, -360), "type": "speed", "points": [Vector3(-330,0,-250)], "gold": 120.0, "silver": 95.0, "bronze": 75.0, "reward": 2200},
		{"name": "Valley Tour", "start": Vector3(40, 0, 430), "type": "checkpoint", "points": [Vector3(390,0,300), Vector3(390,0,60), Vector3(0,0,-330), Vector3(-370,0,60), Vector3(40,0,430)], "gold": 245.0, "silver": 285.0, "bronze": 330.0, "reward": 5000},
	]


func _build_reflection_probes() -> void:
	for data in [[Vector3(40, 6, 60), Vector3(260, 40, 340)], [Vector3(-370, 6, 60), Vector3(430, 40, 520)], [Vector3(390, 6, 170), Vector3(470, 40, 470)]]:
		var probe := ReflectionProbe.new()
		probe.position = data[0]
		probe.size = data[1]
		probe.update_mode = ReflectionProbe.UPDATE_ONCE
		probe.intensity = 0.85
		probe.max_distance = 420.0
		add_child(probe)


func _soft_particle_texture() -> ImageTexture:
	# One shared 64x64 soft puff: radial falloff broken up by a fixed
	# hash so overlapping sprites do not read as identical circles.
	# Generated once in code, no binary asset to ship.
	if _soft_sprite:
		return _soft_sprite
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var d := Vector2(x - 31.5, y - 31.5).length() / 31.5
			var wobble := 0.82 + 0.18 * sin(float(x) * 12.9898 + float(y) * 78.233)
			var a := clampf(1.0 - d * wobble, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, pow(a, 1.7)))
	_soft_sprite = ImageTexture.create_from_image(img)
	return _soft_sprite


func make_particles(parent: Node3D, pos: Vector3, amount: int, lifetime: float, color: Color, size: float, velocity: float, gravity_y: float, dir := Vector3(0, 1, 0), spread := 32.0, grow := 2.4, damping := 0.0) -> GPUParticles3D:
	# Batch 8: soft sprite + alpha fade in/out over life + growth
	# curve + slow tumble, so spray/smoke read as vapour, not squares
	# popping in and out. Still one draw call per emitter.
	var particles := GPUParticles3D.new()
	particles.amount = amount
	particles.lifetime = lifetime
	particles.position = pos
	particles.visibility_aabb = AABB(Vector3(-30, -10, -30), Vector3(60, 40, 60))
	particles.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.direction = dir.normalized()
	pm.spread = spread
	pm.initial_velocity_min = velocity * 0.55
	pm.initial_velocity_max = velocity
	pm.gravity = Vector3(0.35, gravity_y, 0.12)
	pm.damping_min = damping * 0.7
	pm.damping_max = damping
	pm.scale_min = 0.7
	pm.scale_max = 1.4
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.angular_velocity_min = -35.0
	pm.angular_velocity_max = 35.0
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.18, 0.65, 1.0])
	ramp.colors = PackedColorArray([
		Color(color.r, color.g, color.b, 0.0),
		color,
		Color(color.r, color.g, color.b, color.a * 0.75),
		Color(color.r, color.g, color.b, 0.0)])
	var ramp_tex := GradientTexture1D.new()
	ramp_tex.gradient = ramp
	pm.color_ramp = ramp_tex
	var curve := Curve.new()
	curve.max_value = 4.0
	curve.add_point(Vector2(0.0, 0.35))
	curve.add_point(Vector2(0.45, 1.0))
	curve.add_point(Vector2(1.0, grow))
	var curve_tex := CurveTexture.new()
	curve_tex.curve = curve
	pm.scale_curve = curve_tex
	particles.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	var qm := StandardMaterial3D.new()
	qm.albedo_texture = _soft_particle_texture()
	qm.vertex_color_use_as_albedo = true
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	qm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	quad.material = qm
	particles.draw_pass_1 = quad
	parent.add_child(particles)
	return particles


func _build_village_pines() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 123
	var transforms: Array = []
	for i in 110:
		var side := -1.0 if i % 2 == 0 else 1.0
		var x := 40.0 + side * rng.randf_range(17.0, 95.0)
		var z := rng.randf_range(-210.0, 250.0)
		var sc := rng.randf_range(0.7, 1.45)
		transforms.append(_pine_transform(Vector3(x, -0.15, z), sc, rng.randf() * TAU, rng.randf_range(0.85, 1.2)))
	_scatter_pines(transforms, true)

func _build_collectibles() -> void:
	var gold := _mat(Color(1.0, 0.77, 0.34), 0.32, 1.0).duplicate() as StandardMaterial3D
	gold.emission_enabled = true
	gold.emission = Color(0.85, 0.62, 0.20)
	gold.emission_energy_multiplier = 1.2
	var spots := [Vector3(40,0,-120), Vector3(-120,0,40), Vector3(180,0,180), Vector3(-370,0,-80), Vector3(390,0,320), Vector3(-390,0,-430), Vector3(0,0,430), Vector3(240,0,-240), Vector3(-240,0,240), Vector3(520,0,60), Vector3(-520,0,-60), Vector3(60,0,-520)]
	for pos in spots:
		var flag := Node3D.new()
		flag.position = pos + Vector3(0, 2.2, 0)
		add_child(flag)
		_box(flag, Vector3(0.14, 4.4, 0.14), Vector3(0, -0.4, 0), gold)
		_box(flag, Vector3(1.5, 0.85, 0.07), Vector3(0.75, 1.55, 0), gold)
		collectibles.append({"pos": pos, "node": flag, "taken": false})


func key_tapped(code: Key) -> bool:
	var down := Input.is_key_pressed(code)
	var was: bool = key_was_down.get(code, false)
	key_was_down[code] = down
	return down and not was

# Batch 10 mountain backdrop (queue 12): two procedural ridge rings in
# ONE flat-shaded vertex-colour mesh, replacing 26 peak cones + 26 caps
# + 2 backdrop MultiMeshes (54 draw calls -> 1). Crest radius/height vary
# with layered periodic sines so the silhouette has spurs, saddles and
# crags instead of identical white cones; colour is baked per vertex:
# dark treeline low, blue-grey rock on the steep bands, snow above a
# wobbling snowline, far ring pre-hazed toward the fog colour. The
# profile is shared with _ridge_y so the backdrop forest ring plants
# its bases on the inner slope. No collision: backdrop only, terrain
# rim (130 m at the square edge) still bounds driving.
const _RIDGE_PROFILE := [
	[-430.0, -0.06], [-310.0, 0.08], [-205.0, 0.30], [-115.0, 0.58],
	[-45.0, 0.86], [0.0, 1.0], [85.0, 0.72], [200.0, 0.40], [350.0, -0.06],
]

func _ridge_crest(angle: float, far: bool) -> Vector2:
	var n1 := sin(angle * 3.0 + 1.7) * 0.5 + sin(angle * 5.0 - 0.6) * 0.3 + sin(angle * 9.0 + 2.1) * 0.2
	var n2 := sin(angle * 13.0 - 1.2) * 0.55 + sin(angle * 23.0 + 0.4) * 0.45
	if far:
		return Vector2(1420.0 + n1 * 150.0, 430.0 + n1 * 70.0 + maxf(n2, 0.0) * 60.0)
	return Vector2(985.0 + n1 * 120.0, 255.0 + n1 * 55.0 + pow(maxf(n2, 0.0), 1.5) * 85.0)

func _ridge_y(angle: float, r: float, far := false) -> float:
	var crest := _ridge_crest(angle, far)
	var d := r - crest.x
	for k in _RIDGE_PROFILE.size() - 1:
		var a: Array = _RIDGE_PROFILE[k]
		var b: Array = _RIDGE_PROFILE[k + 1]
		if d <= float(b[0]):
			var t := clampf((d - float(a[0])) / (float(b[0]) - float(a[0])), 0.0, 1.0)
			return lerpf(float(a[1]), float(b[1]), t) * crest.y
	return -0.06 * crest.y

func _ridge_color(y: float, crest_h: float, angle: float, far: bool) -> Color:
	var frac := y / maxf(crest_h, 1.0)
	var snowline := 0.66 + 0.08 * sin(angle * 7.0 + 0.8) + 0.05 * sin(angle * 17.0 - 2.0)
	var c := Color(0.19, 0.25, 0.35).lerp(Color(0.76, 0.82, 0.90), smoothstep(snowline - 0.14, snowline + 0.20, frac))
	# Wind-stripped steep band just under the crest reads as bare rock.
	c = c.lerp(Color(0.13, 0.18, 0.26), 0.55 * smoothstep(0.52, 0.76, frac) * (1.0 - smoothstep(0.90, 1.0, frac)))
	# Treeline: dark spruce green-blue fading out with altitude, so the
	# forest ring and the slope read as one band instead of a hard edge.
	c = c.lerp(Color(0.12, 0.23, 0.21), (1.0 - smoothstep(16.0, 72.0, y)) * 0.78)
	if y < 2.0:
		c = c.lerp(Color(0.60, 0.68, 0.80), 0.55)  # shadowed snow foothill
	# Crag variation so flat facets do not band by height alone.
	var v := 0.93 + 0.07 * sin(angle * 31.0 + y * 0.05)
	c = Color(c.r * v, c.g * v, c.b * v)
	if far:
		c = c.lerp(Color(0.46, 0.56, 0.74), 0.34)  # pre-hazed aerial layer
	return c

func _build_mountains() -> void:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	for far in [false, true]:
		var segs := 180 if not far else 144
		var rings: Array = []  # rings[i][k] = [pos, color]
		for i in segs + 1:
			var a := TAU * float(i) / float(segs)
			var crest := _ridge_crest(a, far)
			var ring: Array = []
			for k in _RIDGE_PROFILE.size():
				var off := float(_RIDGE_PROFILE[k][0])
				var frac := float(_RIDGE_PROFILE[k][1])
				# Spur jitter: mid-slope rings wander radially, crest and
				# feet stay put so the silhouette and ground seam hold.
				var spur := 0.0
				if k > 0 and k < _RIDGE_PROFILE.size() - 1 and off != 0.0:
					spur = sin(a * 17.0 + float(k) * 2.3) * 20.0
				var r := crest.x + off + spur
				var y := frac * crest.y
				if frac > 0.0:
					y += sin(a * 29.0 + float(k) * 1.7) * 4.5 * frac
				ring.append([Vector3(cos(a) * r, y, sin(a) * r), _ridge_color(y, crest.y, a, far)])
			rings.append(ring)
		for i in segs:
			for k in _RIDGE_PROFILE.size() - 1:
				var quad := [rings[i][k], rings[i + 1][k], rings[i + 1][k + 1], rings[i][k + 1]]
				for tri in [[0, 1, 2], [0, 2, 3]]:
					var p0: Vector3 = quad[tri[0]][0]
					var p1: Vector3 = quad[tri[1]][0]
					var p2: Vector3 = quad[tri[2]][0]
					var n := (p1 - p0).cross(p2 - p0)
					if n.length() < 0.001:
						continue
					n = n.normalized()
					var order: Array = tri
					if n.y < 0.0:  # every profile slope faces up/outward
						order = [tri[0], tri[2], tri[1]]
						n = -n
					for vi in order:
						verts.append(quad[vi][0])
						normals.append(n)
						colors.append(quad[vi][1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.92
	mat.metallic_specular = 0.18
	var mi := MeshInstance3D.new()
	mi.mesh = am
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-2100, -60, -2100), Vector3(4200, 700, 4200))
	add_child(mi)
	print("ridge: verts=", verts.size(), " draw_calls=1 (was 54 cone/cap draws)")

func _build_parked_cars() -> void:
	var colors := [Color(0.62, 0.16, 0.14), Color(0.14, 0.28, 0.42), Color(0.16, 0.34, 0.26), Color(0.85, 0.62, 0.20), Color(0.30, 0.30, 0.32)]
	var glass := _mat(Color(0.05, 0.08, 0.10), 0.08).duplicate() as StandardMaterial3D
	var tyre := _mat(Color(0.12, 0.13, 0.14), 0.70)
	# CC0 fictional rally glbs (kayquer, CC0-1.0) if downloaded, else boxes.
	var glb_paths := ["res://assets/models/rally_hatchback_agata.glb", "res://assets/models/rally_pickup_chapadao.glb", "res://assets/models/rally_sedan_candeia.glb"]
	var glb_scenes: Array = []
	for gp in glb_paths:
		glb_scenes.append(load(gp) if ResourceLoader.exists(gp) else null)
	for i in 10:
		var car_node := Node3D.new()
		var side := -1.0 if i % 2 == 0 else 1.0
		car_node.position = Vector3(40.0 + side * 8.5, 0, -150.0 + i * 38.0)
		car_node.rotation.y = 0.0 if side < 0 else PI
		add_child(car_node)
		var glb_scene = glb_scenes[i % glb_scenes.size()]
		if glb_scene:
			var inst: Node3D = glb_scene.instantiate()
			car_node.add_child(inst)
			_solid(car_node, Vector3(1.9, 1.5, 4.4), Vector3(0, 0.75, 0))
			_contact_ao(car_node, Vector3(0, 0.05, 0), 2.6, 0.30)
			continue
		var paint := _mat(colors[i % colors.size()], 0.32, 0.75).duplicate() as StandardMaterial3D
		paint.clearcoat_enabled = true
		paint.clearcoat = 1.0
		paint.clearcoat_roughness = 0.06
		_box(car_node, Vector3(1.85, 0.72, 4.3), Vector3(0, 0.62, 0), paint)
		_box(car_node, Vector3(1.65, 0.62, 2.2), Vector3(0, 1.22, -0.25), glass)
		_box(car_node, Vector3(1.72, 0.10, 2.3), Vector3(0, 1.58, -0.25), paint)
		_box(car_node, Vector3(1.7, 0.16, 2.6), Vector3(0, 1.68, -0.25), _mat(Color(0.86, 0.90, 0.96), 0.72))
		for wx in [-0.82, 0.82]:
			for wz in [1.35, -1.35]:
				var wheel := MeshInstance3D.new()
				var wm := CylinderMesh.new()
				wm.top_radius = 0.36
				wm.bottom_radius = 0.36
				wm.height = 0.28
				wm.radial_segments = 16
				wheel.mesh = wm
				wheel.rotation.z = PI / 2
				wheel.position = Vector3(wx, 0.36, wz)
				wheel.material_override = tyre
				car_node.add_child(wheel)
		_solid(car_node, Vector3(1.9, 1.5, 4.4), Vector3(0, 0.75, 0))
		_contact_ao(car_node, Vector3(0, 0.05, 0), 2.6, 0.30)
