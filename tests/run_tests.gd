extends SceneTree
## Lancer : godot --headless --path . -s tests/run_tests.gd

const CarPhysics = preload("res://scripts/car_physics.gd")
const City = preload("res://scripts/city.gd")
const RideManager = preload("res://scripts/ride_manager.gd")
const Passengers = preload("res://scripts/passengers.gd")
const SnowCover = preload("res://scripts/snow_cover.gd")
const Weather = preload("res://scripts/weather.gd")
const CarRadio = preload("res://scripts/car_radio.gd")
const Climate = preload("res://scripts/climate.gd")
const Taximeter = preload("res://scripts/taximeter.gd")
const DoorRules = preload("res://scripts/door_rules.gd")
const TrunkStorage = preload("res://scripts/trunk_storage.gd")
const WindshieldFlakes = preload("res://scripts/windshield_flakes.gd")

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
	test_wind()
	test_cover_parked_engine_off()
	test_cover_wipers()
	test_cover_engine_on_and_driving()
	test_cover_wind_side()
	test_radio()
	test_climate()
	test_heater_melts_windshield()
	test_frozen_windshield()
	test_taximeter()
	test_driver_outside_blocks_rides()
	test_door_rules()
	test_trunk_storage()
	test_windshield_flakes()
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

func _run_cover(c, seconds: float, engine_on: bool, speed: float, wipers: bool, wind_local := Vector3.ZERO) -> void:
	var t := 0.0
	while t < seconds:
		c.update(0.1, engine_on, speed, wipers, wind_local)
		t += 0.1

func test_wind() -> void:
	print("vent")
	var w = Weather.new(42)
	var max_s := 0.0
	var min_s := 99.0
	var bounded := true
	for i in 3000:   # 300 s
		w.update(0.1)
		var s: float = w.wind.length()
		max_s = maxf(max_s, s)
		if i > 100:
			min_s = minf(min_s, s)
		if s > Weather.MAX_WIND + 0.01:
			bounded = false
	check(bounded, "le vent ne dépasse jamais MAX_WIND")
	check(max_s > 1.5, "il y a des rafales (max %.2f m/s)" % max_s)
	check(min_s < 0.8, "il y a des accalmies (min %.2f m/s)" % min_s)
	check(is_equal_approx(w.wind.y, 0.0), "le vent est horizontal")

func test_cover_parked_engine_off() -> void:
	print("neige : garé moteur coupé")
	var c = SnowCover.new()
	_run_cover(c, 10.0, false, 0.0, false)
	var after10: float = c.get_level("windshield")
	check(after10 > 0.1 and after10 < 0.6, "après 10 s le pare-brise est partiellement couvert (%.2f)" % after10)
	_run_cover(c, 50.0, false, 0.0, false)
	for s in SnowCover.SURFACES:
		check(c.get_level(s) >= 0.95, "après 60 s, %s est recouvert (%.2f)" % [s, c.get_level(s)])

func test_cover_wipers() -> void:
	print("neige : essuie-glaces")
	var c = SnowCover.new()
	_run_cover(c, 60.0, false, 0.0, false)
	_run_cover(c, 3.0, false, 0.0, true)
	check(c.get_level("windshield_wiped") > 0.9, "essuie-glaces sans moteur : rien ne bouge")
	_run_cover(c, 3.0, true, 0.0, true)
	check(c.get_level("windshield_wiped") < 0.1, "essuie-glaces moteur allumé : zone balayée nettoyée")
	check(c.get_level("windshield") > 0.9, "les coins du pare-brise restent enneigés")
	check(c.get_level("left") > 0.9, "les vitres latérales restent enneigées")

