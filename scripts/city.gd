extends RefCounted
## Quartier pavillonnaire low poly : pavillons enneigés, jardins, haies, sapins, lampadaires orange.

const BLOCKS := 7
const BLOCK := 40.0
const STREET := 12.0
const PITCH := BLOCK + STREET          # 52 m d'un centre de rue à l'autre
const ROAD_HALF := STREET * 0.5
const ADDRESS_OFFSET := 23.0           # du centre du bloc vers la voie, côté trottoir
const DEPOT := "Dépôt Central"
const CEMETERY := Vector2i(6, 3)

## nom -> [bloc x, bloc z, côté]  (n = -z, s = +z, e = +x, w = -x)
const ADDRESS_TABLE := {
	"Dépôt Central": [0, 0, "s"],
	"4, allée des Bouleaux": [5, 1, "w"],
	"Clinique Saint-Gall": [2, 5, "n"],
	"Café Lumen": [4, 4, "e"],
	"Halte du Nord": [6, 0, "n"],
	"École Jules-Ferry": [1, 3, "e"],
	"Impasse des Saules": [6, 6, "s"],
	"Pharmacie de garde": [2, 1, "e"],
	"Pont Gris": [0, 6, "w"],
	"9, rue des Tilleuls": [5, 5, "w"],
	"Motel Borealis": [3, 2, "n"],
	"Église Sainte-Claire": [4, 0, "s"],
	"Bar L'Ours Blanc": [1, 5, "e"],
	"Cimetière Est": [6, 3, "w"],
}

## Ce qui se trouve sur la parcelle de chaque adresse.
const LANDMARK := {
	"Dépôt Central": "depot", "4, allée des Bouleaux": "house", "Clinique Saint-Gall": "clinic",
	"Café Lumen": "shop", "Halte du Nord": "station", "École Jules-Ferry": "school",
	"Impasse des Saules": "empty", "Pharmacie de garde": "pharmacy", "Pont Gris": "bridge",
	"9, rue des Tilleuls": "house", "Motel Borealis": "shop", "Église Sainte-Claire": "church",
	"Bar L'Ours Blanc": "shop", "Cimetière Est": "cemetery",
}

const SIDE_DIR := {"n": Vector3(0, 0, -1), "s": Vector3(0, 0, 1), "e": Vector3(1, 0, 0), "w": Vector3(-1, 0, 0)}

var lamps: Array[SpotLight3D] = []
var rng := RandomNumberGenerator.new()
var _mats := {}

static func block_center(bx: int, bz: int) -> Vector3:
	return Vector3(bx * PITCH + PITCH * 0.5, 0.0, bz * PITCH + PITCH * 0.5)

static func is_on_road(pos: Vector3) -> bool:
	var mx := fposmod(pos.x, PITCH)
	var mz := fposmod(pos.z, PITCH)
	return minf(mx, PITCH - mx) <= ROAD_HALF or minf(mz, PITCH - mz) <= ROAD_HALF

static func city_size() -> float:
	return BLOCKS * PITCH

func get_addresses() -> Dictionary:
	var out := {}
	for n in ADDRESS_TABLE:
		var e: Array = ADDRESS_TABLE[n]
		out[n] = block_center(e[0], e[1]) + SIDE_DIR[e[2]] * ADDRESS_OFFSET
	return out

## Point sur le trottoir, devant l'adresse (pour faire attendre un client).
func sidewalk_point(name: String) -> Vector3:
	var e: Array = ADDRESS_TABLE[name]
	return block_center(e[0], e[1]) + SIDE_DIR[e[2]] * 18.5 + Vector3(0, 0.15, 0)

## Direction de la rue devant l'adresse (pour orienter la voiture au départ).
func side_dir(name: String) -> Vector3:
	return SIDE_DIR[ADDRESS_TABLE[name][2]]

