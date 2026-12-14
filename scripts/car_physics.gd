extends RefCounted
## Modèle d'adhérence : la voiture tient la route, sauf freinage à fond lancé.

const HARD_BRAKE := 0.95        # gâchette quasiment à fond
const SLIDE_MIN_SPEED := 8.0    # m/s (~29 km/h)
const SLIDE_GRIP := 0.15
const LATERAL_DAMP := 18.0      # plus c'est haut, moins ça dérape

static func grip_factor(brake: float, forward_speed: float) -> float:
	if brake >= HARD_BRAKE and forward_speed > SLIDE_MIN_SPEED:
		return SLIDE_GRIP
	return 1.0

static func lateral_after(lateral: Vector3, grip: float, delta: float) -> Vector3:
	return lateral * exp(-LATERAL_DAMP * grip * delta)