func test_cover_engine_on_and_driving() -> void:
	print("neige : moteur allumé / en roulant")
	var c = SnowCover.new()
	_run_cover(c, 60.0, false, 0.0, false)
	_run_cover(c, 30.0, true, 0.0, false)
	check(c.get_level("hood") < 0.9, "capot chaud moteur allumé : la neige fond (%.2f)" % c.get_level("hood"))
	var c2 = SnowCover.new()
	_run_cover(c2, 60.0, false, 0.0, false)
	_run_cover(c2, 20.0, true, 20.0, false)
	check(c2.get_level("hood") < 0.3, "à 72 km/h la neige s'envole du capot (%.2f)" % c2.get_level("hood"))
	check(c2.get_level("left") < 0.5, "à 72 km/h les vitres latérales se dégagent (%.2f)" % c2.get_level("left"))
	var c3 = SnowCover.new()
	_run_cover(c3, 30.0, true, 15.0, false)
	check(c3.get_level("windshield_wiped") > 0.2, "en roulant sans essuie-glaces, le pare-brise se couvre (%.2f)" % c3.get_level("windshield_wiped"))

func test_cover_wind_side() -> void:
	print("neige : côté exposé au vent")
	var c = SnowCover.new()
	_run_cover(c, 15.0, false, 0.0, false, Vector3(3.0, 0, 0))  # vent venant de la gauche, soufflant vers +x
	check(c.get_level("left") > c.get_level("right") + 0.1, "la vitre au vent se couvre plus vite (G %.2f / D %.2f)" % [c.get_level("left"), c.get_level("right")])

func test_radio() -> void:
	print("autoradio")
	var r = CarRadio.new()
	check(not r.on and r.display() == "", "éteinte au départ, écran vide")
	r.press()
	check(r.on and r.kind() == "music", "1er appui : Radio Nocturne (musique)")
	check(r.display().contains("94.7"), "l'écran affiche la fréquence (%s)" % r.display())
	r.press()
	check(r.kind() == "static", "2e appui : Fréquence perdue (parasites)")
	r.press()
	check(not r.on and r.kind() == "", "3e appui : éteinte")

func test_climate() -> void:
	print("chauffage / buée")
	var c = Climate.new()
	for i in 4:
		c.cycle()
	check(c.level == 0, "4 appuis : retour à l'arrêt")
	for i in 600:
		c.update(0.1, true, false)
	check(c.mist > 0.5 and c.mist < 0.8, "chauffage coupé, 60 s seul : buée partielle (%.2f)" % c.mist)
	var c2 = Climate.new()
	for i in 600:
		c2.update(0.1, true, true)
	check(c2.mist > c.mist + 0.2, "avec un passager, la buée vient plus vite (%.2f)" % c2.mist)
	c2.level = 3
	for i in 60:
		c2.update(0.1, true, true)
	check(c2.mist < 0.05, "chauffage à 3 : buée dissipée en 6 s (%.2f)" % c2.mist)
	var c3 = Climate.new()
	c3.mist = 0.8
	c3.level = 3
	for i in 100:
		c3.update(0.1, false, false)
	check(c3.mist >= 0.8, "moteur coupé : le chauffage ne souffle pas")
	check(c3.effective_level(false) == 0 and c3.effective_level(true) == 3, "puissance effective selon le moteur")

func test_heater_melts_windshield() -> void:
	print("pare-brise sans essuie-glaces : recouvert en 20 s, plus vite en roulant")
	for engine in [false, true]:
		for heater in [0, 3]:
			var c = SnowCover.new()
			var t := 0.0
			while t < 15.0 - 0.001:
				c.update(0.1, engine, 0.0, false, Vector3.ZERO, heater)
				t += 0.1
			check(c.get_level("windshield_wiped") < 0.9, "à l'arrêt (moteur %s, chauffage %d) : pas encore couvert à 15 s (%.2f)" % [engine, heater, c.get_level("windshield_wiped")])
			while t < 20.0 - 0.001:
				c.update(0.1, engine, 0.0, false, Vector3.ZERO, heater)
				t += 0.1
			check(c.get_level("windshield_wiped") >= 0.999 and c.get_level("windshield") >= 0.999, "à l'arrêt (moteur %s, chauffage %d) : couvert à 20 s" % [engine, heater])
	var d = SnowCover.new()
	var t2 := 0.0
	while d.get_level("windshield_wiped") < 1.0 and t2 < 60.0:
		d.update(0.1, true, 13.9, false, Vector3.ZERO, 3)
		t2 += 0.1
	check(t2 < 9.0, "à 50 km/h sans essuie-glaces : couvert en %.1f s" % t2)
	_run_cover(d, 3.0, true, 13.9, true)
	check(d.get_level("windshield_wiped") < 0.1, "les essuie-glaces dégagent la zone balayée en roulant (%.2f)" % d.get_level("windshield_wiped"))

