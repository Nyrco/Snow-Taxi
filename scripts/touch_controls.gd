extends Control
## Commandes tactiles (téléphone, navigateur) : joystick à gauche (volant / marcher),
## pédales et boutons à droite, glisser ailleurs sur l'écran pour tourner la tête.
## Affichées seulement sur un écran tactile. Multi-touch : chaque doigt est suivi par son index.

const STICK_RADIUS := 95.0
const LOOK_GAIN := 1.6

var main: Node                       # pour savoir si l'on est au volant ou à pied, et tourner la tête
var _buttons: Array = []             # [{action, label, rect, hold}]
var _finger_action := {}             # index du doigt -> action tenue
var _stick_finger := -1
var _stick_center := Vector2.ZERO
var _stick_vec := Vector2.ZERO
var _look_finger := -1
var _look_last := Vector2.ZERO       # dernière position du doigt qui regarde (déplacement calculé ici, par doigt)
var _font: Font
var _fullscreen := true              # navigateur : déjà en plein écran (ou lancé depuis l'écran d'accueil) ?
var _fs_check := 0.0

static func wanted() -> bool:
	return OS.get_cmdline_user_args().has("--touch") or DisplayServer.is_touchscreen_available() or OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios")

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = ThemeDB.fallback_font
	get_viewport().size_changed.connect(_layout)
	_layout()

func _layout() -> void:
	size = get_viewport_rect().size
	var w := size.x
	var h := size.y
	var r := 62.0
	_buttons = [
		# pédales (tenues), en bas à droite
		{"action": "accelerate_key", "label": "GAZ", "pos": Vector2(w - 95, h - 110), "r": 78.0, "hold": true},
		{"action": "brake_key", "label": "FREIN", "pos": Vector2(w - 255, h - 80), "r": r, "hold": true},
		# actions ponctuelles
		{"action": "interact", "label": "F", "sub": "porte", "pos": Vector2(w - 95, h - 285), "r": 48.0, "hold": false},
		{"action": "engine", "label": "E", "sub": "moteur", "pos": Vector2(w - 205, h - 235), "r": 42.0, "hold": false},
		{"action": "heater", "label": "H", "sub": "chauffage", "pos": Vector2(w - 305, h - 200), "r": 40.0, "hold": false},
		{"action": "wipers", "label": "R", "sub": "essuie-gl.", "pos": Vector2(w - 400, h - 140), "r": 38.0, "hold": false},
		{"action": "radio", "label": "T", "sub": "radio", "pos": Vector2(w - 490, h - 110), "r": 34.0, "hold": false},
		{"action": "choice_1", "label": "1", "pos": Vector2(w * 0.5 - 70, 150), "r": 34.0, "hold": false},
		{"action": "choice_2", "label": "2", "pos": Vector2(w * 0.5 + 70, 150), "r": 34.0, "hold": false},
		{"action": "sprint", "label": "»", "sub": "courir", "pos": Vector2(250, h - 255), "r": 34.0, "hold": true},
		{"action": "fullscreen", "label": "", "sub": "plein écran", "pos": Vector2(w - 50, 120), "r": 28.0, "hold": false},
	]
	queue_redraw()

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_touch_down(event.index, event.position)
		else:
			_touch_up(event.index)
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		if event.index == _stick_finger:
			_stick_vec = (event.position - _stick_center).limit_length(STICK_RADIUS) / STICK_RADIUS
			_apply_stick()
		elif event.index == _look_finger:
			# pas event.relative : dans le navigateur, avec deux doigts qui bougent (joystick + regard),
			# il peut être calculé depuis la position de l'autre doigt -> la caméra saute dans tous les sens
			var rel: Vector2 = event.position - _look_last
			_look_last = event.position
			if rel.length() < 250.0:
				_look(rel * LOOK_GAIN)
		get_viewport().set_input_as_handled()
		queue_redraw()

func _touch_down(index: int, pos: Vector2) -> void:
	for b in _buttons:
		if not _button_visible(b):
			continue
		if pos.distance_to(b.pos) <= b.r * 1.15:
			_finger_action[index] = b.action
			if b.action == "fullscreen":
				_go_fullscreen()
			else:
				_send(b.action, true)
			queue_redraw()
			return
	if pos.x < size.x * 0.4 and pos.y > size.y * 0.35 and _stick_finger < 0:
		_stick_finger = index
		_stick_center = pos
		_stick_vec = Vector2.ZERO
		_apply_stick()
	elif _look_finger < 0:
		_look_finger = index
		_look_last = pos
		_set_touch_looking(true)
	queue_redraw()

func _touch_up(index: int) -> void:
	if _finger_action.has(index):
		if _finger_action[index] != "fullscreen":
			_send(_finger_action[index], false)
		_finger_action.erase(index)
	if index == _stick_finger:
		_stick_finger = -1
		_stick_vec = Vector2.ZERO
		_apply_stick()
	if index == _look_finger:
		_look_finger = -1
		_set_touch_looking(false)
	queue_redraw()

