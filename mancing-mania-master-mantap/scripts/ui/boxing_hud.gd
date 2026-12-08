class_name BoxingHud
extends CanvasLayer
## Boxing HUD (GDD 42, 94, 167.9, 168.7): both HP bars, the round clock, the
## telegraph read-out and the four controls.
##
## The portrait screen keeps the fight in the upper part and puts four large
## thumb buttons in the lower part: the two dodges (arrows) under one thumb and
## the two punches (gloves) under the other. The buttons feed the same input
## actions as the keyboard; the keys are named above them while a keyboard is
## in use.

signal pause_pressed()

const BAR_HEIGHT := 20.0
const HP_CATCH_UP_PER_SEC := 1.6
const WIDGET_SIZE := Vector2(520.0, 112.0)
## Share of the screen height that belongs to the fight (GDD 94); the 2x2
## thumb grid fills the rest.
const FIGHT_SHARE_PORTRAIT := 0.68
## Each row in the 2x2 thumb grid never grows taller than this.
const BUTTON_MAX_HEIGHT := 84.0
## Maximum total width of the 2x2 button grid on tablets/wide screens.
const GRID_MAX_WIDTH := 520.0
const LOW_TIME_SEC := 10.0

@onready var _safe_root: Control = $SafeRoot
@onready var _player_hp: VBoxContainer = $SafeRoot/PlayerHP
@onready var _fish_hp: VBoxContainer = $SafeRoot/FishHP
@onready var _timer: PanelContainer = $SafeRoot/RoundTimer
@onready var _widget: TelegraphWidget = $SafeRoot/TelegraphWidget
@onready var _controls: Control = $SafeRoot/MobileControls
@onready var _dodge_left: GameButton = $SafeRoot/MobileControls/DodgeLeftButton
@onready var _dodge_right: GameButton = $SafeRoot/MobileControls/DodgeRightButton
@onready var _jab: GameButton = $SafeRoot/MobileControls/JabButton
@onready var _cross: GameButton = $SafeRoot/MobileControls/CrossButton

var _player_bar: ProgressBar
var _fish_bar: ProgressBar
var _player_name: Label
var _fish_name: Label
var _timer_label: Label
var _pause_button: GameButton
var _banner_title: Label
var _banner_body: Label
var _banner_left: float = 0.0
var _timer_urgent: bool = false
var _hint: Label
var _keys: Label
var _comic_callout: Label
var _callout_left: float = 0.0
var _callout_tween: Tween
var _player_shake_tween: Tween
var _fish_shake_tween: Tween
var _last_timer_text: String = ""


func _ready() -> void:
	_player_bar = _build_hp(_player_hp, TextDb.t(&"boxing.hud.player"), UiTokens.GRASS_500, HORIZONTAL_ALIGNMENT_LEFT)
	_fish_bar = _build_hp(_fish_hp, "", UiTokens.TERRACOTTA_500, HORIZONTAL_ALIGNMENT_RIGHT)
	_fish_bar.fill_mode = ProgressBar.FILL_END_TO_BEGIN
	_player_name = _player_hp.get_child(0)
	_fish_name = _fish_hp.get_child(0)
	_build_timer()
	_build_labels()
	_build_controls()

	_safe_root.resized.connect(_layout)
	PlatformService.viewport_class_changed.connect(_on_layout_changed)
	InputManager.input_device_changed.connect(_on_layout_changed)
	_layout.call_deferred()


func _process(delta: float) -> void:
	if _banner_left > 0.0:
		_banner_left -= delta
		if _banner_left <= 0.0:
			_banner_title.visible = false
			_banner_body.visible = false
	if _callout_left > 0.0:
		_callout_left -= delta
		if _callout_left <= 0.0:
			_comic_callout.visible = false


# --- Called by the boxing scene ---------------------------------------------

func setup(fish: FishData, snapshot: Dictionary) -> void:
	_fish_name.text = fish.get_display_name().to_upper()
	_fit_fish_name()
	_player_bar.max_value = float(snapshot["player_max_hp"])
	_player_bar.value = float(snapshot["player_hp"])
	_fish_bar.max_value = float(snapshot["fish_max_hp"])
	_fish_bar.value = float(snapshot["fish_hp"])
	_widget.clear()
	show_hint("")
	refresh(snapshot, 0.0)


