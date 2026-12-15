extends RefCounted
## Neige accumulée sur le taxi (0 = propre, 1 = recouvert). Logique pure, testée en headless.

const SURFACES := ["windshield", "windshield_wiped", "hood", "left", "right", "rear"]
const MOVING_SPEED := 1.0        # m/s
const BLOW_OFF_SPEED := 8.0      # m/s (~30 km/h) : le vent de la course chasse la neige
const WIPE_RATE := 1.5           # par seconde, zone balayée
const DEFROST_RATE := 1.0 / 45.0 # par seconde et par cran de chauffage

## vitesses d'accumulation garé moteur coupé (par seconde) : tout est couvert en ~40 s
const PARKED_OFF := {"windshield": 1.0 / 35.0, "windshield_wiped": 1.0 / 35.0, "hood": 1.0 / 28.0,
	"left": 1.0 / 45.0, "right": 1.0 / 45.0, "rear": 1.0 / 40.0}
## garé moteur allumé : dégivrage lent, capot chaud qui fait fondre
const PARKED_ON := {"windshield": 1.0 / 150.0, "windshield_wiped": 1.0 / 150.0, "hood": -1.0 / 40.0,
	"left": 1.0 / 120.0, "right": 1.0 / 120.0, "rear": 1.0 / 150.0}

var levels := {}

func _init() -> void:
	for s in SURFACES:
		levels[s] = 0.0

func get_level(surface: String) -> float:
	return levels[surface]

## wind_local : vent dans le repère de la voiture (x = vers la droite, z = vers l'arrière)
## heater : puissance du chauffage (0..3), qui dégivre le pare-brise moteur allumé.
func update(delta: float, engine_on: bool, speed: float, wipers_on: bool, wind_local: Vector3, heater := 0) -> void:
	var v := absf(speed)
	var moving := v > MOVING_SPEED
	for s in SURFACES:
		var rate: float
		if not moving:
			rate = (PARKED_ON if engine_on else PARKED_OFF)[s]
		else:
			match s:
				"windshield", "windshield_wiped":
					rate = (1.0 / 120.0) * (1.0 + v / 25.0)
				"hood":
					if v > BLOW_OFF_SPEED:
						rate = -v / 200.0
					else:
						rate = PARKED_ON["hood"] if engine_on else 1.0 / 60.0
				"left", "right":
					rate = -v / 250.0 if v > BLOW_OFF_SPEED else 1.0 / 120.0
				"rear":
					rate = 1.0 / 100.0
		if rate > 0.0:
			if s == "left":
				rate *= 1.0 + maxf(0.0, wind_local.x) * 0.5
			elif s == "right":
				rate *= 1.0 + maxf(0.0, -wind_local.x) * 0.5
		if engine_on and heater > 0 and (s == "windshield" or s == "windshield_wiped"):
			rate -= heater * DEFROST_RATE
		levels[s] = clampf(levels[s] + rate * delta, 0.0, 1.0)
	if wipers_on and engine_on:
		levels["windshield_wiped"] = maxf(0.0, levels["windshield_wiped"] - WIPE_RATE * delta)
