extends CharacterBody3D
## Le chauffeur à pied : vue à la première personne, on voit ses pieds en baissant les yeux.
## Monter / descendre du taxi : séquences animées (main qui saisit la poignée, portière qui
## s'ouvre, on se baisse pour entrer, on referme). Les séquences sont évaluées à partir du
## temps écoulé : seek() permet de les figer à un instant précis (captures d'écran).

const DoorRules = preload("res://scripts/door_rules.gd")
const DriverModel = preload("res://models/driver.glb")   # jambes, mains, manche (tools/blender/build_driver.py)

signal entered_car
signal exited_car
signal step                       # un pas dans la neige
signal door_sound(kind: String)   # "open" (déclic) ou "slam" (claquement)

const WALK_SPEED := 2.3
const RUN_SPEED := 4.0
const STANCE := 0.07                          # jambes un peu en avant : le bout des bottes dépasse du ventre
const EYE := Vector3(0, 1.62, -0.17)          # les yeux un peu en avant des hanches
const PITCH_LIMIT := deg_to_rad(85.0)
const SEAT_EYE := Vector3(-0.38, 1.18, 0.15)
const OUT_EYE := Vector3(-1.4, 1.62, 0.5)        # debout devant la portière
const DUCK := Vector3(-1.1, 1.25, 0.25)          # on se baisse pour passer sous le toit

var active := false                # contrôle à pied
var busy := false                  # séquence monter / descendre en cours
var hold := false                  # séquence figée (captures)
var camera: Camera3D
var legs: Node3D
var hand_r: Node3D
var hand_l: Node3D
var body_light: OmniLight3D        # lueur douce sur les mains et les pieds (sinon invisibles la nuit)

var _yaw := 0.0
var _pitch := 0.0
var _phase := 0.0
var _move01 := 0.0
var _leg_l: Node3D
var _leg_r: Node3D
var _sleeve := {}                  # main -> manche
var _hand_t := {}                  # main -> 0 (repos) .. 1 (sur la prise)
var _hand_grip := {}               # main -> Marker3D visé
var _seq: Array = []               # [début, durée, Callable(t)]
var _seq_events: Array = []        # [instant, Callable] (sons)
var _seq_time := 0.0
var _seq_len := 0.0
var _seq_done: Callable
var _car: Node3D
var _model: Node3D                 # modèle Blender, source des maillages (libéré après construction)
var _shape: CollisionShape3D
var held: Node3D = null            # objet porté à deux mains (carry_item.gd), ou null
const CARRY_POS := Vector3(0.0, -0.4, -0.72)   # devant soi, à hauteur de ceinture (repère caméra)

func _ready() -> void:
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.75
	cs.shape = cap
	cs.position.y = 0.875
	add_child(cs)
	_shape = cs
	camera = Camera3D.new()
	camera.position = EYE
	camera.fov = 72.0
	camera.near = 0.03
	camera.far = 400.0
	add_child(camera)
	_model = DriverModel.instantiate()
	_build_legs()
	body_light = OmniLight3D.new()
	body_light.position = Vector3(0, 0.0, -0.75)
	body_light.light_color = Color(0.75, 0.8, 1.0)
	body_light.light_energy = 0.55
	body_light.omni_range = 1.8
	body_light.omni_attenuation = 1.2
	body_light.light_specular = 0.0
	body_light.light_volumetric_fog_energy = 0.0
	body_light.visible = false
	camera.add_child(body_light)
	hand_r = _build_hand(1.0)
	hand_l = _build_hand(-1.0)
	_model.free()
	legs.visible = false

## Au volant : le corps à pied est rangé et ne gêne pas la voiture.
func sit_in(car: Node3D) -> void:
	_car = car
	active = false
	_shape.disabled = true
	legs.visible = false
	body_light.visible = false

# ---------------------------------------------------------------- modèle

## Maillage du modèle Blender (nœud nommé), prêt à être accroché.
func _model_part(part_name: String) -> MeshInstance3D:
	var src: MeshInstance3D = _model.find_child(part_name, true, false)
	var mi := MeshInstance3D.new()
	mi.name = part_name
	mi.mesh = src.mesh
	return mi