func test_taximeter() -> void:
	print("taximètre")
	var m = Taximeter.new()
	m.update(10.0, 500.0)
	check(is_equal_approx(m.fare, 0.0) and not m.running, "à l'arrêt : rien ne tourne")
	m.start()
	check(is_equal_approx(m.fare, Taximeter.BASE_FARE), "prise en charge : %.2f €" % Taximeter.BASE_FARE)
	m.update(60.0, 1000.0)
	check(is_equal_approx(m.fare, Taximeter.BASE_FARE + Taximeter.PER_KM), "1 km en 1 min : + %.2f €" % Taximeter.PER_KM)
	m.update(60.0, 0.0)
	check(is_equal_approx(m.fare, Taximeter.BASE_FARE + Taximeter.PER_KM + Taximeter.PER_MIN_WAIT), "1 min d'attente : + %.2f €" % Taximeter.PER_MIN_WAIT)
	var total: float = m.fare
	m.stop()
	m.update(60.0, 1000.0)
	check(is_equal_approx(m.fare, total) and not m.running, "arrêté : le montant reste affiché")
	m.start()
	check(is_equal_approx(m.fare, Taximeter.BASE_FARE), "nouvelle course : remise à zéro")

func test_driver_outside_blocks_rides() -> void:
	print("courses : le chauffeur doit être au volant")
	var r := _make_rm()
	var rm = r[0]
	var addrs: Dictionary = r[1]
	rm.start()
	rm.update_logic(Vector3(999, 0, 999), 0.0, 5.0)
	rm.update_logic(addrs["P0"], 0.0, 0.1, false)
	check(rm.state == RideManager.State.TO_PICKUP, "taxi garé devant le client, chauffeur dehors : personne ne monte")
	rm.update_logic(addrs["P0"], 0.0, 0.1, true)
	check(rm.state == RideManager.State.BOARDING, "chauffeur remonté : le client monte")

func test_door_rules() -> void:
	print("portière : monter / descendre")
	var car := Transform3D(Basis(Vector3.UP, 0.7), Vector3(10, 0, -4))
	var spot: Vector3 = car * DoorRules.OUTSIDE_SPOT
	check(DoorRules.can_enter(car, spot, 0.0), "devant la portière, taxi arrêté : on peut monter")
	check(DoorRules.can_enter(car, spot + car.basis.z * 0.8, 0.0), "un peu en arrière de la portière : ça marche encore")
	check(not DoorRules.can_enter(car, car * Vector3(1.6, 0, 0), 0.0), "côté passager : non")
	check(not DoorRules.can_enter(car, spot + Vector3(5, 0, 5), 0.0), "trop loin : non")
	check(not DoorRules.can_enter(car, spot, 4.0), "taxi qui roule : non")
	check(DoorRules.can_exit(0.3), "à l'arrêt : on peut descendre")
	check(not DoorRules.can_exit(3.0), "en roulant : non")
	print("les autres portières")
	for n in ["FR", "RL", "RR"]:
		check(DoorRules.interaction(car, car * DoorRules.door_spot(n), 0.0) == n, "devant la portière %s : on l'ouvre" % n)
		check(DoorRules.interaction(car, car * DoorRules.door_spot(n), 4.0) == "", "%s, taxi qui roule : rien" % n)
	check(DoorRules.interaction(car, spot, 0.0) == "enter", "devant la portière conducteur : on monte au volant")
	check(DoorRules.interaction(car, car * Vector3(-1.45, 0, 0.8), 0.0) == "enter", "là où l'on descend du taxi : on remonte au volant")
	check(DoorRules.interaction(car, car * Vector3(0, 0, -6), 0.0) == "", "loin devant le taxi : rien")
	print("capot et coffre")
	check(DoorRules.interaction(car, car * Vector3(0.3, 0, -2.9), 0.0) == "HOOD", "devant la calandre : on ouvre le capot")
	check(DoorRules.interaction(car, car * Vector3(-0.4, 0, 2.8), 0.0) == "TRUNK", "derrière le pare-chocs : on ouvre le coffre")
	check(DoorRules.interaction(car, car * Vector3(0, 0, 2.8), 3.0) == "", "coffre, taxi qui roule : rien")
	var hood_tip := Vector3(0, 0, -0.8).rotated(Vector3.RIGHT, DoorRules.lid_angle("HOOD", 1.0))
	var trunk_tip := Vector3(0, 0, 0.7).rotated(Vector3.RIGHT, DoorRules.lid_angle("TRUNK", 1.0))
	check(hood_tip.y > 0.5 and trunk_tip.y > 0.5, "capot et coffre se lèvent (vers le haut)")
	check(DoorRules.label("TRUNK") == "le coffre" and DoorRules.label("RR") == "la portière", "libellés des indications")
	var hinge_left := Vector3(0, 0, 0.8).rotated(Vector3.UP, DoorRules.open_angle("RL", 1.0))
	var hinge_right := Vector3(0, 0, 0.8).rotated(Vector3.UP, DoorRules.open_angle("RR", 1.0))
	check(hinge_left.x < -0.5 and hinge_right.x > 0.5, "les portières s'ouvrent vers l'extérieur des deux côtés")
	check(is_zero_approx(DoorRules.open_angle("FR", 0.0)), "fermée : angle nul")

