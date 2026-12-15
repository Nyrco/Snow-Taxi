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
	["t5_portieres_ouvertes_gauche", Vector3(-3.6, 1.8, -1.4), Vector3(0, 0.8, 0.4), ["FL", "FR", "RL", "RR"]],
	["t6_portieres_ouvertes_droite", Vector3(3.4, 1.8, 2.6), Vector3(0, 0.8, 0.2), ["FL", "FR", "RL", "RR"]],
	["t7_portiere_client_ouverte", Vector3(3.0, 1.5, 0.2), Vector3(0.6, 0.9, 0.8), ["RR"]],
	["t8_capot_ouvert", Vector3(-1.9, 2.1, -4.3), Vector3(0, 0.75, -1.5), ["HOOD"]],
	["t9_coffre_ouvert", Vector3(1.4, 2.3, 4.4), Vector3(0, 0.65, 1.95), ["TRUNK"]],
]
const OPEN_FROM := 4       # à partir de cette vue, les portières sont ouvertes

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	main = load("res://scenes/main.tscn").instantiate()
	main.cold_start = false            # sinon : moteur coupé et pare-brise gelé au départ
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
	if i >= OPEN_FROM and (frame - 70) % 8 == 0:
		var open: Array = v[3]
		for door_name in ["FR", "RL", "RR", "HOOD", "TRUNK"]:
			car.set_door_target(door_name, open.has(door_name))
		car.cabin.set_door("FL", 1.0 if open.has("FL") else 0.0)
	var C: Transform3D = car.global_transform
	cam.global_position = C * v[1]
	cam.look_at(C * v[2], Vector3.UP)
	cam.make_current()
	if (frame - 70) % 8 == 7:
		root.get_texture().get_image().save_png(out_dir.path_join(v[0] + ".png"))
		print("saved ", v[0])
	return false
