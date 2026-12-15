extends RefCounted
## Machine à états d'une nuit de courses. Logique pure, testée en headless.

signal say(speaker: String, text: String, is_radio: bool)
signal show_choices(a: String, b: String)
signal hide_choices
signal target_changed(pos: Vector3, label: String)
signal event(name: String)

enum State { DISPATCH, TO_PICKUP, BOARDING, TO_DROPOFF, ALIGHTING, RETURN_DEPOT, NIGHT_OVER }

const RIDES_PER_NIGHT := 5
const STOP_RADIUS := 9.0
const STOP_SPEED := 1.5
const CHOICE_TIMEOUT := 10.0
const DISPATCH_TIME := 3.0
const BOARDING_TIME := 2.0
const ALIGHT_TIME := 3.5

var state: State = State.DISPATCH
var rides_done := 0
var current: Dictionary = {}
var target_pos := Vector3.ZERO
var target_label := ""

var _addresses: Dictionary
var _passengers: Array
var _depot: String
var _timer := 0.0
var _line_index := 0
var _line_wait := 0.0
var _awaiting_choice := false
var _choice_time := 0.0
var _stopped_time := 0.0
var _complain_index := 0

func _init(addresses: Dictionary, passengers: Array, depot: String) -> void:
	_addresses = addresses
	_passengers = passengers
	_depot = depot

func start() -> void:
	rides_done = 0
	_enter(State.DISPATCH)

func is_carrying() -> bool:
	return state == State.TO_DROPOFF or state == State.BOARDING or state == State.ALIGHTING

## driver_in : le chauffeur est au volant (à pied, le taxi ne « s'arrête » pour personne).
func update_logic(car_pos: Vector3, speed: float, delta: float, driver_in := true) -> void:
	var stopped_here := driver_in and _flat_dist(car_pos, target_pos) < STOP_RADIUS and absf(speed) < STOP_SPEED
	match state:
		State.DISPATCH:
			_timer -= delta
			if _timer <= 0.0:
				_enter(State.TO_PICKUP)
		State.TO_PICKUP:
			if stopped_here:
				_enter(State.BOARDING)
		State.BOARDING:
			_timer -= delta
			if _timer <= 0.0:
				_enter(State.TO_DROPOFF)
		State.TO_DROPOFF:
			_update_lines(delta)
			_update_dont_stop(car_pos, speed, delta)
			if stopped_here:
				_enter(State.ALIGHTING)
		State.ALIGHTING:
			_timer -= delta
			if _timer <= 0.0:
				event.emit("vanish" if current.strange.has("vanish") else "alight")
				rides_done += 1
				_enter(State.RETURN_DEPOT if rides_done >= RIDES_PER_NIGHT else State.DISPATCH)
		State.RETURN_DEPOT:
			if stopped_here:
				_enter(State.NIGHT_OVER)
		State.NIGHT_OVER:
			pass

func choose(index: int) -> void:
	if not _awaiting_choice:
		return
	_awaiting_choice = false
	hide_choices.emit()
	var line: Dictionary = current.lines[_line_index]
	say.emit(current.name, line.replies[clampi(index, 0, 1)], false)
	_advance_line()

func _enter(s: State) -> void:
	state = s
	match s:
		State.DISPATCH:
			current = _passengers[rides_done]
			_timer = DISPATCH_TIME
			event.emit("radio")
			say.emit("Central", current.radio, true)
		State.TO_PICKUP:
			_set_target(current.pickup)
		State.BOARDING:
			_timer = BOARDING_TIME
			event.emit("board")
		State.TO_DROPOFF:
			_set_target(current.dropoff)
			_line_index = 0
			_awaiting_choice = false
			_stopped_time = 0.0
			_complain_index = 0
			_line_wait = current.lines[0].get("wait", 3.0) if current.lines.size() > 0 else 0.0
		State.ALIGHTING:
			if _awaiting_choice:
				_awaiting_choice = false
				hide_choices.emit()
			_timer = ALIGHT_TIME
			if not current.strange.has("vanish"):
				event.emit("alighting")            # le client ouvre sa portière
			say.emit(current.name, current.end_line, false)
		State.RETURN_DEPOT:
			_set_target(_depot)
			event.emit("radio")
			say.emit("Central", "Central à 14. C'est fini pour cette nuit. Rentrez au dépôt.", true)
		State.NIGHT_OVER:
			event.emit("night_over")

func _set_target(name: String) -> void:
	target_label = name
	target_pos = _addresses[name]
	target_changed.emit(target_pos, name)

func _update_lines(delta: float) -> void:
	if _awaiting_choice:
		_choice_time += delta
		if _choice_time >= CHOICE_TIMEOUT:
			choose(0)
		return
	if _line_index >= current.lines.size():
		return
	_line_wait -= delta
	if _line_wait > 0.0:
		return
	var line: Dictionary = current.lines[_line_index]
	say.emit(current.name, line.text, false)
	if line.has("event"):
		event.emit(line.event)
	if line.has("choices"):
		_awaiting_choice = true
		_choice_time = 0.0
		show_choices.emit(line.choices[0], line.choices[1])
	else:
		_advance_line()

func _advance_line() -> void:
	_line_index += 1
	if _line_index < current.lines.size():
		_line_wait = current.lines[_line_index].get("wait", 4.0)

func _update_dont_stop(car_pos: Vector3, speed: float, delta: float) -> void:
	if not current.strange.has("dont_stop") or _flat_dist(car_pos, target_pos) < 40.0:
		return
	if absf(speed) < 2.0:
		_stopped_time += delta
		if _stopped_time > 2.5:
			var lines: Array = current.stop_lines
			say.emit(current.name, lines[_complain_index % lines.size()], false)
			event.emit("flicker")
			_complain_index += 1
			_stopped_time = -4.0
	elif _stopped_time > 0.0:
		_stopped_time = 0.0

static func _flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
