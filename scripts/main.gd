extends Node3D
## Assemble la nuit : ville, ambiance, taxi, courses, interface, son.

const InputSetup = preload("res://scripts/input_setup.gd")
const Atmosphere = preload("res://scripts/atmosphere.gd")
const City = preload("res://scripts/city.gd")
const CarScript = preload("res://scripts/car.gd")
const RideManager = preload("res://scripts/ride_manager.gd")
const Passengers = preload("res://scripts/passengers.gd")
const Figure = preload("res://scripts/passenger_figure.gd")
const Hud = preload("res://scripts/hud.gd")
const AudioScript = preload("res://scripts/audio.gd")
const Weather = preload("res://scripts/weather.gd")
const PlayerScript = preload("res://scripts/player.gd")
const DoorRules = preload("res://scripts/door_rules.gd")
const Climate = preload("res://scripts/climate.gd")
const TrunkStorage = preload("res://scripts/trunk_storage.gd")
const CarryItem = preload("res://scripts/carry_item.gd")
const TouchControls = preload("res://scripts/touch_controls.gd")
const MeshBatcher = preload("res://scripts/mesh_batcher.gd")

const SNOW_FALL_SPEED := 2.4   # m/s, vitesse de chute moyenne des flocons

const FLICKER_RADIUS := 60.0

var city
var rm
var car: CharacterBody3D
var player: CharacterBody3D
var hud: CanvasLayer
var audio: Node
var snow: GPUParticles3D
var beacon: Node3D
var weather = Weather.new()
var waiting_figure: Node3D
var seated_figure: Node3D
var _started := false
var _flickering := {}        # SpotLight3D -> temps restant
var _base_energy := {}
var _stopped_for := 0.0
var cold_start := true          # moteur coupé et pare-brise gelé au lancement (les essais le désactivent)
var trunk = TrunkStorage.new()   # ce qui est rangé dans le coffre
var items: Array = []            # objets qu'on peut porter (carry_item.gd)

func _ready() -> void:
	InputSetup.setup()
	snow = Atmosphere.build(self)
	city = City.new()
	city.build(self)
	for l in city.lamps:
		_base_energy[l] = l.light_energy

	car = CharacterBody3D.new()
	car.set_script(CarScript)
	add_child(car)
	var depot: Vector3 = city.get_addresses()[City.DEPOT]
	car.global_position = depot + Vector3(-8, 0.1, 0)
	car.rotation.y = -PI / 2.0
	if cold_start:                 # début de nuit : moteur froid, pare-brise gelé
		car.engine_on = false
		car.climate.ice = 1.0
	car.bumped.connect(func(_s): audio.radio_burst(0.15))

	player = CharacterBody3D.new()
	player.set_script(PlayerScript)
	add_child(player)
	player.global_position = car.global_position + Vector3(0, 0, 3)
	player.sit_in(car)
	player.step.connect(func(): audio.footstep())
	player.door_sound.connect(func(kind): audio.door(kind))
	car.door_sound.connect(func(kind): audio.door(kind))
	player.exited_car.connect(func(): hud.set_hint(""))
	_spawn_items()

	_build_beacon()
	hud = CanvasLayer.new()
	hud.set_script(Hud)
	add_child(hud)
	if TouchControls.wanted():          # téléphone / tablette : joystick, pédales et boutons à l'écran
		var layer := CanvasLayer.new()
		layer.layer = 2
		add_child(layer)
		var touch := Control.new()
		touch.set_script(TouchControls)
		touch.main = self
		layer.add_child(touch)
	audio = Node.new()
	audio.set_script(AudioScript)
	add_child(audio)

	rm = RideManager.new(city.get_addresses(), Passengers.list(), City.DEPOT)
	rm.say.connect(hud.say)
	rm.show_choices.connect(hud.show_choices)
	rm.hide_choices.connect(hud.hide_choices)
	rm.target_changed.connect(_on_target_changed)
	rm.event.connect(_on_event)

	hud.show_title()
	if Atmosphere.lite():       # navigateur / téléphone : moins d'objets à dessiner
		var merged := MeshBatcher.batch(self, [car, player, beacon] + items)
		print("ville : %d objets fusionnés" % merged)
		_limit_draw_distance.call_deferred()
	if DisplayServer.get_name() != "headless" and not _phone():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	get_tree().create_timer(4.5).timeout.connect(func():
		_started = true
		rm.start())