## Brings every read-out up to date with the fight.
func refresh(snapshot: Dictionary, delta: float) -> void:
	# HP slides to its new value, so a hit reads as a loss and not a jump.
	var step := delta * HP_CATCH_UP_PER_SEC if delta > 0.0 else 1.0
	_player_bar.value = move_toward(_player_bar.value, float(snapshot["player_hp"]), step * _player_bar.max_value)
	_fish_bar.value = move_toward(_fish_bar.value, float(snapshot["fish_hp"]), step * _fish_bar.max_value)

	var sudden: bool = snapshot["sudden_death"]
	var seconds := ceili(float(snapshot["time_left"]))
	var timer_text := TextDb.t(&"boxing.hud.sudden_death") if sudden else TextDb.tf(&"boxing.hud.timer", {"seconds": seconds})
	if timer_text != _last_timer_text:
		_last_timer_text = timer_text
		_timer_label.text = timer_text
	# The last seconds are marked by a heavier frame as well as a colour.
	var urgent := sudden or float(snapshot["time_left"]) <= LOW_TIME_SEC
	if urgent != _timer_urgent:
		_timer_urgent = urgent
		_timer.add_theme_stylebox_override(&"panel", _timer_style(urgent))

	var telegraph_sec := maxf(float(snapshot["telegraph_sec"]), 0.01)
	if snapshot["attack_direction"] != &"":
		_widget.show_telegraph(
			snapshot["attack_direction"], float(snapshot["time_to_impact"]) / telegraph_sec,
			GameData.get_boxing_config().perfect_dodge_window_sec / telegraph_sec, snapshot["in_perfect_window"])
	elif snapshot["counter_open"]:
		var config := GameData.get_boxing_config()
		var window := config.perfect_counter_sec if snapshot["counter_perfect"] else config.normal_counter_sec
		_widget.show_counter(snapshot["counter_perfect"], float(snapshot["counter_left"]) / window)
	else:
		_widget.clear()


## A headline over the fight for a few seconds (round start, sudden death).
func show_banner(title: String, body: String, seconds: float) -> void:
	_banner_title.text = title
	UiTokens.fit_banner_title(_banner_title, _safe_root.size.x)
	_banner_title.visible = title != ""
	_banner_body.text = body
	_banner_body.visible = body != ""
	_banner_left = seconds


## One line of tutorial guidance under the HP bars; an empty text hides it.
func show_hint(text: String) -> void:
	_hint.text = text
	_hint.visible = text != ""


