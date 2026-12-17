extends RefCounted
## Quartier pavillonnaire low poly : pavillons enneigés (kit Blender), jardins, haies, sapins, lampadaires orange.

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
const LAMP_SHIFT := 10.0
const HOUSES := ["HouseA", "HouseB", "HouseC", "HouseD"]
const HOUSE_LOD := 40.0          # au-delà, version simplifiée des maisons (PC)
const HOUSE_LOD_LITE := 26.0     # navigateur / téléphone

const KitScene = preload("res://models/city_kit.glb")       # tools/blender/build_city_kit.py
const SnowGround = preload("res://shaders/snow_ground.gdshader")
const Siding = preload("res://shaders/siding.gdshader")
const Atmosphere = preload("res://scripts/atmosphere.gd")

var lamps: Array[SpotLight3D] = []
var rng := RandomNumberGenerator.new()
var _mats := {}
var _kit := {}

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
	return block_center(e[0], e[1]) + SIDE_DIR[e[2]] * 19.5 + Vector3(0, 0.15, 0)

## Direction de la rue devant l'adresse (pour orienter la voiture au départ).
func side_dir(name: String) -> Vector3:
	return SIDE_DIR[ADDRESS_TABLE[name][2]]

func build(parent: Node3D) -> void:
	rng.seed = 1337
	_load_kit()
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
			# neige du bloc en dalles de 10 m (même raison que la chaussée : lumières par objet)
			for ix in 4:
				for iz in 4:
					_box(parent, c + Vector3(-15 + ix * 10, 0.075, -15 + iz * 10), Vector3(10, 0.15, 10), _mat("snow"), false)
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

## Pied du lampadaire d'un côté de bloc : au bord du trottoir, décalé le long de la rue
## (les lampadaires des deux trottoirs alternent, tous les 20 à 32 m).
static func lamp_base(c: Vector3, side: String) -> Vector3:
	var dir: Vector3 = SIDE_DIR[side]
	return c + dir * 19.6 + Vector3(dir.z, 0, dir.x) * LAMP_SHIFT

# ---------------------------------------------------------------- kit Blender (models/city_kit.glb)

## Lit le kit une fois : maillage, repères (fenêtres, porche, collisions…) et surfaces par matériau.
func _load_kit() -> void:
	if not _kit.is_empty():
		return
	var root: Node = KitScene.instantiate()
	for n in root.get_children():
		if not n is MeshInstance3D:
			continue
		var mi := n as MeshInstance3D
		var surf := {}
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s)
			var k: String = m.resource_name if m else ""
			if not surf.has(k):
				surf[k] = []
			surf[k].append(s)
		var marks := []
		for c in mi.get_children():
			if c is Node3D:
				marks.append([String(c.name), (c as Node3D).transform])
		_kit[String(mi.name)] = {"mesh": mi.mesh, "marks": marks, "surf": surf}
	root.free()

## Repères d'une pièce dont le nom commence par prefix (repère local de la pièce).
func _marks(piece: String, prefix: String) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for mk in _kit[piece]["marks"]:
		if (mk[0] as String).begins_with(prefix):
			out.append(mk[1])
	return out

## Pose une pièce du kit ; over : nom de matériau Blender -> matériau du jeu. Ajoute ses collisions.
func _place(parent: Node3D, piece: String, xf: Transform3D, over := {}) -> MeshInstance3D:
	var e: Dictionary = _kit[piece]
	var mi := MeshInstance3D.new()
	mi.mesh = e["mesh"]
	mi.transform = xf
	var mats := {"Snow": _mat("snow"), "LampLens": _mat("lamp"), "PorchLamp": _mat("porch_off"), "Wall": _mat("wall0")}
	mats.merge(over, true)
	var surf: Dictionary = e["surf"]
	for k in surf:
		# les pièces sans matériau propre partagent un seul matériau à couleurs de sommets
		var m: Material = mats[k] if mats.has(k) else _mat("kit")
		for s in surf[k]:
			mi.set_surface_override_material(s, m)
	parent.add_child(mi)
	for t in _marks(piece, "Col"):
		var size: Vector3 = t.basis.get_scale() * xf.basis.get_scale()
		_collider(parent, Transform3D(xf.basis.orthonormalized(), xf * t.origin), size)
	return mi

