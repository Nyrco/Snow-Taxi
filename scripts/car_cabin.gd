extends RefCounted
## Modèle 3D du taxi : carrosserie, habitacle détaillé, instruments animés,
## autoradio, CB, chauffage / ventilation, taximètre, désodorisant, buée.
## Repère voiture : avant = -Z, conducteur à gauche (x = -0.38), yeux à (−0.38, 1.18, 0.15).

const MistShader = preload("res://shaders/mist.gdshader")
const DoorRules = preload("res://scripts/door_rules.gd")
const WindshieldFlakes = preload("res://scripts/windshield_flakes.gd")
const TaxiModel = preload("res://models/taxi.glb")
const WHEEL_RADIUS := 0.315

var wheel: Node3D
var wipers: Array[Node3D] = []
var gps: Node3D
var speed_needle: Node3D
var rpm_needle: Node3D
var fuel_needle: Node3D
var temp_fill: Node3D            # jauge de température moteur (barre qui monte en chauffant)
var defrost_knob: Node3D
var radio_label: Label3D
var radio_screen: MeshInstance3D
var radio_knobs: Array[Node3D] = []
var fan_knob: Node3D
var temp_knob: Node3D
var fan_digits: Array[Label3D] = []   # 0 1 2 3 autour du bouton de ventilation
var vent_flaps: Array[Node3D] = []
var meter_label: Label3D
var meter_flag: Label3D
var cb_led: MeshInstance3D
var warn_lights := {}            # nom -> MeshInstance3D
var freshener: Node3D
var dash_light: OmniLight3D
var panel_lights: Array[OmniLight3D] = []   # rétroéclairage, allumé moteur en marche
var mist_mats: Array[ShaderMaterial] = []
# portière conducteur (pivote sur sa charnière avant) et prises pour les mains
var door: Node3D
var door_handle_out: Marker3D    # poignée extérieure
var door_handle_in: Marker3D     # poignée intérieure
var door_pull: Marker3D          # tirette de l'accoudoir (pour refermer de l'intérieur)
var door_edge: Marker3D          # haut de la portière, côté arrière (pour la pousser de l'extérieur)
var dome_light: OmniLight3D
var wheels: Array[Node3D] = []
var doors := {}                  # "FL" (conducteur), "FR", "RL", "RR" -> pivot à la charnière
var lids := {}                   # "HOOD", "TRUNK" -> pivot à la charnière (axe X)
var _door_t := {"FL": 0.0, "FR": 0.0, "RL": 0.0, "RR": 0.0}
var _wheel_spin := 0.0

var _mats := {}
var _backlit_labels: Array[Label3D] = []
var _backlight_on := true
const BACKLIT_MATS := ["needle", "dial_bezel", "tick_major", "tick_minor", "tick_red", "knob_mark", "cold", "hot"]
var _fresh_angle := 0.0
var _fresh_vel := 0.0
var _time := 0.0
var _speed_t := 0.0
var _rpm_t := 0.0
var _prev_yaw := 0.0

# ---------------------------------------------------------------- outils

func mat(key: String, color: Color, emission := 0.0, unshaded := false, metallic := 0.0, rough := 0.9) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metallic
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mats[key] = m
	return m

func part(parent: Node3D, pos: Vector3, size: Vector3, material: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = material
	mi.position = pos
	mi.rotation_degrees = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

## Disque tourné vers +Z (cadrans, boutons).
func disc(parent: Node3D, pos: Vector3, radius: float, depth: float, material: Material, segments := 16) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = depth
	cm.radial_segments = segments
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = material
	mi.position = pos
	mi.rotation_degrees = Vector3(90, 0, 0)
	parent.add_child(mi)
	return mi

func node(parent: Node3D, pos: Vector3, rot := Vector3.ZERO) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	n.rotation_degrees = rot
	parent.add_child(n)
	return n

func label(parent: Node3D, pos: Vector3, text: String, size: int, color: Color, pixel := 0.0007) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = pixel
	l.modulate = color
	l.outline_size = 0
	l.position = pos
	l.shaded = false
	l.double_sided = false
	l.set_meta("lit", color)
	parent.add_child(l)
	return l

## Inscriptions rétroéclairées : elles s'éteignent avec le moteur.
func lit(l: Label3D) -> Label3D:
	_backlit_labels.append(l)
	return l

# ---------------------------------------------------------------- construction

func build(car: Node3D) -> void:
	_build_body(car)
	_build_dashboard(car)
	_build_cluster(car)
	_build_steering(car)
	_build_center_stack(car)
	_build_devices(car)
	_build_console_and_seats(car)
	_build_doors_and_roof(car)
	_build_wipers(car)

func _build_body(car: Node3D) -> void:
	var yellow := mat("yellow", Color(0.95, 0.72, 0.1), 0.0, false, 0.3, 0.45)
	var chrome := mat("chrome", Color(0.7, 0.72, 0.75), 0.0, false, 1.0, 0.25)
	# carrosserie modélisée dans Blender (tools/blender/build_taxi.py)
	var model: Node3D = TaxiModel.instantiate()
	model.name = "TaxiModel"
	car.add_child(model)
	for nm in ["Wheel_FL", "Wheel_FR", "Wheel_RL", "Wheel_RR"]:
		wheels.append(model.find_child(nm, true, false))
	_build_driver_door(car, yellow, chrome)
	doors["FL"] = door
	for door_name in ["FR", "RL", "RR"]:
		doors[door_name] = node(car, DoorRules.DOORS[door_name].hinge)
	# chaque portière du modèle (tôle, cadre de vitre, vitre, poignée, damier) suit son pivot
	for pair in [["DriverDoor", "FL"], ["DoorFR", "FR"], ["DoorRL", "RL"], ["DoorRR", "RR"]]:
		var body_door: Node3D = model.find_child(pair[0], true, false)
		body_door.reparent(doors[pair[1]], true)
	for pair in [["Hood", "HOOD"], ["Trunk", "TRUNK"]]:
		lids[pair[1]] = node(car, DoorRules.LIDS[pair[1]].hinge)
		var lid: Node3D = model.find_child(pair[0], true, false)
		lid.reparent(lids[pair[1]], true)
		var lamp := OmniLight3D.new()       # lampe de coffre / de compartiment moteur, allumée à l'ouverture
		lamp.name = "Lamp"
		lamp.position = Vector3(0, -0.12, -0.35 if pair[1] == "HOOD" else 0.3)
		lamp.light_color = Color(1.0, 0.85, 0.6)
		lamp.light_energy = 0.0
		lamp.omni_range = 2.2
		lamp.light_specular = 0.1
		lamp.light_volumetric_fog_energy = 0.0
		lamp.visible = false
		lids[pair[1]].add_child(lamp)
	part(car, Vector3(0, 1.52, 0.45), Vector3(1.66, 0.03, 1.86), mat("headliner", Color(0.16, 0.15, 0.14)))
	# appuis de vitres intérieurs (la ligne de ceinture du modèle monte à 0,95)
	var sill := mat("door_panel", Color(0.1, 0.09, 0.085))
	for door_name in doors:
		var d: Dictionary = DoorRules.DOORS[door_name]
		var z0: float = d.hinge.z + 0.01
		var z1: float = d.hinge.z + d.length - 0.01
		on_door(door_name, Vector3(d.side * 0.835, 0.9, (z0 + z1) * 0.5), Vector3(0.04, 0.1, z1 - z0), sill)
	for sx in [-1.0, 1.0]:      # derrière les portières arrière (custodes)
		part(car, Vector3(sx * 0.835, 0.9, 1.35), Vector3(0.04, 0.1, 0.18), sill)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.6, 0.7, 0.8, 0.06)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.05
	glass.metallic_specular = 0.8
	part(car, Vector3(0, 1.17, -0.6), Vector3(1.66, 0.8, 0.01), glass, Vector3(30, 0, 0))

