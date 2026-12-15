extends RefCounted
## Taximètre : prise en charge + kilomètres + attente.

const BASE_FARE := 3.10
const PER_KM := 1.25
const PER_MIN_WAIT := 0.60
const WAIT_SPEED := 2.0       # m/s : en dessous, on compte l'attente

var running := false
var fare := 0.0

func start() -> void:
	running = true
	fare = BASE_FARE

func stop() -> void:
	running = false

func update(delta: float, meters: float) -> void:
	if not running or delta <= 0.0:
		return
	fare += meters / 1000.0 * PER_KM
	if meters / delta < WAIT_SPEED:
		fare += delta / 60.0 * PER_MIN_WAIT