## Jambes de pantalon et bottes d'hiver lacées (modèle Blender), juste sous la caméra.
## Chaque jambe pend de sa hanche, qui pivote pour la marche.
func _build_legs() -> void:
	legs = Node3D.new()
	add_child(legs)
	legs.add_child(_model_part("Coat"))       # bas du manteau : on voit son ventre en baissant les yeux
	for sx in [-1.0, 1.0]:
		var hip := Node3D.new()
		hip.position = Vector3(sx * 0.11, 0.92, -0.05)
		hip.rotation.x = STANCE
		legs.add_child(hip)
		hip.add_child(_model_part("Leg_L" if sx < 0.0 else "Leg_R"))
		if sx < 0.0:
			_leg_l = hip
		else:
			_leg_r = hip

## Main gantée refermée en prise (doigts vers -Z, dos de la main vers +Y, origine au creux
## de la paume) + manche du manteau, étirée de l'épaule au poignet.
func _build_hand(side: float) -> Node3D:
	var h := Node3D.new()
	h.top_level = true
	h.visible = false
	add_child(h)
	h.add_child(_model_part("Hand_R" if side > 0.0 else "Hand_L"))
	var sleeve := _model_part("Sleeve")     # longueur 1 le long de Z, poignet côté -Z
	sleeve.top_level = true
	sleeve.visible = false
	add_child(sleeve)
	_sleeve[h] = sleeve
	_hand_t[h] = 0.0
	return h

# ---------------------------------------------------------------- à pied

func _unhandled_input(event: InputEvent) -> void:
	if active and event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		look(event.relative)

## Tourner la tête (souris, ou doigt qui glisse sur l'écran tactile).
func look(rel: Vector2) -> void:
	_yaw -= rel.x * 0.0025
	_pitch = clampf(_pitch - rel.y * 0.0025, -PITCH_LIMIT, PITCH_LIMIT)

func _physics_process(delta: float) -> void:
	if not active or hold:
		return
	var stick := Vector2(Input.get_axis("look_left", "look_right"), Input.get_axis("look_up", "look_down"))
	if stick.length() > 0.1:
		_yaw -= stick.x * 2.5 * delta
		_pitch = clampf(_pitch - stick.y * 2.0 * delta, -PITCH_LIMIT, PITCH_LIMIT)
	rotation.y = _yaw
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var speed := RUN_SPEED if Input.is_action_pressed("sprint") else WALK_SPEED
	var wish := (global_transform.basis * Vector3(input.x, 0, input.y)) * speed
	velocity.x = move_toward(velocity.x, wish.x, delta * 12.0)
	velocity.z = move_toward(velocity.z, wish.z, delta * 12.0)
	velocity.y = 0.0 if is_on_floor() else velocity.y - 20.0 * delta
	move_and_slide()
	var flat := Vector2(velocity.x, velocity.z).length()
	_animate_walk(delta, flat)

func _animate_walk(delta: float, flat_speed: float) -> void:
	_move01 = move_toward(_move01, clampf(flat_speed / WALK_SPEED, 0.0, 1.6), delta * 6.0)
	var before := sin(_phase)
	_phase += delta * flat_speed * 2.9
	if signf(sin(_phase)) != signf(before) and _move01 > 0.2:
		step.emit()
	var swing := sin(_phase) * 0.42 * minf(_move01, 1.2)
	_leg_l.rotation.x = STANCE + swing
	_leg_r.rotation.x = STANCE - swing
	camera.position = EYE + _neck(_pitch) + Vector3(0, absf(cos(_phase)) * 0.03 * minf(_move01, 1.2) - 0.015 * minf(_move01, 1.0), 0)
	camera.rotation = Vector3(_pitch, 0, 0)

## En baissant les yeux, on penche la tête : les yeux avancent et descendent un peu
## (on voit alors le bout de ses bottes, au-delà du ventre).
func _neck(pitch: float) -> Vector3:
	var k := clampf(-pitch / 1.3, 0.0, 1.0)
	k *= k
	return Vector3(0, -0.07 * k, -0.2 * k)

