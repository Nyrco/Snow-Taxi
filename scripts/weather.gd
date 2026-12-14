extends RefCounted
## Vent : alternance d'accalmies et de rafales, direction qui tourne autour d'un vent dominant.

const MAX_WIND := 4.0     # m/s horizontaux

var wind := Vector3.ZERO
var _target := Vector3.ZERO
var _timer := 0.0
var _prevailing := 0.0
var _rng := RandomNumberGenerator.new()

func _init(seed_value := 0) -> void:
	if seed_value != 0:
		_rng.seed = seed_value
	else:
		_rng.randomize()
	_prevailing = _rng.randf_range(0.0, TAU)

## Force une rafale immédiate (pour les scènes scriptées et les captures).
func force(target: Vector3) -> void:
	_target = target.limit_length(MAX_WIND)
	wind = _target
	_timer = 8.0

func update(delta: float) -> void:
	_timer -= delta
	if _timer <= 0.0:
		var strength := _rng.randf_range(0.0, 0.6) if _rng.randf() < 0.4 else _rng.randf_range(1.5, MAX_WIND)
		var angle := _prevailing + _rng.randf_range(-1.0, 1.0)
		_target = Vector3(cos(angle), 0.0, sin(angle)) * strength
		_timer = _rng.randf_range(3.0, 9.0)
	wind = wind.lerp(_target, 1.0 - exp(-delta * 0.8))
	wind.y = 0.0
	wind = wind.limit_length(MAX_WIND)

func strength01() -> float:
	return wind.length() / MAX_WIND
