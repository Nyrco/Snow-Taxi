extends SceneTree
## Pare-brise qui se recouvre sans essuie-glaces : à l'arrêt (0 à 20 s) puis à 50 km/h.
## xvfb-run godot --path . -s tests/screenshot_windshield_cover.gd -- <dossier>

const SnowCover = preload("res://scripts/snow_cover.gd")

var frame := 0
var main: Node
var out_dir := "user://"
var simulated := 0.0

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	main = load("res://scenes/main.tscn").instantiate()
	main.cold_start = false
	root.add_child(main)

## Fait passer le temps de la neige d'un coup (la scène, elle, ne bouge pas).
func _advance(seconds: float, speed: float) -> void:
	var c = SnowCover.new()
	c.levels = _frozen.duplicate()
	var t := 0.0
	while t < seconds - 0.001:
		c.update(0.1, true, speed, false, Vector3.ZERO, 0)
		t += 0.1
	_frozen = c.levels.duplicate()
	simulated += seconds

var _frozen := {}

func _process(_delta: float) -> bool:
	frame += 1
	if main == null or main.car == null:
		return false
	main.weather.force(Vector3.ZERO)
	if not _frozen.is_empty():
		main.car.cover.levels = _frozen.duplicate()   # le jeu n'ajoute rien entre deux images
	match frame:
		100:
			_frozen = SnowCover.new().levels.duplicate()
			simulated = 0.0
		110: _shot("s1_arret_0s")
		111: _advance(5.0, 0.0)
		120: _shot("s2_arret_5s")
		121: _advance(5.0, 0.0)
		130: _shot("s3_arret_10s")
		131: _advance(5.0, 0.0)
		140: _shot("s4_arret_15s")
		141: _advance(5.0, 0.0)
		150: _shot("s5_arret_20s")
		151:
			_frozen = SnowCover.new().levels.duplicate()
			simulated = 0.0
		160: _advance(3.5, 13.9)
		170: _shot("s6_50kmh_3s5")
		171: _advance(3.5, 13.9)
		180: _shot("s7_50kmh_7s")
		200:
			return true
	return false

func _shot(name: String) -> void:
	root.get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	print("saved %s  t=%.1f s  couverture=%.2f" % [name, simulated, main.car.cover.get_level("windshield_wiped")])