## Téléphone / tablette : pas de souris capturée (les touchers génèrent de faux mouvements de souris).
func _phone() -> bool:
	return OS.has_feature("web_android") or OS.has_feature("web_ios") or OS.has_feature("mobile")

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("release_mouse"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed and not _phone():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed("interact"):
		_toggle_car()
	elif not car.driver_inside or player.busy:
		return          # à pied : pas de commandes du taxi
	elif event.is_action_pressed("engine"):
		car.engine_on = not car.engine_on
		audio.radio_burst(0.1)
	elif event.is_action_pressed("wipers"):
		car.wipers_on = not car.wipers_on
	elif event.is_action_pressed("radio"):
		car.radio.press()
	elif event.is_action_pressed("heater"):
		car.climate.cycle()
	elif event.is_action_pressed("choice_1"):
		rm.choose(0)
	elif event.is_action_pressed("choice_2"):
		rm.choose(1)
	elif event.is_action_pressed("restart") and rm.state == RideManager.State.NIGHT_OVER:
		get_tree().reload_current_scene()

func _process(delta: float) -> void:
	weather.update(delta)
	car.wind = weather.wind
	_update_snowfall()
	audio.speed = car.forward_speed
	audio.engine_on = car.engine_on
	audio.outside = not car.driver_inside
	audio.radio_kind = car.radio.kind() if car.engine_on else ""
	audio.fan_level = car.climate.effective_level(car.engine_on)
	audio.wind_strength = weather.strength01()
	_update_flicker(delta)
	if not _started:
		return
	rm.update_logic(car.global_position, car.forward_speed, delta, car.driver_inside and not player.busy)
	_stopped_for = _stopped_for + delta if absf(car.forward_speed) < 0.3 and car.driver_inside else 0.0
	_update_objective()
	beacon.rotation.y += delta * 0.5

func _update_objective() -> void:
	var S := RideManager.State
	var dist := Vector2(rm.target_pos.x - car.global_position.x, rm.target_pos.z - car.global_position.z).length()
	var ride := "Course %d/%d" % [mini(rm.rides_done + 1, RideManager.RIDES_PER_NIGHT), RideManager.RIDES_PER_NIGHT]
	var text := ""
	match rm.state:
		S.DISPATCH: text = ride + " — Appel radio..."
		S.TO_PICKUP: text = "%s — Prendre : %s  (%d m)" % [ride, rm.target_label, dist]
		S.BOARDING: text = ride + " — Le client monte..."
		S.TO_DROPOFF: text = "%s — Déposer à : %s  (%d m)" % [ride, rm.target_label, dist]
		S.ALIGHTING: text = ride + " — Arrivé."
		S.RETURN_DEPOT: text = "Retour au %s  (%d m)" % [rm.target_label, dist]
		S.NIGHT_OVER: text = ""
	hud.set_objective(text)
	var near: bool = dist < 25.0 and (rm.state == S.TO_PICKUP or rm.state == S.TO_DROPOFF or rm.state == S.RETURN_DEPOT)
	if player.busy:
		hud.set_hint("")
	elif not car.driver_inside:
		hud.set_hint(_foot_hint())
	elif not car.engine_on and car.climate.ice > 0.15:
		hud.set_hint("Pare-brise givré — E / Y : démarrer le moteur, puis H / croix bas : chauffage")
	elif not car.engine_on:
		hud.set_hint("Moteur coupé — E / Y pour démarrer  ·  F / B : descendre")
	elif car.climate.ice > 0.15 and car.climate.level == 0:
		hud.set_hint("Pare-brise givré — H / croix bas : chauffage pour dégivrer")
	elif car.climate.ice > 0.15:
		hud.set_hint("Dégivrage… %d %%%s%s" % [roundi((1.0 - car.climate.ice) * 100.0),
			"  (moteur encore froid)" if car.climate.warmth < 0.5 else "",
			"  ·  H : plus fort" if car.climate.level < Climate.MAX_LEVEL else ""])
	elif car.climate.mist > 0.45 and car.climate.level == 0:
		hud.set_hint("Buée — H / croix bas : chauffage")
	else:
		hud.set_hint("Arrêtez-vous ici" if near else ("F / B : descendre" if _stopped_for > 3.0 else ""))

## Les flocons suivent le taxi et penchent avec le vent (rafales = neige en biais).
func _update_snowfall() -> void:
	var w: Vector3 = weather.wind
	var fwd: Vector3 = -car.global_transform.basis.z
	if car.driver_inside:
		snow.global_position = car.global_position + fwd * (8.0 + maxf(car.forward_speed, 0.0) * 0.8) \
			+ Vector3(0, 8, 0) - w * 1.5
	else:   # à pied : la neige tombe autour du chauffeur
		var look: Vector3 = -player.camera.global_transform.basis.z
		snow.global_position = player.global_position + Vector3(look.x, 0, look.z).normalized() * 6.0 \
			+ Vector3(0, 8, 0) - w * 1.5
	var pm := snow.process_material as ParticleProcessMaterial
	pm.direction = Vector3(w.x / SNOW_FALL_SPEED, -1.0, w.z / SNOW_FALL_SPEED).normalized()
	var k := sqrt(1.0 + pow(w.length() / SNOW_FALL_SPEED, 2.0))
	pm.initial_velocity_min = 2.0 * k
	pm.initial_velocity_max = 2.8 * k
	# en rafale, les flocons s'étirent : la neige en biais se lit même sur une image fixe
	var flake := snow.draw_pass_1.surface_get_material(0) as ShaderMaterial
	flake.set_shader_parameter("fall_dir", Vector3(w.x, -SNOW_FALL_SPEED, w.z).normalized())
	flake.set_shader_parameter("stretch", 1.0 + maxf(0.0, weather.strength01() - 0.2) * 3.0)

# ---------------------------------------------------------------- événements

func _on_target_changed(pos: Vector3, label: String) -> void:
	beacon.global_position = Vector3(pos.x, 0, pos.z)
	beacon.visible = true
	car.target_pos = pos
	car.has_target = true
	if rm.state == RideManager.State.TO_PICKUP:
		_clear(waiting_figure)
		waiting_figure = Figure.make(rm.current.name, 1)
		add_child(waiting_figure)
		var p: Vector3 = city.sidewalk_point(label)
		waiting_figure.global_position = p
		var face: Vector3 = city.side_dir(label)
		waiting_figure.look_at(p + face, Vector3.UP)

func _on_event(name: String) -> void:
	match name:
		"radio":
			audio.radio_burst()
			car.cb_flash = 3.0
		"board":
			_passenger_door(1.4)
			_clear(waiting_figure)
			waiting_figure = null
			seated_figure = Figure.make(rm.current.name, CarScript.PASSENGER_LAYER)
			car.passenger_seat.add_child(seated_figure)
			seated_figure.position = Vector3(0, -0.55, 0)
			car.mirror_hides_passenger = rm.current.strange.has("no_reflection")
			car.passenger_aboard = true
			car.meter.start()
		"alighting":
			car.set_door_target(DoorRules.PASSENGER_DOOR, true)
		"alight":
			_passenger_door(0.8)
			if seated_figure:
				var fig := seated_figure
				seated_figure = null
				var out: Vector3 = car.global_position + car.global_transform.basis.x * 2.6
				fig.get_parent().remove_child(fig)
				add_child(fig)
				fig.global_position = Vector3(out.x, 0.0, out.z)
				for c in fig.get_children():
					c.layers = 1
				get_tree().create_timer(6.0).timeout.connect(func(): _clear(fig))
			car.mirror_hides_passenger = false
			car.passenger_aboard = false
			car.meter.stop()
		"vanish":
			_clear(seated_figure)
			seated_figure = null
			car.mirror_hides_passenger = false
			car.passenger_aboard = false
			car.meter.stop()
			car.radio_glitch = 2.0
			_flicker_near(1.2)
		"flicker":
			_flicker_near(1.8)
			audio.radio_burst(0.8)
			car.radio_glitch = 1.5
		"night_over":
			beacon.visible = false
			car.has_target = false
			hud.set_objective("")
			hud.set_hint("")
			hud.show_end(rm.rides_done)

## Navigateur / téléphone : la ville n'est dessinée qu'à ~55 m (au-delà, le brouillard la cache déjà : il en reste 2 %).
func _limit_draw_distance() -> void:
	var dist := 55.0
	for n in find_children("*", "GeometryInstance3D", true, false):
		if car.is_ancestor_of(n) or player.is_ancestor_of(n) or n is GPUParticles3D:
			continue
		var g := n as GeometryInstance3D
		if g.visibility_range_end == 0.0 or g.visibility_range_end > dist:
			g.visibility_range_end = dist
			g.visibility_range_end_margin = 4.0

## Monter / descendre du taxi (F ou B), seulement à l'arrêt ; à pied, ouvrir / fermer les autres portières.
func _toggle_car() -> void:
	if player.busy:
		return
	if car.driver_inside:
		if DoorRules.can_exit(car.forward_speed):
			if player.exit_blocked(car):
				hud.say("", "Pas la place d'ouvrir la portière.", false)
			else:
				player.exit_car(car)
		return
	if player.held != null:
		_put_down()
		return
	var item := _aimed_item()
	if item != null:
		_pick_up(item)
		return
	var what := DoorRules.interaction(car.global_transform, player.global_position, car.forward_speed)
	if what == "enter":
		player.enter_car(car)
	elif what != "":
		car.toggle_door(what)

# ---------------------------------------------------------------- objets et coffre

## Quelques affaires laissées derrière le taxi au dépôt : à ranger dans le coffre.
func _spawn_items() -> void:
	var ground: float = car.global_position.y - 0.1 - car.RIDE
	for e in [["valise", Vector3(-1.7, 0, 3.1), 25.0], ["jerrican", Vector3(-1.1, 0, 3.6), -30.0],
			["colis", Vector3(-2.3, 0, 3.6), 70.0], ["sel", Vector3(-0.4, 0, 3.9), 5.0]]:
		var item := Node3D.new()
		item.set_script(CarryItem)
		item.setup(e[0])
		add_child(item)
		var p: Vector3 = car.global_transform * e[1]
		item.global_position = Vector3(p.x, ground, p.z)
		item.rotation.y = car.rotation.y + deg_to_rad(e[2])
		items.append(item)

func _trunk_reachable() -> bool:
	return TrunkStorage.can_reach(car.global_transform, player.global_position, car.door_amount("TRUNK"))

## L'objet regardé, à portée de main (au sol, ou dans le coffre ouvert), sinon null.
func _aimed_item() -> Node3D:
	var candidates := items.filter(func(i): return i != player.held and (not trunk.contains(i) or _trunk_reachable()))
	var cam: Transform3D = player.camera.global_transform
	var k := TrunkStorage.aimed(candidates.map(func(i): return i.center()), cam.origin, -cam.basis.z)
	return candidates[k] if k >= 0 else null

func _pick_up(item: Node3D) -> void:
	trunk.take(item)
	player.carry(item)
	audio.door("open")

## Range l'objet porté dans le coffre ouvert (si l'on est derrière), sinon le pose au sol devant soi.
func _put_down() -> void:
	var item: Node3D = player.held
	if _trunk_reachable():
		var slot: int = trunk.store(item)
		if slot < 0:
			hud.say("", "Le coffre est plein.", false)
			return
		player.release()
		item.reparent(car, false)          # rangé : il voyage avec le taxi
		item.transform = Transform3D(Basis(), TrunkStorage.SLOTS[slot])
		audio.door("slam")
		return
	player.release()
	item.reparent(self, false)
	item.global_transform = Transform3D(Basis(Vector3.UP, player.rotation.y), player.drop_point())
	audio.footstep()

## Indication à pied : objet porté, objet visé, portière / capot / coffre.
func _foot_hint() -> String:
	if player.held != null:
		var held_name: String = player.held.display_name
		if _trunk_reachable():
			if trunk.is_full():
				return "Le coffre est plein (%d/%d)" % [trunk.count(), TrunkStorage.CAPACITY]
			return "F / B : ranger %s dans le coffre (%d/%d)" % [held_name, trunk.count(), TrunkStorage.CAPACITY]
		return "F / B : poser %s" % held_name
	var item := _aimed_item()
	if item != null:
		return "F / B : prendre %s%s" % [item.display_name, " (coffre)" if trunk.contains(item) else ""]
	var what := DoorRules.interaction(car.global_transform, player.global_position, car.forward_speed)
	if what == "enter":
		return "F / B : monter dans le taxi"
	if what == "":
		return ""
	var hint := "F / B : %s %s" % ["fermer" if car.door_targets[what] else "ouvrir", DoorRules.label(what)]
	if what == "TRUNK" and car.door_targets[what]:
		hint += "  ·  coffre : %d/%d" % [trunk.count(), TrunkStorage.CAPACITY]
	return hint

## Le client ouvre la portière arrière droite, puis la referme au bout de « hold » secondes.
func _passenger_door(hold: float) -> void:
	car.set_door_target(DoorRules.PASSENGER_DOOR, true)
	get_tree().create_timer(hold).timeout.connect(func(): car.set_door_target(DoorRules.PASSENGER_DOOR, false))

## Où se trouve le regard du joueur (au volant ou à pied).
func viewpoint() -> Vector3:
	return car.global_position if car.driver_inside else player.global_position

func _clear(n: Node) -> void:
	if is_instance_valid(n):
		n.queue_free()

func _flicker_near(duration: float) -> void:
	for l in city.lamps:
		if l.global_position.distance_to(viewpoint()) < FLICKER_RADIUS:
			_flickering[l] = duration + randf() * 0.6

func _update_flicker(delta: float) -> void:
	# de temps en temps, un lampadaire grésille tout seul
	if randf() < delta * 0.4 and city.lamps.size() > 0:
		var l: SpotLight3D = city.lamps[randi() % city.lamps.size()]
		if l.global_position.distance_to(viewpoint()) < 90.0:
			_flickering[l] = randf_range(0.3, 1.2)
	for l in _flickering.keys():
		_flickering[l] -= delta
		if _flickering[l] <= 0.0:
			l.light_energy = _base_energy[l]
			_flickering.erase(l)
		else:
			l.light_energy = _base_energy[l] * (0.0 if randf() < 0.6 else randf_range(0.2, 1.0))

func _build_beacon() -> void:
	beacon = Node3D.new()
	add_child(beacon)
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.5
	cyl.bottom_radius = 0.9
	cyl.height = 60.0
	cyl.radial_segments = 6
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(0.3, 0.9, 0.6, 0.12)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.mesh = cyl
	mi.material_override = m
	mi.position.y = 30.0
	beacon.add_child(mi)
	var light := OmniLight3D.new()
	light.position.y = 1.0
	light.light_color = Color(0.3, 0.9, 0.6)
	light.light_energy = 1.5
	light.omni_range = 6.0
	beacon.add_child(light)
	beacon.visible = false