## Position pour les captures : place le chauffeur à pied et oriente le regard.
func place(pos: Vector3, yaw: float, pitch: float) -> void:
	global_position = pos
	_yaw = yaw
	_pitch = pitch
	rotation.y = yaw
	camera.rotation = Vector3(pitch, 0, 0)
	camera.position = EYE + _neck(pitch)

## Pas de marche figé à une phase donnée (captures).
func pose_walk(phase: float, amount := 1.0) -> void:
	_phase = phase
	_move01 = amount
	var swing := sin(_phase) * 0.42 * amount
	_leg_l.rotation.x = STANCE + swing
	_leg_r.rotation.x = STANCE - swing

# ---------------------------------------------------------------- mains

func _process(delta: float) -> void:
	if busy:
		if not hold:
			_seq_time = minf(_seq_time + delta, _seq_len)
		_eval(_seq_time)
		if _seq_time >= _seq_len and not hold:
			busy = false
			_seq_done.call()
	_update_hands()

## Main au repos : hors champ, sous la caméra. Sur la prise : collée au Marker3D (qui suit la portière).
func _update_hands() -> void:
	for h in [hand_r, hand_l]:
		var t: float = _hand_t[h]
		var sleeve: MeshInstance3D = _sleeve[h]
		if t <= 0.001 or not _hand_grip.has(h):
			h.visible = false
			sleeve.visible = false
			continue
		var side := 1.0 if h == hand_r else -1.0
		var cam := camera.global_transform
		var rest := cam * Transform3D(Basis.from_euler(Vector3(0.5, 0, 0)), Vector3(0.24 * side, -0.55, -0.3))
		var grip: Marker3D = _hand_grip[h]
		var k := smoothstep(0.0, 1.0, t)
		h.global_transform = rest.interpolate_with(grip.global_transform, k)
		h.visible = true
		var shoulder := cam * Vector3(0.32 * side, -0.5, 0.08)
		var wrist: Vector3 = h.global_transform * Vector3(0, 0, 0.08)
		var d: Vector3 = wrist - shoulder
		if d.length() > 0.05:
			var b := Basis.looking_at(d.normalized(), Vector3.UP if absf(d.normalized().y) < 0.95 else Vector3.FORWARD)
			sleeve.global_transform = Transform3D(b.scaled(Vector3(1, 1, d.length())), (shoulder + wrist) * 0.5)
			sleeve.visible = true

## Porter un objet à deux mains : il suit le regard, les mains sur ses flancs.
func carry(item: Node3D) -> void:
	held = item
	item.reparent(camera, false)
	item.transform = Transform3D(Basis.from_euler(Vector3(0.12, 0, 0)), CARRY_POS - Vector3(0, item.size.y * 0.5, 0))
	_hand(hand_r, item.grip_r, 1.0)
	_hand(hand_l, item.grip_l, 1.0)

## Lâcher l'objet porté (l'appelant le pose ailleurs) ; renvoie l'objet.
func release() -> Node3D:
	var item := held
	held = null
	for h in [hand_r, hand_l]:
		_hand_t[h] = 0.0
		_hand_grip.erase(h)
	return item

## Où poser un objet au sol : un pas devant soi.
func drop_point() -> Vector3:
	var fwd := -global_transform.basis.z
	return global_position + Vector3(fwd.x, 0, fwd.z).normalized() * 0.7

func _hand(h: Node3D, grip: Marker3D, t: float) -> void:
	_hand_grip[h] = grip
	_hand_t[h] = t

# ---------------------------------------------------------------- séquences

func _start(steps: Array, events: Array, done: Callable) -> void:
	_seq = []
	var t := 0.0
	for s in steps:
		_seq.append([t, s[0], s[1]])
		t += s[0]
	_seq_len = t
	_seq_events = events
	_seq_time = 0.0
	_seq_done = done
	busy = true
	_eval(0.0)

var _fired := {}
func _eval(time: float) -> void:
	for s in _seq:
		if time >= s[0]:
			s[2].call(clampf((time - s[0]) / s[1], 0.0, 1.0))
	for i in _seq_events.size():
		if time >= _seq_events[i][0] and not _fired.has(i):
			_fired[i] = true
			_seq_events[i][1].call()

