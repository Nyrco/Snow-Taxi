extends SceneTree
## À pied, sortir et monter : xvfb-run godot --path . -s tests/screenshot_walk.gd -- <dossier>

var frame := 0
var main: Node
var out_dir := "user://"
var _seek := -1.0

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
	var p = main.player
	main.weather.force(Vector3.ZERO)
	if _seek >= 0.0 and p.busy:
		p.seek(_seek)
	var C: Transform3D = car.global_transform
	match frame:
		90:
			car.velocity = Vector3.ZERO
			p.exit_car(car)
			_seek = 0.55
		96: _shot("01_descendre_main_sur_la_poignee")
		97: _seek = 1.05
		103: _shot("02_descendre_portiere_ouverte")
		104: _seek = 1.75
		110: _shot("03_sortir_en_se_baissant")
		111: _seek = 2.85
		117: _shot("04_claquer_la_portiere")
		118:
			_seek = -1.0
			p.seek(p.sequence_length())
			p.release_hold()
		125:   # à pied, à côté du taxi, on regarde ses pieds
			p.hold = true
			p.place(C * Vector3(-2.2, 0.0, 1.6), car.rotation.y + 2.6, -1.45)
			p.pose_walk(0.0, 0.0)
		132: _shot("05_a_pied_regard_vers_les_pieds")
		133:
			p.place(C * Vector3(-2.2, 0.0, 1.6), car.rotation.y + 2.6, -1.25)
			p.pose_walk(1.4, 1.0)
		140: _shot("06_a_pied_en_marchant")
		141:   # le taxi vu de dehors, garé, portière fermée
			var at: Vector3 = C * Vector3(-4.5, 0.0, -1.5)
			var to: Vector3 = C * Vector3(0, 0, 0)
			p.place(at, atan2(-(to - at).x, -(to - at).z), -0.12)
			p.pose_walk(0.0, 0.0)
		148: _shot("07_le_taxi_vu_de_dehors")
		149:
			p.place(C * Vector3(-1.9, 0.0, 1.3), car.rotation.y + 0.4, -0.2)
			p.hold = false
			p.enter_car(car)
			_seek = 0.9
		155: _shot("08_monter_main_sur_la_poignee")
		156: _seek = 1.45
		162: _shot("09_monter_ouverture_portiere")
		163: _seek = 2.25
		169: _shot("10_monter_on_se_baisse")
		170: _seek = 3.35
		176: _shot("11_refermer_de_l_interieur")
		177:
			_seek = -1.0
			p.seek(p.sequence_length())
			p.release_hold()
		185:
			_shot("12_de_nouveau_au_volant")
			print("inside=", car.driver_inside, " active=", p.active)
			return true
	return false

func _shot(name: String) -> void:
	root.get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	print("saved ", name)