func build(parent: Node3D) -> void:
	rng.seed = 1337
	_build_ground(parent)
	var address_at := {}      # Vector3i(bx, bz, côté) -> nom
	for n in ADDRESS_TABLE:
		var e: Array = ADDRESS_TABLE[n]
		address_at[_side_key(e[0], e[1], e[2])] = n
	var lit: Array[Transform3D] = []
	var dark: Array[Transform3D] = []
	for bx in BLOCKS:
		for bz in BLOCKS:
			var b := Vector2i(bx, bz)
			var c := block_center(bx, bz)
			_box(parent, c + Vector3(0, 0.075, 0), Vector3(BLOCK, 0.15, BLOCK), _mat("snow"), false)
			if b == CEMETERY:
				_build_cemetery(parent, c)
			else:
				_build_houses(parent, bx, bz, address_at, lit, dark)
			for side in ["n", "s", "e", "w"]:
				_build_lamp(parent, c, side)
				if not address_at.has(_side_key(bx, bz, side)) and rng.randf() < 0.2:
					_build_parked_car(parent, c, side)
	_build_window_multimesh(parent, lit, "window")
	_build_window_multimesh(parent, dark, "window_dark")
	for n in ADDRESS_TABLE:
		_build_sign(parent, n)
	_build_bounds(parent)

static func _side_key(bx: int, bz: int, side: String) -> Vector3i:
	return Vector3i(bx, bz, "nsew".find(side))

# ---------------------------------------------------------------- matériaux

func _mat(key: String) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.roughness = 1.0
	match key:
		"snow": m.albedo_color = Color(0.93, 0.95, 0.98)
		"road": m.albedo_color = Color(0.82, 0.84, 0.88)      # neige tassée, à peine plus grise
		"track": m.albedo_color = Color(0.5, 0.52, 0.56)     # traces de pneus
		"pole": m.albedo_color = Color(0.12, 0.12, 0.13)
		"stone": m.albedo_color = Color(0.35, 0.36, 0.38)
		"bark": m.albedo_color = Color(0.1, 0.08, 0.07)
		"lamp":
			m.albedo_color = Color(1.0, 0.7, 0.35)
			m.emission_enabled = true
			m.emission = Color(1.0, 0.62, 0.25)
			m.emission_energy_multiplier = 4.0
		"window":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_color = Color(1.0, 0.78, 0.45)
		"window_dark":
			m.albedo_color = Color(0.05, 0.06, 0.09)
			m.roughness = 0.2
		"roof": m.albedo_color = Color(0.8, 0.82, 0.88)
		"roof_edge": m.albedo_color = Color(0.25, 0.16, 0.13)
		"door": m.albedo_color = Color(0.2, 0.12, 0.08)
		"garage_door": m.albedo_color = Color(0.45, 0.45, 0.47)
		"hedge": m.albedo_color = Color(0.2, 0.28, 0.22)
		"pine": m.albedo_color = Color(0.16, 0.25, 0.2)
		"pine_snow": m.albedo_color = Color(0.9, 0.93, 0.96)
		"water": m.albedo_color = Color(0.02, 0.03, 0.05); m.roughness = 0.1
		"porch":
			m.albedo_color = Color(1.0, 0.6, 0.25)
			m.emission_enabled = true
			m.emission = Color(1.0, 0.55, 0.2)
			m.emission_energy_multiplier = 6.0
		"cross_red":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_color = Color(1.0, 0.15, 0.1)
		"cross_green":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_color = Color(0.2, 1.0, 0.35)
		_:
			if key.begins_with("wall"):
				# crépis de pavillons, teintes passées
				var palette := [Color(0.62, 0.56, 0.47), Color(0.5, 0.52, 0.55), Color(0.45, 0.5, 0.58),
					Color(0.6, 0.48, 0.36), Color(0.55, 0.3, 0.25), Color(0.68, 0.66, 0.6)]
				m.albedo_color = palette[int(key.substr(4)) % palette.size()]
			elif key.begins_with("car"):
				var cars := [Color(0.35, 0.05, 0.05), Color(0.1, 0.15, 0.3), Color(0.15, 0.15, 0.15), Color(0.3, 0.3, 0.32)]
				m.albedo_color = cars[int(key.substr(3)) % cars.size()]
	_mats[key] = m
	return m

func _box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material, collide: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	if collide:
		var body := StaticBody3D.new()
		body.position = pos
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		body.add_child(cs)
		parent.add_child(body)
		mi.position = Vector3.ZERO
		body.add_child(mi)
	else:
		parent.add_child(mi)
	return mi

# ---------------------------------------------------------------- sol et rues

