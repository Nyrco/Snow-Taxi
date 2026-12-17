extends SceneTree
## Roues avant en gros plan (droites et braquées) : vérifier qu'elles ne traversent pas la carrosserie.
## xvfb-run godot --path . -s tests/screenshot_wheels.gd -- <dossier>

var frame := 0
var main: Node
var out_dir := "user://"
var cam: Camera3D

const VIEWS := [   # nom, caméra, cible (repère du taxi), braquage (-1..1)
	["w1_roue_avant_profil", Vector3(-2.4, 0.7, -1.4), Vector3(-0.8, 0.5, -1.4), 0.0],
	["w2_roue_avant_braquee_gauche", Vector3(-2.4, 0.7, -1.4), Vector3(-0.8, 0.5, -1.4), -1.0],
	["w3_roue_avant_braquee_droite", Vector3(-2.4, 0.7, -1.4), Vector3(-0.8, 0.5, -1.4), 1.0],
	["w4_roue_avant_de_face", Vector3(-1.4, 0.9, -3.6), Vector3(-0.8, 0.5, -1.4), 1.0],
	["w5_roue_avant_de_haut", Vector3(-2.0, 1.9, -2.4), Vector3(-0.8, 0.5, -1.4), -1.0],
	["w6_taxi_avant_trois_quarts", Vector3(-3.2, 1.5, -4.6), Vector3(0, 0.7, -0.6), 0.6],
	["w7_capot_vu_du_siege_braque_gauche", Vector3(-0.38, 1.18, -0.1), Vector3(-0.5, 0.75, -2.2), -1.0],
	["w8_capot_vu_du_siege_braque_droite", Vector3(-0.38, 1.18, -0.1), Vector3(0.3, 0.75, -2.2), 1.0],
	["w9_capot_de_haut_braque_droite", Vector3(0.0, 2.6, -2.0), Vector3(0.0, 0.6, -1.6), 1.0],
]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	main = load("res://scenes/main.tscn").instantiate()
	main.cold_start = false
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
		cam.fov = 50.0
		root.add_child(cam)
	if frame < 70:
		return false
	var i := (frame - 70) / 8   # 8 images par vue : le volant a le temps de tourner
	if i >= VIEWS.size():
		return true
	var v: Array = VIEWS[i]
	Input.action_release("steer_left")
	Input.action_release("steer_right")
	if v[3] < 0.0:
		Input.action_press("steer_left", -v[3])
	elif v[3] > 0.0:
		Input.action_press("steer_right", v[3])
	var C: Transform3D = car.global_transform
	cam.global_position = C * v[1]
	cam.look_at(C * v[2], Vector3.UP)
	cam.make_current()
	if (frame - 70) % 8 == 7:
		print("braquage ", car._steer)
		root.get_texture().get_image().save_png(out_dir.path_join(v[0] + ".png"))
		print("saved ", v[0])
	return false
