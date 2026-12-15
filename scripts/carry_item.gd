extends Node3D
## Un objet qu'on peut porter à pied et ranger dans le coffre du taxi.
## Origine au milieu du dessous ; deux prises (Marker3D) pour les mains, de part et d'autre.

const KINDS := {
	"valise": {"name": "la valise", "size": Vector3(0.38, 0.28, 0.13), "color": Color(0.32, 0.17, 0.09)},
	"jerrican": {"name": "le jerrican", "size": Vector3(0.2, 0.3, 0.13), "color": Color(0.62, 0.08, 0.05)},
	"colis": {"name": "le colis", "size": Vector3(0.3, 0.2, 0.22), "color": Color(0.58, 0.43, 0.26)},
	"sel": {"name": "le sac de sel", "size": Vector3(0.34, 0.13, 0.21), "color": Color(0.8, 0.82, 0.86)},
}

var kind := "colis"
var display_name := ""
var size := Vector3.ONE
var grip_r: Marker3D
var grip_l: Marker3D

func setup(item_kind: String) -> Node3D:
	kind = item_kind
	var k: Dictionary = KINDS[kind]
	display_name = k.name
	size = k.size
	name = "Item_" + kind
	var main := _mat(k.color)
	_box(Vector3(0, size.y * 0.5, 0), size, main)
	match kind:
		"valise":
			var dark := _mat(Color(0.08, 0.06, 0.05))
			var metal := _mat(Color(0.6, 0.6, 0.58), 0.3)
			_box(Vector3(0, size.y + 0.02, 0), Vector3(0.12, 0.025, 0.03), dark)            # poignée
			for x in [-0.05, 0.05]:
				_box(Vector3(x, size.y + 0.008, 0), Vector3(0.015, 0.02, 0.025), dark)
			for x in [-0.12, 0.12]:
				_box(Vector3(x, size.y - 0.02, size.z * 0.5 + 0.004), Vector3(0.03, 0.02, 0.008), metal)  # fermoirs
			_box(Vector3(0, size.y * 0.5, 0), Vector3(size.x + 0.006, 0.02, size.z + 0.006), dark)       # jonc
		"jerrican":
			var cap := _mat(Color(0.15, 0.15, 0.15))
			_box(Vector3(0.0, size.y + 0.025, 0), Vector3(0.06, 0.05, 0.08), cap)            # anse
			_box(Vector3(0.065, size.y + 0.02, 0), Vector3(0.035, 0.04, 0.035), cap)          # bouchon
			for x in [-0.05, 0.05]:
				_box(Vector3(x, size.y * 0.5, size.z * 0.5 + 0.003), Vector3(0.02, size.y * 0.8, 0.006), main)   # nervures
		"colis":
			var tape := _mat(Color(0.75, 0.68, 0.5), 0.4)
			_box(Vector3(0, size.y + 0.002, 0), Vector3(0.06, 0.004, size.z + 0.004), tape)
			_box(Vector3(0, size.y * 0.5, size.z * 0.5 + 0.002), Vector3(0.06, size.y, 0.004), tape)
			var label := _mat(Color(0.92, 0.92, 0.88))
			_box(Vector3(0.07, size.y + 0.003, 0.04), Vector3(0.08, 0.003, 0.06), label)
		"sel":
			var blue := _mat(Color(0.15, 0.3, 0.65))
			_box(Vector3(0, size.y * 0.55, size.z * 0.5 + 0.003), Vector3(size.x * 0.7, size.y * 0.45, 0.005), blue)  # étiquette
			_box(Vector3(0, size.y * 0.5, 0), Vector3(size.x + 0.02, size.y * 0.7, size.z - 0.03), main)              # sac bombé
	# prises : paumes contre les flancs, doigts vers l'avant (-Z), dos de la main vers l'extérieur
	grip_r = _grip(Vector3(size.x * 0.5 + 0.015, size.y * 0.75, 0.0), Basis(Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1)))
	grip_l = _grip(Vector3(-size.x * 0.5 - 0.015, size.y * 0.75, 0.0), Basis(Vector3(0, 1, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1)))
	return self

## Où regarder pour viser l'objet (son centre).
func center() -> Vector3:
	return global_transform * Vector3(0, size.y * 0.5, 0)

func _mat(color: Color, rough := 0.8) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	return m

func _box(pos: Vector3, box_size: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = box_size
	mi.mesh = bm
	mi.material_override = m
	mi.position = pos
	add_child(mi)
	return mi

func _grip(pos: Vector3, b: Basis) -> Marker3D:
	var m := Marker3D.new()
	m.position = pos
	m.basis = b
	add_child(m)
	return m
