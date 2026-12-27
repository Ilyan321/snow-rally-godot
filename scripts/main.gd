extends Node3D
# Snow Rally Godot: builds valley, village, pines, car, camera in code.
# Same layout as web/Unity versions. Press Play, WASD drive, Space handbrake.

var car: VehicleBody3D
var camera: Camera3D
var steer := 0.0

func _ready() -> void:
	_build_environment()
	_build_terrain()
	_build_village()
	_build_forest()
	car = _build_car()
	camera = Camera3D.new()
	camera.fov = 62.0
	camera.far = 2500.0
	add_child(camera)

func _mat(color: Color, roughness := 0.9, metallic := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	return m

func _build_environment() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, -35, 0)
	sun.light_energy = 1.35
	sun.light_color = Color(1, 0.9, 0.75)
	sun.shadow_enabled = true
	add_child(sun)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.16, 0.36, 0.58)
	sky_mat.sky_horizon_color = Color(0.95, 0.91, 0.84)
	sky.sky_material = sky_mat
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.fog_enabled = true
	e.fog_light_color = Color(0.84, 0.88, 0.89)
	e.fog_density = 0.00012
	e.tonemap_exposure = 0.82
	e.adjustment_enabled = true
	e.adjustment_contrast = 1.12
	e.adjustment_saturation = 1.18
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.glow_enabled = true
	env.environment = e
	add_child(env)

func _height(x: float, z: float) -> float:
	var n := FastNoiseLite.new()
	n.frequency = 0.004
	var h := n.get_noise_2d(x + 2500.0, z + 2500.0) * 7.0 + 7.0
	var edge := maxf(absf(x), absf(z)) / 600.0
	h += pow(clampf((edge - 0.55) / 0.45, 0.0, 1.0), 2.0) * 130.0
	var lake := Vector2(x, z).distance_to(Vector2(-370, 60))
	h = lerpf(-4.0, h, clampf((lake - 190.0) / 90.0, 0.0, 1.0))
	var village := Vector2(x, z).length()
	h = lerpf(0.0, h, clampf((village - 150.0) / 90.0, 0.0, 1.0))
	return h

func _build_terrain() -> void:
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(1200, 1200)
	mesh.subdivide_width = 160
	mesh.subdivide_depth = 160
	var arrays := mesh.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in verts.size():
		verts[i].y = _height(verts[i].x, verts[i].z)
	arrays[Mesh.ARRAY_VERTEX] = verts
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var body := StaticBody3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = am
	mi.material_override = _mat(Color(0.78, 0.82, 0.86), 0.92)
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