## Fige la séquence en cours à l'instant t (en secondes depuis son début).
func seek(t: float) -> void:
	hold = true
	_seq_time = clampf(t, 0.0, _seq_len)
	_eval(_seq_time)
	_update_hands()

func release_hold() -> void:
	hold = false

func sequence_length() -> float:
	return _seq_len

static func _bezier(a: Vector3, b: Vector3, c: Vector3, t: float) -> Vector3:
	return a.lerp(b, t).lerp(b.lerp(c, t), t)

static func _look(from: Vector3, at: Vector3) -> Transform3D:
	return Transform3D(Basis.looking_at(at - from, Vector3.UP), from)

## Y a-t-il la place de se tenir à côté de la portière (haie, mur, voiture garée) ?
func exit_blocked(car: Node3D) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.3                       # au-dessus du sol et des trottoirs
	q.shape = cap
	q.transform = Transform3D(Basis(), car.global_transform * (DoorRules.OUTSIDE_SPOT + Vector3(-0.05, 1.15, 0.15)))
	q.exclude = [car.get_rid(), get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(q, 1).size() > 0

static func _aim(from: Vector3, at: Vector3) -> Basis:
	return Basis.looking_at(at - from, Vector3.UP)

## Monter : on se place devant la portière, main droite sur la poignée, on ouvre,
## on se baisse pour s'asseoir, main gauche sur la tirette, on referme. Le regard suit la main.
func enter_car(car: Node3D) -> void:
	_car = car
	active = false
	velocity = Vector3.ZERO
	_fired.clear()
	var cabin = car.cabin
	var C: Transform3D = car.global_transform
	camera.top_level = true
	var cam_from := camera.global_transform
	var body_from := global_position
	var body_to := C * DoorRules.OUTSIDE_SPOT
	var out_eye := C * OUT_EYE
	var handle: Marker3D = cabin.door_handle_out
	var pull: Marker3D = cabin.door_pull
	var handle_closed: Vector3 = handle.global_position
	var t_out := Transform3D(_aim(out_eye, handle_closed), out_eye)
	# positions des prises portière ouverte (pour préparer les regards)
	cabin.set_door_open(1.0)
	var handle_open: Vector3 = handle.global_position
	var pull_open: Vector3 = pull.global_position
	cabin.set_door_open(0.0)
	var pull_closed: Vector3 = pull.global_position
	var seat := C * SEAT_EYE
	var b_seat := C.basis
	var b_open := _aim(out_eye, handle_open)
	var b_pull := _aim(seat, pull_open)
	var yaw_to := atan2(-(handle_closed - out_eye).x, -(handle_closed - out_eye).z)
	var yaw_from := rotation.y
	var duck := C * DUCK
	var steps := [
		[0.5, func(t):                       # on s'approche de la portière
			var k := smoothstep(0.0, 1.0, t)
			camera.global_transform = cam_from.interpolate_with(t_out, k)
			global_position = body_from.lerp(body_to, k)
			rotation.y = lerp_angle(yaw_from, yaw_to, k)
			legs.visible = true],
		[0.4, func(t): _hand(hand_r, handle, t)],
		[0.6, func(t):                       # on tire la portière, le regard suit la poignée
			_hand(hand_r, handle, 1.0)
			cabin.set_door_open(ease(t, -1.8))
			camera.global_transform = Transform3D(_aim(out_eye, handle.global_position), out_eye)],
		[0.3, func(t): _hand(hand_r, handle, 1.0 - t)],
		[0.95, func(t):                      # on se baisse et on s'assoit, on tourne la tête vers la portière
			var k := smoothstep(0.0, 1.0, t)
			var p := _bezier(out_eye, duck, seat, k)
			camera.global_transform = Transform3D(b_open.slerp(b_pull, smoothstep(0.1, 1.0, t)), p)
			legs.visible = t < 0.35],
		[0.4, func(t): _hand(hand_l, pull, t)],
		[0.45, func(t):                      # on referme en regardant la tirette
			_hand(hand_l, pull, 1.0)
			cabin.set_door_open(1.0 - ease(t, 2.4))
			camera.global_transform = Transform3D(_aim(seat, pull.global_position), seat)],
		[0.3, func(t): _hand(hand_l, pull, 1.0 - t)],
		[0.4, func(t):                       # regard de nouveau vers la route
			camera.global_transform = Transform3D(_aim(seat, pull_closed).slerp(b_seat, smoothstep(0.0, 1.0, t)), seat)],
	]
	var events := [
		[0.95, func(): door_sound.emit("open")],
		[3.6, func():
			door_sound.emit("slam")
			car._shake = 0.25],
	]
	body_light.visible = true
	_start(steps, events, func():
		camera.top_level = false
		legs.visible = false
		body_light.visible = false
		_shape.disabled = true
		car._look_yaw = 0.0
		car._look_pitch = 0.0
		car.camera.make_current()
		car.driver_inside = true
		entered_car.emit())
	camera.make_current()

## Descendre : on tourne la tête, main gauche sur la poignée intérieure, on ouvre, on sort
## en se baissant, main droite sur le haut de la portière, on la claque derrière soi.
func exit_car(car: Node3D) -> void:
	_car = car
	_fired.clear()
	var cabin = car.cabin
	var C: Transform3D = car.global_transform
	car.driver_inside = false
	camera.top_level = true
	var t_seat: Transform3D = car.camera.global_transform
	var seat := t_seat.origin
	camera.global_transform = t_seat
	camera.make_current()
	var handle: Marker3D = cabin.door_handle_in
	var edge: Marker3D = cabin.door_edge
	var out_eye := C * (OUT_EYE + Vector3(-0.05, 0, 0.15))
	var handle_closed: Vector3 = handle.global_position
	cabin.set_door_open(1.0)
	var handle_open: Vector3 = handle.global_position
	var edge_open: Vector3 = edge.global_position
	cabin.set_door_open(0.0)
	var b_handle := _aim(seat, handle_closed)
	var b_handle_open := _aim(seat, handle_open)
	var b_out := _aim(out_eye, edge_open)
	var duck := C * DUCK
	global_position = C * (DoorRules.OUTSIDE_SPOT + Vector3(-0.05, 0, 0.15))
	rotation.y = atan2(-(edge_open - out_eye).x, -(edge_open - out_eye).z)
	var steps := [
		[0.4, func(t):                       # on regarde la poignée, la main gauche la saisit
			camera.global_transform = Transform3D(t_seat.basis.slerp(b_handle, smoothstep(0.0, 1.0, t)), seat)
			_hand(hand_l, handle, t)],
		[0.55, func(t):
			_hand(hand_l, handle, 1.0)
			cabin.set_door_open(ease(t, -1.8))
			camera.global_transform = Transform3D(_aim(seat, handle.global_position), seat)],
		[0.25, func(t): _hand(hand_l, handle, 1.0 - t)],
		[0.95, func(t):                      # on sort en se baissant
			var k := smoothstep(0.0, 1.0, t)
			var p := _bezier(seat, duck, out_eye, k)
			camera.global_transform = Transform3D(b_handle_open.slerp(b_out, smoothstep(0.0, 0.85, t)), p)
			legs.visible = t > 0.6],
		[0.4, func(t): _hand(hand_r, edge, t)],
		[0.45, func(t):                      # on claque la portière en la suivant des yeux
			_hand(hand_r, edge, 1.0)
			cabin.set_door_open(1.0 - ease(t, 2.4))
			camera.global_transform = Transform3D(_aim(out_eye, edge.global_position), out_eye)],
		[0.3, func(t): _hand(hand_r, edge, 1.0 - t)],
	]
	var events := [
		[0.4, func(): door_sound.emit("open")],
		[3.0, func(): door_sound.emit("slam")],
	]
	body_light.visible = true
	_start(steps, events, func():
		var f := -camera.global_transform.basis.z
		_yaw = atan2(-f.x, -f.z)
		_pitch = clampf(asin(clampf(f.y, -1.0, 1.0)), -PITCH_LIMIT, PITCH_LIMIT)
		rotation.y = _yaw
		camera.top_level = false
		camera.position = EYE
		camera.rotation = Vector3(_pitch, 0, 0)
		legs.visible = true
		_shape.disabled = false
		active = true
		exited_car.emit())