func _collider(parent: Node3D, xf: Transform3D, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.transform = xf
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	body.add_child(cs)
	parent.add_child(body)

# ---------------------------------------------------------------- matériaux

func _mat(key: String) -> Material:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.roughness = 1.0
	match key:
		"snow", "road", "path":
			# neige qui renvoie la lumière des lampadaires (shaders/snow_ground.gdshader)
			var sm := ShaderMaterial.new()
			sm.shader = SnowGround
			sm.set_shader_parameter("fill", 0.05)
			if key == "road":        # neige tassée de la chaussée, ornières lisses et brillantes
				sm.set_shader_parameter("albedo", Color(0.9, 0.92, 0.96))
				sm.set_shader_parameter("ruts", true)
				sm.set_shader_parameter("pitch", PITCH)
				sm.set_shader_parameter("sheen", 0.3)
			elif key == "path":      # allées piétinées
				sm.set_shader_parameter("albedo", Color(0.86, 0.88, 0.92))
				sm.set_shader_parameter("sheen", 0.3)
			_mats[key] = sm
			return sm
		"kit":
			m.vertex_color_use_as_albedo = true
			m.roughness = 0.75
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
		"door": m.albedo_color = Color(0.2, 0.12, 0.08)
		"garage_door": m.albedo_color = Color(0.45, 0.45, 0.47)
		"water": m.albedo_color = Color(0.02, 0.03, 0.05); m.roughness = 0.1
		"porch":
			m.albedo_color = Color(1.0, 0.6, 0.25)
			m.emission_enabled = true
			m.emission = Color(1.0, 0.55, 0.2)
			m.emission_energy_multiplier = 6.0
		"porch_off":
			m.albedo_color = Color(0.35, 0.3, 0.22)
			m.roughness = 0.3
		"stained_R", "stained_B", "stained_Y", "stained_G":
			# vitraux éclairés de l'intérieur (cierges) : verre coloré qui luit dans la nuit
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_color = {"stained_R": Color(0.7, 0.12, 0.08), "stained_B": Color(0.12, 0.2, 0.65),
				"stained_Y": Color(0.95, 0.62, 0.22), "stained_G": Color(0.15, 0.5, 0.25)}[key]
		"cross_red":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_color = Color(1.0, 0.15, 0.1)
		"cross_green":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_color = Color(0.2, 1.0, 0.35)
		_:
			if key.begins_with("wall"):
				# bardage des pavillons, teintes passées (shaders/siding.gdshader)
				var palette := [Color(0.62, 0.56, 0.47), Color(0.5, 0.52, 0.55), Color(0.45, 0.5, 0.58),
					Color(0.6, 0.48, 0.36), Color(0.55, 0.3, 0.25), Color(0.68, 0.66, 0.6)]
				var sm := ShaderMaterial.new()
				sm.shader = Siding
				sm.set_shader_parameter("albedo", palette[int(key.substr(4)) % palette.size()])
				_mats[key] = sm
				return sm
			elif key.begins_with("car"):
				var cars := [Color(0.35, 0.05, 0.05), Color(0.1, 0.15, 0.3), Color(0.15, 0.15, 0.15), Color(0.3, 0.3, 0.32)]
				m.albedo_color = cars[int(key.substr(3)) % cars.size()]
				m.roughness = 0.35
				m.metallic = 0.3
			elif key.begins_with("doorc"):
				var doors := [Color(0.32, 0.1, 0.07), Color(0.1, 0.17, 0.28), Color(0.12, 0.22, 0.15), Color(0.82, 0.8, 0.74)]
				m.albedo_color = doors[int(key.substr(5)) % doors.size()]
				m.roughness = 0.6
			elif key.begins_with("shutter"):
				var sh := [Color(0.15, 0.22, 0.2), Color(0.12, 0.14, 0.22), Color(0.3, 0.12, 0.1), Color(0.1, 0.1, 0.11)]
				m.albedo_color = sh[int(key.substr(7)) % sh.size()]
				m.roughness = 0.7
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
	# sol lointain (sous les blocs et hors de la ville)
	var size := city_size() + 200.0
	var center := Vector3(city_size() * 0.5, -0.04, city_size() * 0.5)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(size, size)
	mi.mesh = pm
	mi.material_override = _mat("snow")
	mi.position = center
	parent.add_child(mi)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = WorldBoundaryShape3D.new()
	body.add_child(cs)
	parent.add_child(body)
	# chaussée en dalles : le rendu Compatibilité n'éclaire chaque objet qu'avec quelques lumières,
	# une seule grande dalle ne recevrait la lumière que de 8 lampadaires pour toute la ville.
	# Les ornières sont dessinées par le shader.
	var half := BLOCK * 0.25
	for k in BLOCKS + 1:
		for j in BLOCKS + 1:
			_road_tile(parent, Vector3(k * PITCH, 0, j * PITCH), Vector2(STREET, STREET))
			if j < BLOCKS:
				for h in 2:
					var off := j * PITCH + ROAD_HALF + half + h * half * 2.0
					_road_tile(parent, Vector3(k * PITCH, 0, off), Vector2(STREET, half * 2.0))
					_road_tile(parent, Vector3(off, 0, k * PITCH), Vector2(half * 2.0, STREET))

func _road_tile(parent: Node3D, pos: Vector3, size: Vector2) -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = size
	mi.mesh = pm
	mi.material_override = _mat("road")
	mi.position = pos
	parent.add_child(mi)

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
		var lamp_x := (frame.affine_inverse() * lamp_base(c, side)).x               # pied du lampadaire, repère parcelle
		match kind:
			"house": _house(parent, frame, 12.5, lit, dark, address_at.has(key) and lot[1] == 0.0, lamp_x)
			"empty": _empty_lot(parent, frame)
			"bridge": _bridge(parent, frame)
			_: _landmark(parent, frame, kind, lit, dark)

## Place une boîte dans le repère d'une parcelle (x = le long de la rue, z = vers la rue, origine au bord du trottoir).
func _lbox(parent: Node3D, frame: Transform3D, local: Vector3, size: Vector3, mat: Material, collide := false, rot_y := 0.0) -> MeshInstance3D:
	var mi := _box(parent, frame * local, size, mat, collide)
	var target: Node3D = mi.get_parent() if collide else mi
	target.transform = Transform3D(frame.basis * Basis(Vector3.UP, rot_y), frame * local)
	return mi

## Pavillon du kit Blender : 4 modèles (et leurs miroirs), teinte du bardage, porte et volets au hasard,
## garage éventuel, allée, haie ou palissade avec congère, boîte aux lettres, sapin.
func _house(parent: Node3D, frame: Transform3D, lot_w: float, lit: Array[Transform3D], dark: Array[Transform3D],
		porch_on: bool, lamp_x: float) -> void:
	var type: String = HOUSES[rng.randi() % HOUSES.size()]
	var piece := type + ("_m" if rng.randf() < 0.5 else "")
	var size: Vector3 = _marks(piece, "Col")[0].basis.get_scale()
	var w := size.x
	var half := lot_w * 0.5 - 0.3
	var garage := (type == "HouseC" or type == "HouseD") and rng.randf() < 0.6
	var gside := 1.0 if rng.randf() < 0.5 else -1.0
	var shift := 0.0
	if garage:      # maison d'un côté, garage de l'autre, le tout dans la parcelle
		shift = -gside * rng.randf_range(maxf(0.0, w * 0.5 + 3.9 - half), half - w * 0.5)
	else:
		shift = rng.randf_range(-1.0, 1.0) * maxf(half - w * 0.5, 0.0) * 0.6
	var front := -6.0 - rng.randf_range(0.0, 1.2)
	var xf := frame * Transform3D(Basis.IDENTITY, Vector3(shift, 0, front))
	var wall := _mat("wall%d" % rng.randi_range(0, 5))
	var porch_lit := porch_on or rng.randf() < 0.35
	var over := {"Wall": wall, "Door": _mat("doorc%d" % rng.randi_range(0, 3)),
		"Shutter": _mat("shutter%d" % rng.randi_range(0, 3)), "PorchLamp": _mat("porch" if porch_lit else "porch_off")}
	# détail de près, simple volume enneigé au loin (dans le brouillard)
	var lod := HOUSE_LOD_LITE if Atmosphere.lite() else HOUSE_LOD
	var near := _place(parent, piece, xf, over)
	near.visibility_range_end = lod
	near.visibility_range_end_margin = 2.0
	var far := _place(parent, piece + "_far", xf, over)
	far.visibility_range_begin = lod
	far.visibility_range_begin_margin = 2.0
	for t in _marks(piece, "Win"):
		var wt := xf * t
		if rng.randf() < 0.15:
			lit.append(wt)
		else:
			dark.append(wt)
	if porch_lit:
		for t in _marks(piece, "Porch"):
			_porch_light(parent, xf * t.origin)
	var door_x := shift + _marks(piece, "Door")[0].origin.x
	var gaps := [[door_x, 0.75]]
	_lbox(parent, frame, Vector3(door_x, 0.152, (front + 1.2) * 0.5), Vector3(1.3, 0.01, -(front + 1.2)), _mat("path"))
	var gx := 0.0
	if garage:
		gx = shift + gside * (w * 0.5 + 1.95)
		_place(parent, "Garage", frame * Transform3D(Basis.IDENTITY, Vector3(gx, 0, front)), {"Wall": wall})
		_lbox(parent, frame, Vector3(gx, 0.152, front * 0.5), Vector3(3.0, 0.01, -front), _mat("path"))
		gaps.append([gx, 1.6])
	# haie ou palissade en bordure de jardin, ouverte devant l'allée ; congère du chasse-neige devant
	var fence := rng.randf() < 0.35
	for seg in _segments(-half, half, gaps):
		var a: float = seg[0]
		var b: float = seg[1]
		var length := b - a
		if length < 0.5:
			continue
		var mid := (a + b) * 0.5
		_place(parent, "Fence" if fence else "Hedge", frame * Transform3D(Basis.from_scale(Vector3(length / 4.0, 1, 1)), Vector3(mid, 0, -1.2)))
		_collider(parent, frame * Transform3D(Basis.IDENTITY, Vector3(mid, 0.55, -1.2)), Vector3(length, 1.1, 0.6))
		if length > 1.5:
			var bank := Basis.from_scale(Vector3((length - 0.4) / 6.0, rng.randf_range(0.7, 1.15), 1.0))
			_place(parent, "Snowbank", frame * Transform3D(bank, Vector3(mid, 0.0, 0.45)))
	# boîte aux lettres au bord de l'allée (pas contre le lampadaire ni devant le garage)
	var mx := door_x + 1.2
	if absf(mx - lamp_x) < 1.0 or (garage and absf(mx - gx) < 2.0) or mx > half:
		mx = door_x - 1.2
	_place(parent, "Mailbox", frame * Transform3D(Basis.IDENTITY, Vector3(mx, 0, -0.55)), {"Paint": _mat("car%d" % rng.randi_range(0, 3))})
	# sapin dans le jardin
	if rng.randf() < 0.65:
		var tx := (half - 1.8) * (1.0 if rng.randf() < 0.5 else -1.0)
		var clear := absf(tx - door_x) > 2.5 and (not garage or absf(tx - gx) > 3.5) and absf(tx - shift) > w * 0.5 + 1.0
		if clear:
			_pine(parent, frame * Vector3(tx, 0, -3.2), rng.randf_range(3.5, 6.5))

func _porch_light(parent: Node3D, pos: Vector3, energy := 1.6, range_m := 5.5) -> void:
	var porch := OmniLight3D.new()
	porch.position = pos
	porch.light_color = Color(1.0, 0.6, 0.3)
	porch.light_energy = energy
	porch.omni_range = range_m
	porch.light_volumetric_fog_energy = 0.5
	porch.distance_fade_enabled = true
	porch.distance_fade_begin = 40.0 if Atmosphere.lite() else 70.0
	porch.distance_fade_length = 10.0 if Atmosphere.lite() else 15.0
	parent.add_child(porch)

## Intervalles de [a, b] privés des trous [centre, demi-largeur].
static func _segments(a: float, b: float, gaps: Array) -> Array:
	var cuts := gaps.duplicate()
	cuts.sort_custom(func(p, q): return p[0] < q[0])
	var out := []
	var cur := a
	for g in cuts:
		var lo: float = g[0] - g[1]
		var hi: float = g[0] + g[1]
		if lo > cur:
			out.append([cur, minf(lo, b)])
		cur = maxf(cur, hi)
	if cur < b:
		out.append([cur, b])
	return out

func _window(frame: Transform3D, local: Vector3, rot_y: float, lit: Array[Transform3D], dark: Array[Transform3D], lit_chance: float) -> void:
	var t := frame * Transform3D(Basis(Vector3.UP, rot_y), local)
	if rng.randf() < lit_chance:
		lit.append(t)
	else:
		dark.append(t)

func _pine(parent: Node3D, base: Vector3, height: float) -> void:
	var s := height / 5.5
	var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s))
	_place(parent, "PineA" if rng.randf() < 0.5 else "PineB", Transform3D(b, base + Vector3(0, 0.1, 0)))

