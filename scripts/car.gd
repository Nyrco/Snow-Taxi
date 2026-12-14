extends CharacterBody3D
## Le taxi : conduite arcade adhérente, vue intérieure uniquement, rétroviseur réel.

const CarPhysics = preload("res://scripts/car_physics.gd")
const SnowCover = preload("res://scripts/snow_cover.gd")
const SnowShader = preload("res://shaders/snow_cover.gdshader")

signal bumped(strength: float)

const ACCEL := 7.0
const MAX_SPEED := 22.0          # ~80 km/h
const BRAKE := 16.0
const REVERSE_ACCEL := 5.0
const MAX_REVERSE := 6.0
const DRAG := 0.25
const ROLLING := 0.6
const STEER_RATE := 1.7          # rad/s
const KEY_BRAKE := 0.85          # frein clavier : ferme mais ne fait pas glisser
const PASSENGER_LAYER := 2       # bit de rendu du passager
const LOOK_YAW_LIMIT := deg_to_rad(150.0)
const LOOK_PITCH_LIMIT := deg_to_rad(40.0)

var forward_speed := 0.0
var engine_on := true:
	set(v):
		engine_on = v
		for l in _headlights:
			l.visible = v
		if _dash_light:
			_dash_light.visible = v
var wipers_on := false
var wind := Vector3.ZERO          # vent (repère monde), fourni par main
var cover = SnowCover.new()
var brake_input := 0.0
var sliding := false
var target_pos := Vector3.ZERO
var has_target := false
var mirror_hides_passenger := false:
	set(v):
		mirror_hides_passenger = v
		if mirror_camera:
			mirror_camera.cull_mask = 0xFFFFF & ~PASSENGER_LAYER if v else 0xFFFFF

var camera: Camera3D
var mirror_camera: Camera3D
var passenger_seat: Marker3D
var _mirror_anchor: Marker3D
var _wheel: Node3D
var _wipers: Array[Node3D] = []
var _gps: Node3D
var _speedo: Label3D
var _steer := 0.0
var _look_yaw := 0.0
var _look_pitch := 0.0
var _shake := 0.0
var _time := 0.0
var _mats := {}
var _headlights: Array[Node3D] = []
var _dash_light: OmniLight3D
var _wiper_angle := 0.0
var _wiper_phase := 0.0
var _snow_mats := {}             # surface -> Array[ShaderMaterial]
var _noise_tex: NoiseTexture2D

func _ready() -> void:
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(1.8, 1.2, 4.4)
	cs.shape = sh
	cs.position = Vector3(0, 0.75, 0)
	add_child(cs)
	floor_snap_length = 0.5
	_build_body()
	_build_interior()
	_build_lights()
	_build_mirror()
	_build_snow_cover()
	camera = Camera3D.new()
	camera.position = Vector3(-0.38, 1.18, 0.15)
	camera.fov = 72.0
	camera.near = 0.03
	camera.far = 400.0
	add_child(camera)
	camera.make_current()
	passenger_seat = Marker3D.new()
	passenger_seat.position = Vector3(0.4, 0.45, 0.95)
	add_child(passenger_seat)
	var snow_block := GPUParticlesCollisionBox3D.new()
	snow_block.size = Vector3(1.9, 1.3, 3.0)
	snow_block.position = Vector3(0, 1.0, 0.3)
	add_child(snow_block)

# ---------------------------------------------------------------- conduite

