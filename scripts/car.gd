extends CharacterBody3D
## Le taxi : conduite arcade adhérente, vue intérieure uniquement, rétroviseur réel.

const RIDE := 0.07          # caisse surélevée : pneus 7 cm plus bas que les passages de roue (build_taxi.py)
const Atmosphere = preload("res://scripts/atmosphere.gd")
const CarPhysics = preload("res://scripts/car_physics.gd")
const SnowCover = preload("res://scripts/snow_cover.gd")
const WindshieldFlakes = preload("res://scripts/windshield_flakes.gd")
const SnowShader = preload("res://shaders/snow_cover.gdshader")
const FrostShader = preload("res://shaders/frost.gdshader")
const CarCabin = preload("res://scripts/car_cabin.gd")
const CarRadio = preload("res://scripts/car_radio.gd")
const Climate = preload("res://scripts/climate.gd")
const Taximeter = preload("res://scripts/taximeter.gd")
const DoorRules = preload("res://scripts/door_rules.gd")

signal bumped(strength: float)
signal door_sound(kind: String)  # portières passagers : "open" (déclic) ou "slam" (claquement)

const DOOR_OPEN_SPEED := 2.2     # 1/s : une portière s'ouvre en ~0,45 s
const DOOR_CLOSE_SPEED := 3.0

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
var wipers_on := false
var driver_inside := true        # faux quand le chauffeur est descendu (ou en train de monter / descendre)
var wind := Vector3.ZERO          # vent (repère monde), fourni par main
var cover = SnowCover.new()
var flakes = WindshieldFlakes.new()   # flocons isolés sur le pare-brise + balais
var _ws_mat: ShaderMaterial
var radio = CarRadio.new()
var climate = Climate.new()
var _frost_mat: ShaderMaterial
var meter = Taximeter.new()
var cabin = CarCabin.new()
var passenger_aboard := false
var door_targets := {"FR": false, "RL": false, "RR": false, "HOOD": false, "TRUNK": false}   # ouvert ou non
var _door_t := {"FR": 0.0, "RL": 0.0, "RR": 0.0, "HOOD": 0.0, "TRUNK": 0.0}
var cb_flash := 0.0               # secondes de clignotement de la CB (appel du central)
var radio_glitch := 0.0           # secondes de brouillage de l'autoradio
var throttle_input := 0.0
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
var _steer := 0.0
var _look_yaw := 0.0
var _look_pitch := 0.0
var _shake := 0.0
var _time := 0.0
var _headlights: Array[Node3D] = []
var _snow_mats := {}             # surface -> Array[ShaderMaterial]
var _noise_tex: NoiseTexture2D
var _prev_yaw := 0.0
var _lateral_accel := 0.0

func _ready() -> void:
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(1.8, 1.2, 4.4)
	cs.shape = sh
	cs.position = Vector3(0, 0.75 - RIDE, 0)    # le bas de la caisse de collision = le dessous des pneus
	add_child(cs)
	floor_snap_length = 0.5
	cabin.build(self)
	_build_lights()
	_build_mirror()
	_build_snow_cover()
	cabin.build_mist(self, _noise_tex)
	_build_frost()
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
	if not driver_inside:            # personne au volant : roues droites (frein à main plus bas)
		throttle = 0.0
		brake_input = 0.0
		steer_in = 0.0
	throttle_input = throttle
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
	if not driver_inside:            # frein à main : le taxi ne bouge plus
		f = move_toward(f, 0.0, BRAKE * delta)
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
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and driver_inside:
		look(event.relative)

## Tourner la tête (souris, ou doigt qui glisse sur l'écran tactile).
var touch_looking := false        # un doigt tient le regard : il ne revient pas vers la route
func look(rel: Vector2) -> void:
	_look_yaw -= rel.x * 0.0025
	_look_pitch -= rel.y * 0.0025

func _process(delta: float) -> void:
	_time += delta
	var stick := Vector2(Input.get_axis("look_left", "look_right"), Input.get_axis("look_up", "look_down"))
	if not driver_inside:
		stick = Vector2.ZERO
	if stick.length() > 0.1:
		_look_yaw -= stick.x * 2.5 * delta
		_look_pitch -= stick.y * 2.0 * delta
	elif Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not touch_looking:
		_look_yaw = lerpf(_look_yaw, 0.0, delta * 3.0)
		_look_pitch = lerpf(_look_pitch, 0.0, delta * 3.0)
	_look_yaw = clampf(_look_yaw, -LOOK_YAW_LIMIT, LOOK_YAW_LIMIT)
	_look_pitch = clampf(_look_pitch, -LOOK_PITCH_LIMIT, LOOK_PITCH_LIMIT)
	_shake = move_toward(_shake, 0.0, delta * 1.5)
	var bob := sin(_time * 9.0) * 0.004 * clampf(absf(forward_speed) / 10.0, 0.0, 1.0)
	camera.rotation = Vector3(_look_pitch + randf_range(-_shake, _shake) * 0.05,
		_look_yaw + randf_range(-_shake, _shake) * 0.05, 0.0)
	camera.position.y = 1.18 + bob

	# accélération latérale (pour le désodorisant)
	var yaw_rate := wrapf(rotation.y - _prev_yaw, -PI, PI) / maxf(delta, 0.0001)
	_prev_yaw = rotation.y
	_lateral_accel = lerpf(_lateral_accel, yaw_rate * forward_speed, delta * 8.0)
	cb_flash = maxf(0.0, cb_flash - delta)
	radio_glitch = maxf(0.0, radio_glitch - delta)
	climate.update(delta, engine_on, passenger_aboard)
	meter.update(delta, absf(forward_speed) * delta)
	var wind_local := global_transform.basis.inverse() * wind
	cover.update(delta, engine_on, forward_speed, wipers_on, wind_local, climate.effective_level(engine_on))
	flakes.update(delta, forward_speed, wipers_on, engine_on, climate.effective_level(engine_on))
	_apply_snow_cover()
	_frost_mat.set_shader_parameter("ice", climate.ice)
	cabin.update_wheels(delta, forward_speed, _steer)
	_update_doors(delta)
	var gps_angle := 0.0
	if has_target:
		var to := target_pos - global_position
		var local := global_transform.basis.inverse() * Vector3(to.x, 0, to.z)
		gps_angle = atan2(-local.x, -local.z)
	cabin.update(delta, {
		"engine_on": engine_on, "steer": _steer, "wipers_on": wipers_on, "wiper_angles": [flakes.angle(0), flakes.angle(1)], "speed": forward_speed,
		"throttle": throttle_input, "heater": climate.effective_level(engine_on), "mist": climate.mist,
		"warmth": climate.warmth, "ice": climate.ice,
		"radio_text": radio.display(), "radio_index": radio.index, "radio_glitch": radio_glitch > 0.0,
		"fare": meter.fare, "meter_running": meter.running, "cb_flash": cb_flash,
		"has_target": has_target, "gps_angle": gps_angle, "lateral_accel": _lateral_accel,
	})
	if mirror_camera:
		mirror_camera.global_transform = _mirror_anchor.global_transform