func _build_ground(parent: Node3D) -> void:
	var size := city_size() + 200.0
	var center := Vector3(city_size() * 0.5, 0, city_size() * 0.5)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(size, size)
	mi.mesh = pm
	mi.material_override = _mat("road")
	mi.position = center
	parent.add_child(mi)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = WorldBoundaryShape3D.new()
	body.add_child(cs)
	parent.add_child(body)
	# traces de pneus sombres dans la neige tassée
	var length := city_size() + STREET
	for k in BLOCKS + 1:
		var line := k * PITCH
		for off in [-3.2, -1.6, 1.6, 3.2]:
			_box(parent, Vector3(line + off, 0.01, city_size() * 0.5), Vector3(0.5, 0.02, length), _mat("track"), false)
			_box(parent, Vector3(city_size() * 0.5, 0.012, line + off), Vector3(length, 0.02, 0.5), _mat("track"), false)

func _build_bounds(parent: Node3D) -> void:
	var s := city_size()
	var h := 30.0
	for data in [[Vector3(s * 0.5, h * 0.5, -ROAD_HALF - 1), Vector3(s + 20, h, 2)],
			[Vector3(s * 0.5, h * 0.5, s + ROAD_HALF + 1), Vector3(s + 20, h, 2)],
			[Vector3(-ROAD_HALF - 1, h * 0.5, s * 0.5), Vector3(2, h, s + 20)],
			[Vector3(s + ROAD_HALF + 1, h * 0.5, s * 0.5), Vector3(2, h, s + 20)]]:
		var body := StaticBody3D.new()
		body.position = data[0]
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = data[1]
		cs.shape = sh
		body.add_child(cs)
		parent.add_child(body)
	# murs de neige visibles en bordure
	for data in [[Vector3(s * 0.5, 1.5, -ROAD_HALF - 2), Vector3(s + 24, 3, 2)],
			[Vector3(s * 0.5, 1.5, s + ROAD_HALF + 2), Vector3(s + 24, 3, 2)],
			[Vector3(-ROAD_HALF - 2, 1.5, s * 0.5), Vector3(2, 3, s + 24)],
			[Vector3(s + ROAD_HALF + 2, 1.5, s * 0.5), Vector3(2, 3, s + 24)]]:
		_box(parent, data[0], data[1], _mat("snow"), false)

# ---------------------------------------------------------------- pavillons

## 8 parcelles par bloc : 3 côté nord, 3 côté sud, 1 à l'est, 1 à l'ouest. Chaque maison regarde sa rue.
func _build_houses(parent: Node3D, bx: int, bz: int, address_at: Dictionary,
		lit: Array[Transform3D], dark: Array[Transform3D]) -> void:
	var c := block_center(bx, bz)
	var lots := [["n", -13.3], ["n", 0.0], ["n", 13.3], ["s", -13.3], ["s", 0.0], ["s", 13.3], ["e", 0.0], ["w", 0.0]]
	for lot in lots:
		var side: String = lot[0]
		var dir: Vector3 = SIDE_DIR[side]
		var tangent := Vector3(-dir.z, 0, dir.x)
		var lot_origin: Vector3 = c + dir * BLOCK * 0.5 + tangent * float(lot[1])   # milieu du bord de la parcelle, côté rue
		var basis := Basis.looking_at(-dir, Vector3.UP)                              # +Z local = vers la rue
		var key := _side_key(bx, bz, side)
		var kind := "house"
		if lot[1] == 0.0 and address_at.has(key):
			kind = LANDMARK[address_at[key]]
		var frame := Transform3D(basis, lot_origin)
		match kind:
			"house": _house(parent, frame, 12.5, lit, dark, address_at.has(key) and lot[1] == 0.0)
			"empty": _empty_lot(parent, frame)
			"bridge": _bridge(parent, frame)
			_: _landmark(parent, frame, kind, lit, dark)

## Place une boîte dans le repère d'une parcelle (x = le long de la rue, z = vers la rue, origine au bord du trottoir).
func _lbox(parent: Node3D, frame: Transform3D, local: Vector3, size: Vector3, mat: Material, collide := false, rot_y := 0.0) -> MeshInstance3D:
	var mi := _box(parent, frame * local, size, mat, collide)
	var target: Node3D = mi.get_parent() if collide else mi
	target.transform = Transform3D(frame.basis * Basis(Vector3.UP, rot_y), frame * local)
	return mi

