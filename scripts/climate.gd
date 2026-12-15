extends RefCounted
## Chauffage / ventilation : 0 = arrêt, 1 à 3 = puissance.
## Sans chauffage, la buée envahit les vitres (plus vite avec un passager qui respire).

const MAX_LEVEL := 3
const MIST_RATE := 1.0 / 100.0      # par seconde, seul, chauffage coupé
const CLEAR_RATE := 1.0 / 15.0      # par seconde et par cran de chauffage

var level := 0
var mist := 0.0

func cycle() -> void:
	level = (level + 1) % (MAX_LEVEL + 1)

func effective_level(engine_on: bool) -> int:
	return level if engine_on else 0

func update(delta: float, engine_on: bool, passenger_aboard: bool) -> void:
	var heat := effective_level(engine_on)
	if heat == 0:
		mist += MIST_RATE * (2.0 if passenger_aboard else 1.0) * delta
	else:
		mist -= CLEAR_RATE * heat * delta
	mist = clampf(mist, 0.0, 1.0)
