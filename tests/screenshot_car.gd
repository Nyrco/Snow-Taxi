extends SceneTree
## Habitacle : xvfb-run godot --path . -s tests/screenshot_car.gd -- <dossier>

var frame := 0
var main: Node
var out_dir := "user://"

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	main = load("res://scenes/main.tscn").instantiate()
	main.cold_start = false            # sinon : moteur coupé et pare-brise gelé au départ
	root.add_child(main)

func _view(yaw: float, pitch: float, fov := 72.0) -> void:
	main.car._look_yaw = deg_to_rad(yaw)
	main.car._look_pitch = deg_to_rad(pitch)
	main.car.camera.fov = fov

func _process(_delta: float) -> bool:
	frame += 1
	var car = main.car if main else null
	if car:
		main.weather.force(Vector3.ZERO)
	match frame:
		100:
			car.climate.level = 2
			car.radio.press()                  # Radio Nocturne
			car.meter.start()
			car.meter.fare = 12.4
			car.wipers_on = false
			Input.action_press("accelerate_key")
		150: Input.action_press("steer_left")
		160: Input.action_release("steer_left")
		175:
			Input.action_release("accelerate_key")
			car.cb_flash = 30.0
			_view(0, -8)
		180: _shot("1_poste_de_conduite")
		185: _view(-4, -24, 42)
		195: _shot("2_compteurs_gros_plan")
		200: _view(-26, -34, 34)
		210: _shot("3_autoradio_et_chauffage")
		215: _view(-45, -32, 60)
		225: _shot("4_cote_passager_cb_taximetre")
		230: _view(150, -12, 72)
		240: _shot("5_vue_arriere_habitacle")
		245:
			car.climate.level = 0
			car.climate.mist = 0.85
			_view(0, -4)
		255: _shot("6_buee_chauffage_coupe")
		260:
			car.climate.level = 3
			car.climate.mist = 0.25
		270: _shot("7_chauffage_3_desembuage")
		275:
			car.climate.mist = 0.0
			car.radio.press()                  # Fréquence perdue
			car.radio_glitch = 0.0
			_view(-26, -34, 34)
		285: _shot("8_frequence_perdue")
		290:
			car.engine_on = false
			_view(0, -8)
		340:   # laisse le temps aux aiguilles de retomber
			_shot("9_moteur_coupe")
			return true
	return false

func _shot(name: String) -> void:
	root.get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	print("saved ", name)
