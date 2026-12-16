extends SceneTree
## La rue vue à hauteur d'homme (route, lampadaires, pavillons) : xvfb-run godot --path . -s tests/screenshot_street.gd -- <dossier>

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

## Vues : nom, position, cible (repère monde, autour du bloc (2,2)).
func _views() -> Array:
	var c := City.block_center(2, 2)
	var n := c + Vector3(0, 0, -City.BLOCK * 0.5 - City.ROAD_HALF)       # milieu de la rue au nord du bloc
	return [
		["s1_rue_dans_l_axe", n + Vector3(-30, 1.7, 2.5), n + Vector3(10, 1.0, 0.5)],
		["s2_route_sous_lampadaire", n + Vector3(-8, 1.7, -2.0), n + Vector3(2, 0.0, 2.5)],
		["s3_pavillons", n + Vector3(-4, 1.7, -3.5), n + Vector3(2, 2.5, 12.0)],
		["s4_maison_de_pres", n + Vector3(-2, 1.7, 1.5), n + Vector3(1, 2.8, 14.0)],
		["s5_carrefour", c + Vector3(-City.BLOCK * 0.5 - 14, 3.0, -City.BLOCK * 0.5 - 14), c + Vector3(-City.BLOCK * 0.5, 0.5, -City.BLOCK * 0.5 + 10)],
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
