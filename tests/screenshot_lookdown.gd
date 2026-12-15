extends SceneTree
## Regard vers le bas dans l'habitacle (plancher, sièges, pédalier) : repérer les défauts d'affichage.
## xvfb-run godot --path . -s tests/screenshot_lookdown.gd -- <dossier>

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

func _view(yaw: float, pitch: float) -> void:
	main.car._look_yaw = deg_to_rad(yaw)
	main.car._look_pitch = deg_to_rad(pitch)

func _process(_delta: float) -> bool:
	frame += 1
	if main and main.car:
		main.weather.force(Vector3.ZERO)
	match frame:
		90: _view(0, -55)
		100: _shot("d1_regard_bas")
		105: _view(-40, -50)
		115: _shot("d2_regard_bas_droite")
		120: _view(35, -50)
		130: _shot("d3_regard_bas_gauche")
		135: return true
	return false

func _shot(name: String) -> void:
	root.get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	print("saved ", name)
