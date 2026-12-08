class_name SuwitHud
extends CanvasLayer
## Suwit HUD (GDD 64-68, 168.10, 185.19): score dots, the countdown, the
## fish's tell, the three move buttons and the Charm.
##
## The move buttons are far apart and large, so a thumb never hits the
## neighbour (SUWIT-009). Every move is a hand symbol and a word.

signal move_pressed(move: StringName)
signal charm_pressed()
signal pause_pressed()

const BUTTON_SIZE := Vector2(110.0, 130.0)
## The fish's tell card: one size whatever it says (revision 6.12). Its word
## wraps to at most two lines and shrinks, down to TELL_MIN_FONT, until the
## longest word fits; the card never grows past the edge of the screen.
const TELL_ICON := 84.0
const TELL_MIN_FONT := 13
const SPEED_LINE_COUNT := 24

@onready var _safe_root: Control = $SafeRoot
@onready var _dots: HBoxContainer = $SafeRoot/ScoreDots
@onready var _countdown: Label = $SafeRoot/Countdown
@onready var _tell: PanelContainer = $SafeRoot/TellWidget
@onready var _row: HBoxContainer = $SafeRoot/ChoiceRow
@onready var _rock: GameButton = $SafeRoot/ChoiceRow/RockButton
@onready var _scissors: GameButton = $SafeRoot/ChoiceRow/ScissorsButton
@onready var _paper: GameButton = $SafeRoot/ChoiceRow/PaperButton
@onready var _charm: GameButton = $SafeRoot/CharmButton

var _tell_icon: MoveIcon
var _tell_label: Label
var _player_dots: Array[Panel] = []
var _fish_dots: Array[Panel] = []
var _banner: Label
var _banner_body: Label
var _banner_left: float = 0.0
var _keys: Label
var _pause_button: GameButton
var _buttons: Dictionary[StringName, GameButton] = {}
var _move_icons: Dictionary[StringName, MoveIcon] = {}
var _move_labels: Dictionary[StringName, Label] = {}
var _move_columns: Dictionary[StringName, VBoxContainer] = {}
var _speed_lines: Control
var _impact_flash: ColorRect
var _flash_tween: Tween
var _comic_callout: Label
var _callout_left: float = 0.0
var _callout_tween: Tween
var _drama_intensity: float = 0.0
var _drama_target: float = 0.0
var _drama_pulse: float = 0.0
var _drama_color: Color = UiTokens.SUN_500
var _fx_clock: float = 0.0
var _last_countdown: String = ""
var _last_tell_text: String = ""
var _tell_fitted: bool = false
var _last_charm_charges: int = -1
var _speed_pts: PackedVector2Array
var _speed_cols: PackedColorArray
var _speed_indices: PackedInt32Array
var _speed_last_tick: int = -1
var _speed_last_intensity: float = -1.0
var _speed_last_color: Color = Color.TRANSPARENT


func _ready() -> void:
	_build_cinematic_layers()
	_buttons = {SuwitController.ROCK: _rock, SuwitController.SCISSORS: _scissors, SuwitController.PAPER: _paper}
	for move: StringName in _buttons:
		_build_move_button(_buttons[move], move)
	_charm.focus_mode = Control.FOCUS_NONE
	_charm.pressed.connect(func() -> void: charm_pressed.emit())
	_row.add_theme_constant_override(&"separation", UiTokens.SPACE_32)
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_tell()
	_build_dots()
	_countdown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_countdown.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiTokens.outline_text(_countdown, 64)
	_banner = _outlined(40)
	_banner_body = _outlined(UiTokens.FONT_HEADER)
	_comic_callout = _outlined(40)
	UiSkin.sign_text(_comic_callout, 42, DioramaStyle.BUTTER, 12)
	_comic_callout.name = "ComicCallout"
	_keys = _outlined(UiTokens.FONT_SMALL)
	_keys.text = TextDb.tf(&"suwit.keys", {
		"rock": _key(&"suwit_rock"), "scissors": _key(&"suwit_scissors"), "paper": _key(&"suwit_paper"), "charm": _key(&"suwit_charm")})
	_pause_button = GameButton.new()
	_pause_button.name = "PauseButton"
	HudChip.make_pause_button(_pause_button)
	_pause_button.pressed.connect(func() -> void: pause_pressed.emit())
	_safe_root.add_child(_pause_button)
	_safe_root.resized.connect(_layout)
	PlatformService.viewport_class_changed.connect(func(_c: StringName) -> void: _layout())
	_layout.call_deferred()