func test_trunk_storage() -> void:
	print("coffre : ranger des objets")
	var t = TrunkStorage.new()
	var a := RefCounted.new()
	var b := RefCounted.new()
	check(t.count() == 0 and not t.is_full(), "coffre vide au départ")
	check(t.store(a) == 0 and t.store(b) == 1, "rangés dans les premiers emplacements libres")
	check(t.store(a) == 0 and t.count() == 2, "ranger deux fois le même objet ne le duplique pas")
	check(t.take(a) and not t.contains(a) and t.contains(b), "on reprend un objet, l'autre reste")
	check(t.store(RefCounted.new()) == 0, "l'emplacement libéré resservira")
	t.store(RefCounted.new())
	t.store(RefCounted.new())
	check(t.is_full() and t.store(RefCounted.new()) == -1, "4 objets : le coffre est plein")
	check(not t.take(a), "on ne reprend pas ce qui n'y est pas")
	for slot in TrunkStorage.SLOTS:
		check(slot.x > -0.2 and absf(slot.x) < 0.55 and slot.z > 1.8 and slot.z < 2.2, "emplacement %s : sur le tapis, à côté de la roue de secours" % slot)
	var car := Transform3D(Basis(Vector3.UP, -1.2), Vector3(3, 0, 8))
	var behind: Vector3 = car * Vector3(0.2, 0, 2.9)
	check(TrunkStorage.can_reach(car, behind, 1.0), "derrière le coffre ouvert : on y range")
	check(not TrunkStorage.can_reach(car, behind, 0.0), "coffre fermé : non")
	check(not TrunkStorage.can_reach(car, car * Vector3(-1.4, 0, 0.45), 1.0), "devant la portière : trop loin du coffre")
	var eye := Vector3(0, 1.62, 0)
	var ground := [Vector3(0.1, 0.1, -0.9), Vector3(1.0, 0.1, 0.2), Vector3(0, 0.1, -3.0)]
	check(TrunkStorage.aimed(ground, eye, Vector3(0, -1.6, -0.9)) == 0, "on vise l'objet regardé à ses pieds")
	check(TrunkStorage.aimed(ground, eye, Vector3(0, 0, -1)) == -1, "regard à l'horizon : aucun objet visé")
	check(TrunkStorage.aimed([Vector3(0, 0.1, -3.0)], eye, Vector3(0, -1.6, -3.0)) == -1, "objet à 3 m : hors de portée")

