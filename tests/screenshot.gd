extends SceneTree
## Captures automatiques : xvfb-run godot --path . -s tests/screenshot.gd -- <dossier>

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

func _process(_delta: float) -> bool:
	frame += 1
	var car = main.car if main else null
	match frame:
		200: Input.action_press("accelerate_key")
		260: _shot("1_route")
		270:
			Input.action_release("accelerate_key")
			# on pose le taxi à 30 m du premier client, face à lui
			var addr: Vector3 = main.rm.target_pos
			var dir: Vector3 = main.city.side_dir(main.rm.target_label)
			var along := Vector3(dir.z, 0, -dir.x)
			car.global_position = addr - along * 30.0 + Vector3(0, 0.1, 0)
			car.velocity = Vector3.ZERO
			car.look_at(car.global_position + along, Vector3.UP)
		300: _shot("2_client_attend")
		305: car.global_position += -car.global_transform.basis.z * 28.0
		400:
			car._look_yaw = deg_to_rad(150)
		420: _shot("3_passager")
		425:
			car._look_yaw = deg_to_rad(5)
			car._look_pitch = deg_to_rad(14)
		445: _shot("4_retro")
		450: car.mirror_hides_passenger = true
		470:
			_shot("5_retro_vide")
			return true
	return false

func _shot(name: String) -> void:
	root.get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	print("saved ", name, "  state=", main.rm.state)
