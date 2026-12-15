extends RefCounted
## Modèle 3D du taxi : carrosserie, habitacle détaillé, instruments animés,
## autoradio, CB, chauffage / ventilation, taximètre, désodorisant, buée.
## Repère voiture : avant = -Z, conducteur à gauche (x = -0.38), yeux à (−0.38, 1.18, 0.15).

const MistShader = preload("res://shaders/mist.gdshader")

var wheel: Node3D
var wipers: Array[Node3D] = []
var gps: Node3D
var speed_needle: Node3D
var rpm_needle: Node3D
var fuel_needle: Node3D
var radio_label: Label3D
var radio_screen: MeshInstance3D
var radio_knobs: Array[Node3D] = []
var fan_knob: Node3D
var temp_knob: Node3D
var fan_leds: Array[MeshInstance3D] = []
var vent_flaps: Array[Node3D] = []
var meter_label: Label3D
var meter_flag: Label3D
var cb_led: MeshInstance3D
var warn_lights := {}            # nom -> MeshInstance3D
var freshener: Node3D
var dash_light: OmniLight3D
var mist_mats: Array[ShaderMaterial] = []

var _mats := {}
var _fresh_angle := 0.0
var _fresh_vel := 0.0
var _wiper_angle := 0.0
var _wiper_phase := 0.0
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
	parent.add_child(l)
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
	var dark := mat("dark", Color(0.05, 0.05, 0.06))
	var trim := mat("trim", Color(0.07, 0.065, 0.06))
	var chrome := mat("chrome", Color(0.7, 0.72, 0.75), 0.0, false, 1.0, 0.25)
	# caisse en pièces : l'habitacle reste creux
	part(car, Vector3(0, 0.24, 0), Vector3(1.8, 0.16, 4.4), dark)                        # soubassement
	part(car, Vector3(0, 0.56, -1.56), Vector3(1.8, 0.52, 1.3), yellow)                  # compartiment moteur
	part(car, Vector3(0, 0.58, 1.83), Vector3(1.8, 0.56, 0.75), yellow)                  # coffre
	for sx in [-1.0, 1.0]:
		part(car, Vector3(sx * 0.89, 0.58, 0.15), Vector3(0.04, 0.52, 2.65), yellow)      # flancs (portes)
	# capot creusé entre deux ailes, bossage central
	part(car, Vector3(0, 0.83, -1.55), Vector3(1.4, 0.07, 1.3), yellow, Vector3(-4, 0, 0))
	for x in [-0.79, 0.79]:
		part(car, Vector3(x, 0.86, -1.55), Vector3(0.24, 0.1, 1.32), yellow, Vector3(-4, 0, 0))
	part(car, Vector3(0, 0.875, -1.5), Vector3(0.45, 0.04, 1.1), yellow, Vector3(-4, 0, 0))
	part(car, Vector3(0, 0.62, -2.21), Vector3(1.2, 0.18, 0.02), dark)                   # calandre
	part(car, Vector3(0, 0.45, -2.23), Vector3(1.82, 0.12, 0.08), chrome)               # pare-chocs
	part(car, Vector3(0, 0.45, 2.23), Vector3(1.82, 0.12, 0.08), chrome)
	part(car, Vector3(0, 0.9, -0.86), Vector3(1.72, 0.04, 0.14), dark)                   # baie d'essuie-glaces
	part(car, Vector3(0, 0.88, 1.75), Vector3(1.78, 0.08, 0.9), yellow)                  # coffre
	part(car, Vector3(0, 1.55, 0.45), Vector3(1.7, 0.04, 1.9), yellow)                   # toit
	part(car, Vector3(0, 1.52, 0.45), Vector3(1.66, 0.03, 1.86), mat("headliner", Color(0.16, 0.15, 0.14)))
	# lanterne TAXI sur le toit
	part(car, Vector3(0, 1.64, 0.35), Vector3(0.55, 0.14, 0.18), mat("taxi_sign", Color(1.0, 0.85, 0.4), 2.0))
	for x in [-0.85, 0.85]:
		part(car, Vector3(x, 1.18, -0.6), Vector3(0.07, 0.8, 0.08), trim, Vector3(30, 0, 0))     # montants avant
		part(car, Vector3(x, 1.18, 0.45), Vector3(0.06, 0.7, 0.07), trim)                         # montants milieu
		part(car, Vector3(x, 1.18, 1.35), Vector3(0.07, 0.7, 0.08), trim, Vector3(-25, 0, 0))     # montants arrière
		part(car, Vector3(x, 1.5, 0.4), Vector3(0.06, 0.05, 2.0), trim)                           # haut de portes
	# rétroviseurs extérieurs
	for sx in [-1.0, 1.0]:
		part(car, Vector3(sx * 0.93, 0.97, -0.52), Vector3(0.12, 0.04, 0.06), dark)
		part(car, Vector3(sx * 1.04, 1.0, -0.52), Vector3(0.16, 0.12, 0.1), yellow)
		part(car, Vector3(sx * 1.04, 1.0, -0.468), Vector3(0.13, 0.09, 0.004), mat("side_mirror", Color(0.25, 0.28, 0.32), 0.0, false, 1.0, 0.05))
	for wx in [-0.8, 0.8]:
		for wz in [-1.4, 1.4]:
			part(car, Vector3(wx, 0.33, wz), Vector3(0.25, 0.66, 0.66), dark)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.6, 0.7, 0.8, 0.06)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.05
	glass.metallic_specular = 0.8
	part(car, Vector3(0, 1.17, -0.6), Vector3(1.66, 0.8, 0.01), glass, Vector3(30, 0, 0))

