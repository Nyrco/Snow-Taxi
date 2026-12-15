extends RefCounted
## Déclare les contrôles (clavier AZERTY/QWERTY via touches physiques + manette).

static func setup() -> void:
	_add("accelerate_key", [_key(KEY_W), _key(KEY_UP)])
	_add("brake_key", [_key(KEY_S), _key(KEY_DOWN)])
	_add("hard_brake", [_key(KEY_SPACE)])
	_add("accelerate_pad", [_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)])
	_add("brake_pad", [_axis(JOY_AXIS_TRIGGER_LEFT, 1.0)])
	_add("steer_left", [_key(KEY_A), _key(KEY_LEFT), _axis(JOY_AXIS_LEFT_X, -1.0)])
	_add("steer_right", [_key(KEY_D), _key(KEY_RIGHT), _axis(JOY_AXIS_LEFT_X, 1.0)])
	_add("look_left", [_axis(JOY_AXIS_RIGHT_X, -1.0)])
	_add("look_right", [_axis(JOY_AXIS_RIGHT_X, 1.0)])
	_add("look_up", [_axis(JOY_AXIS_RIGHT_Y, -1.0)])
	_add("look_down", [_axis(JOY_AXIS_RIGHT_Y, 1.0)])
	_add("choice_1", [_key(KEY_1), _key(KEY_KP_1), _button(JOY_BUTTON_DPAD_LEFT), _button(JOY_BUTTON_LEFT_SHOULDER)])
	_add("choice_2", [_key(KEY_2), _key(KEY_KP_2), _button(JOY_BUTTON_DPAD_RIGHT), _button(JOY_BUTTON_RIGHT_SHOULDER)])
	_add("engine", [_key(KEY_E), _button(JOY_BUTTON_Y)])
	_add("wipers", [_key(KEY_R), _button(JOY_BUTTON_X)])
	_add("radio", [_key(KEY_T), _button(JOY_BUTTON_DPAD_UP)])
	_add("heater", [_key(KEY_H), _button(JOY_BUTTON_DPAD_DOWN)])
	# à pied (touches physiques : ZQSD en AZERTY = WASD en QWERTY)
	_add("move_forward", [_key(KEY_W), _key(KEY_UP), _axis(JOY_AXIS_LEFT_Y, -1.0)])
	_add("move_back", [_key(KEY_S), _key(KEY_DOWN), _axis(JOY_AXIS_LEFT_Y, 1.0)])
	_add("move_left", [_key(KEY_A), _key(KEY_LEFT), _axis(JOY_AXIS_LEFT_X, -1.0)])
	_add("move_right", [_key(KEY_D), _key(KEY_RIGHT), _axis(JOY_AXIS_LEFT_X, 1.0)])
	_add("sprint", [_key(KEY_SHIFT), _button(JOY_BUTTON_LEFT_STICK)])
	_add("interact", [_key(KEY_F), _button(JOY_BUTTON_B)])
	_add("restart", [_key(KEY_ENTER), _button(JOY_BUTTON_START)])
	_add("release_mouse", [_key(KEY_ESCAPE)])

static func _add(action: String, events: Array) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action, 0.15)
	for e in events:
		InputMap.action_add_event(action, e)

static func _key(code: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	return e

static func _axis(axis: JoyAxis, value: float) -> InputEventJoypadMotion:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = value
	return e

static func _button(b: JoyButton) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = b
	return e
