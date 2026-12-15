extends SceneTree
## Début de nuit : pare-brise gelé, on démarre, chauffage, dégivrage.
## xvfb-run godot --path . -s tests/screenshot_frost.gd -- <dossier>

var frame := 0
var main: Node
var out_dir := "user://"

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)

func _view(yaw: float, pitch: float, fov := 72.0) -> void:
	main.car._look_yaw = deg_to_rad(yaw)
	main.car._look_pitch = deg_to_rad(pitch)
	main.car.camera.fov = fov

func _state(ice: float, warmth: float) -> void:
	main.car.climate.ice = ice
	main.car.climate.warmth = warmth

func _process(_delta: float) -> bool:
	frame += 1
	var car = main.car if main else null
	if car:
		main.weather.force(Vector3.ZERO)
	match frame:
		100: _view(0, -6)
		110: _shot("g1_pare_brise_gele_moteur_coupe")
		115:
			car.engine_on = true
			car.climate.level = 3
			_state(0.97, 0.1)
		125: _shot("g2_moteur_et_chauffage_air_encore_froid")
		130: _state(0.62, 0.45)
		140: _shot("g3_degivrage_par_le_bas")
		145: _state(0.32, 0.85)
		155: _shot("g4_degivrage_presque_fini")
		160: _state(0.0, 1.0)
		170: _shot("g5_pare_brise_degage")
		175:
			_state(0.5, 0.35)
			_view(-22, -30, 40)
		185: _shot("g6_tableau_de_bord_chauffage_et_temperature")
		190: return true
	return false

func _shot(name: String) -> void:
	root.get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	print("saved ", name, "  indication: ", main.hud.hint.text)