func _build_dashboard(car: Node3D) -> void:
	var dash := mat("dash", Color(0.085, 0.08, 0.078))
	var dash_top := mat("dash_top", Color(0.13, 0.12, 0.115))
	part(car, Vector3(0, 0.8, -0.74), Vector3(1.7, 0.26, 0.42), dash)
	part(car, Vector3(0, 0.94, -0.77), Vector3(1.72, 0.035, 0.44), dash_top)            # planche (dessus)
	part(car, Vector3(0, 0.6, -0.6), Vector3(1.7, 0.18, 0.2), dash)                     # bas de planche
	part(car, Vector3(0, 0.35, 0.3), Vector3(1.7, 0.1, 3.0), mat("carpet", Color(0.06, 0.06, 0.065)))
	# boîte à gants
	part(car, Vector3(0.46, 0.79, -0.528), Vector3(0.42, 0.13, 0.01), mat("dash_line", Color(0.11, 0.105, 0.1)))
	part(car, Vector3(0.46, 0.83, -0.52), Vector3(0.08, 0.015, 0.012), mat("chrome", Color(0.7, 0.72, 0.75), 0.0, false, 1.0, 0.25))
	# aérateurs latéraux
	for x in [-0.74, 0.74]:
		_vent(car, Vector3(x, 0.86, -0.528))
	dash_light = OmniLight3D.new()
	dash_light.position = Vector3(-0.2, 1.02, -0.45)
	dash_light.light_color = Color(1.0, 0.7, 0.4)
	dash_light.light_energy = 0.14
	dash_light.omni_range = 1.4
	dash_light.light_specular = 0.0   # pas de reflet rond sur le pare-brise
	dash_light.light_volumetric_fog_energy = 0.0   # sinon halo flou dans le brouillard volumétrique
	car.add_child(dash_light)

func _vent(parent: Node3D, pos: Vector3) -> void:
	var v := node(parent, pos)
	part(v, Vector3.ZERO, Vector3(0.14, 0.065, 0.02), mat("vent_frame", Color(0.03, 0.03, 0.035)))
	for i in 4:
		var flap := node(v, Vector3(0, -0.022 + i * 0.015, 0.008))
		part(flap, Vector3.ZERO, Vector3(0.125, 0.004, 0.016), mat("vent_slat", Color(0.18, 0.18, 0.19), 0.0, false, 0.5, 0.4))
		vent_flaps.append(flap)

