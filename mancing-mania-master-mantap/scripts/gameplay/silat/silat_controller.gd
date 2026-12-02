class_name SilatController
extends DuelControllerBase
## Silat (Kenanga River): a fast reaction stance-matching duel.
##
## No memorisation required: the fish immediately flashes a directional jurus
## (LEFT, RIGHT, UP, or DOWN) along with a draining timer bar. The player must
## match each move before time runs out. Completing the round's combo lands a
## counter (+1 point for Darto); a wrong move or running out of time gets Darto
## hit (+1 point for the fish). First to three points wins.

signal show_step(move: StringName)
signal input_checked(move: StringName, correct: bool)
signal round_resolved(outcome: Dictionary)

const DUEL_ID := &"silat"

const LEFT := &"left"
const DOWN := &"down"
const UP := &"up"
const RIGHT := &"right"
## In lane order: the four arrows sit on S D J K like the Dance lanes.
const MOVES: Array[StringName] = [LEFT, DOWN, UP, RIGHT]

const STATE_INPUT := &"input"
const STATE_REVEAL := &"reveal"

const OUTCOME_COUNTER := &"counter"
const OUTCOME_WRONG := &"wrong"
const OUTCOME_SLOW := &"slow"

const POINTS_REQUIRED := 3
const BASE_LENGTH := 3
const MAX_LENGTH := 8
const REVEAL_SEC := 1.25
const MIN_WINDOW_SEC := 0.85
const ROUND_SPEEDUP_SEC := 0.08

var _round: int = 0
var _player_points: int = 0
var _fish_points: int = 0
var _sequence: Array[StringName] = []
var _input_index: int = 0
var _move_serial: int = 0
var _window_sec: float = 1.65
var _last: Dictionary = {}
var _history: Array[Dictionary] = []
var _wrong_presses: int = 0


func get_duel_id() -> StringName:
	return DUEL_ID


## Base seconds allowed per move on round 1: 1.75 s for weak fish, 1.15 s for
## legends.
func window_sec() -> float:
	return lerpf(1.75, 1.15, skill())


## Seconds allowed per move in round `index` (0-based): tightens slightly each
## round while staying fair and readable.
func move_window_sec(round_index: int) -> float:
	return maxf(window_sec() - float(maxi(round_index, 0)) * ROUND_SPEEDUP_SEC, MIN_WINDOW_SEC)


## Combo length of round `index` (0-based).
func length_for_round(index: int) -> int:
	var base := BASE_LENGTH + (1 if _fish != null and _fish.duel_skill >= 70.0 else 0)
	return mini(base + index, MAX_LENGTH)


## The live move currently shown on screen that the player must match now.
func get_current_move() -> StringName:
	if _state == STATE_INPUT and _input_index >= 0 and _input_index < _sequence.size():
		return _sequence[_input_index]
	return &""


## Plays one of the four moves. Only counts while a move prompt is active.
func press(move: StringName) -> void:
	if _state != STATE_INPUT or not MOVES.has(move):
		return
	var expected := _sequence[_input_index]
	var correct := move == expected
	input_checked.emit(move, correct)
	if not correct:
		_wrong_presses += 1
		_resolve(OUTCOME_WRONG)
		return
	_input_index += 1
	if _input_index >= _sequence.size():
		_resolve(OUTCOME_COUNTER)
		return
	_timer = _window_sec
	_move_serial += 1
	show_step.emit(_sequence[_input_index])


## The full combo of this round, for tests and QA tooling.
func debug_get_sequence() -> Array[StringName]:
	return _sequence.duplicate()


func get_history() -> Array[Dictionary]:
	return _history.duplicate(true)


# --- Rules ----------------------------------------------------------------------

func _begin() -> void:
	_round = 0
	_player_points = 0
	_fish_points = 0
	_sequence.clear()
	_history.clear()
	_last = {}
	_wrong_presses = 0
	_move_serial = 0
	_window_sec = window_sec()


func _after_intro() -> void:
	_start_round()


func _tick_rules(dt: float) -> void:
	_timer -= dt
	match _state:
		STATE_INPUT:
			if _timer <= 0.0:
				_resolve(OUTCOME_SLOW)
		STATE_REVEAL:
			if _timer <= 0.0:
				_start_round()


func _start_round() -> void:
	_round += 1
	_sequence.clear()
	var previous: StringName = &""
	for _index: int in length_for_round(_round - 1):
		var options: Array[StringName] = MOVES.filter(func(move: StringName) -> bool: return move != previous)
		var move: StringName = options[_rng.randi() % options.size()]
		_sequence.append(move)
		previous = move
	_input_index = 0
	_window_sec = move_window_sec(_round - 1)
	_state = STATE_INPUT
	_timer = _window_sec
	_move_serial += 1
	show_step.emit(_sequence[0])


func _resolve(outcome: StringName) -> void:
	if outcome == OUTCOME_COUNTER:
		_player_points += 1
	else:
		_fish_points += 1
	_last = {
		"round": _round, "outcome": outcome, "length": _sequence.size(),
		"answered": _input_index, "player_points": _player_points, "fish_points": _fish_points,
	}
	_history.append(_last.duplicate())
	_state = STATE_REVEAL
	_timer = REVEAL_SEC
	round_resolved.emit(_last.duplicate())
	if _player_points >= POINTS_REQUIRED or _fish_points >= POINTS_REQUIRED:
		var counters := 0
		var longest := 0
		for entry: Dictionary in _history:
			if entry["outcome"] == OUTCOME_COUNTER:
				counters += 1
				longest = maxi(longest, int(entry["length"]))
		_finish(_player_points >= POINTS_REQUIRED, {
			"rounds": _history.size(), "player_points": _player_points, "fish_points": _fish_points,
			"counters": counters, "longest_sequence": longest, "wrong_presses": _wrong_presses,
		})


func _snapshot_rules() -> Dictionary:
	return {
		"round": _round,
		"player_points": _player_points,
		"fish_points": _fish_points,
		"points_required": POINTS_REQUIRED,
		"sequence_length": _sequence.size(),
		"current_move": get_current_move(),
		"input_index": _input_index,
		"move_serial": _move_serial,
		"time_left": maxf(_timer, 0.0) if _state == STATE_INPUT else 0.0,
		"window_sec": _window_sec,
		"last_round": _last.duplicate(),
	}
