extends SceneTree
## Visite du quartier : xvfb-run godot --path . -s tests/screenshot_city.gd -- <dossier>

const City = preload("res://scripts/city.gd")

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

## Pose le taxi sur la voie devant une adresse ; la parcelle est à sa droite (yaw négatif = regarder à droite).
func _visit(name: String, back := 14.0, yaw_deg := 0.0) -> void:
	var car = main.car
	var addr: Vector3 = main.city.get_addresses()[name]
	var dir: Vector3 = main.city.side_dir(name)
	var along := Vector3(-dir.z, 0, dir.x)
	var pos := addr + dir * 2.0 - along * back
	car.global_position = Vector3(pos.x, 0.1, pos.z)
	car.velocity = Vector3.ZERO
	car.look_at(car.global_position + along, Vector3.UP)
	car._look_yaw = deg_to_rad(yaw_deg)
	car._look_pitch = deg_to_rad(10)
	main.weather.force(Vector3.ZERO)
	car.cover = load("res://scripts/snow_cover.gd").new()

func _process(_delta: float) -> bool:
	frame += 1
	match frame:
		150: Input.action_press("accelerate_key")
		215:
			Input.action_release("accelerate_key")
			_shot("1_rue_pavillonnaire")
		220: _visit("4, allée des Bouleaux", 11.0, -48.0)
		250: _shot("2_maison_mme_arsene")
		255: _visit("Impasse des Saules", 11.0, -50.0)
		285: _shot("3_impasse_des_saules_parcelle_vide")
		290: _visit("Église Sainte-Claire", 16.0, -38.0)
		320: _shot("4_eglise")
		325: _visit("Pharmacie de garde", 11.0, -48.0)
		355: _shot("5_pharmacie")
		360:
			# vue aérienne (brouillard réduit uniquement pour cette image)
			var env: Environment = main.get_children().filter(func(n): return n is WorldEnvironment)[0].environment
			env.fog_density = 0.006
			env.volumetric_fog_density = 0.008
			var cam := Camera3D.new()
			cam.far = 600.0
			main.add_child(cam)
			var target := City.block_center(2, 2)
			cam.global_position = target + Vector3(-45, 55, -45)
			cam.look_at(target + Vector3(20, 0, 20), Vector3.UP)
			cam.make_current()
		395:
			_shot("6_vue_aerienne")
			# vue de rue à hauteur d'homme, brouillard réduit
			var cam: Camera3D = get_root().get_viewport().get_camera_3d()
			var p := City.block_center(3, 2) + Vector3(0, 0, City.PITCH * 0.5)
			cam.global_position = p + Vector3(-30, 2.2, 0)
			cam.look_at(p + Vector3(30, 1.5, -4), Vector3.UP)
		430:
			_shot("7_rue_vue_exterieure")
			var cam: Camera3D = get_root().get_viewport().get_camera_3d()
			var c := City.block_center(4, 0) + Vector3(0, 0, 20)
			cam.global_position = c + Vector3(-18, 2.2, 6)
			cam.look_at(c + Vector3(0, 5, -8), Vector3.UP)
		465:
			_shot("8_eglise_vue_exterieure")
			return true
	return false

func _shot(name: String) -> void:
	root.get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	print("saved ", name)