func _house(parent: Node3D, frame: Transform3D, lot_w: float, lit: Array[Transform3D], dark: Array[Transform3D], porch_on: bool) -> void:
	var w := rng.randf_range(7.0, 9.0)
	var d := rng.randf_range(6.5, 8.0)
	var floors := 1 if rng.randf() < 0.45 else 2
	var h := 3.0 * floors
	var rh := rng.randf_range(2.2, 3.2)
	var shift := rng.randf_range(-1.0, 1.0)
	var front := -6.0                      # façade à 6 m du trottoir
	var cz := front - d * 0.5
	var wall := _mat("wall%d" % rng.randi_range(0, 5))
	_lbox(parent, frame, Vector3(shift, h * 0.5, cz), Vector3(w, h, d), wall, true)
	# toit à deux pans enneigé, faîtage parallèle à la rue
	var roof := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = Vector3(d + 0.9, rh, w + 0.7)
	roof.mesh = pm
	roof.material_override = _mat("roof")
	roof.transform = frame * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(shift, h + rh * 0.5, cz))
	parent.add_child(roof)
	_lbox(parent, frame, Vector3(shift, h + 0.05, cz), Vector3(w + 0.7, 0.12, d + 0.9), _mat("roof_edge"))
	_lbox(parent, frame, Vector3(shift + w * 0.25, h + rh * 0.75, cz - d * 0.15), Vector3(0.6, 1.6, 0.6), _mat("roof_edge"))
	# porte, lampe de porche
	var door_x := shift + rng.randf_range(-w * 0.25, w * 0.25)
	_lbox(parent, frame, Vector3(door_x, 1.05, front + 0.04), Vector3(1.0, 2.1, 0.08), _mat("door"))
	if porch_on or rng.randf() < 0.35:
		_lbox(parent, frame, Vector3(door_x + 0.8, 2.3, front + 0.1), Vector3(0.2, 0.3, 0.2), _mat("porch"))
		var porch := OmniLight3D.new()
		porch.position = frame * Vector3(door_x + 0.8, 2.1, front + 0.7)
		porch.light_color = Color(1.0, 0.6, 0.3)
		porch.light_energy = 1.6
		porch.omni_range = 5.5
		porch.light_volumetric_fog_energy = 0.5
		porch.distance_fade_enabled = true
		porch.distance_fade_begin = 70.0
		porch.distance_fade_length = 15.0
		parent.add_child(porch)
	# fenêtres de façade et de pignon (quelques-unes allumées)
	for f in floors:
		var y := 1.6 + f * 3.0
		for wx in [-w * 0.32, w * 0.32, 0.0]:
			if f == 0 and absf(shift + wx - door_x) < 1.3:
				continue
			_window(frame, Vector3(shift + wx, y, front + 0.03), 0.0, lit, dark, 0.15)
		for sx in [-1.0, 1.0]:
			_window(frame, Vector3(shift + sx * (w * 0.5 + 0.03), y, cz), sx * PI * 0.5, lit, dark, 0.1)
	# garage
	var garage_side := 0.0
	if w < 8.2 and rng.randf() < 0.55:
		garage_side = 1.0 if shift < 0.0 else -1.0
		var gx := shift + garage_side * (w * 0.5 + 1.8)
		_lbox(parent, frame, Vector3(gx, 1.4, front - 3.0), Vector3(3.6, 2.8, 6.0), wall, true)
		_lbox(parent, frame, Vector3(gx, 2.88, front - 3.0), Vector3(3.8, 0.18, 6.2), _mat("snow"))
		_lbox(parent, frame, Vector3(gx, 1.1, front + 0.03), Vector3(2.8, 2.2, 0.08), _mat("garage_door"))
	# haie basse en bordure de jardin, ouverte devant l'allée
	var gap := door_x if garage_side == 0.0 else shift + garage_side * (w * 0.5 + 1.8)
	var half := lot_w * 0.5 - 0.3
	for seg in [[-half, gap - 1.6], [gap + 1.6, half]]:
		var a: float = seg[0]
		var b: float = seg[1]
		if b - a > 0.5:
			_lbox(parent, frame, Vector3((a + b) * 0.5, 0.55, -0.6), Vector3(b - a, 1.1, 0.7), _mat("hedge"), true)
			_lbox(parent, frame, Vector3((a + b) * 0.5, 1.13, -0.6), Vector3(b - a + 0.05, 0.08, 0.75), _mat("snow"))
	# boîte aux lettres
	_lbox(parent, frame, Vector3(gap + 1.2, 0.5, -0.3), Vector3(0.08, 1.0, 0.08), _mat("pole"))
	_lbox(parent, frame, Vector3(gap + 1.2, 1.05, -0.3), Vector3(0.35, 0.25, 0.45), _mat("car%d" % rng.randi_range(0, 3)))
	# sapin dans le jardin
	if rng.randf() < 0.65:
		var tx := (half - 1.6) * (1.0 if rng.randf() < 0.5 else -1.0)
		if absf(tx - gap) > 2.5:
			_pine(parent, frame * Vector3(tx, 0, -3.0), rng.randf_range(3.5, 6.5))