func _physics_process(delta: float) -> void:
	var throttle := 0.0 if not engine_on else maxf(Input.get_action_strength("accelerate_pad"), 1.0 if Input.is_action_pressed("accelerate_key") else 0.0)
	brake_input = Input.get_action_strength("brake_pad")
	if Input.is_action_pressed("brake_key"):
		brake_input = maxf(brake_input, KEY_BRAKE)
	if Input.is_action_pressed("hard_brake"):
		brake_input = 1.0
	var steer_in := Input.get_axis("steer_left", "steer_right")
	_steer = move_toward(_steer, steer_in, delta * 4.0)

	var fwd := -global_transform.basis.z
	var hvel := Vector3(velocity.x, 0, velocity.z)
	forward_speed = hvel.dot(fwd)
	var grip := CarPhysics.grip_factor(brake_input, forward_speed)
	sliding = grip < 1.0

	# rotation
	var speed_factor := clampf(absf(forward_speed) / 5.0, 0.0, 1.0)
	var high_speed_damp := 1.0 - 0.45 * clampf(absf(forward_speed) / MAX_SPEED, 0.0, 1.0)
	var yaw := -_steer * STEER_RATE * speed_factor * high_speed_damp * signf(forward_speed)
	if sliding:
		yaw *= 1.5
	rotate_y(yaw * delta)

	# décomposition de la vitesse dans le nouveau repère
	fwd = -global_transform.basis.z
	var f := hvel.dot(fwd)
	var lateral := hvel - fwd * f
	if throttle > 0.0 and f < MAX_SPEED:
		f += throttle * ACCEL * (1.0 - f / MAX_SPEED * 0.6) * delta
	if brake_input > 0.05:
		if f > 0.3:
			f = maxf(0.0, f - brake_input * BRAKE * delta)
		elif throttle < 0.05:
			f = maxf(-MAX_REVERSE, f - brake_input * REVERSE_ACCEL * delta)
	f -= f * DRAG * delta
	f = move_toward(f, 0.0, ROLLING * delta)
	lateral = CarPhysics.lateral_after(lateral, grip, delta)
	if sliding:
		lateral = lateral.move_toward(Vector3.ZERO, BRAKE * 0.4 * delta)
	hvel = fwd * f + lateral

	velocity.x = hvel.x
	velocity.z = hvel.z
	velocity.y = 0.0 if is_on_floor() else velocity.y - 20.0 * delta
	var before := hvel.length()
	move_and_slide()
	var after := Vector3(velocity.x, 0, velocity.z).length()
	if before - after > 3.0:
		_shake = clampf((before - after) / 15.0, 0.1, 0.6)
		bumped.emit(before - after)

# ---------------------------------------------------------------- caméra & habitacle

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_look_yaw -= event.relative.x * 0.0025
		_look_pitch -= event.relative.y * 0.0025

func _process(delta: float) -> void:
	_time += delta
	var stick := Vector2(Input.get_axis("look_left", "look_right"), Input.get_axis("look_up", "look_down"))
	if stick.length() > 0.1:
		_look_yaw -= stick.x * 2.5 * delta
		_look_pitch -= stick.y * 2.0 * delta
	elif Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_look_yaw = lerpf(_look_yaw, 0.0, delta * 3.0)
		_look_pitch = lerpf(_look_pitch, 0.0, delta * 3.0)
	_look_yaw = clampf(_look_yaw, -LOOK_YAW_LIMIT, LOOK_YAW_LIMIT)
	_look_pitch = clampf(_look_pitch, -LOOK_PITCH_LIMIT, LOOK_PITCH_LIMIT)
	_shake = move_toward(_shake, 0.0, delta * 1.5)
	var bob := sin(_time * 9.0) * 0.004 * clampf(absf(forward_speed) / 10.0, 0.0, 1.0)
	camera.rotation = Vector3(_look_pitch + randf_range(-_shake, _shake) * 0.05,
		_look_yaw + randf_range(-_shake, _shake) * 0.05, 0.0)
	camera.position.y = 1.18 + bob

	_wheel.rotation.z = -_steer * 2.2
	if wipers_on and engine_on:
		_wiper_phase += delta * 2.4
		_wiper_angle = (0.5 - 0.5 * cos(_wiper_phase)) * 1.6
	else:
		_wiper_angle = move_toward(_wiper_angle, 0.0, delta * 2.0)
		_wiper_phase = 0.0
	for w in _wipers:
		w.rotation.z = _wiper_angle
	_speedo.text = "%d km/h" % int(absf(forward_speed) * 3.6) if engine_on else ""
	var wind_local := global_transform.basis.inverse() * wind
	cover.update(delta, engine_on, forward_speed, wipers_on, wind_local)
	_apply_snow_cover()
	if has_target:
		var to := target_pos - global_position
		var local := global_transform.basis.inverse() * Vector3(to.x, 0, to.z)
		_gps.rotation.y = atan2(-local.x, -local.z)
		_gps.visible = true
	else:
		_gps.visible = false
	if mirror_camera:
		mirror_camera.global_transform = _mirror_anchor.global_transform

