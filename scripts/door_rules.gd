extends RefCounted
## Règles de la portière conducteur (logique pure, testée en headless).
## Repère voiture : avant = -Z, conducteur à gauche.

const HINGE := Vector3(-0.89, 0.0, -0.5)          # charnière avant de la portière
const OUTSIDE_SPOT := Vector3(-1.4, 0.0, 0.45)      # où l'on se tient pour ouvrir / après être sorti
const ENTER_RADIUS := 1.3
const MAX_SPEED := 1.0                              # m/s : au-delà, on ne monte ni ne descend

static func can_enter(car: Transform3D, player_pos: Vector3, car_speed: float) -> bool:
	if absf(car_speed) > MAX_SPEED:
		return false
	var spot := car * OUTSIDE_SPOT
	return Vector2(player_pos.x - spot.x, player_pos.z - spot.z).length() < ENTER_RADIUS

static func can_exit(car_speed: float) -> bool:
	return absf(car_speed) <= MAX_SPEED