## Vitres en multimesh, une par case de 16 m : chaque groupe disparaît avec ses maisons
## (portée de visibilité calculée depuis le centre de la case).
func _build_window_multimesh(parent: Node3D, windows: Array[Transform3D], mat_key: String) -> void:
	var cells := {}
	for t in windows:
		var key := Vector2i(floori(t.origin.x / 16.0), floori(t.origin.z / 16.0))
		if not cells.has(key):
			cells[key] = []
		cells[key].append(t)
	var q := QuadMesh.new()
	q.size = Vector2(1.1, 1.3)
	for key in cells:
		var list: Array = cells[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = q
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = _mat(mat_key)
		parent.add_child(mmi)

## Impasse des Saules : une parcelle vide entre deux pavillons. Juste des arbres morts.
func _empty_lot(parent: Node3D, frame: Transform3D) -> void:
	for i in 3:
		var p := frame * Vector3(rng.randf_range(-4.5, 4.5), 0.1, rng.randf_range(-12.0, -3.0))
		var s := rng.randf_range(1.1, 1.6)
		_place(parent, "DeadTree", Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), p))
	# une vieille boîte aux lettres, seule, de travers
	_place(parent, "Mailbox", frame * Transform3D(Basis(Vector3.UP, 0.3), Vector3(1.5, 0, -0.55)), {"Paint": _mat("car0")})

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
		"church", "school", "station":
			_monument(parent, frame, kind, lit, dark)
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

