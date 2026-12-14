extends Node
## Sons générés : vent, moteur, grésillement radio. Aucun fichier audio.

const RATE := 22050.0
var speed := 0.0
var engine_on := true
var wind_strength := 0.3   # 0..1
var _player: AudioStreamPlayer
var _playback: AudioStreamGeneratorPlayback
var _phase := 0.0
var _wind := 0.0
var _wind2 := 0.0
var _t := 0.0
var _static := 0.0

func _ready() -> void:
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = RATE
	gen.buffer_length = 0.15
	_player = AudioStreamPlayer.new()
	_player.stream = gen
	_player.volume_db = -6.0
	add_child(_player)
	_player.play()
	_playback = _player.get_stream_playback()

func radio_burst(duration := 1.2) -> void:
	_static = maxf(_static, duration)

func _process(delta: float) -> void:
	if _playback == null:
		return
	_static = maxf(0.0, _static - delta)
	var freq := 32.0 + absf(speed) * 3.5
	var frames := _playback.get_frames_available()
	for i in frames:
		_t += 1.0 / RATE
		_phase = fmod(_phase + freq / RATE, 1.0)
		var engine := 0.0 if not engine_on else (sin(TAU * _phase) + 0.45 * sin(2.0 * TAU * _phase) + 0.2 * sin(3.0 * TAU * _phase)) * 0.06
		var n := randf_range(-1.0, 1.0)
		_wind = _wind * 0.996 + n * 0.004
		_wind2 = _wind2 * 0.9 + n * 0.1
		var gust := 0.35 + wind_strength * 1.1
		var wind := (_wind * 3.5 + _wind2 * 0.03) * gust
		var s := engine + wind
		if _static > 0.0:
			s += n * 0.12 * minf(_static, 1.0) * (0.6 + 0.4 * sin(_t * 60.0))
		_playback.push_frame(Vector2(s, s))
