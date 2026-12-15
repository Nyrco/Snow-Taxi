extends SceneTree
## Essai en temps réel (headless) : descendre, prendre la valise, ouvrir le coffre, l'y ranger,
## refermer, rouler : elle voyage avec le taxi ; puis la reprendre et la poser au sol.
## godot --headless --path . -s tests/play_trunk.gd

var main: Node
var t := 0.0
var stage := 0
var ok := true
var valise: Node3D

func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.cold_start = false            # sinon : moteur coupé et pare-brise gelé au départ
	root.add_child(main)

func _check(cond: bool, label: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + label)
	ok = ok and cond

## Place le chauffeur (repère voiture) et le fait regarder un point (monde).
func _stand(car_local: Vector3, look: Vector3) -> void:
	var p = main.player
	var pos: Vector3 = main.car.global_transform * car_local
	pos.y = main.car.global_position.y - 0.1
	var d := look - (pos + Vector3(0, 1.62, 0))
	p.place(pos, atan2(-d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length()))

func _process(delta: float) -> bool:
	t += delta
	var car = main.car
	var p = main.player
	match stage:
		0:
			if t > 1.0:
				main._toggle_car()
				stage = 1
		1:
			if not p.busy:
				for it in main.items:
					if it.kind == "valise":
						valise = it
				_check(valise != null and main.items.size() == 4, "quatre objets derrière le taxi")
				_stand(Vector3(-1.7, 0, 2.3), valise.center())
				t = 0.0
				stage = 2
		2:
			if t > 0.1:
				_check(main._foot_hint().begins_with("F / B : prendre la valise"), "indication : %s" % main._foot_hint())
				main._toggle_car()
				_check(p.held == valise, "F : on porte la valise")
				_check(p._hand_t[p.hand_r] == 1.0 and p._hand_grip[p.hand_l] == valise.grip_l, "les deux mains sur la valise")
				_stand(Vector3(0.0, 0, 2.95), car.global_transform * Vector3(0, 0.6, 2.0))
				main._toggle_car()
				_check(p.held == null and car.door_targets["TRUNK"] == false, "valise en main, coffre fermé : F la pose au sol")
				t = 0.0
				stage = 3
		3:
			# la valise a été posée : la reprendre, puis ouvrir le coffre les mains vides
			if t > 0.1:
				if p.held == null:
					_check(valise.get_parent() == main, "la valise est posée au sol")
					car.toggle_door("TRUNK")
				t = 0.0
				stage = 4
		4:
			if t > 1.0:
				_check(car.door_amount("TRUNK") > 0.95, "coffre ouvert")
				_stand(Vector3(0.0, 0, 2.95), valise.center())
				main._toggle_car()
				_check(p.held == valise, "on reprend la valise")
				_stand(Vector3(0.0, 0, 2.95), car.global_transform * Vector3(0, 0.6, 2.0))
				_check(main._foot_hint().begins_with("F / B : ranger la valise dans le coffre"), "indication : %s" % main._foot_hint())
				main._toggle_car()
				_check(p.held == null and main.trunk.contains(valise), "F : la valise est dans le coffre")
				_check(valise.get_parent() == car, "elle est accrochée au taxi")
				var local: Vector3 = car.global_transform.affine_inverse() * valise.global_position
				_check(local.distance_to(main.TrunkStorage.SLOTS[0]) < 0.01, "à son emplacement sur le tapis")
				car.toggle_door("TRUNK")
				t = 0.0
				stage = 5
		5:
			if t > 1.0:
				_check(car.door_amount("TRUNK") == 0.0, "coffre refermé")
				_stand(Vector3(-1.4, 0, 0.45), car.global_transform * Vector3(-0.9, 1.0, 0.0))
				main._toggle_car()
				stage = 6
		6:
			if not p.busy:
				_check(car.driver_inside, "au volant")
				Input.action_press("accelerate_key")
				t = 0.0
				stage = 7
		7:
			if t > 1.5:
				Input.action_release("accelerate_key")
				var local: Vector3 = car.global_transform.affine_inverse() * valise.global_position
				_check(car.forward_speed > 3.0 and local.distance_to(main.TrunkStorage.SLOTS[0]) < 0.01, "en roulant, la valise reste dans le coffre")
				print("ALL OK" if ok else "SOME FAILED")
				return true
	return false
