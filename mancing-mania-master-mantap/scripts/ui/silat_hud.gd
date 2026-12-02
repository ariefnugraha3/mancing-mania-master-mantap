class_name SilatHud
extends SpotDuelHud
## Silat HUD: score dots, live directional prompt card (LEFT/RIGHT/UP/DOWN),
## color-coded draining timer bar, round combo progress slots, and four big
## thumb arrow buttons along the bottom.

const ICONS: Dictionary[StringName, StringName] = {
	SilatController.LEFT: IconPainter.ARROW_LEFT,
	SilatController.DOWN: IconPainter.ARROW_DOWN,
	SilatController.UP: IconPainter.ARROW_UP,
	SilatController.RIGHT: IconPainter.ARROW_RIGHT,
}
const ACTIONS: Dictionary[StringName, StringName] = {
	SilatController.LEFT: &"dance_lane_1",
	SilatController.DOWN: &"dance_lane_2",
	SilatController.UP: &"dance_lane_3",
	SilatController.RIGHT: &"dance_lane_4",
}
const SLOT_SIZE := 26.0
const CARD_WIDTH := 180.0
const CARD_HEIGHT := 132.0
const CLOCK_HEIGHT := 24.0

var _status: Label
var _card: PanelContainer
var _card_icon: UiIcon
var _card_label: Label
var _card_tween: Tween
var _slots: HBoxContainer
var _clock: ProgressBar
var _buttons: Dictionary[StringName, GameButton] = {}
var _last_move_serial: int = -1
var _clock_band: int = -1
var _last_card_move: StringName = &""
var _last_slot_count: int = -1
var _last_slot_filled: int = -1


func _build() -> void:
	_build_dots(SilatController.POINTS_REQUIRED)
	_status = _outlined(28, DioramaStyle.BUTTER)
	_status.text = TextDb.t(&"silat.your_turn")
	_card = PanelContainer.new()
	_card.name = "MoveCard"
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_theme_stylebox_override(&"panel", _card_style(false))
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override(&"separation", 4)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(column)
	_card_icon = UiIcon.new()
	_card_icon.name = "MoveIcon"
	_card_icon.icon_size = 72.0
	_card_icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(_card_icon)
	_card_label = Label.new()
	_card_label.name = "MoveLabel"
	_card_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_card_label.add_theme_font_size_override(&"font_size", UiTokens.FONT_HEADER)
	_card_label.add_theme_font_override(&"font", UiSkin.bold_font())
	_card_label.add_theme_color_override(&"font_color", UiTokens.INK_900)
	column.add_child(_card_label)
	_safe_root.add_child(_card)
	_card.visible = false
	_slots = HBoxContainer.new()
	_slots.name = "Slots"
	_slots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_slots.alignment = BoxContainer.ALIGNMENT_CENTER
	_slots.add_theme_constant_override(&"separation", UiTokens.SPACE_8)
	_safe_root.add_child(_slots)
	_slots.visible = false
	_clock = ProgressBar.new()
	_clock.name = "AnswerClock"
	_clock.show_percentage = false
	_clock.max_value = 1.0
	_clock.step = 0.0
	_clock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	HudChip.style_bar(_clock, UiTokens.GRASS_500, 12)
	_safe_root.add_child(_clock)
	_clock.visible = false
	for move: StringName in SilatController.MOVES:
		var button := _action_button("%sButton" % String(move).capitalize(), TextDb.t(StringName("silat.move.%s" % move)), ICONS[move], ACTIONS[move], false)
		button.add_theme_font_size_override(&"font_size", UiTokens.FONT_SMALL)
		_buttons[move] = button


func refresh(snapshot: Dictionary) -> void:
	if not snapshot.has("player_points"):
		return
	_refresh_dots(int(snapshot["player_points"]), int(snapshot["fish_points"]))
	var state: StringName = snapshot["state"]
	var answering := state == SilatController.STATE_INPUT
	var move: StringName = snapshot.get("current_move", &"")
	_status.visible = answering and not _banner.visible and not _banner_body.visible
	_card.visible = answering and move != &""
	if answering and move != &"":
		if move != _last_card_move:
			_last_card_move = move
			_card_icon.icon_id = ICONS[move]
			_card_label.text = TextDb.t(StringName("silat.move.%s" % move))
		var serial := int(snapshot.get("move_serial", 0))
		if serial != _last_move_serial:
			_last_move_serial = serial
			_pop_card()
	else:
		_last_move_serial = -1
		_last_card_move = &""
	_set_slots(int(snapshot["sequence_length"]), int(snapshot["input_index"]))
	_slots.visible = answering
	_clock.visible = answering
	if answering:
		var ratio := clampf(float(snapshot["time_left"]) / maxf(float(snapshot["window_sec"]), 0.01), 0.0, 1.0)
		_clock.value = ratio
		_update_clock_band(ratio)
	for key: StringName in _buttons:
		_buttons[key].disabled = not answering


