extends SceneTree
## Le taxi vu de l'extérieur, en jeu : xvfb-run godot --path . -s tests/screenshot_taxi.gd -- <dossier>

var frame := 0
var main: Node
var out_dir := "user://"
var cam: Camera3D

const VIEWS := [
	["t1_taxi_avant_trois_quarts", Vector3(-3.2, 1.5, -4.6), Vector3(0, 0.7, -0.6)],
	["t2_taxi_profil", Vector3(5.6, 1.2, 0.2), Vector3(0, 0.75, 0.0)],
	["t3_taxi_arriere_trois_quarts", Vector3(3.0, 1.7, 4.6), Vector3(0, 0.75, 0.4)],
	["t4_taxi_roue_et_portiere", Vector3(-2.6, 0.9, -1.4), Vector3(-0.8, 0.6, -0.6)],
]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)

func _process(_delta: float) -> bool:
	frame += 1
	if main == null or main.car == null:
		return false
	var car = main.car
	main.weather.force(Vector3.ZERO)
	if frame == 60:
		car.velocity = Vector3.ZERO
		cam = Camera3D.new()
		cam.fov = 55.0
		root.add_child(cam)
	if frame < 70:
		return false
	var i := (frame - 70) / 8
	if i >= VIEWS.size():
		return true
	var v: Array = VIEWS[i]
	var C: Transform3D = car.global_transform
	cam.global_position = C * v[1]
	cam.look_at(C * v[2], Vector3.UP)
	cam.make_current()
	if (frame - 70) % 8 == 7:
		root.get_texture().get_image().save_png(out_dir.path_join(v[0] + ".png"))
		print("saved ", v[0])
	return false
