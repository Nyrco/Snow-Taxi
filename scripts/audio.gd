extends Node
## Sons générés : vent, moteur, ventilation, autoradio (musique / parasites), CB. Aucun fichier audio.

const WebAudio = preload("res://scripts/web_audio.gd")
const RATE := 22050.0
# Radio Nocturne : la mineur — fa — do — sol, arpèges lents
const CHORDS := [[220.0, 261.63, 329.63], [174.61, 220.0, 261.63], [130.81, 164.81, 196.0], [196.0, 246.94, 293.66]]
const ARP := [0, 1, 2, 1, 2, 0]
const NOTE_LEN := 0.42

var speed := 0.0
var engine_on := true
var wind_strength := 0.3   # 0..1
var radio_kind := ""       # "", "music", "static"
var fan_level := 0         # 0..3
var outside := false       # chauffeur à pied : moteur et radio étouffés, vent plus fort

var _player: AudioStreamPlayer
var _playback: AudioStreamGeneratorPlayback
var _phase := 0.0
var _wind := 0.0
var _wind2 := 0.0
var _fan := 0.0
var _t := 0.0
var _static := 0.0
# musique
var _note_t := 0.0
var _note_i := 0
var _note_freq := 220.0
var _note_phase := 0.0
var _bass_phase := 0.0
var _echo := PackedFloat32Array()
var _echo_i := 0
# fréquence perdue
var _lost := 0.0
var _sweep_phase := 0.0
var _beep_phase := 0.0
var _fan_gain := 0.0
var _radio_gain := 0.0
var _out := 0.0
var _radio_lp := 0.0
var _step_age := 9.0
var _step_lp := 0.0
var _click_age := 9.0
var _slam_age := 9.0
var _eng_gain := 1.0
var _eng_lp1 := 0.0
var _eng_lp2 := 0.0
var _web := false           # navigateur : le synthé tourne dans un AudioWorklet (web_audio.gd)
var _web_t := 0.0

func _init() -> void:
	_echo.resize(int(0.33 * RATE))

func _ready() -> void:
	if OS.has_feature("web"):
		_web = true
		WebAudio.start()
		return
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = RATE
	gen.buffer_length = 0.15
	_player = AudioStreamPlayer.new()
	_player.stream = gen
	_player.volume_db = -6.0
	_player.playback_type = AudioServer.PLAYBACK_TYPE_STREAM   # navigateur : son généré, pas un échantillon
	add_child(_player)
	_player.play()
	_playback = _player.get_stream_playback()

## Pas dans la neige : crissement court.
func footstep() -> void:
	_step_age = 0.0
	if _web:
		WebAudio.event("step")

## Portière : "open" (déclic de la serrure) ou "slam" (claquement sourd).
func door(kind: String) -> void:
	if kind == "slam":
		_slam_age = 0.0
	else:
		_click_age = 0.0
	if _web:
		WebAudio.event("slam" if kind == "slam" else "open")

func radio_burst(duration := 1.2) -> void:
	_static = maxf(_static, duration)
	if _web:
		WebAudio.event("burst", duration)

func _process(delta: float) -> void:
	if _web:
		_web_t -= delta
		if _web_t <= 0.0:          # l'état du jeu, ~20 fois par seconde (le worklet lisse lui-même)
			_web_t = 0.05
			WebAudio.params(speed, engine_on, wind_strength, radio_kind, fan_level, outside)
		return
	if _playback == null:
		return
	_static = maxf(0.0, _static - delta)
	var frames := _playback.get_frames_available()
	for i in frames:
		var v := next_sample()
		_playback.push_frame(Vector2(v, v))

