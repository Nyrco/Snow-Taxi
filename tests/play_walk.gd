extends SceneTree
## Essai en temps réel (headless) : descendre, marcher, remonter, repartir.
## godot --headless --path . -s tests/play_walk.gd

var main: Node
var t := 0.0
var stage := 0
var car_pos0: Vector3
var p_pos0: Vector3
var ok := true

func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.cold_start = false            # sinon : moteur coupé et pare-brise gelé au départ
	root.add_child(main)

func _check(cond: bool, label: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + label)
	ok = ok and cond

func _process(delta: float) -> bool:
	t += delta
	var car = main.car
	var p = main.player
	match stage:
		0:
			if t > 1.0:
				car_pos0 = car.global_position
				main._toggle_car()
				_check(p.busy and not car.driver_inside, "F : la séquence de sortie démarre")
				stage = 1
		1:
			if not p.busy:
				_check(p.active, "à pied après la sortie")
				_check(car.cabin.door.rotation.y == 0.0, "portière refermée")
				_check(car.global_position.distance_to(car_pos0) < 0.05, "le taxi n'a pas bougé (frein à main)")
				p_pos0 = p.global_position
				p._yaw = car.rotation.y + PI            # vers l'arrière du taxi, le long de la rue
				Input.action_press("move_forward")
				t = 0.0
				stage = 2
		2:
			if t > 1.5:
				Input.action_release("move_forward")
				var d: float = Vector2(p.global_position.x - p_pos0.x, p.global_position.z - p_pos0.z).length()
				_check(d > 2.0, "on marche (%.1f m en 1,5 s)" % d)
				main._toggle_car()
				_check(not p.busy, "trop loin de la portière : on ne monte pas")
				p.global_position = p_pos0
				t = 0.0
				stage = 3
		3:
			if t > 0.2:
				main._toggle_car()
				_check(p.busy, "devant la portière : la séquence pour monter démarre")
				stage = 4
		4:
			if not p.busy:
				_check(car.driver_inside and not p.active, "de nouveau au volant")
				_check(car.camera.current, "caméra du taxi active")
				Input.action_press("accelerate_key")
				t = 0.0
				stage = 5
		5:
			if t > 1.5:
				Input.action_release("accelerate_key")
				_check(car.forward_speed > 3.0, "le taxi repart (%.1f m/s)" % car.forward_speed)
				main._toggle_car()
				_check(not p.busy, "en roulant : impossible de descendre")
				Input.action_press("hard_brake")
				t = 0.0
				stage = 6
		6:
			if t > 3.0:
				Input.action_release("hard_brake")
				var wall := StaticBody3D.new()
				var cs := CollisionShape3D.new()
				var box := BoxShape3D.new()
				box.size = Vector3(0.6, 2.0, 2.0)
				cs.shape = box
				wall.add_child(cs)
				main.add_child(wall)
				wall.global_position = car.global_transform * Vector3(-1.5, 1.0, 0.4)
				t = 0.0
				stage = 7
		7:
			if t > 0.2:
				main._toggle_car()
				_check(not p.busy and car.driver_inside, "un mur contre la portière : on reste dans le taxi")
				print("ALL OK" if ok else "SOME FAILED")
				return true
	return false
