extends SceneTree
## Captures des cas neige / vent / moteur / essuie-glaces :
## xvfb-run godot --path . -s tests/screenshot_snow.gd -- <dossier>

const SnowCover = preload("res://scripts/snow_cover.gd")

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

## Avance la neige accumulée comme si `seconds` secondes s'étaient écoulées.
func _simulate(seconds: float, engine_on: bool, speed: float, wipers: bool) -> void:
	var t := 0.0
	while t < seconds:
		main.car.cover.update(0.1, engine_on, speed, wipers, Vector3.ZERO)
		t += 0.1

func _process(_delta: float) -> bool:
	frame += 1
	var car = main.car if main else null
	match frame:
		150:
			main.weather.force(Vector3.ZERO)
			car.cover = SnowCover.new()
			Input.action_press("accelerate_key")
		225: main.weather.force(Vector3.ZERO)
		230: _shot("A_vent_calme_neige_droite")
		240:
			Input.action_release("accelerate_key")
			Input.action_press("brake_key")
			main.weather.force(car.global_transform.basis.x * 4.0)   # rafale de gauche à droite
			car.cover = SnowCover.new()
		295: main.weather.force(car.global_transform.basis.x * 4.0)
		300: _shot("B_rafale_neige_en_biais")
		305:
			Input.action_release("brake_key")
			main.weather.force(car.global_transform.basis.x * 1.0)
			car.engine_on = false
			car.cover = SnowCover.new()
			_simulate(12.0, false, 0.0, false)
		325: _shot("C_moteur_coupe_12s")
		330: _simulate(48.0, false, 0.0, false)
		350: _shot("D_moteur_coupe_60s")
		355: car._look_yaw = deg_to_rad(75)
		375: _shot("E_vitre_laterale_couverte")
		380:
			car._look_yaw = 0.0
			car.engine_on = true
			car.wipers_on = true
			_simulate(2.0, true, 0.0, true)
		398: _shot("F_essuie_glaces")
		400:
			_simulate(15.0, true, 20.0, true)
			Input.action_press("accelerate_key")
		470:
			_shot("G_en_roulant_capot_vitres_degages")
			return true
	return false

func _shot(name: String) -> void:
	root.get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	var c = main.car.cover
	print("saved %s  pare-brise=%.2f balayé=%.2f capot=%.2f gauche=%.2f arrière=%.2f vent=%.1f m/s" % [name,
		c.get_level("windshield"), c.get_level("windshield_wiped"), c.get_level("hood"),
		c.get_level("left"), c.get_level("rear"), main.weather.wind.length()])
