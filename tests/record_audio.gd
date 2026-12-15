extends SceneTree
## Enregistre des extraits sonores en WAV : godot --headless --path . -s tests/record_audio.gd -- <dossier>

const AudioScript = preload("res://scripts/audio.gd")

func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "user://"
	_record(out, "radio_nocturne", 14.0, {"radio_kind": "music", "speed": 12.0, "wind_strength": 0.2})
	_record(out, "frequence_perdue", 12.0, {"radio_kind": "static", "speed": 0.0, "wind_strength": 0.3})
	_record(out, "chauffage_puissance_3", 8.0, {"fan_level": 3, "speed": 0.0, "wind_strength": 0.2})
	_record(out, "appel_cb_central", 4.0, {"speed": 8.0, "wind_strength": 0.3, "burst": true})
	# à pied à côté du taxi (moteur et Radio Nocturne étouffés) : quelques pas, on ouvre, on claque
	var ev := []
	for i in 7:
		ev.append([0.4 + i * 0.45, "footstep", null])
	ev.append([4.0, "door", "open"])
	ev.append([6.2, "door", "slam"])
	_record(out, "a_pied_pas_et_portiere", 8.0, {"radio_kind": "music", "outside": true, "speed": 0.0, "wind_strength": 0.35, "events": ev, "gain": 1.6})
	quit()

func _record(dir: String, name: String, seconds: float, opts: Dictionary) -> void:
	var a = AudioScript.new()
	for k in opts:
		if k != "burst" and k != "events" and k != "gain":
			a.set(k, opts[k])
	if opts.get("outside", false):
		a._out = 1.0
	var events: Array = opts.get("events", [])
	if opts.get("burst", false):
		a.radio_burst(1.5)
	var n := int(seconds * AudioScript.RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		if opts.get("burst", false):
			a._static = maxf(0.0, a._static - 1.0 / AudioScript.RATE)
		for e in events:
			if i == int(e[0] * AudioScript.RATE):
				if e[2] == null:
					a.call(e[1])
				else:
					a.call(e[1], e[2])
		var v := clampf(a.next_sample() * float(opts.get("gain", 2.5)), -1.0, 1.0)
		data.encode_s16(i * 2, int(v * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = int(AudioScript.RATE)
	wav.stereo = false
	wav.data = data
	wav.save_to_wav(dir.path_join(name + ".wav"))
	print("saved ", name)
	a.free()