## Pièce posée sur une portière (position donnée dans le repère de la voiture).
func on_door(door_name: String, pos: Vector3, size: Vector3, material: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	return part(doors[door_name], pos - DoorRules.DOORS[door_name].hinge, size, material, rot)

## Roues du modèle : rotation selon la vitesse, braquage des roues avant.
func update_wheels(delta: float, speed: float, steer: float) -> void:
	_wheel_spin = wrapf(_wheel_spin - speed / WHEEL_RADIUS * delta, -TAU, TAU)
	for i in wheels.size():
		var w := wheels[i]
		var yaw := -steer * deg_to_rad(28.0) if i < 2 else 0.0
		w.rotation = Vector3(_wheel_spin, yaw, 0.0)

## Portière conducteur : tout ce qui est dessus est enfant du pivot « door ».
func _build_driver_door(car: Node3D, yellow: Material, chrome: Material) -> void:
	door = node(car, DoorRules.HINGE)
	var h := DoorRules.HINGE
	var panel := mat("door_panel", Color(0.1, 0.09, 0.085))
	var insert := mat("door_insert", Color(0.18, 0.12, 0.09))
	part(door, Vector3(-0.865, 0.62, -0.05) - h, Vector3(0.04, 0.44, 0.9), panel)           # contre-porte
	part(door, Vector3(-0.845, 0.66, -0.05) - h, Vector3(0.01, 0.2, 0.7), insert)
	part(door, Vector3(-0.82, 0.76, 0.0) - h, Vector3(0.07, 0.035, 0.42), panel)            # accoudoir
	part(door, Vector3(-0.838, 0.85, -0.35) - h, Vector3(0.012, 0.03, 0.09), chrome)        # poignée intérieure
	var crank := disc(door, Vector3(-0.84, 0.66, -0.25) - h, 0.02, 0.01, chrome, 8)       # lève-vitre
	crank.rotation_degrees = Vector3(0, 0, 90)
	# la vitre et son cadre viennent du modèle (DriverDoor), accrochés à ce pivot
	# prises pour les mains (orientation = main : doigts vers -Z, dos de la main vers +Y)
	door_handle_out = _grip(Vector3(-0.955, 0.84, 0.3) - h, Basis(Vector3(0, 0, -1), Vector3(0, -1, 0), Vector3(-1, 0, 0)))   # paume vers le haut, doigts dans la poignée
	door_handle_in = _grip(Vector3(-0.8, 0.84, -0.35) - h, Basis(Vector3(0, 0, 1), Vector3(0, -1, 0), Vector3(1, 0, 0)))
	door_pull = _grip(Vector3(-0.79, 0.8, 0.0) - h, Basis(Vector3(0, 0, 1), Vector3(0, -1, 0), Vector3(1, 0, 0)))
	door_edge = _grip(Vector3(-0.88, 0.92, 0.33) - h, Basis(Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0)))          # paume sur le rebord

func _grip(pos: Vector3, b: Basis) -> Marker3D:
	var m := Marker3D.new()
	m.position = pos
	m.basis = b
	door.add_child(m)
	return m

## Ouverture de la portière, 0 (fermée) à 1 (grande ouverte, 70°). Le plafonnier s'allume.
func set_door_open(t: float) -> void:
	set_door("FL", t)