func _m(key: String, color: Color, emission := 0.0, unshaded := false) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.9
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mats[key] = m
	return m

func _part(parent: Node3D, pos: Vector3, size: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot
	parent.add_child(mi)
	return mi

func _build_body() -> void:
	var yellow := _m("yellow", Color(0.95, 0.72, 0.1))
	var dark := _m("dark", Color(0.06, 0.06, 0.07))
	_part(self, Vector3(0, 0.55, 0), Vector3(1.8, 0.5, 4.4), yellow)                 # caisse
	_part(self, Vector3(0, 0.82, -1.55), Vector3(1.78, 0.08, 1.3), yellow, Vector3(-4, 0, 0))  # capot
	_part(self, Vector3(0, 0.88, 1.75), Vector3(1.78, 0.08, 0.9), yellow)             # coffre
	var trim := _m("trim", Color(0.07, 0.065, 0.06))
	_part(self, Vector3(0, 1.55, 0.45), Vector3(1.7, 0.04, 1.9), yellow)              # toit
	_part(self, Vector3(0, 1.52, 0.45), Vector3(1.66, 0.03, 1.86), trim)              # ciel de toit
	for x in [-0.85, 0.85]:
		_part(self, Vector3(x, 1.18, -0.6), Vector3(0.07, 0.8, 0.07), trim, Vector3(30, 0, 0))  # montants avant
		_part(self, Vector3(x, 1.18, 0.45), Vector3(0.06, 0.7, 0.06), trim)                        # montants milieu
		_part(self, Vector3(x, 1.18, 1.35), Vector3(0.07, 0.7, 0.07), trim, Vector3(-25, 0, 0))     # montants arrière
		_part(self, Vector3(x, 0.82, 0.3), Vector3(0.06, 0.12, 2.6), trim)                         # bas des vitres
	for wx in [-0.8, 0.8]:
		for wz in [-1.4, 1.4]:
			var w := _part(self, Vector3(wx, 0.33, wz), Vector3(0.25, 0.66, 0.66), dark)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.6, 0.7, 0.8, 0.07)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.1
	_part(self, Vector3(0, 1.17, -0.6), Vector3(1.66, 0.8, 0.01), glass, Vector3(30, 0, 0))