func _process(delta: float) -> void:
	var dt := minf(delta, 0.1)
	_fx_clock += dt
	if _banner_left > 0.0:
		_banner_left -= dt
		if _banner_left <= 0.0:
			_banner.visible = false
			_banner_body.visible = false
	if _callout_left > 0.0:
		_callout_left -= dt
		if _callout_left <= 0.0:
			_comic_callout.visible = false
	_drama_pulse = maxf(_drama_pulse - dt * 1.9, 0.0)
	var reduced := bool(GameState.get_setting(&"reduced_motion"))
	var wanted := 0.0 if reduced else clampf(_drama_target + _drama_pulse, 0.0, 1.0)
	_drama_intensity = lerpf(_drama_intensity, wanted, minf(dt * 10.0, 1.0))
	if _speed_lines != null:
		var was_visible := _speed_lines.visible
		var now_visible := _drama_intensity > 0.03
		_speed_lines.visible = now_visible
		if now_visible:
			var tick := int(floorf(_fx_clock * 20.0))
			if not was_visible or tick != _speed_last_tick or absf(_drama_intensity - _speed_last_intensity) > 0.015 or _drama_color != _speed_last_color:
				_speed_lines.queue_redraw()


func refresh(snapshot: Dictionary) -> void:
	var counting: bool = snapshot["state"] == SuwitController.STATE_COUNTDOWN
	_countdown.visible = counting
	if counting:
		var cd_text := str(ceili(float(snapshot["countdown_left"])))
		if cd_text != _last_countdown:
			_last_countdown = cd_text
			_countdown.text = cd_text
			if not bool(GameState.get_setting(&"reduced_motion")):
				_countdown.pivot_offset = _countdown.size * 0.5
				_countdown.scale = Vector2.ONE * 1.38
				var tw := create_tween()
				tw.tween_property(_countdown, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		if _last_countdown != "":
			_last_countdown = ""
		if _countdown.scale != Vector2.ONE:
			_countdown.scale = Vector2.ONE
	for index: int in _player_dots.size():
		_style_dot(_player_dots[index], index < int(snapshot["player_wins"]), UiTokens.GRASS_500)
		_style_dot(_fish_dots[index], index < int(snapshot["fish_wins"]), UiTokens.TERRACOTTA_500)
	var charm_move: StringName = snapshot["charm_move"]
	var tell: StringName = snapshot["tell"]
	var tell_text := ""
	if charm_move != &"":
		_tell.visible = true
		_tell_icon.move = charm_move
		_tell_icon.highlighted = true
		tell_text = TextDb.tf(&"suwit.real_move", {"move": TextDb.t(StringName("suwit.move.%s" % charm_move))})
	elif tell != &"":
		_tell.visible = true
		_tell_icon.move = tell
		_tell_icon.highlighted = false
		tell_text = TextDb.t(StringName("suwit.move.%s" % tell))
	else:
		_tell.visible = counting
		_tell_icon.move = &""
		tell_text = TextDb.t(&"suwit.tell")
	if not _tell_fitted or tell_text != _last_tell_text:
		_tell_fitted = true
		_last_tell_text = tell_text
		_tell_label.text = tell_text
		_fit_tell_text()
	var picked: StringName = snapshot["player_move"]
	for move: StringName in _buttons:
		var enabled := counting and (picked == &"" or picked == move)
		_buttons[move].disabled = not enabled
		if _move_icons.has(move):
			_move_icons[move].highlighted = (picked == move)
		if _move_columns.has(move):
			_move_columns[move].modulate = Color.WHITE if enabled else Color(1.0, 1.0, 1.0, 0.42)
	var charges := int(snapshot["charm_charges"])
	if charges != _last_charm_charges:
		_last_charm_charges = charges
		_charm.text = TextDb.tf(&"suwit.charm", {"count": charges}) if charges > 0 else TextDb.t(&"suwit.charm_none")
	_charm.disabled = not counting or charges <= 0 or charm_move != &""


func show_banner(title: String, body: String, seconds: float) -> void:
	_banner.text = title
	UiTokens.fit_banner_title(_banner, _safe_root.size.x)
	_banner.visible = title != ""
	_banner_body.text = body
	_banner_body.visible = body != ""
	_banner_left = seconds


func get_move_button(move: StringName) -> GameButton:
	return _buttons[move]


func get_tell_label_text() -> String:
	return _tell_label.text if _tell.visible else ""


func get_charm_button() -> GameButton:
	return _charm


func set_drama(intensity: float, color: Color = UiTokens.SUN_500) -> void:
	_drama_target = clampf(intensity, 0.0, 1.0)
	_drama_color = color


func pulse_drama(boost: float, color: Color = UiTokens.SUN_500) -> void:
	_drama_pulse = maxf(_drama_pulse, clampf(boost, 0.0, 1.0))
	_drama_color = color


func trigger_flash(color: Color, duration: float = 0.22) -> void:
	if _impact_flash == null or bool(GameState.get_setting(&"reduced_flash")) or bool(GameState.get_setting(&"reduced_motion")):
		return
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_impact_flash.color = color
	_impact_flash.visible = true
	_flash_tween = create_tween()
	_flash_tween.tween_property(_impact_flash, "color:a", 0.0, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_flash_tween.tween_callback(func() -> void: _impact_flash.visible = false)


func show_callout(text_id: String, text_en: String, tint: Color = DioramaStyle.BUTTER, size: int = 44, tilt_deg: float = -7.0, duration: float = 0.68) -> void:
	if _comic_callout == null:
		return
	var text := text_id if TextDb.get_language() == TextDb.INDONESIAN else text_en
	if text == "":
		return
	UiSkin.sign_text(_comic_callout, size, tint, 12)
	_comic_callout.text = text
	UiSkin.fit_single_line(_comic_callout, maxf(_safe_root.size.x - float(UiTokens.SPACE_24), 1.0), size, 18)
	_comic_callout.visible = true
	_callout_left = duration
	_comic_callout.pivot_offset = _comic_callout.size * 0.5
	if bool(GameState.get_setting(&"reduced_motion")):
		_comic_callout.rotation_degrees = 0.0
		_comic_callout.scale = Vector2.ONE
		return
	_comic_callout.rotation_degrees = tilt_deg
	_comic_callout.scale = Vector2.ONE * 1.48
	if _callout_tween != null and _callout_tween.is_valid():
		_callout_tween.kill()
	_callout_tween = create_tween()
	_callout_tween.tween_property(_comic_callout, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _build_cinematic_layers() -> void:
	var vert_count := SPEED_LINE_COUNT * 3
	_speed_pts = PackedVector2Array()
	_speed_pts.resize(vert_count)
	_speed_cols = PackedColorArray()
	_speed_cols.resize(vert_count)
	_speed_indices = PackedInt32Array()
	_speed_indices.resize(vert_count)
	for i: int in vert_count:
		_speed_indices[i] = i

	_speed_lines = Control.new()
	_speed_lines.name = "SpeedLines"
	_speed_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_speed_lines.set_anchors_preset(Control.PRESET_FULL_RECT)
	_speed_lines.visible = false
	_speed_lines.draw.connect(_draw_speed_lines)
	add_child(_speed_lines)
	move_child(_speed_lines, 0)

	_impact_flash = ColorRect.new()
	_impact_flash.name = "ImpactFlash"
	_impact_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_impact_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_impact_flash.color = Color(1.0, 1.0, 1.0, 0.0)
	_impact_flash.visible = false
	add_child(_impact_flash)


func _draw_speed_lines() -> void:
	if _drama_intensity <= 0.03:
		return
	var area := _speed_lines.size
	if area.x <= 1.0 or area.y <= 1.0:
		return
	var tick_i := int(floorf(_fx_clock * 20.0))
	_speed_last_tick = tick_i
	_speed_last_intensity = _drama_intensity
	_speed_last_color = _drama_color
	var center := Vector2(area.x * 0.5, area.y * 0.36)
	var outer_r := area.length() * 0.85
	var inner_base := minf(area.x, area.y) * lerpf(0.44, 0.25, _drama_intensity)
	var alpha := clampf(0.16 + _drama_intensity * 0.50, 0.0, 0.68)
	var tick := float(tick_i)
	var half_base := lerpf(3.0, 9.0, _drama_intensity)
	var inv_count := TAU / float(SPEED_LINE_COUNT)
	for index: int in SPEED_LINE_COUNT:
		var base_angle := float(index) * inv_count
		var jitter := sin(float(index) * 3.17 + tick * 1.9) * 0.05
		var angle := base_angle + jitter
		var dir := Vector2(cos(angle), sin(angle))
		var perp := Vector2(-dir.y, dir.x)
		var inner_r := inner_base * (0.86 + 0.26 * fmod(sin(float(index) * 12.7 + tick) * 43758.5453, 1.0))
		var half_w := half_base * (0.65 + 0.45 * float(index % 2))
		var p_in := center + dir * inner_r
		var p_out := center + dir * outer_r
		var base_v := index * 3
		_speed_pts[base_v] = p_in
		_speed_pts[base_v + 1] = p_out + perp * half_w
		_speed_pts[base_v + 2] = p_out - perp * half_w
		var col := _drama_color if index % 3 == 0 else UiTokens.CREAM_50
		col.a = alpha * (0.9 if index % 2 == 0 else 0.6)
		_speed_cols[base_v] = col
		_speed_cols[base_v + 1] = col
		_speed_cols[base_v + 2] = col
	RenderingServer.canvas_item_add_triangle_array(_speed_lines.get_canvas_item(), _speed_indices, _speed_pts, _speed_cols)


# --- Construction -----------------------------------------------------------

func _build_move_button(button: GameButton, move: StringName) -> void:
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = BUTTON_SIZE
	var empty := StyleBoxEmpty.new()
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
		button.add_theme_stylebox_override(state, empty)
	button.pressed.connect(func() -> void: move_pressed.emit(move))
	var column := VBoxContainer.new()
	column.set_anchors_preset(Control.PRESET_FULL_RECT)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override(&"separation", UiTokens.SPACE_4)
	button.add_child(column)
	var icon := MoveIcon.new()
	icon.move = move
	icon.custom_minimum_size = Vector2(84.0, 84.0)
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(icon)
	var label := Label.new()
	label.text = TextDb.t(StringName("suwit.move.%s" % move))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiTokens.outline_text(label, UiTokens.FONT_BUTTON, UiTokens.CREAM_50, 7)
	column.add_child(label)
	_move_icons[move] = icon
	_move_labels[move] = label
	_move_columns[move] = column


func _build_tell() -> void:
	_tell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tell.add_theme_stylebox_override(&"panel", UiSkin.card(UiTokens.CREAM_50, 22, UiTokens.SPACE_12, 3))
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	_tell.add_child(column)
	_tell_icon = MoveIcon.new()
	_tell_icon.custom_minimum_size = Vector2(TELL_ICON, TELL_ICON)
	_tell_icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(_tell_icon)
	_tell_label = Label.new()
	_tell_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tell_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_tell_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tell_label.max_lines_visible = 2
	_tell_label.add_theme_font_size_override(&"font_size", UiTokens.FONT_BUTTON)
	_tell_label.add_theme_font_override(&"font", UiSkin.bold_font())
	column.add_child(_tell_label)
	_tell.visible = false


## The tell's word at the largest size, from FONT_BUTTON down, whose longest
## word fits the card and whose whole text fits two lines.
func _fit_tell_text() -> void:
	var font := _tell_label.get_theme_font(&"font")
	var room := _tell.size.x - _tell.get_theme_stylebox(&"panel").get_minimum_size().x
	var font_size := UiTokens.FONT_BUTTON
	while font_size > TELL_MIN_FONT:
		var lines := font.get_multiline_string_size(_tell_label.text, HORIZONTAL_ALIGNMENT_CENTER, room, font_size).y / font.get_height(font_size)
		if OverlayPanel.longest_word_width(font, font_size, _tell_label.text) <= room and lines <= 2.05:
			break
		font_size -= 1
	_tell_label.add_theme_font_size_override(&"font_size", font_size)


func _build_dots() -> void:
	_dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dots.add_theme_constant_override(&"separation", UiTokens.SPACE_8)
	var wins := GameData.get_suwit_config().wins_required
	for side: int in 2:
		var label := Label.new()
		label.text = TextDb.t(&"boxing.hud.player" if side == 0 else &"suwit.hud.fish")
		UiTokens.outline_text(label, UiTokens.FONT_SMALL, UiTokens.CREAM_50, 6)
		if side == 1:
			var spacer := Control.new()
			spacer.custom_minimum_size.x = 24.0
			_dots.add_child(spacer)
		_dots.add_child(label)
		for index: int in wins:
			var dot := Panel.new()
			dot.name = "Dot%d_%d" % [side, index]
			dot.custom_minimum_size = Vector2(26.0, 26.0)
			dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_dots.add_child(dot)
			(_player_dots if side == 0 else _fish_dots).append(dot)


## A won point is a filled round dot with a thick border; an open one is a
## hollow ring. Filled versus hollow reads without the colours (GDD 189.5).
func _style_dot(dot: Panel, filled: bool, color: Color) -> void:
	if dot.has_meta(&"filled") and bool(dot.get_meta(&"filled")) == filled:
		return
	var box := StyleBoxFlat.new()
	box.set_corner_radius_all(15)
	box.border_color = UiTokens.INK_900 if filled else UiTokens.CREAM_50
	box.set_border_width_all(UiTokens.hud_border(4) if filled else UiTokens.hud_border(3))
	box.bg_color = color if filled else Color(UiTokens.INK_900, 0.35)
	box.shadow_color = UiTokens.SHADOW
	box.shadow_size = 3
	box.shadow_offset = Vector2(0.0, 2.0)
	box.anti_aliasing = true
	dot.add_theme_stylebox_override(&"panel", box)
	dot.set_meta(&"filled", filled)


func _outlined(font_size: int) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.visible = false
	UiTokens.outline_text(label, font_size)
	_safe_root.add_child(label)
	return label


func _key(action: StringName) -> String:
	for event: InputEvent in InputMap.action_get_events(action):
		var key := event as InputEventKey
		if key != null:
			return OS.get_keycode_string(key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode)
	return ""


func _layout() -> void:
	var area := _safe_root.size
	UiTokens.anchor_at(_pause_button, Control.PRESET_TOP_RIGHT)
	_dots.reset_size()
	var dots_size := _dots.get_combined_minimum_size()
	# The score dots get their own row under Pause, centred.
	var dots_top := float(UiTokens.TOUCH_TARGET_PREFERRED) + UiTokens.SPACE_8
	_place(_dots, Rect2((area.x - dots_size.x) * 0.5, dots_top, dots_size.x, 40.0))
	# Bottom: the Charm across the thumb zone; above it, the three moves,
	# as wide as the screen allows with a clear gap between them.
	# A clear gap, so a thumb never presses the neighbour (SUWIT-009).
	var gap := float(UiTokens.SPACE_24 if PlatformService.is_tablet() else 20)
	var row_width := minf(area.x, 560.0)
	var button := Vector2((row_width - gap * 2.0) / 3.0, clampf(roundf(area.y * 0.18), 120.0, 170.0))
	_row.add_theme_constant_override(&"separation", int(gap))
	for move: StringName in _buttons:
		_buttons[move].custom_minimum_size = button
		if _move_labels.has(move):
			UiSkin.fit_single_line(_move_labels[move], button.x, UiTokens.FONT_BUTTON, 12)
	var charm_height := float(UiTokens.TOUCH_TARGET_PREFERRED)
	var charm_width := minf(row_width, 320.0)
	_place(_charm, Rect2((area.x - charm_width) * 0.5, area.y - charm_height, charm_width, charm_height))
	_place(_row, Rect2((area.x - row_width) * 0.5, _charm.position.y - button.y - UiTokens.SPACE_16, row_width, button.y))
	# The tell sits beside the fish, never over its face: one fixed card with
	# room for the hand and two lines of its largest text.
	var line := _tell_label.get_theme_font(&"font").get_height(UiTokens.FONT_BUTTON) + float(_tell_label.get_theme_constant(&"line_spacing"))
	var two_lines := line * 2.0
	_tell_label.custom_minimum_size.y = two_lines
	var column_gap := float((_tell.get_child(0) as BoxContainer).get_theme_constant(&"separation"))
	var tell_size := Vector2(minf(170.0, area.x * 0.44), _tell.get_theme_stylebox(&"panel").get_minimum_size().y + TELL_ICON + column_gap + two_lines)
	var under_dots := dots_top + 48.0
	_place(_tell, Rect2(area.x - tell_size.x, under_dots, tell_size.x, tell_size.y))
	_fit_tell_text()
	_place(_countdown, Rect2(0.0, under_dots, area.x * 0.45, 80.0))
	# The intro banner's first line starts under the tell card, never over it.
	var title_line := _banner.get_theme_font(&"font").get_height(_banner.get_theme_font_size(&"font_size"))
	var banner_top := maxf(area.y * 0.2, _tell.position.y + _tell.size.y + UiTokens.SPACE_8 + title_line - UiTokens.BANNER_TITLE_HEIGHT)
	UiTokens.place_banner(_banner, _banner_body, banner_top, area.x)
	if _comic_callout != null:
		var callout_top := _row.position.y - 102.0
		_place(_comic_callout, Rect2(0.0, callout_top, area.x, 86.0))
		_comic_callout.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_keys.visible = InputManager.is_keyboard_active()
	_place(_keys, Rect2(0.0, _row.position.y - 30.0, area.x, 28.0))


func _place(control: Control, rect: Rect2) -> void:
	UiTokens.place_at(control, rect)
