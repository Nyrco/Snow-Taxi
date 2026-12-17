extends SceneTree
## Flocons sur le pare-brise, balais modernes, flocons de près :
## xvfb-run godot --path . -s tests/screenshot_windshield.gd -- <dossier>

const SnowCover = preload("res://scripts/snow_cover.gd")

var frame := 0
var main: Node
var out_dir := "user://"

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	main = load("res://scenes/main.tscn").instantiate()
	main.cold_start = false
	root.add_child(main)

func _process(_delta: float) -> bool:
	frame += 1
	var car = main.car if main else null
	if car and frame > 100 and frame < 440:
		car.cover = SnowCover.new()     # pas de couche de neige : on ne regarde que les flocons
	# la rue est courte : après l'élan, on continue de « rouler » pour les flocons du pare-brise
	if car and frame > 160 and frame < 345:
		car.flakes.update(0.12, 14.0, car.wipers_on, true)
	match frame:
		110:
			main.weather.force(Vector3.ZERO)
			Input.action_press("accelerate_key")
		160:
			Input.action_release("accelerate_key")
			Input.action_press("brake_key")
		200: _shot("s1_flocons_en_roulant")
		260: _shot("s2_flocons_en_roulant_plus_tard")
		262:
			car.wipers_on = true
		268: _shot("s3_balais_en_course")
		276: _shot("s4_balais_en_haut")
		290: _shot("s5_apres_balayage")
		292: car.wipers_on = false
		340: _shot("s6_flocons_reviennent")
		400:
			Input.action_release("brake_key")
			car.wipers_on = true
		430: _shot("s7_balais_arret")
		432:
			car.wipers_on = false
		440:
			# vitre couverte de neige, puis un seul coup de balai
			car.cover.levels["windshield"] = 1.0
			car.cover.levels["windshield_wiped"] = 1.0
		470:
			car.wipers_on = true
		474: _shot("s8_neige_premier_passage")
		479: _shot("s9_neige_en_haut")
		492: _shot("sA_neige_degagee")
		500:
			return true
	return false

func _shot(name: String) -> void:
	root.get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	var f = main.car.flakes
	print("saved %s  clock=%.2f densite=%.2f course=%.2f vitesse=%.1f" % [name, f.clock, f.density, f.sweep, main.car.forward_speed])