func _build_cluster(car: Node3D) -> void:
	var dash_top := mat("dash_top", Color(0.13, 0.12, 0.115))
	part(car, Vector3(-0.38, 1.0, -0.6), Vector3(0.52, 0.05, 0.22), dash_top)            # visière du bloc compteurs
	var cl := node(car, Vector3(-0.38, 0.935, -0.515), Vector3(-12, 0, 0))
	part(cl, Vector3.ZERO, Vector3(0.5, 0.15, 0.02), mat("cluster", Color(0.015, 0.015, 0.02)))
	var face := mat("dial_face", Color(0.09, 0.06, 0.04), 0.6)
	var tick := mat("tick", Color(1.0, 0.6, 0.25), 2.0, true)
	var needle_mat := mat("needle", Color(1.0, 0.2, 0.1), 3.0, true)
	var dials := [[-0.115, "km/h"], [0.115, "x1000"]]
	for d in dials:
		var cx: float = d[0]
		disc(cl, Vector3(cx, 0.0, 0.012), 0.066, 0.004, face, 24)
		for i in 10:
			var a := deg_to_rad(135.0 - i * 30.0)
			var p := Vector3(cx - sin(a) * 0.055, cos(a) * 0.055, 0.016)
			part(cl, p, Vector3(0.003, 0.009, 0.002), tick, Vector3(0, 0, rad_to_deg(a)))
		label(cl, Vector3(cx, -0.03, 0.016), d[1], 18, Color(1.0, 0.65, 0.3, 0.8), 0.0005)
		var pivot := node(cl, Vector3(cx, 0.0, 0.018))
		part(pivot, Vector3(0, 0.025, 0), Vector3(0.0035, 0.05, 0.002), needle_mat)
		disc(pivot, Vector3(0, 0, 0.001), 0.008, 0.003, mat("hub", Color(0.1, 0.1, 0.1)))
		if cx < 0:
			speed_needle = pivot
		else:
			rpm_needle = pivot
	# jauge d'essence au centre
	disc(cl, Vector3(0, -0.02, 0.012), 0.028, 0.004, face, 16)
	fuel_needle = node(cl, Vector3(0, -0.035, 0.018))
	part(fuel_needle, Vector3(0, 0.014, 0), Vector3(0.0025, 0.028, 0.002), needle_mat)
	label(cl, Vector3(0, 0.0, 0.016), "E  F", 16, Color(1.0, 0.65, 0.3, 0.8), 0.0005)
	# voyants
	var specs := [["oil", Color(1, 0.15, 0.1), -0.045], ["battery", Color(1, 0.15, 0.1), -0.015],
		["lights", Color(0.2, 1, 0.3), 0.015], ["heater", Color(1, 0.55, 0.1), 0.045]]
	for sp in specs:
		var led := part(cl, Vector3(sp[2], 0.058, 0.013), Vector3(0.012, 0.008, 0.002), mat("warn_" + sp[0], sp[1], 3.0, true))
		warn_lights[sp[0]] = led

