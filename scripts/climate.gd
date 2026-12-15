extends RefCounted
## Chauffage / ventilation : 0 = arrêt, 1 à 3 = puissance.
## Le moteur chauffe peu à peu : l'air soufflé est froid au démarrage, puis de plus en plus chaud.
## Sans chauffage, la buée envahit les vitres (plus vite avec un passager qui respire).
## Givre : au début de la nuit le pare-brise est gelé ; seul l'air chaud des bouches de
## dégivrage le fait fondre (moteur allumé + chauffage), les essuie-glaces n'y peuvent rien.

const MAX_LEVEL := 3
const MIST_RATE := 1.0 / 100.0      # par seconde, seul, chauffage coupé
const CLEAR_RATE := 1.0 / 15.0      # par seconde et par cran de chauffage (air chaud)
const WARM_UP := 1.0 / 20.0         # moteur chaud en ~20 s
const COOL_DOWN := 1.0 / 150.0      # moteur coupé : refroidit en ~2 min 30
const DEFROST_RATE := 1.0 / 30.0    # givre fondu par seconde et par cran, air chaud
const COLD_AIR := 0.15              # efficacité de l'air encore froid
const REFREEZE_RATE := 1.0 / 300.0  # moteur coupé et froid : le givre revient (5 min)

var level := 0
var mist := 0.0
var warmth := 0.0                   # 0 = moteur froid, 1 = à température
var ice := 0.0                      # givre sur le pare-brise, 0 = net, 1 = opaque

func cycle() -> void:
	level = (level + 1) % (MAX_LEVEL + 1)

func effective_level(engine_on: bool) -> int:
	return level if engine_on else 0

## Efficacité de l'air soufflé (froid au démarrage, chaud ensuite).
func air_heat() -> float:
	return COLD_AIR + (1.0 - COLD_AIR) * warmth

## Le pare-brise est-il assez dégagé pour voir la route ?
func windshield_clear() -> bool:
	return ice < 0.15

func update(delta: float, engine_on: bool, passenger_aboard: bool) -> void:
	warmth = move_toward(warmth, 1.0 if engine_on else 0.0, (WARM_UP if engine_on else COOL_DOWN) * delta)
	var heat := effective_level(engine_on)
	if heat == 0:
		mist += MIST_RATE * (2.0 if passenger_aboard else 1.0) * delta
	else:
		mist -= CLEAR_RATE * heat * (0.5 + 0.5 * warmth) * delta
	mist = clampf(mist, 0.0, 1.0)
	if heat > 0:
		ice -= DEFROST_RATE * heat * air_heat() * delta
	elif not engine_on and warmth < 0.1:
		ice += REFREEZE_RATE * delta
	ice = clampf(ice, 0.0, 1.0)
