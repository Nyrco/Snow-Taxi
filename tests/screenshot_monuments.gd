extends SceneTree
## Église, école et gare vues depuis la rue : xvfb-run godot --path . -s tests/screenshot_monuments.gd -- <dossier>

const City = preload("res://scripts/city.gd")

var frame := 0
var main: Node
var out_dir := "user://"
var cam: Camera3D

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	main = load("res://scenes/main.tscn").instantiate()
	main.cold_start = false
	root.add_child(main)

func _view(file: String, name: String, side_off: float, back: float, h: float, look_h: float) -> Array:
	var e: Array = City.ADDRESS_TABLE[name]
	var c := City.block_center(e[0], e[1])
	var dir: Vector3 = City.SIDE_DIR[e[2]]
	var tangent := Vector3(-dir.z, 0, dir.x)
	var p := c + dir * City.ADDRESS_OFFSET
	return [file, p + dir * back + tangent * side_off + Vector3(0, h, 0), c + dir * 12.0 + Vector3(0, look_h, 0)]

func _views() -> Array:
	return [
		_view("m1_eglise", "Église Sainte-Claire", 9.0, 3.0, 1.7, 7.0),
		_view("m2_eglise_face", "Église Sainte-Claire", 0.0, 6.0, 1.7, 5.0),
		_view("m3_ecole", "École Jules-Ferry", -8.0, 3.0, 1.7, 3.5),
		_view("m4_ecole_face", "École Jules-Ferry", 0.0, 4.0, 1.7, 3.5),
		_view("m5_gare", "Halte du Nord", 8.0, 2.0, 1.7, 1.5),
		_view("m6_gare_face", "Halte du Nord", -2.0, 3.0, 2.5, 1.0),
		_view("m7_depot", "Dépôt Central", 6.0, 4.0, 1.7, 3.0),
		_view("m8_clinique", "Clinique Saint-Gall", -6.0, 4.0, 1.7, 3.5),
		_view("m9_pharmacie", "Pharmacie de garde", 5.0, 3.0, 1.7, 3.0),
		_view("mA_cafe", "Café Lumen", -5.0, 3.0, 1.7, 2.5),
		_view("mB_motel", "Motel Borealis", 6.0, 3.0, 1.7, 2.5),
		_view("mC_bar", "Bar L'Ours Blanc", -5.0, 3.0, 1.7, 3.0),
	]

func _process(_delta: float) -> bool:
	frame += 1
	if main == null or main.car == null:
		return false
	main.weather.force(Vector3.ZERO)
	if frame == 60:
		cam = Camera3D.new()
		cam.fov = 70.0
		cam.far = 400.0
		root.add_child(cam)
	if frame < 70:
		return false
	var views := _views()
	var i := (frame - 70) / 10
	if i >= views.size():
		return true
	var v: Array = views[i]
	cam.global_position = v[1]
	cam.look_at(v[2], Vector3.UP)
	cam.make_current()
	if (frame - 70) % 10 == 9:
		root.get_texture().get_image().save_png(out_dir.path_join(v[0] + ".png"))
		print("saved ", v[0])
	return false