## Une action comme si la touche était enfoncée / relâchée (déclenche aussi is_action_pressed).
func _send(action: String, pressed: bool) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = pressed
	e.strength = 1.0 if pressed else 0.0
	Input.parse_input_event(e)

## Le joystick : volant (axe X) au volant ; marcher (X et Y) à pied.
func _apply_stick() -> void:
	var v := _stick_vec
	var dead := 0.12
	for pair in [["steer_left", -v.x], ["steer_right", v.x], ["move_left", -v.x], ["move_right", v.x],
			["move_forward", -v.y], ["move_back", v.y]]:
		var amount: float = pair[1]
		if amount > dead:
			Input.action_press(pair[0], clampf((amount - dead) / (1.0 - dead), 0.0, 1.0))
		else:
			Input.action_release(pair[0])

func _look(rel: Vector2) -> void:
	if main == null:
		return
	if main.car.driver_inside:
		main.car.look(rel)
	elif main.player.active:
		main.player.look(rel)

func _set_touch_looking(on: bool) -> void:
	if main != null:
		main.car.touch_looking = on

func _driving() -> bool:
	return main == null or main.car.driver_inside

func _button_visible(b: Dictionary) -> bool:
	match b.action:
		"accelerate_key", "brake_key", "engine", "heater", "wipers", "radio":
			return _driving()
		"sprint":
			return not _driving()
		"choice_1", "choice_2":
			return main != null and main.hud.choices_label.text != ""
		"fullscreen":
			return not _fullscreen
	return true

## Navigateur : plein écran + paysage. Appelé juste après le toucher, le navigateur l'accepte.
func _go_fullscreen() -> void:
	if not OS.has_feature("web"):
		return
	JavaScriptBridge.eval("""(function(){var d=document.documentElement;
		var f=d.requestFullscreen||d.webkitRequestFullscreen; if(!f)return;
		var p=f.call(d,{navigationUI:'hide'});
		var lock=function(){if(screen.orientation&&screen.orientation.lock)screen.orientation.lock('landscape').catch(function(){});};
		if(p&&p.then)p.then(lock).catch(function(e){console.warn('plein ecran refuse : '+e);});else lock();})()""", true)

func _process(delta: float) -> void:
	_fs_check -= delta
	if _fs_check <= 0.0 and OS.has_feature("web"):
		_fs_check = 0.5
		_fullscreen = bool(JavaScriptBridge.eval("!!(document.fullscreenElement||document.webkitFullscreenElement)"
				+ "||matchMedia('(display-mode: fullscreen)').matches||matchMedia('(display-mode: standalone)').matches", true))
	queue_redraw()

func _draw() -> void:
	# joystick
	var base := _stick_center if _stick_finger >= 0 else Vector2(170, size.y - 140)
	draw_circle(base, STICK_RADIUS, Color(1, 1, 1, 0.08))
	draw_arc(base, STICK_RADIUS, 0, TAU, 48, Color(1, 1, 1, 0.3), 3.0)
	draw_circle(base + _stick_vec * STICK_RADIUS, 38, Color(1, 1, 1, 0.3 if _stick_finger >= 0 else 0.18))
	var stick_label := "volant" if _driving() else "marcher"
	draw_string(_font, base + Vector2(-40, STICK_RADIUS + 28), stick_label, HORIZONTAL_ALIGNMENT_CENTER, 80, 18, Color(1, 1, 1, 0.5))
	# boutons
	for b in _buttons:
		if not _button_visible(b):
			continue
		var held := _finger_action.values().has(b.action)
		draw_circle(b.pos, b.r, Color(1, 1, 1, 0.28 if held else 0.1))
		draw_arc(b.pos, b.r, 0, TAU, 40, Color(1, 1, 1, 0.45), 3.0)
		if b.action == "fullscreen":          # quatre coins
			var k: float = b.r * 0.45
			var c := Color(1, 1, 1, 0.85)
			for sx in [-1.0, 1.0]:
				for sy in [-1.0, 1.0]:
					var corner: Vector2 = b.pos + Vector2(sx * k, sy * k)
					draw_line(corner, corner - Vector2(sx * k * 0.6, 0), c, 3.0)
					draw_line(corner, corner - Vector2(0, sy * k * 0.6), c, 3.0)
		var fs := 30 if b.label.length() <= 2 else 20
		draw_string(_font, b.pos + Vector2(-b.r, fs * 0.35), b.label, HORIZONTAL_ALIGNMENT_CENTER, b.r * 2, fs, Color(1, 1, 1, 0.85))
		if b.has("sub"):
			draw_string(_font, b.pos + Vector2(-b.r - 20, b.r + 18), b.sub, HORIZONTAL_ALIGNMENT_CENTER, b.r * 2 + 40, 14, Color(1, 1, 1, 0.55))