func _window(frame: Transform3D, local: Vector3, rot_y: float, lit: Array[Transform3D], dark: Array[Transform3D], lit_chance: float) -> void:
	var t := frame * Transform3D(Basis(Vector3.UP, rot_y), local)
	if rng.randf() < lit_chance:
		lit.append(t)
	else:
		dark.append(t)

func _pine(parent: Node3D, base: Vector3, height: float) -> void:
	_box(parent, base + Vector3(0, 0.6, 0), Vector3(0.3, 1.2, 0.3), _mat("bark"), true)
	for i in 3:
		var cone := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.0
		cm.bottom_radius = height * (0.32 - i * 0.07)
		cm.height = height * 0.45
		cm.radial_segments = 7
		cm.rings = 1
		cone.mesh = cm
		cone.material_override = _mat("pine_snow" if i == 2 else "pine")
		cone.position = base + Vector3(0, 1.0 + i * height * 0.22 + cm.height * 0.5, 0)
		parent.add_child(cone)

func _build_window_multimesh(parent: Node3D, windows: Array[Transform3D], mat_key: String) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var q := QuadMesh.new()
	q.size = Vector2(1.1, 1.3)
	mm.mesh = q
	mm.instance_count = windows.size()
	for i in windows.size():
		mm.set_instance_transform(i, windows[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _mat(mat_key)
	parent.add_child(mmi)

## Impasse des Saules : une parcelle vide entre deux pavillons. Juste des arbres morts.
func _empty_lot(parent: Node3D, frame: Transform3D) -> void:
	for i in 3:
		var p := frame * Vector3(rng.randf_range(-4.5, 4.5), 0, rng.randf_range(-12.0, -3.0))
		_box(parent, p + Vector3(0, 2.5, 0), Vector3(0.35, 5, 0.35), _mat("bark"), true)
		_box(parent, p + Vector3(0.7, 4.2, 0), Vector3(1.6, 0.18, 0.18), _mat("bark"), false)
		_box(parent, p + Vector3(-0.5, 3.4, 0.3), Vector3(1.1, 0.16, 0.16), _mat("bark"), false)
	# une vieille boîte aux lettres, seule
	_lbox(parent, frame, Vector3(1.5, 0.5, -0.3), Vector3(0.08, 1.0, 0.08), _mat("pole"))
	_lbox(parent, frame, Vector3(1.5, 1.05, -0.3), Vector3(0.35, 0.25, 0.45), _mat("car0"), false, 0.15)

## Pont Gris : un parapet de pierre au-dessus d'un ruisseau noir.
func _bridge(parent: Node3D, frame: Transform3D) -> void:
	_lbox(parent, frame, Vector3(0, 0.05, -7.0), Vector3(12.0, 0.1, 12.0), _mat("water"))
	for x in [-6.0, 6.0]:
		_lbox(parent, frame, Vector3(x, 0.6, -7.0), Vector3(0.6, 1.2, 12.0), _mat("stone"), true)
	_lbox(parent, frame, Vector3(0, 0.6, -0.8), Vector3(12.0, 1.2, 0.6), _mat("stone"), true)

## Petits bâtiments de quartier : commerces, clinique, école, église, dépôt, halte.
func _landmark(parent: Node3D, frame: Transform3D, kind: String, lit: Array[Transform3D], dark: Array[Transform3D]) -> void:
	var front := -4.0
	match kind:
		"church":
			_lbox(parent, frame, Vector3(0, 3.5, front - 7.0), Vector3(8.0, 7.0, 14.0), _mat("stone"), true)
			var roof := MeshInstance3D.new()
			var pm := PrismMesh.new()
			pm.size = Vector3(8.8, 3.5, 14.4)
			roof.mesh = pm
			roof.material_override = _mat("roof")
			roof.transform = frame * Transform3D(Basis.IDENTITY, Vector3(0, 8.75, front - 7.0))
			parent.add_child(roof)
			_lbox(parent, frame, Vector3(0, 7.0, front - 0.5), Vector3(3.2, 14.0, 3.2), _mat("stone"), true)
			var spire := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.0
			cm.bottom_radius = 2.3
			cm.height = 6.0
			cm.radial_segments = 4
			spire.mesh = cm
			spire.material_override = _mat("roof")
			spire.transform = frame * Transform3D(Basis(Vector3.UP, PI * 0.25), Vector3(0, 17.0, front - 0.5))
			parent.add_child(spire)
			_lbox(parent, frame, Vector3(0, 1.5, front + 1.12), Vector3(1.6, 3.0, 0.1), _mat("door"))
		"school":
			_lbox(parent, frame, Vector3(0, 2.2, front - 4.5), Vector3(12.0, 4.4, 9.0), _mat("wall1"), true)
			_lbox(parent, frame, Vector3(0, 4.5, front - 4.5), Vector3(12.4, 0.2, 9.4), _mat("snow"))
			for x in [-4.5, -1.5, 1.5, 4.5]:
				_window(frame, Vector3(x, 2.4, front + 0.03), 0.0, lit, dark, 0.0)
			_lbox(parent, frame, Vector3(0, 1.1, front + 0.04), Vector3(1.8, 2.2, 0.08), _mat("door"))
		"station":
			_lbox(parent, frame, Vector3(0, 0.4, front - 4.0), Vector3(12.0, 0.8, 5.0), _mat("stone"), true)
			for x in [-5.0, 5.0]:
				_lbox(parent, frame, Vector3(x, 2.0, front - 4.0), Vector3(0.2, 2.4, 0.2), _mat("pole"))
			_lbox(parent, frame, Vector3(0, 3.3, front - 4.0), Vector3(12.0, 0.2, 4.0), _mat("snow"))
			_lbox(parent, frame, Vector3(0, 0.2, front - 9.0), Vector3(12.0, 0.15, 0.3), _mat("pole"))
			_lbox(parent, frame, Vector3(0, 0.2, front - 10.5), Vector3(12.0, 0.15, 0.3), _mat("pole"))
		"depot":
			_lbox(parent, frame, Vector3(0, 2.6, front - 6.0), Vector3(12.0, 5.2, 12.0), _mat("wall4"), true)
			_lbox(parent, frame, Vector3(0, 5.3, front - 6.0), Vector3(12.4, 0.2, 12.4), _mat("snow"))
			_lbox(parent, frame, Vector3(-2.8, 1.8, front + 0.04), Vector3(4.2, 3.6, 0.08), _mat("garage_door"))
			_lbox(parent, frame, Vector3(2.8, 1.8, front + 0.04), Vector3(4.2, 3.6, 0.08), _mat("garage_door"))
			_lbox(parent, frame, Vector3(0, 4.3, front + 0.1), Vector3(0.3, 0.3, 0.3), _mat("porch"))
		_:   # commerce, clinique, pharmacie
			var wall := _mat("wall5") if kind == "clinic" else _mat("wall%d" % rng.randi_range(0, 3))
			_lbox(parent, frame, Vector3(0, 2.3, front - 4.0), Vector3(10.0, 4.6, 8.0), wall, true)
			_lbox(parent, frame, Vector3(0, 4.7, front - 4.0), Vector3(10.4, 0.2, 8.4), _mat("snow"))
			_lbox(parent, frame, Vector3(-2.0, 1.5, front + 0.03), Vector3(4.5, 2.0, 0.06), _mat("window" if rng.randf() < 0.6 else "window_dark"))
			_lbox(parent, frame, Vector3(2.5, 1.1, front + 0.04), Vector3(1.2, 2.2, 0.08), _mat("door"))
			if kind == "clinic" or kind == "pharmacy":
				var cross := _mat("cross_red" if kind == "clinic" else "cross_green")
				_lbox(parent, frame, Vector3(3.5, 3.6, front + 0.15), Vector3(1.0, 0.3, 0.1), cross)
				_lbox(parent, frame, Vector3(3.5, 3.6, front + 0.15), Vector3(0.3, 1.0, 0.1), cross)

func _build_cemetery(parent: Node3D, c: Vector3) -> void:
	for side in [Vector3(0, 0, 19), Vector3(0, 0, -19)]:
		_box(parent, c + side + Vector3(0, 0.6, 0), Vector3(38, 1.2, 0.5), _mat("stone"), true)
	for side in [Vector3(19, 0, 0)]:
		_box(parent, c + side + Vector3(0, 0.6, 0), Vector3(0.5, 1.2, 38), _mat("stone"), true)
	_box(parent, c + Vector3(-19, 0.6, -11), Vector3(0.5, 1.2, 16), _mat("stone"), true)
	_box(parent, c + Vector3(-19, 0.6, 11), Vector3(0.5, 1.2, 16), _mat("stone"), true)
	for ix in 6:
		for iz in 6:
			var p := c + Vector3(-12 + ix * 5, 0, -12 + iz * 5) + Vector3(rng.randf_range(-0.5, 0.5), 0, 0)
			var tomb := _box(parent, p + Vector3(0, 0.55, 0), Vector3(0.8, 1.1, 0.2), _mat("stone"), false)
			tomb.rotation.z = rng.randf_range(-0.12, 0.12)
			if rng.randf() < 0.3:
				_box(parent, p + Vector3(0, 1.4, 0), Vector3(0.12, 0.9, 0.12), _mat("stone"), false)
				_box(parent, p + Vector3(0, 1.6, 0), Vector3(0.55, 0.12, 0.12), _mat("stone"), false)

func _build_parked_car(parent: Node3D, c: Vector3, side: String) -> void:
	var dir: Vector3 = SIDE_DIR[side]
	var along := Vector3(dir.z, 0, dir.x) * rng.randf_range(-14, 14)
	var p := c + dir * 21.6 + along
	var long_x := side == "n" or side == "s"
	var body := Vector3(4.2, 0.8, 1.8) if long_x else Vector3(1.8, 0.8, 4.2)
	var cab := Vector3(2.2, 0.6, 1.6) if long_x else Vector3(1.6, 0.6, 2.2)
	_box(parent, p + Vector3(0, 0.6, 0), body, _mat("car%d" % rng.randi_range(0, 3)), true)
	_box(parent, p + Vector3(0, 1.3, 0), cab, _mat("pole"), false)
	_box(parent, p + Vector3(0, 1.65, 0), cab + Vector3(0.1, -0.5, 0.1), _mat("snow"), false)

# ---------------------------------------------------------------- lampadaires & enseignes

func _build_lamp(parent: Node3D, c: Vector3, side: String) -> void:
	var dir: Vector3 = SIDE_DIR[side]
	var base := c + dir * 19.0 + Vector3(dir.z, 0, dir.x) * 6.0
	_box(parent, base + Vector3(0, 3.5, 0), Vector3(0.18, 7.0, 0.18), _mat("pole"), true)
	_box(parent, base + dir * 1.0 + Vector3(0, 7.0, 0), (Vector3(0.12, 0.12, 0.12) + dir.abs() * 2.0), _mat("pole"), false)
	var head := base + dir * 2.0 + Vector3(0, 6.85, 0)
	_box(parent, head, Vector3(0.6, 0.2, 0.6), _mat("lamp"), false)
	var light := SpotLight3D.new()
	light.position = head + Vector3(0, -0.2, 0)
	light.rotation_degrees = Vector3(-90, 0, 0)
	light.light_color = Color(1.0, 0.66, 0.3)
	light.light_energy = 6.0
	light.spot_range = 13.0
	light.spot_angle = 52.0
	light.spot_attenuation = 0.8
	light.light_volumetric_fog_energy = 2.0
	light.distance_fade_enabled = true
	light.distance_fade_begin = 110.0
	light.distance_fade_length = 20.0
	parent.add_child(light)
	lamps.append(light)

func _build_sign(parent: Node3D, name: String) -> void:
	var e: Array = ADDRESS_TABLE[name]
	var dir: Vector3 = SIDE_DIR[e[2]]
	var label := Label3D.new()
	label.text = name
	label.font_size = 64
	label.pixel_size = 0.012
	label.outline_size = 12
	label.modulate = Color(0.75, 0.9, 1.0) if name != DEPOT else Color(1.0, 0.85, 0.2)
	label.outline_modulate = Color(0, 0, 0, 1)
	label.position = block_center(e[0], e[1]) + dir * 20.3 + Vector3(0, 4.0, 0)
	label.basis = Basis.looking_at(-dir, Vector3.UP)
	parent.add_child(label)