func _build_interior() -> void:
	var dash_mat := _m("dash", Color(0.09, 0.08, 0.08))
	var seat_mat := _m("seat", Color(0.18, 0.12, 0.1))
	_part(self, Vector3(0, 0.82, -0.72), Vector3(1.7, 0.24, 0.45), dash_mat)
	_part(self, Vector3(0, 0.35, 0.3), Vector3(1.7, 0.1, 3.0), dash_mat)   # plancher
	for x in [-0.4, 0.4]:
		_part(self, Vector3(x, 0.55, 0.2), Vector3(0.55, 0.15, 0.55), seat_mat)
		_part(self, Vector3(x, 0.82, 0.5), Vector3(0.55, 0.5, 0.12), seat_mat, Vector3(-10, 0, 0))
	_part(self, Vector3(0, 0.55, 1.0), Vector3(1.6, 0.15, 0.55), seat_mat)   # banquette arrière
	_part(self, Vector3(0, 0.95, 1.3), Vector3(1.6, 0.7, 0.12), seat_mat, Vector3(-10, 0, 0))
	# volant
	var col := Node3D.new()
	col.position = Vector3(-0.38, 0.9, -0.4)
	col.rotation_degrees = Vector3(62, 0, 0)
	add_child(col)
	_wheel = Node3D.new()
	col.add_child(_wheel)
	var torus := TorusMesh.new()
	torus.inner_radius = 0.135
	torus.outer_radius = 0.165
	torus.rings = 12
	torus.ring_segments = 6
	var tm := MeshInstance3D.new()
	tm.mesh = torus
	tm.material_override = dash_mat
	_wheel.add_child(tm)
	_part(_wheel, Vector3.ZERO, Vector3(0.32, 0.03, 0.04), dash_mat)
	# compteur & GPS (lumière verte)
	_speedo = Label3D.new()
	_speedo.font_size = 32
	_speedo.pixel_size = 0.0012
	_speedo.modulate = Color(0.5, 1.0, 0.6)
	_speedo.position = Vector3(-0.1, 0.96, -0.6)
	_speedo.rotation_degrees = Vector3(-25, 0, 0)
	add_child(_speedo)
	var gps_base := Node3D.new()
	gps_base.position = Vector3(0.2, 0.97, -0.62)
	add_child(gps_base)
	_part(gps_base, Vector3(0, -0.02, 0), Vector3(0.16, 0.02, 0.16), dash_mat)
	_gps = Node3D.new()
	_gps.position = Vector3(0, 0.02, 0)
	gps_base.add_child(_gps)
	var prism := PrismMesh.new()
	prism.size = Vector3(0.06, 0.1, 0.015)
	var arrow := MeshInstance3D.new()
	arrow.mesh = prism
	arrow.rotation_degrees = Vector3(-90, 0, 0)
	arrow.material_override = _m("gps", Color(0.3, 1.0, 0.5), 3.0)
	_gps.add_child(arrow)
	# essuie-glaces
	for x in [-0.7, 0.05]:
		var pivot := Node3D.new()
		pivot.position = Vector3(x, 0.96, -0.74)
		pivot.rotation_degrees = Vector3(30, 0, 0)
		add_child(pivot)
		var holder := Node3D.new()
		pivot.add_child(holder)
		_part(holder, Vector3(0.3, 0, 0), Vector3(0.6, 0.02, 0.02), _m("dark", Color.BLACK))
		_wipers.append(holder)
	var dash_light := OmniLight3D.new()
	_dash_light = dash_light
	dash_light.position = Vector3(-0.1, 1.05, -0.5)
	dash_light.light_color = Color(1.0, 0.75, 0.45)
	dash_light.light_energy = 0.12
	dash_light.omni_range = 1.4
	add_child(dash_light)
	var dome := OmniLight3D.new()     # plafonnier arrière, juste assez pour deviner le passager
	dome.position = Vector3(0.1, 1.45, 0.7)
	dome.light_color = Color(1.0, 0.8, 0.6)
	dome.light_energy = 0.18
	dome.omni_range = 1.6
	add_child(dome)

func _build_lights() -> void:
	for x in [-0.65, 0.65]:
		var l := SpotLight3D.new()
		l.position = Vector3(x, 0.7, -2.25)
		l.rotation_degrees = Vector3(-4, 0, 0)
		l.light_color = Color(1.0, 0.95, 0.8)
		l.light_energy = 5.0
		l.spot_range = 26.0
		l.spot_angle = 26.0
		l.shadow_enabled = true
		l.light_volumetric_fog_energy = 1.5
		add_child(l)
		_headlights.append(l)
		_part(self, Vector3(x, 0.65, -2.2), Vector3(0.3, 0.12, 0.02), _m("headlamp", Color(1, 0.95, 0.8), 4.0))
		_part(self, Vector3(x, 0.65, 2.21), Vector3(0.3, 0.12, 0.02), _m("taillamp", Color(0.9, 0.05, 0.05), 3.0))