## Église, école et gare du kit Blender, avec leur clôture, leurs lumières et l'allée jusqu'au trottoir.
func _monument(parent: Node3D, frame: Transform3D, kind: String, lit: Array[Transform3D], dark: Array[Transform3D]) -> void:
	var piece: String = {"church": "Church", "school": "School", "station": "Station"}[kind]
	var front: float = {"church": -5.6, "school": -6.0, "station": -4.2}[kind]
	var xf := frame * Transform3D(Basis.IDENTITY, Vector3(0, 0, front))
	var over := {"PorchLamp": _mat("porch"), "Wall": _mat("wall3")}
	for k in ["R", "B", "Y", "G"]:
		over["Stained" + k] = _mat("stained_" + k)
	_place(parent, piece, xf, over)
	var lit_chance: float = {"church": 0.0, "school": 0.1, "station": 0.6}[kind]
	for t in _marks(piece, "Win"):
		if rng.randf() < lit_chance:
			lit.append(xf * t)
		else:
			dark.append(xf * t)
	for t in _marks(piece, "Porch"):
		_porch_light(parent, xf * t.origin, 1.4, 5.0)
	var door: Vector3 = _marks(piece, "Door")[0].origin
	var door_z := front + door.z
	_lbox(parent, frame, Vector3(door.x, 0.152, door_z * 0.5), Vector3(2.0, 0.01, -door_z), _mat("path"))
	# muret (église), grille (école), rien devant la gare ; congère du chasse-neige
	var half := 6.0
	for seg in _segments(-half, half, [[door.x, 1.3]]):
		var a: float = seg[0]
		var b: float = seg[1]
		var length := b - a
		var mid := (a + b) * 0.5
		if kind != "station":
			_place(parent, "StoneWall" if kind == "church" else "Railing", frame * Transform3D(Basis.from_scale(Vector3(length / 4.0, 1, 1)), Vector3(mid, 0, -1.2)))
			_collider(parent, frame * Transform3D(Basis.IDENTITY, Vector3(mid, 0.6, -1.2)), Vector3(length, 1.2, 0.5))
		var bank := Basis.from_scale(Vector3((length - 0.4) / 6.0, rng.randf_range(0.8, 1.15), 1.0))
		_place(parent, "Snowbank", frame * Transform3D(bank, Vector3(mid, 0.0, 0.45)))
	if kind == "church":    # arbres morts devant, quelques tombes le long de la nef
		for sx in [-1.0, 1.0]:
			var tp := frame * Vector3(sx * 5.3, 0.1, -3.0)
			_place(parent, "DeadTree", Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(1.3, 1.3, 1.3)), tp))
			for z in [-11.0, -14.0, -17.0]:
				var b2 := frame.basis * Basis(Vector3.UP, rng.randf_range(-0.15, 0.15))
				_place(parent, "TombB" if rng.randf() < 0.4 else "TombA", Transform3D(b2, frame * Vector3(sx * 5.4, 0.1, z)))