## Pops a slapstick comic-book sound word ("PLAK!", "BUAGH!", "WUSS!", "K.O.!!")
## over the ring and shakes the hurt fighter's HP bar.
func show_comic_hit(kind: StringName) -> void:
	var id_lang := TextDb.get_language() == "id"
	var text := ""
	var tint := DioramaStyle.BUTTER
	var size := 38
	var tilt_deg := -7.0
	match kind:
		&"jab":
			text = "PLAK!" if id_lang else "BAP!"
			tint = UiTokens.CREAM_50
			size = 34
			tilt_deg = -6.0
			_shake_box(_fish_hp, false)
		&"cross":
			text = "BUAGH!" if id_lang else "POW!"
			tint = DioramaStyle.BUTTER
			size = 44
			tilt_deg = 7.0
			_shake_box(_fish_hp, false)
		&"counter":
			text = "DUAR!!" if id_lang else "SMASH!!"
			tint = UiTokens.SUN_500
			size = 50
			tilt_deg = -9.0
			_shake_box(_fish_hp, false)
		&"blocked":
			text = "DUG!" if id_lang else "BONK!"
			tint = UiTokens.CREAM_100
			size = 30
			tilt_deg = 4.0
		&"dodge":
			text = "WUSS!" if id_lang else "WHOOSH!"
			tint = UiTokens.LAKE_500.lightened(0.45)
			size = 32
			tilt_deg = -8.0
		&"perfect_dodge":
			text = "MANTAP!!" if id_lang else "SLICK!!"
			tint = DioramaStyle.BUTTER
			size = 44
			tilt_deg = 8.0
		&"player_hit":
			text = "ADUH!" if id_lang else "OUCH!"
			tint = UiTokens.RED_500.lightened(0.28)
			size = 42
			tilt_deg = 9.0
			_shake_box(_player_hp, true)
		&"ko":
			text = "K.O.!!"
			tint = UiTokens.SUN_500
			size = 62
			tilt_deg = -6.0
			_shake_box(_fish_hp, false)
			_shake_box(_player_hp, true)
	if text == "":
		return
	UiSkin.sign_text(_comic_callout, size, tint, 12)
	_comic_callout.text = text
	UiSkin.fit_single_line(_comic_callout, maxf(_safe_root.size.x - float(UiTokens.SPACE_24), 1.0), size, 18)
	_comic_callout.visible = true
	_callout_left = 0.9 if kind == &"ko" else 0.48
	_comic_callout.pivot_offset = _comic_callout.size * 0.5
	if GameState.get_setting(&"reduced_motion"):
		_comic_callout.rotation_degrees = 0.0
		_comic_callout.scale = Vector2.ONE
		return
	_comic_callout.rotation_degrees = tilt_deg
	_comic_callout.scale = Vector2.ONE * (1.55 if kind == &"ko" or kind == &"counter" else 1.32)
	if _callout_tween != null and _callout_tween.is_valid():
		_callout_tween.kill()
	_callout_tween = create_tween()
	_callout_tween.tween_property(_comic_callout, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _shake_box(box: Control, is_player: bool) -> void:
	var shake_mode := str(GameState.get_setting(&"hud_shake"))
	if GameState.get_setting(&"reduced_motion") or shake_mode == "off":
		return
	var scale := 0.45 if shake_mode == "reduced" else 1.0
	var current := _player_shake_tween if is_player else _fish_shake_tween
	if current != null and current.is_valid():
		current.kill()
	box.pivot_offset = box.size * 0.5
	var tween := create_tween()
	tween.tween_property(box, "rotation_degrees", (-3.2 if is_player else 3.2) * scale, 0.04)
	tween.tween_property(box, "rotation_degrees", (2.6 if is_player else -2.6) * scale, 0.05)
	tween.tween_property(box, "rotation_degrees", 0.0, 0.06)
	if is_player:
		_player_shake_tween = tween
	else:
		_fish_shake_tween = tween


func get_hint_text() -> String:
	return _hint.text if _hint.visible else ""


func get_widget() -> TelegraphWidget:
	return _widget


func get_shown_hp() -> Vector2:
	return Vector2(_player_bar.value, _fish_bar.value)


## The portrait screen always shows the thumb buttons.
func uses_touch_layout() -> bool:
	return true


# --- Construction -----------------------------------------------------------

func _build_hp(box: VBoxContainer, title: String, fill: Color, alignment: HorizontalAlignment) -> ProgressBar:
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.alignment = BoxContainer.ALIGNMENT_END
	box.add_theme_constant_override(&"separation", UiTokens.SPACE_4)
	var label := Label.new()
	label.name = "Name"
	label.text = title
	label.horizontal_alignment = alignment
	label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiTokens.outline_text(label, UiTokens.FONT_BUTTON, UiTokens.CREAM_50, 7)
	box.add_child(label)

	var bar := ProgressBar.new()
	bar.name = "Bar"
	bar.show_percentage = false
	bar.custom_minimum_size.y = BAR_HEIGHT
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	HudChip.style_bar(bar, fill)
	box.add_child(bar)
	return bar


func _build_timer() -> void:
	_timer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_timer.add_theme_stylebox_override(&"panel", _timer_style(false))
	_timer_label = Label.new()
	_timer_label.name = "Seconds"
	_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_timer_label.custom_minimum_size.x = 64.0
	_timer_label.add_theme_font_size_override(&"font_size", UiTokens.FONT_HEADER)
	_timer_label.add_theme_font_override(&"font", UiSkin.heavy_font())
	_timer.add_child(_timer_label)

	_pause_button = GameButton.new()
	_pause_button.name = "PauseButton"
	HudChip.make_pause_button(_pause_button)
	_pause_button.pressed.connect(func() -> void: pause_pressed.emit())
	_safe_root.add_child(_pause_button)


func _timer_style(urgent: bool) -> StyleBoxFlat:
	return HudChip.timer_style(urgent)


func _build_labels() -> void:
	_banner_title = _outlined(40)
	UiSkin.sign_text(_banner_title, 44, DioramaStyle.BUTTER, 12)
	_banner_title.name = "BannerTitle"
	_banner_body = _outlined(UiTokens.FONT_HEADER)
	_banner_body.name = "BannerBody"
	_hint = _outlined(UiTokens.FONT_BUTTON)
	_hint.name = "Hint"
	_keys = _outlined(UiTokens.FONT_SMALL)
	_keys.name = "KeyHints"
	_comic_callout = _outlined(40)
	UiSkin.sign_text(_comic_callout, 40, DioramaStyle.BUTTER, 12)
	_comic_callout.name = "ComicCallout"
	for label: Label in [_banner_title, _banner_body, _hint, _comic_callout]:
		label.visible = false


func _outlined(font_size: int) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiTokens.outline_text(label, font_size)
	_safe_root.add_child(label)
	return label


func _build_controls() -> void:
	_controls.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var buttons: Dictionary[GameButton, Array] = {
		_dodge_left: [&"boxing.button.dodge_left", &"box_dodge_left", &"", IconPainter.ARROW_LEFT],
		_dodge_right: [&"boxing.button.dodge_right", &"box_dodge_right", &"", IconPainter.ARROW_RIGHT],
		_jab: [&"boxing.button.jab", &"box_jab", UiTokens.TYPE_CTA_BUTTON, IconPainter.GLOVE],
		_cross: [&"boxing.button.cross", &"box_cross", UiTokens.TYPE_CTA_BUTTON, IconPainter.GLOVE],
	}
	for button: GameButton in buttons:
		var spec: Array = buttons[button]
		button.text = TextDb.t(spec[0])
		button.focus_mode = Control.FOCUS_NONE
		button.click_sfx = &""
		button.add_theme_font_size_override(&"font_size", DisplaySettings.text_size(UiTokens.FONT_BUTTON + 2))
		if spec[2] != &"":
			button.theme_type_variation = spec[2]
		# Procedural icon paired and centered neatly alongside the caption.
		button.icon_pixels = 30
		button.icon_id = spec[3]
		button.center_icon_with_text = true
		button.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT if button == _dodge_right else HORIZONTAL_ALIGNMENT_LEFT
		button.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
		button.add_theme_constant_override(&"icon_max_width", 30)
		button.add_theme_constant_override(&"h_separation", 8)
		button.set_side_padding(12.0)
		# A touch acts on press, like a key, not on release.
		button.button_down.connect(InputManager.press_action.bind(spec[1]))
		button.button_up.connect(InputManager.release_action.bind(spec[1]))


## The four keys as they are bound right now, so a remap shows up here.
func _key_hint_text() -> String:
	return TextDb.tf(&"boxing.keys", {
		"left": _key_name(&"box_dodge_left"), "right": _key_name(&"box_dodge_right"),
		"jab": _key_name(&"box_jab"), "cross": _key_name(&"box_cross"),
	})


func _key_name(action: StringName) -> String:
	for event: InputEvent in InputMap.action_get_events(action):
		var key := event as InputEventKey
		if key != null:
			var code := key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
			return OS.get_keycode_string(code)
	return "?"


# --- Layout -----------------------------------------------------------------

func _on_layout_changed(_value: StringName = &"") -> void:
	_layout()


## Places every block for the current screen shape and input device.
func _layout() -> void:
	var area := _safe_root.size
	var row := float(UiTokens.TOUCH_TARGET_PREFERRED)
	var gap := float(UiTokens.SPACE_12)

	# Top row: the clock in the middle, Pause on the right. Under it, both HP
	# bars side by side, Darto left and the fish right.
	UiTokens.anchor_at(_pause_button, Control.PRESET_TOP_RIGHT)
	_place(_timer, Rect2((area.x - 88.0) * 0.5, 0.0, 88.0, row))
	var bars_top := row + UiTokens.SPACE_8
	var bar_width := (area.x - gap) * 0.5
	_fit_fish_name(bar_width)
	var name_height := _hp_name_height()
	_player_name.custom_minimum_size.y = name_height
	_fish_name.custom_minimum_size.y = name_height
	var bar_height := maxf(BAR_HEIGHT, _player_bar.get_combined_minimum_size().y)
	var bar_block := name_height + float(UiTokens.SPACE_4) + bar_height
	_place(_player_hp, Rect2(0.0, bars_top, bar_width, bar_block))
	_place(_fish_hp, Rect2(area.x - bar_width, bars_top, bar_width, bar_block))

	var under_bars := bars_top + bar_block + gap
	var widget_width := minf(WIDGET_SIZE.x, area.x)
	# The hint may wrap to two lines on a phone (in Indonesian it does), so
	# the attack sign starts under both and never over the second.
	var hint_height := ceilf(_hint.get_theme_font(&"font").get_height(_hint.get_theme_font_size(&"font_size")) * 2.0)
	_place(_hint, Rect2(0.0, under_bars, area.x, hint_height))
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_place(_widget, Rect2((area.x - widget_width) * 0.5, under_bars + hint_height + 2.0, widget_width, WIDGET_SIZE.y))
	UiTokens.place_banner(_banner_title, _banner_body, area.y * 0.16, area.x)
	_place(_comic_callout, Rect2(0.0, area.y * 0.34, area.x, 86.0))
	_comic_callout.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	# Bottom: the thumb buttons under the fight.
	var top := roundf(area.y * FIGHT_SHARE_PORTRAIT) + gap
	_controls.visible = true
	_place(_controls, Rect2(0.0, top, area.x, area.y - top))
	_layout_controls()
	_keys.visible = InputManager.is_keyboard_active()
	_keys.text = _key_hint_text()
	_place(_keys, Rect2(0.0, top - 30.0, area.x, 28.0))


## Lays the four controls out as a 2x2 thumb grid: DODGE LEFT/RIGHT on the top
## row (matching screen directions) and JAB/CROSS on the bottom row. A
## left-handed layout switches punches into Southpaw order (CROSS left, JAB
## right) while keeping DODGE LEFT on the left.
func _layout_controls() -> void:
	var box := _controls.size
	var row_gap := float(UiTokens.SPACE_12)
	var col_gap := float(UiTokens.SPACE_16)
	var grid_width := minf(box.x, GRID_MAX_WIDTH)
	var start_x := (box.x - grid_width) * 0.5
	var cell_w := (grid_width - col_gap) * 0.5
	var cell_h := minf((box.y - row_gap) * 0.5, BUTTON_MAX_HEIGHT)
	var grid_h := cell_h * 2.0 + row_gap
	var top_y := maxf(box.y - grid_h, 0.0)
	var punches := [_cross, _jab] if UiTokens.is_left_handed() else [_jab, _cross]
	var rows := [
		[_dodge_left, _dodge_right],
		punches,
	]
	for r: int in rows.size():
		var y := top_y + float(r) * (cell_h + row_gap)
		var row_buttons: Array = rows[r]
		for c: int in row_buttons.size():
			var control: GameButton = row_buttons[c]
			var x := start_x + float(c) * (cell_w + col_gap)
			_fit_button_text(control, cell_w)
			_place(control, Rect2(x, y, cell_w, cell_h))


func _fit_button_text(button: GameButton, width: float) -> void:
	var base_size := DisplaySettings.text_size(UiTokens.FONT_BUTTON + 2)
	var font := button.get_theme_font(&"font")
	if font == null or button.text == "" or width <= 0.0:
		button.add_theme_font_size_override(&"font_size", base_size)
		return
	var h_sep := maxi(button.get_theme_constant(&"h_separation"), 0)
	var room := maxf(width - (24.0 + float(button.icon_pixels) + float(h_sep)), 24.0)
	var fitted := base_size
	while fitted > 12 and font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fitted).x > room:
		fitted -= 1
	button.add_theme_font_size_override(&"font_size", fitted)


func _hp_name_height() -> float:
	var font := _player_name.get_theme_font(&"font")
	var font_height := ceilf(font.get_height(DisplaySettings.text_size(UiTokens.FONT_BUTTON))) if font != null else 28.0
	return maxf(font_height, 28.0)


func _fit_fish_name(width: float = -1.0) -> void:
	if _fish_name == null:
		return
	var bar_width := width if width > 0.0 else (_safe_root.size.x - float(UiTokens.SPACE_12)) * 0.5
	if bar_width > 0.0:
		if _player_name != null:
			UiSkin.fit_single_line(_player_name, bar_width, UiTokens.FONT_BUTTON, 11)
		UiSkin.fit_single_line(_fish_name, bar_width, UiTokens.FONT_BUTTON, 11)


func _place(control: Control, rect: Rect2) -> void:
	UiTokens.place_at(control, rect)