## Ouvre une portière ("FL", "FR", "RL", "RR") de t (0 fermée à 1 grande ouverte).
## Le plafonnier s'allume dès qu'une portière s'entrouvre.
func set_door(door_name: String, t: float) -> void:
	if lids.has(door_name):
		lids[door_name].rotation.x = DoorRules.lid_angle(door_name, t)
		var lamp: OmniLight3D = lids[door_name].get_node("Lamp")
		lamp.visible = t > 0.05
		lamp.light_energy = 1.2 * clampf(t * 2.0, 0.0, 1.0)
		return
	_door_t[door_name] = clampf(t, 0.0, 1.0)
	doors[door_name].rotation.y = DoorRules.open_angle(door_name, t)
	var most := 0.0
	for v in _door_t.values():
		most = maxf(most, v)
	dome_light.light_energy = lerpf(0.18, 0.9, clampf(most * 3.0, 0.0, 1.0))

func _build_dashboard(car: Node3D) -> void:
	var dash := mat("dash", Color(0.11, 0.105, 0.1))
	var dash_top := mat("dash_top", Color(0.15, 0.14, 0.13))
	# la planche s'arrête à la baie du pare-brise (z -0,78) : rien ne dépasse sur le capot
	part(car, Vector3(0, 0.8, -0.655), Vector3(1.7, 0.26, 0.25), dash)
	part(car, Vector3(0, 0.94, -0.665), Vector3(1.7, 0.035, 0.23), dash_top)            # planche (dessus)
	for sx in [-1.0, 1.0]:                                                              # bas de planche, ouvert au centre
		part(car, Vector3(sx * 0.515, 0.6, -0.6), Vector3(0.67, 0.18, 0.2), dash)
	part(car, Vector3(0, 0.53, -0.45), Vector3(0.3, 0.16, 0.18), dash)                  # pied de console
	# moquette : dessus à 0.415, au-dessus du dessous de caisse du modèle (0.40), sinon stries en rendu Compatibilité
	part(car, Vector3(0, 0.365, 0.3), Vector3(1.7, 0.1, 3.0), mat("carpet", Color(0.06, 0.06, 0.065)))
	# boîte à gants
	part(car, Vector3(0.46, 0.79, -0.528), Vector3(0.42, 0.13, 0.01), mat("dash_line", Color(0.14, 0.13, 0.125)))
	part(car, Vector3(0.46, 0.83, -0.52), Vector3(0.08, 0.015, 0.012), mat("chrome", Color(0.7, 0.72, 0.75), 0.0, false, 1.0, 0.25))
	# aérateurs latéraux
	for x in [-0.74, 0.74]:
		_vent(car, Vector3(x, 0.86, -0.528))
	# éclairage d'ambiance de la planche + rétroéclairages (compteurs, console)
	dash_light = _panel_light(car, Vector3(-0.2, 1.02, -0.45), Color(1.0, 0.7, 0.4), 0.3, 1.4)
	_panel_light(car, Vector3(-0.38, 1.0, -0.43), Color(1.0, 0.65, 0.35), 0.22, 0.42)   # bloc compteurs
	_panel_light(car, Vector3(0.0, 0.9, -0.36), Color(1.0, 0.7, 0.45), 0.3, 0.55)       # autoradio / chauffage