func _build_mirror() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(320, 96)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	mirror_camera = Camera3D.new()
	mirror_camera.fov = 45.0
	mirror_camera.near = 0.05
	mirror_camera.far = 200.0
	vp.add_child(mirror_camera)
	_mirror_anchor = Marker3D.new()
	_mirror_anchor.position = Vector3(0, 1.36, -0.4)
	_mirror_anchor.rotation_degrees = Vector3(-8, 180, 0)
	add_child(_mirror_anchor)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = vp.get_texture()
	mat.uv1_scale = Vector3(-1, 1, 1)   # effet miroir
	var quad := QuadMesh.new()
	quad.size = Vector2(0.3, 0.09)
	var pivot := Node3D.new()
	pivot.position = Vector3(-0.05, 1.37, -0.45)
	pivot.rotation_degrees = Vector3(0, 8, 0)
	add_child(pivot)
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	mi.material_override = mat
	pivot.add_child(mi)
	_part(pivot, Vector3(0, 0, -0.01), Vector3(0.33, 0.11, 0.01), _m("dark", Color.BLACK))
	mirror_hides_passenger = mirror_hides_passenger

# ---------------------------------------------------------------- neige sur la voiture

func _build_snow_cover() -> void:
	var noise := FastNoiseLite.new()
	noise.frequency = 0.035
	noise.fractal_octaves = 3
	_noise_tex = NoiseTexture2D.new()
	_noise_tex.noise = noise
	_noise_tex.seamless = true
	_noise_tex.width = 128
	_noise_tex.height = 128
	# pare-brise (même position que la vitre, 1 cm à l'extérieur)
	var ws := _snow_overlay("windshield", Vector3(0, 1.17, -0.6), Vector3(30, 0, 0), Vector2(1.66, 0.8), 0.05)
	ws.translate_object_local(Vector3(0, 0, -0.012))
	var m: ShaderMaterial = ws.material_override
	m.set_shader_parameter("use_wiper_mask", true)
	# axes des essuie-glaces en UV : x -0.7 et 0.05, 24 cm sous le centre de la vitre
	m.set_shader_parameter("pivot_a", Vector2((-0.7 + 0.83) / 1.66, 0.5 + 0.2425 / 0.8))
	m.set_shader_parameter("pivot_b", Vector2((0.05 + 0.83) / 1.66, 0.5 + 0.2425 / 0.8))
	# capot
	_snow_overlay("hood", Vector3(0, 0.868, -1.55), Vector3(-94, 0, 0), Vector2(1.72, 1.25), 0.04)
	# vitres latérales avant et arrière
	for side in [["left", -0.87], ["right", 0.87]]:
		_snow_overlay(side[0], Vector3(side[1], 1.19, -0.03), Vector3(0, 90, 0), Vector2(0.9, 0.6), 0.05)
		_snow_overlay(side[0], Vector3(side[1], 1.19, 0.9), Vector3(0, 90, 0), Vector2(0.85, 0.6), 0.05)
	# lunette arrière (visible dans le rétroviseur)
	_snow_overlay("rear", Vector3(0, 1.18, 1.45), Vector3(-25, 0, 0), Vector2(1.66, 0.72), 0.05)

func _snow_overlay(surface: String, pos: Vector3, rot: Vector3, size: Vector2, self_lit: float) -> MeshInstance3D:
	var mat := ShaderMaterial.new()
	mat.shader = SnowShader
	mat.set_shader_parameter("noise_tex", _noise_tex)
	mat.set_shader_parameter("surface_size", size)
	mat.set_shader_parameter("self_lit", self_lit)
	var q := QuadMesh.new()
	q.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	if not _snow_mats.has(surface):
		_snow_mats[surface] = []
	_snow_mats[surface].append(mat)
	return mi

func _apply_snow_cover() -> void:
	for surface in _snow_mats:
		for mat in _snow_mats[surface]:
			mat.set_shader_parameter("coverage", cover.get_level(surface))
			if surface == "windshield":
				mat.set_shader_parameter("wiped_coverage", cover.get_level("windshield_wiped"))