func _build_steering(car: Node3D) -> void:
	var grip := mat("wheel", Color(0.05, 0.045, 0.045), 0.0, false, 0.0, 0.7)
	part(car, Vector3(-0.38, 0.84, -0.5), Vector3(0.07, 0.07, 0.2), grip, Vector3(62 - 90, 0, 0))   # colonne
	var col := node(car, Vector3(-0.38, 0.9, -0.4), Vector3(62, 0, 0))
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
	var st := node(car, Vector3(0.0, 0.79, -0.528), Vector3(-6, 0, 0))
	var body := mat("stack", Color(0.05, 0.05, 0.055))
	part(st, Vector3(0, -0.02, -0.005), Vector3(0.34, 0.3, 0.02), body)
	_vent(st, Vector3(-0.085, 0.1, 0.006))
	_vent(st, Vector3(0.085, 0.1, 0.006))
	# autoradio
	part(st, Vector3(0, 0.02, 0.008), Vector3(0.3, 0.075, 0.016), mat("radio_body", Color(0.025, 0.025, 0.03), 0.0, false, 0.4, 0.4))
	radio_screen = part(st, Vector3(0, 0.03, 0.017), Vector3(0.16, 0.036, 0.003), mat("radio_off", Color(0.02, 0.04, 0.04)))
	radio_label = label(st, Vector3(0, 0.03, 0.0195), "", 22, Color(0.45, 1.0, 0.95), 0.00042)
	for x in [-0.12, 0.12]:
		var k := node(st, Vector3(x, 0.022, 0.018))
		disc(k, Vector3.ZERO, 0.014, 0.012, mat("knob", Color(0.12, 0.12, 0.13), 0.0, false, 0.6, 0.35), 12)
		part(k, Vector3(0, 0.009, 0.007), Vector3(0.002, 0.008, 0.002), mat("knob_mark", Color(0.9, 0.9, 0.9), 1.0, true))
		radio_knobs.append(k)
	for i in 5:
		part(st, Vector3(-0.05 + i * 0.025, 0.003, 0.017), Vector3(0.018, 0.008, 0.004), mat("button", Color(0.15, 0.15, 0.16)))
	# chauffage / ventilation : température, ventilateur, répartition
	part(st, Vector3(0, -0.08, 0.008), Vector3(0.3, 0.08, 0.016), mat("radio_body", Color(0.025, 0.025, 0.03)))
	part(st, Vector3(-0.09 - 0.022, -0.08, 0.0165), Vector3(0.008, 0.008, 0.002), mat("cold", Color(0.2, 0.5, 1.0), 2.0, true))
	part(st, Vector3(-0.09 + 0.022, -0.08, 0.0165), Vector3(0.008, 0.008, 0.002), mat("hot", Color(1.0, 0.25, 0.1), 2.0, true))
	var knob_mat := mat("knob", Color(0.12, 0.12, 0.13))
	var mark := mat("knob_mark", Color(0.9, 0.9, 0.9), 1.0, true)
	for x in [-0.09, 0.0, 0.09]:
		var k := node(st, Vector3(x, -0.085, 0.018))
		disc(k, Vector3.ZERO, 0.019, 0.014, knob_mat, 14)
		part(k, Vector3(0, 0.012, 0.008), Vector3(0.003, 0.012, 0.002), mark)
		if x < -0.01:
			temp_knob = k
		elif x < 0.01:
			fan_knob = k
	for i in 3:
		var led := part(st, Vector3(-0.014 + i * 0.014, -0.052, 0.017), Vector3(0.008, 0.005, 0.002), mat("led_off", Color(0.15, 0.08, 0.03)))
		fan_leds.append(led)
	label(st, Vector3(0.09, -0.115, 0.017), "DÉGIVR.", 14, Color(0.8, 0.8, 0.8, 0.6), 0.0004)

func _build_devices(car: Node3D) -> void:
	# taximètre sur la planche
	var tm := node(car, Vector3(0.2, 0.99, -0.62), Vector3(-20, -8, 0))
	part(tm, Vector3.ZERO, Vector3(0.17, 0.06, 0.07), mat("meter_body", Color(0.03, 0.03, 0.03), 0.0, false, 0.3, 0.5))
	part(tm, Vector3(0, 0.004, 0.036), Vector3(0.12, 0.03, 0.002), mat("meter_glass", Color(0.06, 0.0, 0.0)))
	meter_label = label(tm, Vector3(0, 0.004, 0.038), "", 30, Color(1.0, 0.15, 0.1), 0.0006)
	meter_flag = label(tm, Vector3(0, 0.024, 0.038), "LIBRE", 16, Color(0.3, 1.0, 0.4), 0.00045)
	# boussole GPS
	var gps_base := node(car, Vector3(0.42, 0.975, -0.64))
	part(gps_base, Vector3(0, -0.005, 0), Vector3(0.12, 0.02, 0.12), mat("dash_top", Color(0.13, 0.12, 0.115)))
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
	var dash := mat("dash", Color(0.085, 0.08, 0.078))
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
	part(car, Vector3(0, 1.08, 1.55), Vector3(1.6, 0.03, 0.3), dash)                     # plage arrière

