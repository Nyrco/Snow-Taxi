extends SceneTree
## Coffre fonctionnel : objets derrière le taxi, valise portée, coffre rempli.
## xvfb-run godot --path . -s tests/screenshot_trunk.gd -- <dossier>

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

func _stand(car_local: Vector3, look: Vector3) -> void:
	var p = main.player
	var pos: Vector3 = main.car.global_transform * car_local
	pos.y = main.car.global_position.y - 0.1
	var d := look - (pos + Vector3(0, 1.62, 0))
	p.place(pos, atan2(-d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length()))

func _item(kind: String) -> Node3D:
	for it in main.items:
		if it.kind == kind:
			return it
	return null

func _process(_delta: float) -> bool:
	frame += 1
	var car = main.car if main else null
	if car:
		main.weather.force(Vector3.ZERO)
	match frame:
		60: main._toggle_car()                      # descendre
		200:
			_stand(Vector3(-1.2, 0, 1.4), car.global_transform * Vector3(-1.2, 0.0, 3.4))
		215: _shot("c1_objets_derriere_le_taxi")
		220:
			_stand(Vector3(-1.7, 0, 2.3), _item("valise").center())
		225: main._toggle_car()                     # prendre la valise
		226:
			_stand(Vector3(-0.6, 0, 3.3), car.global_transform * Vector3(0, 0.5, 1.9))
			car.set_door_target("TRUNK", true)
		245: _shot("c2_valise_en_main_coffre_ouvert")
		250:
			main._toggle_car()                      # ranger la valise
			for k in ["jerrican", "colis"]:          # et deux autres objets
				var it := _item(k)
				main.player.carry(it)
				_stand(Vector3(0.0, 0, 2.95), car.global_transform * Vector3(0, 0.6, 2.0))
				main._put_down()
		255:
			_stand(Vector3(0.1, 0, 3.0), car.global_transform * Vector3(0.1, 0.45, 2.0))
		265: _shot("c3_coffre_rempli")
		270:
			main.player.place(car.global_transform * Vector3(2.2, 0, 4.0) - Vector3(0, 0.1, 0), 0, 0)
			var cam := Camera3D.new()
			root.add_child(cam)
			cam.global_position = car.global_transform * Vector3(1.4, 2.0, 4.3)
			cam.look_at(car.global_transform * Vector3(0.1, 0.55, 1.95), Vector3.UP)
			cam.make_current()
		280: _shot("c4_coffre_vu_de_dehors")
		285: return true
	return false

func _shot(name: String) -> void:
	root.get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	print("saved ", name, "  indication: ", main.hud.hint.text)