func test_frozen_windshield() -> void:
	print("pare-brise gelé au départ")
	var c = Climate.new()
	c.ice = 1.0
	for i in 600:
		c.update(0.1, false, false)
	check(c.ice == 1.0 and not c.windshield_clear(), "moteur coupé : il reste gelé")
	c.level = 3
	for i in 600:
		c.update(0.1, false, false)
	check(c.ice == 1.0, "chauffage réglé mais moteur coupé : rien ne souffle")
	c.level = 0
	for i in 600:
		c.update(0.1, true, false)
	check(c.ice == 1.0 and c.warmth > 0.99, "moteur allumé sans chauffage : toujours gelé (le moteur chauffe)")
	var cold = Climate.new()
	cold.ice = 1.0
	cold.level = 3
	var t := 0.0
	while not cold.windshield_clear() and t < 120.0:
		cold.update(0.1, true, false)
		t += 0.1
	check(t > 15.0 and t < 40.0, "départ à froid, chauffage à 3 : dégivré en %.0f s (l'air chauffe peu à peu)" % t)
	var slow = Climate.new()
	slow.ice = 1.0
	slow.level = 1
	var t1 := 0.0
	while not slow.windshield_clear() and t1 < 300.0:
		slow.update(0.1, true, false)
		t1 += 0.1
	check(t1 > t * 1.8, "chauffage à 1 : bien plus lent (%.0f s)" % t1)
	var w = Climate.new()
	w.warmth = 1.0
	check(w.air_heat() > 0.99 and Climate.new().air_heat() < 0.2, "air froid au démarrage, chaud moteur chaud")
	for i in 3000:
		w.update(0.1, false, false)
	check(w.warmth < 0.1 and w.ice > 0.0, "moteur coupé longtemps : il refroidit et le givre revient")

func test_windshield_flakes() -> void:
	print("flocons sur le pare-brise et balais")
	var f = WindshieldFlakes.new()
	for i in 50:
		f.update(0.1, 0.0, false, false)
	var parked: float = f.clock
	var f2 = WindshieldFlakes.new()
	for i in 50:
		f2.update(0.1, 15.0, false, true)
	check(f2.clock > parked * 5.0, "en roulant, les flocons se posent et fondent bien plus vite qu'à l'arrêt")
	check(f2.density > f.density, "en roulant, plus de flocons sur la vitre")
	check(f2.sweep == 0.0 and f2.wiped_at(0, 0.5) < 0.0, "balais au repos : rien n'est balayé")
	# un demi-aller : la moitié basse de la course est balayée, pas le haut
	while f2.sweep < 0.5:
		f2.update(0.02, 15.0, true, true)
	check(f2.wiped_at(0, 0.3) > 0.0 and f2.wiped_at(1, 0.3) > 0.0, "les deux balais effacent les flocons sur leur passage")
	check(f2.wiped_at(0, 0.95) < 0.0, "le haut de la course n'est pas encore balayé")
	while f2.sweep < 0.99:
		f2.update(0.02, 15.0, true, true)
	check(f2.wiped_at(0, 1.0) > 0.0, "en haut de course tout l'arc est balayé")
	check(absf(f2.angle(0) - WindshieldFlakes.WIPERS[0].a1) < 0.05, "le balai conducteur atteint sa butée")
	# moteur coupé : les balais reviennent au repos
	for i in 100:
		f2.update(0.05, 0.0, true, false)
	check(f2.sweep == 0.0, "moteur coupé, les balais reviennent en bas")
	var f3 = WindshieldFlakes.new()
	for i in 100:
		f3.update(0.1, 0.0, false, true, 3)
	check(f3.melt > 0.5, "le chauffage fait fondre les flocons plus vite")
	f3.update(0.05, 0.0, true, true)
	check(f3.reach < 0.1, "à la mise en marche, la couche de neige n'est pas encore dégagée")
	while f3.sweep < 0.6:
		f3.update(0.02, 0.0, true, true)
	check(f3.reach >= 0.6 and f3.reach < 0.7, "la neige est dégagée jusqu'où le balai est allé")