func _build_cemetery(parent: Node3D, c: Vector3) -> void:
	for side in [Vector3(0, 0, 19), Vector3(0, 0, -19)]:
		_box(parent, c + side + Vector3(0, 0.6, 0), Vector3(38, 1.2, 0.5), _mat("stone"), true)
		_box(parent, c + side + Vector3(0, 1.24, 0), Vector3(38.1, 0.08, 0.56), _mat("snow"), false)
	for side in [Vector3(19, 0, 0)]:
		_box(parent, c + side + Vector3(0, 0.6, 0), Vector3(0.5, 1.2, 38), _mat("stone"), true)
		_box(parent, c + side + Vector3(0, 1.24, 0), Vector3(0.56, 0.08, 38.1), _mat("snow"), false)
	for z in [-11.0, 11.0]:
		_box(parent, c + Vector3(-19, 0.6, z), Vector3(0.5, 1.2, 16), _mat("stone"), true)
		_box(parent, c + Vector3(-19, 1.24, z), Vector3(0.56, 0.08, 16.1), _mat("snow"), false)
	for ix in 6:
		for iz in 6:
			var p := c + Vector3(-12 + ix * 5, 0.1, -12 + iz * 5) + Vector3(rng.randf_range(-0.5, 0.5), 0, 0)
			var b := Basis(Vector3.UP, rng.randf_range(-0.1, 0.1)) * Basis(Vector3.BACK, rng.randf_range(-0.1, 0.1))
			_place(parent, "TombB" if rng.randf() < 0.3 else "TombA", Transform3D(b, p))
	for p in [Vector3(-15, 0.1, -15), Vector3(14, 0.1, 9)]:
		_place(parent, "DeadTree", Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(1.7, 1.7, 1.7)), c + p))

