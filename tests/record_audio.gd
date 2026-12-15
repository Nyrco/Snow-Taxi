extends SceneTree
## Enregistre des extraits sonores en WAV : godot --headless --path . -s tests/record_audio.gd -- <dossier>

const AudioScript = preload("res://scripts/audio.gd")

func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "user://"
	_record(out, "radio_nocturne", 14.0, {"radio_kind": "music", "speed": 12.0, "wind_strength": 0.2})
	_record(out, "frequence_perdue", 12.0, {"radio_kind": "static", "speed": 0.0, "wind_strength": 0.3})
	_record(out, "chauffage_puissance_3", 8.0, {"fan_level": 3, "speed": 0.0, "wind_strength": 0.2})
	_record(out, "appel_cb_central", 4.0, {"speed": 8.0, "wind_strength": 0.3, "burst": true})
	quit()

func _record(dir: String, name: String, seconds: float, opts: Dictionary) -> void:
	var a = AudioScript.new()
	for k in opts:
		if k != "burst":
			a.set(k, opts[k])
	if opts.get("burst", false):
		a.radio_burst(1.5)
	var n := int(seconds * AudioScript.RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		if opts.get("burst", false):
			a._static = maxf(0.0, a._static - 1.0 / AudioScript.RATE)
		var v := clampf(a.next_sample() * 2.5, -1.0, 1.0)
		data.encode_s16(i * 2, int(v * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = int(AudioScript.RATE)
	wav.stereo = false
	wav.data = data
	wav.save_to_wav(dir.path_join(name + ".wav"))
	print("saved ", name)
	a.free()