func _panel_light(car: Node3D, pos: Vector3, color: Color, energy: float, rng: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = color
	l.light_energy = energy
	l.omni_range = rng
	l.light_specular = 0.0                 # pas de reflet rond sur le pare-brise
	l.light_volumetric_fog_energy = 0.0    # sinon halo flou dans le brouillard volumétrique
	l.shadow_enabled = false
	car.add_child(l)
	panel_lights.append(l)
	return l

func _vent(parent: Node3D, pos: Vector3) -> void:
	var v := node(parent, pos)
	part(v, Vector3.ZERO, Vector3(0.14, 0.065, 0.02), mat("vent_frame", Color(0.03, 0.03, 0.035)))
	for i in 4:
		var flap := node(v, Vector3(0, -0.022 + i * 0.015, 0.008))
		part(flap, Vector3.ZERO, Vector3(0.125, 0.004, 0.016), mat("vent_slat", Color(0.18, 0.18, 0.19), 0.0, false, 0.5, 0.4))
		vent_flaps.append(flap)

func _build_cluster(car: Node3D) -> void:
	# bloc compteurs façon années 80 : fond noir, graduations et chiffres rétroéclairés.
	# Placé dans l'ouverture haute du volant pour rester lisible depuis le siège.
	var dash_top := mat("dash_top", Color(0.15, 0.14, 0.13))
	var hood := node(car, Vector3(-0.38, 1.1, -0.6))
	part(hood, Vector3.ZERO, Vector3(0.54, 0.025, 0.2), dash_top)                       # visière
	for sx in [-1.0, 1.0]:
		part(hood, Vector3(sx * 0.265, -0.075, 0.0), Vector3(0.02, 0.15, 0.2), dash_top)  # joues
	var cl := node(car, Vector3(-0.38, 0.995, -0.52), Vector3(-20, 0, 0))
	part(cl, Vector3(0, 0, -0.005), Vector3(0.52, 0.18, 0.02), mat("cluster", Color(0.01, 0.01, 0.012)))
	var face := mat("dial_face", Color(0.012, 0.012, 0.015), 0.0, true)
	var bezel := mat("dial_bezel", Color(1.0, 0.5, 0.18), 1.2, true)
	var major := mat("tick_major", Color(1.0, 0.88, 0.7), 2.5, true)
	var minor := mat("tick_minor", Color(1.0, 0.7, 0.4), 1.5, true)
	var red := mat("tick_red", Color(1.0, 0.12, 0.06), 2.5, true)
	var needle_mat := mat("needle", Color(1.0, 0.28, 0.06), 4.0, true)
	var num_col := Color(1.0, 0.9, 0.72)
	var r := 0.072
	# compteur : 0-180 km/h (chiffres tous les 20) ; compte-tours : 0-8 (zone rouge dès 6)
	var dials := [[-0.12, 9, 20, "km/h"], [0.12, 8, 1, "tr/min x1000"]]
	for d in dials:
		var cx: float = d[0]
		var steps: int = d[1]
		disc(cl, Vector3(cx, 0.0, 0.006), r + 0.004, 0.004, bezel, 32)
		disc(cl, Vector3(cx, 0.0, 0.008), r, 0.004, face, 32)
		var sub := steps * 2
		for i in sub + 1:
			var a := deg_to_rad(135.0 - i * 270.0 / sub)
			var big := i % 2 == 0
			var ln := 0.013 if big else 0.007
			var rr := r - 0.004 - ln * 0.5
			var m := major if big else minor
			if steps == 8 and i >= 12:
				m = red
			part(cl, Vector3(cx - sin(a) * rr, cos(a) * rr, 0.0112), Vector3(0.0032 if big else 0.002, ln, 0.0015), m, Vector3(0, 0, rad_to_deg(a)))
			if big:
				var rn := r - 0.032
				var n := lit(label(cl, Vector3(cx - sin(a) * rn, cos(a) * rn, 0.0112), str((i >> 1) * int(d[2])), 52, num_col, 0.00016))
				n.font = _bold_font()
				if steps == 8 and i >= 12:
					n.modulate = Color(1.0, 0.3, 0.2)
					n.set_meta("lit", n.modulate)
		lit(label(cl, Vector3(cx, -0.03, 0.0112), d[3], 34, Color(1.0, 0.7, 0.4, 0.85), 0.00016))
		var pivot := node(cl, Vector3(cx, 0.0, 0.0125))
		part(pivot, Vector3(0, 0.024, 0), Vector3(0.0045, 0.066, 0.0015), needle_mat)
		disc(pivot, Vector3(0, 0, 0.001), 0.009, 0.003, mat("hub", Color(0.18, 0.18, 0.19), 0.0, false, 0.8, 0.3))
		if cx < 0:
			speed_needle = pivot
		else:
			rpm_needle = pivot
	# jauge d'essence : petit cadran en haut, entre les deux compteurs
	disc(cl, Vector3(0, 0.035, 0.006), 0.032, 0.004, bezel, 20)
	disc(cl, Vector3(0, 0.035, 0.008), 0.029, 0.004, face, 20)
	lit(label(cl, Vector3(-0.017, 0.042, 0.0112), "E", 40, Color(1.0, 0.3, 0.2), 0.00016))
	lit(label(cl, Vector3(0.017, 0.042, 0.0112), "F", 40, num_col, 0.00016))
	lit(label(cl, Vector3(0, 0.02, 0.0112), "ESSENCE", 26, Color(1.0, 0.7, 0.4, 0.85), 0.00016))
	fuel_needle = node(cl, Vector3(0, 0.022, 0.0125))
	part(fuel_needle, Vector3(0, 0.012, 0), Vector3(0.003, 0.026, 0.0015), needle_mat)
	# température moteur : barre verticale à droite du compte-tours, bleue à froid, orange à chaud
	part(cl, Vector3(0.225, 0.0, 0.006), Vector3(0.016, 0.11, 0.004), bezel)
	part(cl, Vector3(0.225, 0.0, 0.008), Vector3(0.012, 0.104, 0.004), face)
	temp_fill = node(cl, Vector3(0.225, -0.05, 0.0105))
	part(temp_fill, Vector3(0, 0.05, 0), Vector3(0.008, 0.1, 0.0015), mat("temp_fill", Color(1.0, 0.45, 0.1), 3.0, true))
	temp_fill.scale.y = 0.05
	lit(label(cl, Vector3(0.225, 0.064, 0.0112), "H", 30, Color(1.0, 0.3, 0.2), 0.00016))
	lit(label(cl, Vector3(0.225, -0.064, 0.0112), "°C", 30, Color(0.5, 0.75, 1.0), 0.00016))
	# voyants, en ligne sous la jauge, chacun avec son nom
	var specs := [["oil", Color(1, 0.15, 0.1), -0.03, "HUILE"], ["battery", Color(1, 0.15, 0.1), -0.01, "BATT"],
		["lights", Color(0.2, 1, 0.3), 0.01, "FEUX"], ["heater", Color(1, 0.55, 0.1), 0.03, "CHAUF"]]
	for sp in specs:
		part(cl, Vector3(sp[2], -0.02, 0.0105), Vector3(0.016, 0.011, 0.001), mat("warn_off", Color(0.05, 0.05, 0.05)))
		var led := part(cl, Vector3(sp[2], -0.02, 0.0115), Vector3(0.015, 0.01, 0.001), mat("warn_" + sp[0], sp[1], 3.0, true))
		warn_lights[sp[0]] = led
		lit(label(cl, Vector3(sp[2], -0.032, 0.0112), sp[3], 30, Color(0.9, 0.85, 0.8, 0.85), 0.00016))

var _font: Font
func _bold_font() -> Font:
	if _font == null:
		var f := SystemFont.new()
		f.font_weight = 700
		_font = f
	return _font

func _build_steering(car: Node3D) -> void:
	var grip := mat("wheel", Color(0.05, 0.045, 0.045), 0.0, false, 0.0, 0.7)
	part(car, Vector3(-0.38, 0.775, -0.5), Vector3(0.07, 0.07, 0.2), grip, Vector3(62 - 90, 0, 0))   # colonne
	var col := node(car, Vector3(-0.38, 0.835, -0.4), Vector3(62, 0, 0))
	for sx in [-1.0, 1.0]:
		part(col, Vector3(sx * 0.1, -0.03, -0.05), Vector3(0.1, 0.012, 0.018), grip)     # commodos
	wheel = node(col, Vector3.ZERO)
	var torus := TorusMesh.new()
	torus.inner_radius = 0.14
	torus.outer_radius = 0.168
	torus.rings = 20
	torus.ring_segments = 6
	var rim := MeshInstance3D.new()
	rim.mesh = torus
	rim.material_override = grip
	wheel.add_child(rim)
	var hub := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.05
	cm.bottom_radius = 0.055
	cm.height = 0.04
	cm.radial_segments = 10
	hub.mesh = cm
	hub.material_override = grip
	hub.position = Vector3(0, 0.01, 0)
	wheel.add_child(hub)
	part(wheel, Vector3(-0.095, 0, 0.012), Vector3(0.1, 0.018, 0.03), grip)              # branches
	part(wheel, Vector3(0.095, 0, 0.012), Vector3(0.1, 0.018, 0.03), grip)
	part(wheel, Vector3(0, 0, 0.095), Vector3(0.03, 0.018, 0.1), grip)
	part(wheel, Vector3(0, 0.032, 0), Vector3(0.035, 0.004, 0.02), mat("chrome", Color(0.7, 0.72, 0.75), 0.0, false, 1.0, 0.25))

func _build_center_stack(car: Node3D) -> void:
	var st := node(car, Vector3(0.0, 0.8, -0.53), Vector3(-6, 0, 0))
	var body := mat("stack", Color(0.06, 0.06, 0.065))
	var legend := Color(1.0, 0.75, 0.45, 0.95)     # inscriptions rétroéclairées orange
	part(st, Vector3(0, -0.06, -0.005), Vector3(0.34, 0.4, 0.02), body)
	_vent(st, Vector3(-0.085, 0.09, 0.006))
	_vent(st, Vector3(0.085, 0.09, 0.006))
	# autoradio : grand écran, touches de présélection numérotées
	part(st, Vector3(0, 0.012, 0.008), Vector3(0.3, 0.08, 0.016), mat("radio_body", Color(0.025, 0.025, 0.03), 0.0, false, 0.4, 0.4))
	radio_screen = part(st, Vector3(0, 0.024, 0.017), Vector3(0.19, 0.044, 0.003), mat("radio_off", Color(0.02, 0.04, 0.04)))
	radio_label = label(st, Vector3(0, 0.024, 0.0192), "", 46, Color(0.55, 1.0, 0.95), 0.00024)
	radio_label.font = _bold_font()
	radio_label.line_spacing = -6
	for x in [-0.12, 0.12]:
		var k := node(st, Vector3(x, 0.016, 0.018))
		disc(k, Vector3.ZERO, 0.014, 0.012, mat("knob", Color(0.16, 0.16, 0.17), 0.0, false, 0.6, 0.35), 12)
		part(k, Vector3(0, 0.009, 0.007), Vector3(0.002, 0.008, 0.002), mat("knob_mark", Color(1.0, 0.8, 0.55), 2.5, true))
		radio_knobs.append(k)
	lit(label(st, Vector3(-0.12, -0.007, 0.0172), "VOL", 30, legend, 0.00016))
	lit(label(st, Vector3(0.12, -0.007, 0.0172), "STATION", 30, legend, 0.00016))
	for i in 5:
		var bx := -0.06 + i * 0.03
		part(st, Vector3(bx, -0.014, 0.017), Vector3(0.024, 0.012, 0.004), mat("button", Color(0.15, 0.15, 0.16)))
		lit(label(st, Vector3(bx, -0.014, 0.0192), str(i + 1), 36, legend, 0.00016))
	# chauffage / ventilation : température, ventilateur (0-3), dégivrage
	part(st, Vector3(0, -0.09, 0.008), Vector3(0.3, 0.1, 0.016), mat("radio_body", Color(0.025, 0.025, 0.03)))
	var knob_mat := mat("knob", Color(0.16, 0.16, 0.17))
	var mark := mat("knob_mark", Color(1.0, 0.8, 0.55), 2.5, true)
	var ky := -0.1
	for x in [-0.09, 0.0, 0.09]:
		var k := node(st, Vector3(x, ky, 0.018))
		disc(k, Vector3.ZERO, 0.017, 0.014, knob_mat, 14)
		part(k, Vector3(0, 0.011, 0.008), Vector3(0.003, 0.011, 0.002), mark)
		if x < -0.01:
			temp_knob = k
		elif x < 0.01:
			fan_knob = k
		else:
			defrost_knob = k
	lit(label(st, Vector3(-0.09, -0.052, 0.0172), "TEMP", 34, legend, 0.00016))
	lit(label(st, Vector3(0.0, -0.052, 0.0172), "VENTIL.", 34, legend, 0.00016))
	lit(label(st, Vector3(0.09, -0.052, 0.0172), "DÉGIVR.", 34, legend, 0.00016))
	# froid / chaud de part et d'autre du bouton de température
	part(st, Vector3(-0.09 - 0.027, ky, 0.0165), Vector3(0.008, 0.008, 0.002), mat("cold", Color(0.25, 0.55, 1.0), 2.5, true))
	part(st, Vector3(-0.09 + 0.027, ky, 0.0165), Vector3(0.008, 0.008, 0.002), mat("hot", Color(1.0, 0.25, 0.1), 2.5, true))
	# chiffres 0-3 autour du ventilateur : la vitesse choisie s'allume
	for i in 4:
		var a := i * 0.9
		var d := label(st, Vector3(sin(a) * 0.029, ky + cos(a) * 0.029, 0.0172), str(i), 44, legend, 0.00016)
		d.font = _bold_font()
		fan_digits.append(d)
	# pictogramme pare-brise du dégivrage
	part(st, Vector3(0.09 + 0.028, ky + 0.004, 0.0165), Vector3(0.012, 0.002, 0.002), mark, Vector3(0, 0, 15))

func _build_devices(car: Node3D) -> void:
	# taximètre sur la planche
	var tm := node(car, Vector3(0.2, 0.99, -0.62), Vector3(-20, -8, 0))
	part(tm, Vector3.ZERO, Vector3(0.17, 0.06, 0.07), mat("meter_body", Color(0.03, 0.03, 0.03), 0.0, false, 0.3, 0.5))
	part(tm, Vector3(0, 0.004, 0.036), Vector3(0.12, 0.03, 0.002), mat("meter_glass", Color(0.06, 0.0, 0.0)))
	meter_label = label(tm, Vector3(0, 0.004, 0.038), "", 30, Color(1.0, 0.15, 0.1), 0.0006)
	meter_label.font = _bold_font()
	meter_flag = label(tm, Vector3(0, 0.026, 0.038), "LIBRE", 40, Color(0.3, 1.0, 0.4), 0.00022)
	meter_flag.font = _bold_font()
	# boussole GPS
	var gps_base := node(car, Vector3(0.42, 0.975, -0.64))
	part(gps_base, Vector3(0, -0.005, 0), Vector3(0.12, 0.02, 0.12), mat("dash_top", Color(0.15, 0.14, 0.13)))
	gps = node(gps_base, Vector3(0, 0.02, 0))
	var prism := PrismMesh.new()
	prism.size = Vector3(0.05, 0.08, 0.012)
	var arrow := MeshInstance3D.new()
	arrow.mesh = prism
	arrow.rotation_degrees = Vector3(-90, 0, 0)
	arrow.material_override = mat("gps", Color(0.3, 1.0, 0.5), 3.0)
	gps.add_child(arrow)
	# CB du central, sous la planche, avec son combiné
	var cb := node(car, Vector3(0.27, 0.6, -0.49))
	part(cb, Vector3.ZERO, Vector3(0.17, 0.05, 0.12), mat("cb", Color(0.04, 0.04, 0.045), 0.0, false, 0.5, 0.4))
	cb_led = part(cb, Vector3(0.06, 0.0, 0.061), Vector3(0.01, 0.01, 0.002), mat("cb_led", Color(1.0, 0.1, 0.05), 4.0, true))
	label(cb, Vector3(-0.03, 0.0, 0.0615), "CB  CANAL 14", 14, Color(0.8, 0.8, 0.8, 0.6), 0.0004)
	part(car, Vector3(0.42, 0.64, -0.44), Vector3(0.04, 0.09, 0.03), mat("cb", Color(0.04, 0.04, 0.045)), Vector3(0, 0, 8))
	# désodorisant sapin accroché au rétroviseur
	freshener = node(car, Vector3(-0.05, 1.31, -0.45))
	part(freshener, Vector3(0, -0.04, 0), Vector3(0.002, 0.08, 0.002), mat("string", Color(0.8, 0.8, 0.75)))
	var tree := MeshInstance3D.new()
	var tp := PrismMesh.new()
	tp.size = Vector3(0.05, 0.08, 0.003)
	tree.mesh = tp
	tree.material_override = mat("freshener", Color(0.15, 0.55, 0.25))
	tree.position = Vector3(0, -0.12, 0)
	freshener.add_child(tree)

func _build_console_and_seats(car: Node3D) -> void:
	var dash := mat("dash", Color(0.11, 0.105, 0.1))
	var seat := mat("seat", Color(0.2, 0.13, 0.1), 0.0, false, 0.0, 0.8)
	var seat_dark := mat("seat_dark", Color(0.12, 0.08, 0.06))
	# console centrale, levier de vitesses, frein à main
	part(car, Vector3(0, 0.47, 0.02), Vector3(0.24, 0.26, 0.78), dash)
	part(car, Vector3(0, 0.6, -0.12), Vector3(0.09, 0.04, 0.09), mat("gaiter", Color(0.04, 0.04, 0.04)))
	part(car, Vector3(0, 0.67, -0.13), Vector3(0.018, 0.13, 0.018), mat("chrome", Color(0.7, 0.72, 0.75), 0.0, false, 1.0, 0.25), Vector3(-10, 0, 0))
	var knob := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.025
	sm.height = 0.05
	sm.radial_segments = 8
	sm.rings = 4
	knob.mesh = sm
	knob.material_override = mat("wheel", Color(0.05, 0.045, 0.045))
	knob.position = Vector3(0, 0.74, -0.145)
	car.add_child(knob)
	part(car, Vector3(0, 0.63, 0.15), Vector3(0.04, 0.035, 0.24), mat("wheel", Color(0.05, 0.045, 0.045)), Vector3(14, 0, 0))
	part(car, Vector3(0, 0.62, 0.36), Vector3(0.22, 0.04, 0.26), seat)                 # accoudoir
	# sièges avant : assise, dossier, appuie-tête
	for x in [-0.4, 0.4]:
		part(car, Vector3(x, 0.55, 0.2), Vector3(0.5, 0.13, 0.5), seat)
		part(car, Vector3(x, 0.55, 0.2), Vector3(0.54, 0.1, 0.46), seat_dark)         # côtés
		part(car, Vector3(x, 0.85, 0.5), Vector3(0.5, 0.56, 0.11), seat, Vector3(-10, 0, 0))
		part(car, Vector3(x, 1.2, 0.57), Vector3(0.26, 0.16, 0.08), seat, Vector3(-10, 0, 0))
		part(car, Vector3(x, 1.1, 0.56), Vector3(0.015, 0.08, 0.015), mat("chrome", Color(0.7, 0.72, 0.75)))
	# banquette arrière et ses appuie-tête
	part(car, Vector3(0, 0.55, 1.0), Vector3(1.6, 0.15, 0.55), seat)
	part(car, Vector3(0, 0.95, 1.3), Vector3(1.6, 0.7, 0.12), seat, Vector3(-10, 0, 0))
	for x in [-0.45, 0.45]:
		part(car, Vector3(x, 1.36, 1.37), Vector3(0.26, 0.14, 0.08), seat, Vector3(-10, 0, 0))
	part(car, Vector3(0, 1.08, 1.39), Vector3(1.6, 0.03, 0.18), dash)                    # plage arrière (sous la lunette)

func _build_doors_and_roof(car: Node3D) -> void:
	var panel := mat("door_panel", Color(0.1, 0.09, 0.085))
	var insert := mat("door_insert", Color(0.18, 0.12, 0.09))
	var chrome := mat("chrome", Color(0.7, 0.72, 0.75), 0.0, false, 1.0, 0.25)
	for door_name in ["FR", "RL", "RR"]:
		var d: Dictionary = DoorRules.DOORS[door_name]
		var sx: float = d.side
		var z: float = d.hinge.z + d.length * 0.5          # milieu de la portière
		var l: float = d.length - 0.04
		on_door(door_name, Vector3(sx * 0.865, 0.62, z), Vector3(0.04, 0.44, l), panel)
		on_door(door_name, Vector3(sx * 0.845, 0.66, z), Vector3(0.01, 0.2, l - 0.2), insert)
		on_door(door_name, Vector3(sx * 0.82, 0.76, z + 0.05), Vector3(0.07, 0.035, 0.42), panel)       # accoudoir
		on_door(door_name, Vector3(sx * 0.838, 0.85, z - 0.3), Vector3(0.012, 0.03, 0.09), chrome)       # poignée
		var crank := disc(doors[door_name], Vector3(sx * 0.84, 0.66, z - 0.2) - d.hinge, 0.02, 0.01, chrome, 8)
		crank.rotation_degrees = Vector3(0, 0, 90)                                                         # lève-vitre
	# pare-soleil, plafonnier
	for x in [-0.38, 0.38]:
		part(car, Vector3(x, 1.475, -0.36), Vector3(0.36, 0.022, 0.16), mat("visor", Color(0.2, 0.19, 0.18)), Vector3(8, 0, 0))
	part(car, Vector3(0, 1.495, 0.25), Vector3(0.18, 0.015, 0.09), mat("dome_lens", Color(1.0, 0.9, 0.7), 0.6))
	var dome := OmniLight3D.new()     # plafonnier : veilleuse, plein feu portière ouverte
	dome_light = dome
	dome.position = Vector3(0.1, 1.45, 0.7)
	dome.light_color = Color(1.0, 0.8, 0.6)
	dome.light_energy = 0.18
	dome.omni_range = 1.6
	dome.light_specular = 0.0
	dome.light_volumetric_fog_energy = 0.0
	car.add_child(dome)

## Essuie-glaces modernes en tandem : bras fin, balai plat à déflecteur (géométrie : windshield_flakes.gd).
func _build_wipers(car: Node3D) -> void:
	var plane := node(car, Vector3(0, 1.17, -0.6), Vector3(30, 0, 0))   # plan du pare-brise (-z = dehors)
	var arm_m := mat("wiper_arm", Color(0.035, 0.035, 0.04), 0.0, false, 0.3, 0.45)
	var blade_m := mat("wiper_blade", Color(0.02, 0.02, 0.025), 0.0, false, 0.0, 0.6)
	for w in WindshieldFlakes.WIPERS:
		var pivot := node(plane, Vector3(w.pivot.x, w.pivot.y, -0.024))
		var holder := node(pivot, Vector3.ZERO)
		var r_in: float = w.r_in
		var r_out: float = w.r_out
		var mid := (r_in + r_out) * 0.5
		var cap := disc(holder, Vector3(0, 0, 0.004), 0.022, 0.026, arm_m, 12)
		# bras : du pivot au milieu du balai, légèrement décollé de la vitre
		part(holder, Vector3(mid * 0.5, 0.0, -0.012), Vector3(mid, 0.016, 0.01), arm_m, Vector3(0, -2.5, 0))
		part(holder, Vector3(mid, 0.0, -0.007), Vector3(0.05, 0.02, 0.012), arm_m)        # attache
		# balai plat : lame, déflecteur incliné, embouts
		var bl := r_out - r_in
		part(holder, Vector3(mid, 0.0, -0.003), Vector3(bl, 0.012, 0.007), blade_m)
		part(holder, Vector3(mid, 0.003, -0.0075), Vector3(bl - 0.01, 0.014, 0.004), blade_m, Vector3(35, 0, 0))
		part(holder, Vector3(mid, 0.0, 0.002), Vector3(bl, 0.004, 0.004), mat("rubber", Color(0.02, 0.02, 0.02)))
		for e in [r_in, r_out]:
			part(holder, Vector3(e, 0.0, -0.004), Vector3(0.012, 0.016, 0.01), arm_m)
		wipers.append(holder)

## Buée intérieure : pare-brise et vitres avant.
func build_mist(car: Node3D, noise_tex: Texture2D) -> void:
	_mist_quad(car, Vector3(0, 1.17, -0.6), Vector3(30, 0, 0), Vector2(1.64, 0.78), noise_tex, Vector3(0, 0, 0.014))
	for door_name in doors:
		var d: Dictionary = DoorRules.DOORS[door_name]
		var front: bool = d.hinge.z < 0.0
		var pos := Vector3(d.side * 0.849, 1.2, -0.03 if front else 0.85)
		_mist_quad(doors[door_name], pos - d.hinge, Vector3(0, 90, 0), Vector2(0.86 if front else 0.72, 0.5), noise_tex, Vector3.ZERO)

func _mist_quad(car: Node3D, pos: Vector3, rot: Vector3, size: Vector2, noise_tex: Texture2D, inward: Vector3) -> void:
	var m := ShaderMaterial.new()
	m.shader = MistShader
	m.set_shader_parameter("noise_tex", noise_tex)
	m.set_shader_parameter("surface_size", size)
	var q := QuadMesh.new()
	q.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	mi.position = pos
	mi.rotation_degrees = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	car.add_child(mi)
	mi.translate_object_local(inward)
	mist_mats.append(m)

# ---------------------------------------------------------------- animation

## state : dictionnaire fourni par la voiture à chaque image.
func _set_backlight(on: bool) -> void:
	if on == _backlight_on:
		return
	_backlight_on = on
	for k in BACKLIT_MATS:
		if _mats.has(k):
			_mats[k].emission_enabled = on
			_mats[k].shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if on else BaseMaterial3D.SHADING_MODE_PER_PIXEL
	for l in _backlit_labels:
		var c: Color = l.get_meta("lit")
		l.modulate = c if on else Color(c.r * 0.25, c.g * 0.25, c.b * 0.25, c.a)

func update(delta: float, s: Dictionary) -> void:
	_time += delta
	var engine_on: bool = s.engine_on
	wheel.rotation.y = -s.steer * 2.4
	# essuie-glaces
	var angles: Array = s.get("wiper_angles", [])
	for i in wipers.size():
		if i < angles.size():
			wipers[i].rotation.z = angles[i]
	# aiguilles : vitesse (0-180 km/h), régime (0-8000 tr/min), essence
	var kmh := absf(s.speed) * 3.6
	_speed_t = move_toward(_speed_t, clampf(kmh / 180.0, 0.0, 1.0) if engine_on else 0.0, delta * 1.5)
	var gear_span := 30.0
	var rpm_target := 0.0
	if engine_on:
		rpm_target = 0.11 + fmod(kmh, gear_span) / gear_span * 0.35 + minf(kmh / 180.0, 0.2) + s.throttle * 0.12
	_rpm_t = move_toward(_rpm_t, clampf(rpm_target, 0.0, 1.0), delta * 2.0)
	speed_needle.rotation.z = deg_to_rad(135.0 - _speed_t * 270.0)
	rpm_needle.rotation.z = deg_to_rad(135.0 - _rpm_t * 270.0)
	fuel_needle.rotation.z = deg_to_rad(50.0 - (0.62 if engine_on else 0.0) * 100.0)
	# voyants
	warn_lights.oil.visible = false
	warn_lights.battery.visible = not engine_on
	warn_lights.lights.visible = engine_on
	warn_lights.heater.visible = engine_on and s.heater > 0
	for l in panel_lights:
		l.visible = engine_on
	_set_backlight(engine_on)
	# autoradio
	var radio_on: bool = engine_on and s.radio_text != ""
	radio_label.text = s.radio_text if radio_on else ""
	if radio_on and s.radio_glitch:
		radio_label.text = "%s FM\n%s" % [str(snappedf(randf_range(87.5, 108.0), 0.1)), "#?%  ¤ ¤ ¤"]
	radio_screen.material_override = mat("radio_on", Color(0.05, 0.25, 0.24), 1.5) if radio_on else mat("radio_off", Color(0.02, 0.04, 0.04))
	radio_knobs[1].rotation.z = -float(s.radio_index) * 0.9 if radio_on else 0.0
	# chauffage
	var heat: int = s.heater
	fan_knob.rotation.z = lerp_angle(fan_knob.rotation.z, -heat * 0.9, delta * 10.0)
	temp_knob.rotation.z = lerp_angle(temp_knob.rotation.z, -0.9 if heat > 0 else 0.6, delta * 10.0)
	defrost_knob.rotation.z = lerp_angle(defrost_knob.rotation.z, -1.2 if heat > 0 and s.get("ice", 0.0) > 0.0 else 0.0, delta * 10.0)
	var warm: float = s.get("warmth", 1.0)
	temp_fill.scale.y = maxf(0.05, warm * 0.75) if engine_on or warm > 0.05 else 0.05
	temp_fill.get_child(0).material_override = mat("temp_cold", Color(0.3, 0.6, 1.0), 3.0, true) if warm < 0.5 else mat("temp_fill", Color(1.0, 0.45, 0.1), 3.0, true)
	temp_fill.visible = engine_on
	for i in fan_digits.size():
		if not engine_on:
			fan_digits[i].modulate = Color(0.25, 0.2, 0.15, 0.6)
		elif i == heat:
			fan_digits[i].modulate = Color(1.0, 0.95, 0.8)
		else:
			fan_digits[i].modulate = Color(0.6, 0.38, 0.2, 0.7)
	for f in vent_flaps:
		f.rotation.x = sin(_time * 40.0 + f.position.y * 300.0) * 0.06 * heat if heat > 0 else 0.0
	for m in mist_mats:
		m.set_shader_parameter("mist", s.mist)
	# taximètre
	meter_label.text = ("%.2f €" % s.fare) if engine_on else ""
	meter_flag.text = ("OCCUPÉ" if s.meter_running else "LIBRE") if engine_on else ""
	meter_flag.modulate = Color(1.0, 0.25, 0.15) if s.meter_running else Color(0.3, 1.0, 0.4)
	# CB : la diode clignote quand le central appelle
	cb_led.visible = s.cb_flash > 0.0 and fmod(_time, 0.4) < 0.2
	# GPS
	if s.has_target:
		gps.visible = true
		gps.rotation.y = s.gps_angle
	else:
		gps.visible = false
	# désodorisant : pendule poussé par les virages et les freinages
	var accel: float = s.lateral_accel
	_fresh_vel += (-_fresh_angle * 40.0 - _fresh_vel * 1.8 + accel * 0.5) * delta
	_fresh_angle = clampf(_fresh_angle + _fresh_vel * delta, -0.9, 0.9)
	freshener.rotation.z = _fresh_angle
