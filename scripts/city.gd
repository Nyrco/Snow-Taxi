extends RefCounted
## Ville procédurale low poly : grille de blocs, rues enneigées, lampadaires orange.

const BLOCKS := 7
const BLOCK := 40.0
const STREET := 12.0
const PITCH := BLOCK + STREET          # 52 m d'un centre de rue à l'autre
const ROAD_HALF := STREET * 0.5
const ADDRESS_OFFSET := 23.0           # du centre du bloc vers la voie, côté trottoir
const DEPOT := "Dépôt Central"
const EMPTY_LOT := Vector2i(6, 6)
const CEMETERY := Vector2i(6, 3)

## nom -> [bloc x, bloc z, côté]  (n = -z, s = +z, e = +x, w = -x)
const ADDRESS_TABLE := {
	"Dépôt Central": [0, 0, "s"],
	"Rue du Port 4": [5, 1, "w"],
	"Hôpital Saint-Gall": [2, 5, "n"],
	"Café Lumen": [4, 4, "e"],
	"Gare du Nord": [6, 0, "n"],
	"École Jules-Ferry": [1, 3, "e"],
	"Impasse des Saules": [6, 6, "s"],
	"Pharmacie de garde": [2, 1, "e"],
	"Pont Gris": [0, 6, "w"],
	"Rue des Tilleuls 9": [5, 5, "w"],
	"Hôtel Borealis": [3, 2, "n"],
	"Église Sainte-Claire": [4, 0, "s"],
	"Bar L'Ours Blanc": [1, 5, "e"],
	"Cimetière Est": [6, 3, "w"],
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
	var address_sides := {}
	for n in ADDRESS_TABLE:
		var e: Array = ADDRESS_TABLE[n]
		address_sides[Vector2i(e[0], e[1])] = address_sides.get(Vector2i(e[0], e[1]), []) + [e[2]]
	var windows: Array[Transform3D] = []
	for bx in BLOCKS:
		for bz in BLOCKS:
			var b := Vector2i(bx, bz)
			var c := block_center(bx, bz)
			_box(parent, c + Vector3(0, 0.075, 0), Vector3(BLOCK, 0.15, BLOCK), _mat("snow"), false)
			if b == EMPTY_LOT:
				_build_empty_lot(parent, c)
			elif b == CEMETERY:
				_build_cemetery(parent, c)
			else:
				_build_buildings(parent, c, windows)
			for side in ["n", "s", "e", "w"]:
				if b == EMPTY_LOT and side != "s":
					continue
				_build_lamp(parent, c, side)
				if not address_sides.get(b, []).has(side) and rng.randf() < 0.25:
					_build_parked_car(parent, c, side)
	_build_windows(parent, windows)
	for n in ADDRESS_TABLE:
		_build_sign(parent, n)
	_build_bounds(parent)

# ---------------------------------------------------------------- matériaux

func _mat(key: String) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.roughness = 1.0
	match key:
		"snow": m.albedo_color = Color(0.82, 0.85, 0.9)
		"road": m.albedo_color = Color(0.42, 0.44, 0.48)
		"track": m.albedo_color = Color(0.22, 0.23, 0.26)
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
		_:
			if key.begins_with("wall"):
				var palette := [Color(0.22, 0.2, 0.22), Color(0.18, 0.2, 0.25), Color(0.28, 0.22, 0.18),
					Color(0.2, 0.23, 0.2), Color(0.3, 0.29, 0.3)]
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

# ---------------------------------------------------------------- bâtiments

func _build_buildings(parent: Node3D, c: Vector3, windows: Array[Transform3D]) -> void:
	var lots := [Vector3(-10, 0, -10), Vector3(10, 0, -10), Vector3(-10, 0, 10), Vector3(10, 0, 10)]
	if rng.randf() < 0.3:
		lots = [Vector3(0, 0, 0)]
	for lot in lots:
		var big: bool = lots.size() == 1
		var w := rng.randf_range(26.0, 32.0) if big else rng.randf_range(12.0, 16.5)
		var d := rng.randf_range(26.0, 32.0) if big else rng.randf_range(12.0, 16.5)
		var h := rng.randf_range(7.0, 30.0)
		var pos: Vector3 = c + lot + Vector3(0, h * 0.5, 0)
		_box(parent, pos, Vector3(w, h, d), _mat("wall%d" % rng.randi_range(0, 4)), true)
		_box(parent, pos + Vector3(0, h * 0.5 + 0.15, 0), Vector3(w + 0.3, 0.3, d + 0.3), _mat("snow"), false)
		_collect_windows(pos, Vector3(w, h, d), windows)

func _collect_windows(pos: Vector3, size: Vector3, windows: Array[Transform3D]) -> void:
	var floors := int(size.y / 3.5)
	for face in 4:
		var normal: Vector3 = [Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(-1, 0, 0)][face]
		var width: float = size.x if face < 2 else size.z
		var depth: float = size.z if face < 2 else size.x
		var tangent := Vector3(normal.z, 0, -normal.x)
		var cols := int(width / 3.0)
		var basis := Basis.looking_at(-normal, Vector3.UP)
		for f in range(1, floors):
			for col in cols:
				if rng.randf() > 0.12:
					continue
				var along := -width * 0.5 + 1.5 + col * 3.0
				var p := pos + normal * (depth * 0.5 + 0.03) + tangent * along \
					+ Vector3(0, -size.y * 0.5 + f * 3.5 - 1.0, 0)
				windows.append(Transform3D(basis, p))

func _build_windows(parent: Node3D, windows: Array[Transform3D]) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var q := QuadMesh.new()
	q.size = Vector2(1.2, 1.6)
	mm.mesh = q
	mm.instance_count = windows.size()
	for i in windows.size():
		mm.set_instance_transform(i, windows[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _mat("window")
	parent.add_child(mmi)

func _build_empty_lot(parent: Node3D, c: Vector3) -> void:
	# Impasse des Saules : il n'y a rien. Juste un arbre mort.
	for i in 3:
		var p := c + Vector3(rng.randf_range(-12, 12), 0, rng.randf_range(-12, 8))
		_box(parent, p + Vector3(0, 2.5, 0), Vector3(0.4, 5, 0.4), _mat("bark"), true)
		_box(parent, p + Vector3(0.8, 4.2, 0), Vector3(1.8, 0.2, 0.2), _mat("bark"), false)
		_box(parent, p + Vector3(-0.5, 3.4, 0.3), Vector3(1.2, 0.18, 0.18), _mat("bark"), false)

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