func _build_doors_and_roof(car: Node3D) -> void:
	var panel := mat("door_panel", Color(0.1, 0.09, 0.085))
	var insert := mat("door_insert", Color(0.18, 0.12, 0.09))
	var chrome := mat("chrome", Color(0.7, 0.72, 0.75), 0.0, false, 1.0, 0.25)
	for sx in [-1.0, 1.0]:
		for z in [-0.05, 0.9]:
			part(car, Vector3(sx * 0.865, 0.62, z), Vector3(0.04, 0.44, 0.9), panel)
			part(car, Vector3(sx * 0.845, 0.66, z), Vector3(0.01, 0.2, 0.7), insert)
			part(car, Vector3(sx * 0.82, 0.76, z + 0.05), Vector3(0.07, 0.035, 0.42), panel)       # accoudoir
			part(car, Vector3(sx * 0.838, 0.85, z - 0.3), Vector3(0.012, 0.03, 0.09), chrome)       # poignée
			var crank := disc(car, Vector3(sx * 0.84, 0.66, z - 0.2), 0.02, 0.01, chrome, 8)       # lève-vitre
			crank.rotation_degrees = Vector3(0, 0, 90)
	# pare-soleil, plafonnier
	for x in [-0.38, 0.38]:
		part(car, Vector3(x, 1.475, -0.36), Vector3(0.36, 0.022, 0.16), mat("visor", Color(0.2, 0.19, 0.18)), Vector3(8, 0, 0))
	part(car, Vector3(0, 1.495, 0.25), Vector3(0.18, 0.015, 0.09), mat("dome_lens", Color(1.0, 0.9, 0.7), 0.6))
	var dome := OmniLight3D.new()     # plafonnier, juste assez pour deviner le passager
	dome.position = Vector3(0.1, 1.45, 0.7)
	dome.light_color = Color(1.0, 0.8, 0.6)
	dome.light_energy = 0.18
	dome.omni_range = 1.6
	dome.light_specular = 0.0
	dome.light_volumetric_fog_energy = 0.0
	car.add_child(dome)

func _build_wipers(car: Node3D) -> void:
	for x in [-0.7, 0.05]:
		var pivot := node(car, Vector3(x, 0.96, -0.74), Vector3(30, 0, 0))
		var holder := node(pivot, Vector3.ZERO)
		part(holder, Vector3(0.3, 0, 0), Vector3(0.6, 0.02, 0.02), mat("dark", Color.BLACK))
		part(holder, Vector3(0.32, 0, 0.012), Vector3(0.55, 0.01, 0.012), mat("rubber", Color(0.02, 0.02, 0.02)))
		wipers.append(holder)

## Buée intérieure : pare-brise et vitres avant.
func build_mist(car: Node3D, noise_tex: Texture2D) -> void:
	_mist_quad(car, Vector3(0, 1.17, -0.6), Vector3(30, 0, 0), Vector2(1.64, 0.78), noise_tex, Vector3(0, 0, 0.014))
	for sx in [-1.0, 1.0]:
		_mist_quad(car, Vector3(sx * 0.855, 1.19, -0.03), Vector3(0, 90, 0), Vector2(0.9, 0.6), noise_tex, Vector3.ZERO)
		_mist_quad(car, Vector3(sx * 0.855, 1.19, 0.9), Vector3(0, 90, 0), Vector2(0.85, 0.6), noise_tex, Vector3.ZERO)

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
func update(delta: float, s: Dictionary) -> void:
	_time += delta
	var engine_on: bool = s.engine_on
	wheel.rotation.y = -s.steer * 2.4
	# essuie-glaces
	if s.wipers_on and engine_on:
		_wiper_phase += delta * 2.4
		_wiper_angle = (0.5 - 0.5 * cos(_wiper_phase)) * 1.6
	else:
		_wiper_angle = move_toward(_wiper_angle, 0.0, delta * 2.0)
		_wiper_phase = 0.0
	for w in wipers:
		w.rotation.z = _wiper_angle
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
	dash_light.visible = engine_on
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
	for i in fan_leds.size():
		fan_leds[i].material_override = mat("led_on", Color(1.0, 0.5, 0.1), 4.0, true) if heat > i else mat("led_off", Color(0.15, 0.08, 0.03))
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
