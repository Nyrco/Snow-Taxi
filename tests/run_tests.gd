extends SceneTree
## Lancer : godot --headless --path . -s tests/run_tests.gd

const CarPhysics = preload("res://scripts/car_physics.gd")
const City = preload("res://scripts/city.gd")
const RideManager = preload("res://scripts/ride_manager.gd")
const Passengers = preload("res://scripts/passengers.gd")

var failures := 0

func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok   ", label)
	else:
		print("  FAIL ", label)
		failures += 1

func _init() -> void:
	test_grip()
	test_city()
	test_passengers_use_real_addresses()
	test_full_night()
	test_no_boarding_while_moving()
	test_choice_timeout()
	if failures == 0:
		print("ALL TESTS PASSED")
	else:
		print("%d TEST(S) FAILED" % failures)
	quit(1 if failures > 0 else 0)

func test_grip() -> void:
	print("grip")
	check(is_equal_approx(CarPhysics.grip_factor(1.0, 20.0), 0.15), "frein à fond à 20 m/s glisse")
	check(is_equal_approx(CarPhysics.grip_factor(0.9, 20.0), 1.0), "frein fort mais pas à fond : adhère")
	check(is_equal_approx(CarPhysics.grip_factor(0.85, 20.0), 1.0), "frein clavier (0.85) : adhère")
	check(is_equal_approx(CarPhysics.grip_factor(1.0, 3.0), 1.0), "frein à fond à basse vitesse : adhère")
	check(is_equal_approx(CarPhysics.grip_factor(1.0, -10.0), 1.0), "frein à fond en marche arrière : adhère")
	check(is_equal_approx(CarPhysics.grip_factor(0.0, 30.0), 1.0), "pas de frein : adhère")

func test_city() -> void:
	print("city")
	var city = City.new()
	var addrs: Dictionary = city.get_addresses()
	check(addrs.has(City.DEPOT), "le dépôt existe")
	check(addrs.size() >= 10, "au moins 10 adresses")
	var all_on_road := true
	for n in addrs:
		if not City.is_on_road(addrs[n]):
			all_on_road = false
			print("     hors route : ", n, " ", addrs[n])
	check(all_on_road, "toutes les adresses sont sur une rue")
	check(not City.is_on_road(Vector3(City.PITCH * 0.5, 0, City.PITCH * 0.5)), "le centre d'un bloc n'est pas une rue")

func test_passengers_use_real_addresses() -> void:
	print("passengers")
	var addrs: Dictionary = City.new().get_addresses()
	var pax: Array = Passengers.list()
	check(pax.size() == RideManager.RIDES_PER_NIGHT, "5 passagers")
	var ok := true
	for p in pax:
		if not addrs.has(p.pickup) or not addrs.has(p.dropoff):
			ok = false
			print("     adresse inconnue pour ", p.name)
	check(ok, "toutes les adresses des passagers existent")

func _make_rm() -> Array:
	var addrs := {"Dépôt": Vector3.ZERO}
	var pax := []
	for i in RideManager.RIDES_PER_NIGHT:
		addrs["P%d" % i] = Vector3(100 + i * 10, 0, 0)
		addrs["D%d" % i] = Vector3(-100 - i * 10, 0, 0)
		pax.append({"name": "N%d" % i, "radio": "r", "pickup": "P%d" % i, "dropoff": "D%d" % i,
			"lines": [{"wait": 1.0, "text": "q", "choices": ["a", "b"], "replies": ["ra", "rb"]}],
			"end_line": "fin", "strange": []})
	var rm = RideManager.new(addrs, pax, "Dépôt")
	return [rm, addrs]

func test_full_night() -> void:
	print("ride manager : nuit complète")
	var r := _make_rm()
	var rm = r[0]
	var addrs: Dictionary = r[1]
	var events := []
	rm.event.connect(func(n): events.append(n))
	rm.start()
	check(rm.state == RideManager.State.DISPATCH, "commence par l'appel radio")
	for i in RideManager.RIDES_PER_NIGHT:
		rm.update_logic(Vector3(999, 0, 999), 0.0, 5.0)
		check(rm.state == RideManager.State.TO_PICKUP, "course %d : en route vers le client" % i)
		rm.update_logic(addrs["P%d" % i], 0.0, 0.1)
		check(rm.state == RideManager.State.BOARDING, "course %d : le client monte" % i)
		rm.update_logic(addrs["P%d" % i], 0.0, 5.0)
		check(rm.state == RideManager.State.TO_DROPOFF, "course %d : en route vers la destination" % i)
		rm.update_logic(addrs["D%d" % i], 0.0, 0.1)
		check(rm.state == RideManager.State.ALIGHTING, "course %d : le client descend" % i)
		rm.update_logic(addrs["D%d" % i], 0.0, 5.0)
	check(rm.rides_done == 5, "5 courses faites")
	check(rm.state == RideManager.State.RETURN_DEPOT, "après la 5e : retour au dépôt")
	check(rm.target_pos == Vector3.ZERO, "la cible est le dépôt")
	rm.update_logic(Vector3.ZERO, 0.0, 0.1)
	check(rm.state == RideManager.State.NIGHT_OVER, "nuit terminée au dépôt")
	check(events.has("night_over"), "événement night_over émis")
	rm.update_logic(Vector3(500, 0, 0), 0.0, 10.0)
	check(rm.state == RideManager.State.NIGHT_OVER, "aucune nouvelle course après la fin")

func test_no_boarding_while_moving() -> void:
	print("ride manager : prise en charge à l'arrêt")
	var r := _make_rm()
	var rm = r[0]
	rm.start()
	rm.update_logic(Vector3(999, 0, 999), 0.0, 5.0)
	rm.update_logic(r[1]["P0"], 5.0, 1.0)
	check(rm.state == RideManager.State.TO_PICKUP, "ne monte pas si la voiture roule")

func test_choice_timeout() -> void:
	print("ride manager : choix ignoré")
	var r := _make_rm()
	var rm = r[0]
	var said := []
	rm.say.connect(func(s, t, radio): said.append(t))
	rm.start()
	rm.update_logic(Vector3(999, 0, 999), 0.0, 5.0)
	rm.update_logic(r[1]["P0"], 0.0, 0.1)
	rm.update_logic(r[1]["P0"], 0.0, 5.0)
	rm.update_logic(Vector3(999, 0, 999), 10.0, 2.0)
	check(said.has("q"), "la question est posée")
	rm.update_logic(Vector3(999, 0, 999), 10.0, RideManager.CHOICE_TIMEOUT + 1.0)
	check(said.has("ra"), "réponse par défaut après le délai")