func get_move_button(move: StringName) -> GameButton:
	return _buttons[move]


func get_status_text() -> String:
	return _status.text if _status.visible else ""


func is_move_card_visible() -> bool:
	return _card != null and _card.visible


func get_move_card_text() -> String:
	return _card_label.text if is_move_card_visible() else ""


func is_timer_bar_visible() -> bool:
	return _clock != null and _clock.visible


func _pop_card() -> void:
	_card.pivot_offset = _card.size * 0.5
	if bool(GameState.get_setting(&"reduced_motion")):
		_card.scale = Vector2.ONE
		return
	if _card_tween != null and _card_tween.is_valid():
		_card_tween.kill()
	_card.scale = Vector2.ONE * 1.15
	_card_tween = create_tween()
	_card_tween.tween_property(_card, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _update_clock_band(ratio: float) -> void:
	var band := 2 if ratio > 0.50 else (1 if ratio > 0.25 else 0)
	if band == _clock_band:
		return
	_clock_band = band
	var tone := UiTokens.GRASS_500 if band == 2 else (UiTokens.SUN_500 if band == 1 else UiTokens.RED_500)
	HudChip.style_bar(_clock, tone, 12)
	_card.add_theme_stylebox_override(&"panel", _card_style(band == 0))


func _card_style(urgent: bool) -> StyleBoxFlat:
	var style := UiSkin.card(UiTokens.CREAM_50, 22, UiTokens.SPACE_12, 4)
	if urgent:
		style.border_color = UiTokens.RED_500
	return style


## Combo slots show how many moves are in this round and how many are matched.
func _set_slots(count: int, filled: int) -> void:
	if count == _last_slot_count and filled == _last_slot_filled:
		return
	_last_slot_count = count
	_last_slot_filled = filled
	while _slots.get_child_count() < count:
		var slot := Panel.new()
		slot.custom_minimum_size = Vector2(SLOT_SIZE, SLOT_SIZE)
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_slots.add_child(slot)
	for index: int in _slots.get_child_count():
		var slot := _slots.get_child(index) as Panel
		slot.visible = index < count
		_style_dot(slot, index < filled, UiTokens.GRASS_500)


func _callout_y(area: Vector2) -> float:
	return area.y * 0.36


func _keys_text() -> String:
	return TextDb.tf(&"silat.keys", {
		"left": _key(&"dance_lane_1"), "down": _key(&"dance_lane_2"), "up": _key(&"dance_lane_3"), "right": _key(&"dance_lane_4")})


func _keys_bottom(area: Vector2) -> float:
	return area.y - _button_height(area) - UiTokens.SPACE_8


func _button_height(area: Vector2) -> float:
	return clampf(roundf(area.y * 0.16), 110.0, 150.0)


func _arrange(area: Vector2, top: float) -> void:
	var gap := 12.0
	var row_width := minf(area.x, 600.0)
	var height := _button_height(area)
	var width := (row_width - gap * 3.0) / 4.0
	var left := (area.x - row_width) * 0.5
	var index := 0
	for move: StringName in SilatController.MOVES:
		_place(_buttons[move], Rect2(left + float(index) * (width + gap), area.y - height, width, height))
		index += 1
	# Place the live prompt unit (combo dots -> big MoveCard -> draining timer
	# bar) directly above the thumb buttons so the player sees the target move
	# and remaining time in one glance while keeping the 3D fighters clear.
	var above := area.y - height - 38.0
	var clock_w := minf(area.x - 24.0, 360.0)
	var clock_y := above - CLOCK_HEIGHT
	_place(_clock, Rect2((area.x - clock_w) * 0.5, clock_y, clock_w, CLOCK_HEIGHT))
	var card_w := minf(CARD_WIDTH, area.x * 0.44)
	var card_y := clock_y - UiTokens.SPACE_12 - CARD_HEIGHT
	_place(_card, Rect2((area.x - card_w) * 0.5, card_y, card_w, CARD_HEIGHT))
	_card.pivot_offset = _card.size * 0.5
	_place(_slots, Rect2(0.0, card_y - UiTokens.SPACE_12 - SLOT_SIZE, area.x, SLOT_SIZE))
	_place(_status, Rect2(0.0, top, area.x, 38.0))