## Un échantillon du mélange (moteur, vent, ventilation, autoradio, CB).
func next_sample() -> float:
	var dt := 1.0 / RATE
	_t += dt
	var n := randf_range(-1.0, 1.0)
	_out += ((1.0 if outside else 0.0) - _out) * 0.0004
	# moteur : impulsions d'échappement (riches en harmoniques, audibles sur un haut-parleur de téléphone)
	# + fondamentale grave ; le régime et le filtre montent avec la vitesse
	var load01 := minf(absf(speed) / 20.0, 1.0)
	_phase = fmod(_phase + (26.0 + absf(speed) * 2.8) * dt, 1.0)
	var engine := 0.0
	_eng_gain += ((1.0 if engine_on else 0.0) - _eng_gain) * 0.0006
	if _eng_gain > 0.001:
		var pulse := exp(-_phase * 7.0) - 0.14 + n * 0.25 * exp(-_phase * 12.0)
		var a := 1.0 - exp(-TAU * (260.0 + 520.0 * load01) * dt)
		_eng_lp1 += (pulse - _eng_lp1) * a
		_eng_lp2 += (_eng_lp1 - _eng_lp2) * a
		engine = (_eng_lp2 * 0.55 + sin(TAU * _phase) * 0.05) * (0.75 + 0.5 * load01) * _eng_gain
	# vent
	_wind = _wind * 0.996 + n * 0.004
	_wind2 = _wind2 * 0.9 + n * 0.1
	var wind := (_wind * 3.5 + _wind2 * 0.03) * (0.35 + wind_strength * 1.1)
	# ventilation : souffle doux
	_fan_gain += (fan_level * 0.035 - _fan_gain) * 0.0005
	_fan = _fan * 0.85 + n * 0.15
	# taxi fermé : le vent est étouffé ; dehors il domine
	var s := engine * lerpf(1.0, 0.55, _out) + wind * lerpf(0.45, 1.35, _out) + _fan * _fan_gain * 2.8 * (1.0 - _out)
	# autoradio
	var music_on := radio_kind == "music"
	var lost_on := radio_kind == "static"
	_radio_gain += ((1.0 if (music_on or lost_on) else 0.0) - _radio_gain) * 0.001
	if _radio_gain > 0.001:
		var r := 0.0
		if music_on:
			_note_t += dt
			if _note_t >= NOTE_LEN:
				_note_t = 0.0
				_note_i += 1
				var chord: Array = CHORDS[int(_note_i / ARP.size()) % CHORDS.size()]
				_note_freq = chord[ARP[_note_i % ARP.size()]] * (2.0 if _note_i % 12 >= 6 else 1.0)
			_note_phase = fmod(_note_phase + _note_freq * dt, 1.0)
			var env := exp(-_note_t * 4.0)
			var tone := (sin(TAU * _note_phase) + 0.25 * sin(3.0 * TAU * _note_phase)) * env * 0.05
			var root: float = CHORDS[int(_note_i / ARP.size()) % CHORDS.size()][0]
			_bass_phase = fmod(_bass_phase + root * 0.5 * dt, 1.0)
			tone += sin(TAU * _bass_phase) * 0.02
			var echoed := _echo[_echo_i]
			_echo[_echo_i] = tone + echoed * 0.45
			_echo_i = (_echo_i + 1) % _echo.size()
			r = tone + echoed * 0.5 + n * 0.004
		elif lost_on:
			_lost = _lost * 0.7 + n * 0.3
			_sweep_phase = fmod(_sweep_phase + (260.0 + 140.0 * sin(_t * 0.23)) * dt, 1.0)
			r = _lost * 0.05 + sin(TAU * _sweep_phase) * 0.012 * (0.5 + 0.5 * sin(_t * 0.7))
			if fmod(_t, 4.3) < 0.6 and fmod(_t * 6.0, 1.0) < 0.5:   # bips lointains
				_beep_phase = fmod(_beep_phase + 880.0 * dt, 1.0)
				r += sin(TAU * _beep_phase) * 0.015
		# dehors, l'autoradio s'entend à travers la carrosserie : plus faible et plus sourd
		_radio_lp += (r - _radio_lp) * lerpf(1.0, 0.12, _out)
		s += _radio_lp * _radio_gain * lerpf(1.0, 0.35, _out)
	# pas dans la neige
	if _step_age < 0.2:
		_step_age += dt
		var crunch := n * exp(-_step_age * 22.0)
		if randf() < 0.06:
			crunch += randf_range(-1.0, 1.0) * exp(-_step_age * 12.0)
		_step_lp += (crunch - _step_lp) * 0.35
		s += _step_lp * 1.4
	# portière
	if _click_age < 0.08:
		_click_age += dt
		s += (n * 0.5 + (0.4 if fmod(_click_age * 900.0, 1.0) < 0.5 else -0.4)) * exp(-_click_age * 70.0) * 0.35
	if _slam_age < 0.5:
		_slam_age += dt
		s += sin(TAU * 62.0 * _slam_age) * exp(-_slam_age * 11.0) * 0.55 + n * exp(-_slam_age * 45.0) * 0.3
	# CB du central
	if _static > 0.0:
		s += n * 0.12 * minf(_static, 1.0) * (0.6 + 0.4 * sin(_t * 60.0))
	return s
