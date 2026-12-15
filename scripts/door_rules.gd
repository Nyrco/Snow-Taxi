extends RefCounted
## Règles des portières (logique pure, testée en headless).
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

# ---------------------------------------------------------------- les quatre portières

## Charnière (bord avant), côté (-1 gauche / +1 droite) et longueur de chaque portière.
const DOORS := {
	"FL": {"hinge": Vector3(-0.89, 0.0, -0.5), "side": -1.0, "length": 0.92},
	"FR": {"hinge": Vector3(0.89, 0.0, -0.5), "side": 1.0, "length": 0.92},
	"RL": {"hinge": Vector3(-0.89, 0.0, 0.42), "side": -1.0, "length": 0.83},
	"RR": {"hinge": Vector3(0.89, 0.0, 0.42), "side": 1.0, "length": 0.83},
}
const OPEN_DEG := 70.0
const DOOR_RADIUS := 0.9          # distance à la poignée pour ouvrir une portière à pied
const PASSENGER_DOOR := "RR"      # le client s'assoit derrière, à droite

## Rotation (autour de Y) d'une portière ouverte à t (0 fermée, 1 grande ouverte) : vers l'extérieur.
static func open_angle(door_name: String, t: float) -> float:
	return DOORS[door_name].side * deg_to_rad(OPEN_DEG) * clampf(t, 0.0, 1.0)

const ENTER_BIAS := 0.3           # m : à distance presque égale, la touche fait monter au volant

## Où l'on se tient pour ouvrir cette portière (dehors, devant sa poignée, près du bord arrière).
static func door_spot(door_name: String) -> Vector3:
	if LIDS.has(door_name):
		return LIDS[door_name].spot
	var d: Dictionary = DOORS[door_name]
	return d.hinge + Vector3(d.side * 0.55, 0.0, d.length * 0.85)

# ---------------------------------------------------------------- capot et coffre

## Charnière (axe X) côté pare-brise pour le capot, côté lunette pour le coffre ; angle d'ouverture
## (rotation.x, positif = l'avant se lève) ; où se tenir pour l'ouvrir.
const LIDS := {
	"HOOD": {"hinge": Vector3(0.0, 0.88, -0.87), "open_deg": 55.0, "spot": Vector3(0.0, 0.0, -2.85)},
	"TRUNK": {"hinge": Vector3(0.0, 0.9, 1.71), "open_deg": -65.0, "spot": Vector3(0.0, 0.0, 2.85)},
}
const LID_RADIUS := 1.1

## Rotation (autour de X) du capot ou du coffre ouvert à t.
static func lid_angle(lid_name: String, t: float) -> float:
	return deg_to_rad(LIDS[lid_name].open_deg) * clampf(t, 0.0, 1.0)

## Nom affiché dans les indications.
static func label(door_name: String) -> String:
	match door_name:
		"HOOD": return "le capot"
		"TRUNK": return "le coffre"
	return "la portière"

## Portière (autre que celle du conducteur), capot ou coffre qu'on peut ouvrir ou fermer d'ici, sinon "".
static func door_near(car: Transform3D, player_pos: Vector3, car_speed: float) -> String:
	if absf(car_speed) > MAX_SPEED:
		return ""
	var best := ""
	var best_d := DOOR_RADIUS
	for door_name in ["FR", "RL", "RR", "HOOD", "TRUNK"]:
		var spot := car * door_spot(door_name)
		var dist := Vector2(player_pos.x - spot.x, player_pos.z - spot.z).length()
		if LIDS.has(door_name):
			dist *= DOOR_RADIUS / LID_RADIUS     # le capot et le coffre sont larges : on y accède de plus loin
		if dist < best_d:
			best_d = dist
			best = door_name
	return best

## À pied, ce que fait la touche d'action ici : "enter" (monter au volant), le nom d'une autre
## portière (l'ouvrir / la fermer) ou "" ; on choisit la plus proche des deux.
static func interaction(car: Transform3D, player_pos: Vector3, car_speed: float) -> String:
	var other := door_near(car, player_pos, car_speed)
	if not can_enter(car, player_pos, car_speed):
		return other
	if other == "":
		return "enter"
	var spot := car * OUTSIDE_SPOT
	var d_enter := Vector2(player_pos.x - spot.x, player_pos.z - spot.z).length()
	var o := car * door_spot(other)
	var d_other := Vector2(player_pos.x - o.x, player_pos.z - o.z).length()
	return other if d_other < d_enter - ENTER_BIAS else "enter"