## Ouvre (true) ou ferme une portière passager ("FR", "RL", "RR"), le capot ("HOOD") ou le coffre ("TRUNK").
func set_door_target(door_name: String, open: bool) -> void:
	if open and not door_targets[door_name] and _door_t[door_name] <= 0.0:
		door_sound.emit("open")
	door_targets[door_name] = open

func toggle_door(door_name: String) -> void:
	set_door_target(door_name, not door_targets[door_name])

func door_amount(door_name: String) -> float:
	return _door_t[door_name]

func _update_doors(delta: float) -> void:
	for door_name in _door_t:
		if absf(forward_speed) > DoorRules.MAX_SPEED:
			door_targets[door_name] = false        # en roulant, les portières se referment
		var t: float = _door_t[door_name]
		var goal := 1.0 if door_targets[door_name] else 0.0
		if is_equal_approx(t, goal):
			continue
		var nt := move_toward(t, goal, delta * (DOOR_OPEN_SPEED if goal > t else DOOR_CLOSE_SPEED))
		if nt <= 0.0 and t > 0.0:
			door_sound.emit("slam")
		_door_t[door_name] = nt
		cabin.set_door(door_name, nt)

func _m(key: String, color: Color, emission := 0.0, unshaded := false) -> StandardMaterial3D:
	return cabin.mat(key, color, emission, unshaded)

func _part(parent: Node3D, pos: Vector3, size: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	return cabin.part(parent, pos, size, mat, rot)

func _build_lights() -> void:
	for x in [-0.63, 0.63]:          # devant les doubles phares ronds du modèle
		var l := SpotLight3D.new()
		l.position = Vector3(x, 0.63, -2.36)
		l.rotation_degrees = Vector3(-4, 0, 0)
		l.light_color = Color(1.0, 0.95, 0.8)
		l.light_energy = 5.0
		l.spot_range = 26.0
		l.spot_angle = 26.0
		l.shadow_enabled = not Atmosphere.lite()   # navigateur / téléphone : pas d'ombres de phares (coûteuses, saccades)
		l.light_volumetric_fog_energy = 1.5
		add_child(l)
		_headlights.append(l)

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
	flakes.setup(m)
	_ws_mat = m
	# capot
	var hood := _snow_overlay("hood", Vector3(0, 0.852, -1.55), Vector3(-94.7, 0, 0), Vector2(1.5, 1.25), 0.04)
	hood.reparent(cabin.lids["HOOD"], true)       # la neige se lève avec le capot
	# vitres latérales avant et arrière
	# vitres latérales : dans l'épaisseur du cadre (x = ±0,859), les bords restent cachés
	# chaque vitre est sur sa portière : la neige s'ouvre avec elle
	for door_name in cabin.doors:
		var d: Dictionary = DoorRules.DOORS[door_name]
		var front: bool = d.hinge.z < 0.0
		var ov := _snow_overlay("left" if d.side < 0.0 else "right", Vector3(d.side * 0.859, 1.2, -0.03 if front else 0.85),
			Vector3(0, 90, 0), Vector2(0.86 if front else 0.72, 0.5), 0.05)
		ov.reparent(cabin.doors[door_name], true)
	# lunette arrière (visible dans le rétroviseur)
	_snow_overlay("rear", Vector3(0, 1.18, 1.45), Vector3(-25, 0, 0), Vector2(1.5, 0.62), 0.05)

## Givre du pare-brise : entre la vitre et la neige, fond devant les bouches de dégivrage.
func _build_frost() -> void:
	_frost_mat = ShaderMaterial.new()
	_frost_mat.shader = FrostShader
	_frost_mat.set_shader_parameter("noise_tex", _noise_tex)
	_frost_mat.set_shader_parameter("surface_size", Vector2(1.66, 0.8))
	_frost_mat.set_shader_parameter("ice", climate.ice)
	var q := QuadMesh.new()
	q.size = Vector2(1.66, 0.8)
	var mi := MeshInstance3D.new()
	mi.name = "Frost"
	mi.mesh = q
	mi.material_override = _frost_mat
	mi.position = Vector3(0, 1.17, -0.6)
	mi.rotation_degrees = Vector3(30, 0, 0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.translate_object_local(Vector3(0, 0, -0.007))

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
	if _ws_mat:
		flakes.apply(_ws_mat)
