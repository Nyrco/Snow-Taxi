extends CanvasLayer
## Interface minimale : objectif, bulles de dialogue, choix, titre, fin de nuit.

var objective: Label
var hint: Label
var dialogue_box: PanelContainer
var speaker_label: Label
var text_label: Label
var choices_label: Label
var fade: ColorRect
var big_label: Label
var _dialogue_time := 0.0

func _ready() -> void:
	objective = _label(20, Color(0.85, 0.9, 1.0))
	objective.position = Vector2(24, 20)
	add_child(objective)
	hint = _label(18, Color(0.6, 1.0, 0.7))
	hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	hint.position.y = 70
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(hint)

	dialogue_box = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.6)
	sb.set_content_margin_all(14)
	sb.set_corner_radius_all(6)
	dialogue_box.add_theme_stylebox_override("panel", sb)
	dialogue_box.anchor_left = 0.2
	dialogue_box.anchor_right = 0.8
	dialogue_box.anchor_top = 1.0
	dialogue_box.anchor_bottom = 1.0
	dialogue_box.offset_top = -170
	dialogue_box.offset_bottom = -60
	add_child(dialogue_box)
	var vb := VBoxContainer.new()
	dialogue_box.add_child(vb)
	speaker_label = _label(18, Color(1.0, 0.8, 0.4))
	vb.add_child(speaker_label)
	text_label = _label(22, Color(0.95, 0.95, 0.95))
	text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(text_label)
	dialogue_box.visible = false

	choices_label = _label(20, Color(0.7, 0.9, 1.0))
	choices_label.anchor_left = 0.2
	choices_label.anchor_right = 0.8
	choices_label.anchor_top = 1.0
	choices_label.anchor_bottom = 1.0
	choices_label.offset_top = -50
	choices_label.offset_bottom = -20
	choices_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(choices_label)

	fade = ColorRect.new()
	fade.color = Color(0, 0, 0, 1)
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fade)
	big_label = _label(56, Color(0.9, 0.93, 1.0))
	big_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	big_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	big_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(big_label)

func _label(size: int, color: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	return l

func _process(delta: float) -> void:
	if dialogue_box.visible:
		_dialogue_time += delta
		if _dialogue_time > 7.0 and choices_label.text == "":
			dialogue_box.visible = false

func show_title() -> void:
	big_label.text = "SNOW TAXI"
	var sub := _label(20, Color(0.7, 0.75, 0.85))
	sub.text = "Accélérer : Z/W ou gâchette droite    Freiner : S ou gâchette gauche (à fond = dérapage)\nTourner : Q/A-D ou stick gauche    Regarder : souris ou stick droit    Réponses : 1/2 ou LB/RB\nMoteur : E ou Y    Essuie-glaces : R ou X    Radio : T ou croix haut    Chauffage : H ou croix bas\nDescendre / monter (à l'arrêt) : F ou B    À pied : ZQSD/WASD ou stick gauche, Maj ou L3 pour courir"
	sub.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.position = Vector2(-sub.get_minimum_size().x * 0.5, -120)
	add_child(sub)
	var t := create_tween()
	t.tween_interval(3.5)
	t.tween_property(fade, "color:a", 0.0, 2.0)
	t.parallel().tween_property(big_label, "modulate:a", 0.0, 2.0)
	t.parallel().tween_property(sub, "modulate:a", 0.0, 2.0)
	t.tween_callback(sub.queue_free)

func show_end(rides: int) -> void:
	big_label.text = "Fin de la nuit.\n\n%d courses.\nLa neige tombe toujours." % rides
	big_label.modulate.a = 0.0
	var sub := _label(20, Color(0.7, 0.75, 0.85))
	sub.text = "Entrée / Start : reprendre le service"
	sub.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	sub.position = Vector2(-sub.get_minimum_size().x * 0.5, -100)
	sub.modulate.a = 0.0
	add_child(sub)
	var t := create_tween()
	t.tween_interval(2.0)
	t.tween_property(fade, "color:a", 1.0, 3.0)
	t.tween_property(big_label, "modulate:a", 1.0, 1.5)
	t.tween_property(sub, "modulate:a", 1.0, 1.0)

func say(speaker: String, text: String, is_radio: bool) -> void:
	speaker_label.text = ("[RADIO]  " + speaker) if is_radio else speaker
	speaker_label.add_theme_color_override("font_color", Color(0.5, 0.9, 1.0) if is_radio else Color(1.0, 0.8, 0.4))
	text_label.text = text
	text_label.visible_ratio = 0.0
	create_tween().tween_property(text_label, "visible_ratio", 1.0, clampf(text.length() * 0.03, 0.4, 3.0))
	dialogue_box.visible = true
	_dialogue_time = 0.0

func show_choices(a: String, b: String) -> void:
	choices_label.text = "[1 / LB]  %s          [2 / RB]  %s" % [a, b]

func hide_choices() -> void:
	choices_label.text = ""

func set_objective(text: String) -> void:
	objective.text = text

func set_hint(text: String) -> void:
	hint.text = text
