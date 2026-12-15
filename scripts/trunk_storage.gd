extends RefCounted
## Le coffre du taxi : quatre emplacements sur le tapis, à côté de la roue de secours.
## Logique pure (testée en headless) ; les objets eux-mêmes sont des Node3D (carry_item.gd).

const DoorRules = preload("res://scripts/door_rules.gd")

## Emplacements, repère voiture (y = dessus du tapis). La roue de secours occupe la gauche (x < -0.2).
const SLOTS := [
	Vector3(0.02, 0.51, 1.87), Vector3(0.44, 0.51, 1.87),
	Vector3(0.02, 0.51, 2.11), Vector3(0.44, 0.51, 2.11),
]
const CAPACITY := 4
const REACH := 1.35               # m : distance jusqu'à l'objet visé pour le prendre
const AIM_COS := 0.8              # cos de l'angle max entre le regard et l'objet (~37°)

var slots: Array = [null, null, null, null]   # objet rangé dans chaque emplacement, ou null

func count() -> int:
	var n := 0
	for s in slots:
		if s != null:
			n += 1
	return n

func is_full() -> bool:
	return count() >= CAPACITY

## Range l'objet au premier emplacement libre ; renvoie son indice, ou -1 si le coffre est plein.
func store(item) -> int:
	if slots.has(item):
		return slots.find(item)
	for i in CAPACITY:
		if slots[i] == null:
			slots[i] = item
			return i
	return -1

## Sort l'objet du coffre (s'il y était) ; renvoie true s'il y était.
func take(item) -> bool:
	var i := slots.find(item)
	if i < 0:
		return false
	slots[i] = null
	return true

func contains(item) -> bool:
	return slots.has(item)

func items() -> Array:
	return slots.filter(func(s): return s != null)

## Peut-on poser / prendre dans le coffre d'ici ? Il faut qu'il soit ouvert et qu'on se tienne derrière.
static func can_reach(car: Transform3D, player_pos: Vector3, trunk_open_amount: float) -> bool:
	if trunk_open_amount < 0.8:
		return false
	var spot := car * DoorRules.LIDS["TRUNK"].spot
	return Vector2(player_pos.x - spot.x, player_pos.z - spot.z).length() < DoorRules.LID_RADIUS

## Parmi des positions d'objets, l'indice de celui qu'on regarde (le plus dans l'axe), sinon -1.
static func aimed(positions: Array, eye: Vector3, forward: Vector3) -> int:
	var best := -1
	var best_cos := AIM_COS
	for i in positions.size():
		var d: Vector3 = positions[i] - eye
		var dist := d.length()
		if dist > 2.1 or dist < 0.01:          # regard à 1,6 m : un objet au sol reste à portée
			continue
		var flat := Vector2(d.x, d.z).length()
		if flat > REACH:
			continue
		var c := d.normalized().dot(forward.normalized())
		if c > best_cos:
			best_cos = c
			best = i
	return best