func _box(parent: Node, size: Vector3, pos: Vector3, mat: Material, rot_y := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.position = pos
	mi.rotation.y = rot_y
	mi.material_override = mat
	parent.add_child(mi)
	return mi

func _build_village() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var wood := _mat(Color(0.36, 0.25, 0.17), 0.92)
	var roof := _mat(Color(0.95, 0.93, 0.89), 0.95)
	var window_mat := _mat(Color(1, 0.79, 0.47), 0.4)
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
		_box(house, Vector3(9, 6, 11), Vector3(0, 3, 0), wood)
		_box(house, Vector3(10, 0.5, 12), Vector3(0, 6.4, 0), roof)
		for w in 4:
			_box(house, Vector3(1, 1.2, 0.1), Vector3(-3 + w * 2, 3.2, 5.56), window_mat)
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(9, 6, 11)
		col.shape = shape
		col.position = Vector3(0, 3, 0)
		var body := StaticBody3D.new()
		body.add_child(col)
		house.add_child(body)

func _build_forest() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var pine := _mat(Color(0.12, 0.23, 0.18), 0.96)
	var trunk := _mat(Color(0.29, 0.22, 0.17), 1.0)
	for i in 700:
		var angle := rng.randf() * TAU
		var radius := sqrt(rng.randf()) * 235.0
		var x := 390.0 + cos(angle) * radius
		var z := 170.0 + sin(angle) * radius
		var s := 0.85 + rng.randf() * 1.15
		var tree := Node3D.new()
		tree.position = Vector3(x, _height(x, z), z)
		add_child(tree)
		var t := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.3 * s
		cyl.bottom_radius = 0.45 * s
		cyl.height = 3.2 * s
		t.mesh = cyl
		t.position.y = 1.6 * s
		t.material_override = trunk
		tree.add_child(t)
		for layer in 3:
			var cone := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.05
			cm.bottom_radius = (2.6 - layer * 0.65) * s
			cm.height = 4.6 * s
			cm.radial_segments = 9
			cone.mesh = cm
			cone.position.y = (4.6 + layer * 2.2) * s
			cone.material_override = pine
			tree.add_child(cone)

func _build_car() -> VehicleBody3D:
	var body := VehicleBody3D.new()
	body.position = Vector3(40, 2.0, 205)
	body.rotation.y = PI
	body.mass = 1800.0
	body.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	body.center_of_mass = Vector3(0, -0.55, 0)
	body.angular_damp = 2.4
	body.linear_damp = 0.12
	add_child(body)
	var paint := _mat(Color(0.95, 0.94, 0.91), 0.32, 0.12)
	var glass := _mat(Color(0.04, 0.07, 0.09), 0.08, 0.4)
	_box(body, Vector3(2.02, 1.15, 4.72), Vector3(0, 0.55, 0), paint)
	_box(body, Vector3(1.9, 0.95, 3.05), Vector3(0, 1.45, -0.62), glass)
	_box(body, Vector3(1.94, 0.13, 3.14), Vector3(0, 1.98, -0.62), paint)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.02, 1.6, 4.72)
	col.shape = shape
	col.position = Vector3(0, 0.8, 0)
	body.add_child(col)
	for pos in [Vector3(-0.85, 0.1, 1.55), Vector3(0.85, 0.1, 1.55), Vector3(-0.85, 0.1, -1.55), Vector3(0.85, 0.1, -1.55)]:
		var wheel := VehicleWheel3D.new()
		wheel.position = pos
		wheel.wheel_radius = 0.42
		wheel.wheel_friction_slip = 3.2
		wheel.suspension_travel = 0.18
		wheel.damping_compression = 0.85
		wheel.damping_relaxation = 0.9
		wheel.suspension_stiffness = 55.0
		wheel.use_as_steering = pos.z > 0
		wheel.use_as_traction = true
		body.add_child(wheel)
		var mesh := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.42
		cyl.bottom_radius = 0.42
		cyl.height = 0.36
		mesh.mesh = cyl
		mesh.rotation.z = PI / 2
		mesh.material_override = _mat(Color(0.05, 0.05, 0.05), 0.95)
		wheel.add_child(mesh)
	return body

func _physics_process(delta: float) -> void:
	if not car:
		return
	var throttle := Input.get_axis("ui_down", "ui_up")
	var steer_input := Input.get_axis("ui_right", "ui_left")
	var speed := car.linear_velocity.length()
	var target := steer_input * (0.35 + 0.65 * clampf(1.0 - speed / 55.0, 0.0, 1.0))
	steer = move_toward(steer, target, 2.2 * delta)
	car.steering = steer * 0.55
	car.engine_force = throttle * 3400.0
	car.brake = 28.0 if Input.is_key_pressed(KEY_SPACE) else 0.0
	if Input.is_key_pressed(KEY_R):
		car.global_position = Vector3(40, 1.2, 205)
		car.linear_velocity = Vector3.ZERO
		car.angular_velocity = Vector3.ZERO

func _process(_delta: float) -> void:
	if not car or not camera:
		return
	var desired := car.global_position - car.global_transform.basis.z * 9.2 + Vector3.UP * 3.1
	camera.global_position = camera.global_position.lerp(desired, 0.08)
	camera.look_at(car.global_position + car.global_transform.basis.z * 6.5 + Vector3.UP * 1.35)