func _build_parked_car(parent: Node3D, c: Vector3, side: String) -> void:
	var dir: Vector3 = SIDE_DIR[side]
	var along := Vector3(dir.z, 0, dir.x) * rng.randf_range(-14, 14)
	var p := c + dir * 21.9 + along
	var yaw := PI * 0.5 if side == "n" or side == "s" else 0.0     # la voiture est rangée le long de la rue
	if rng.randf() < 0.5:
		yaw += PI
	_place(parent, "ParkedCar", Transform3D(Basis(Vector3.UP, yaw), p), {"Paint": _mat("car%d" % rng.randi_range(0, 3))})

# ---------------------------------------------------------------- lampadaires & enseignes

## Lampadaire à crosse : la tête avance de 3 m au-dessus de la chaussée, la lumière tombe sur la route.
func _build_lamp(parent: Node3D, c: Vector3, side: String) -> void:
	var dir: Vector3 = SIDE_DIR[side]
	var xf := Transform3D(Basis.looking_at(-dir, Vector3.UP), lamp_base(c, side))
	_place(parent, "StreetLamp", xf)
	var light := SpotLight3D.new()
	light.position = xf * _marks("StreetLamp", "LightPos")[0].origin
	light.rotation_degrees = Vector3(-90, 0, 0)
	light.light_color = Color(1.0, 0.78, 0.52)
	light.light_energy = 9.0
	light.spot_range = 17.0
	light.spot_angle = 60.0
	light.spot_attenuation = 0.7
	light.light_specular = 1.0
	light.light_volumetric_fog_energy = 1.2
	light.distance_fade_enabled = true
	light.distance_fade_begin = 60.0 if Atmosphere.lite() else 110.0
	light.distance_fade_length = 15.0 if Atmosphere.lite() else 20.0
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
