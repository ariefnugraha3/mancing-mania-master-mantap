class_name ArmWrestleHud
extends CanvasLayer
## Arm wrestling HUD (GDD 50-56, 95, 167.9, 168.8): the position bar, Darto's
## stamina with its power bands, the round clock, the burst warning, dramatic
## anime speed-lines & impact flash, and the big MASH button.
##
## The portrait screen keeps Darto and the fish at the table in the upper
## part, the bars just above the thumbs, and one large MASH button across the
## bottom (GDD Section 95). It feeds the same `arm_mash` action as the
## keyboard; the key is named above it while a keyboard is in use.

signal pause_pressed()

## MASH fills this share of the screen height, within MASH_HEIGHT_RANGE.
const MASH_HEIGHT_PORTRAIT_SHARE := 0.28
const MASH_HEIGHT_RANGE := Vector2(150.0, 240.0)
const STAMINA_HEIGHT := 22.0
const LOW_TIME_SEC := 8.0
const WARNING_PULSE_HZ := 5.0
const SPEED_LINE_COUNT := 26

@onready var _safe_root: Control = $SafeRoot
@onready var _position_bar: PositionBar = $SafeRoot/PositionBar
@onready var _stamina_box: VBoxContainer = $SafeRoot/StaminaBar
@onready var _timer: PanelContainer = $SafeRoot/RoundTimer
@onready var _warning: Label = $SafeRoot/BurstWarning
@onready var _mash: GameButton = $SafeRoot/MashButton

var _stamina_bar: ProgressBar
var _power_label: Label
var _timer_label: Label
var _timer_urgent: bool = false
var _pause_button: GameButton
var _banner_title: Label
var _banner_body: Label
var _banner_left: float = 0.0
var _hint: Label
var _keys: Label
var _clock: float = 0.0
var _warning_on: bool = false

## Cinematic anime speed-lines & pin-impact flash (respecting accessibility settings).
var _speed_lines: Control
var _impact_flash: ColorRect
var _flash_tween: Tween
var _drama_intensity: float = 0.0
var _drama_target: float = 0.0
var _drama_color: Color = UiTokens.SUN_500
var _mash_heat: float = 0.0
var _pos_bar_home: Vector2 = Vector2.ZERO
var _has_pos_home: bool = false
var _bar_shake_phase: float = 0.0
var _bar_shake_amp: float = 0.0
var _speed_pts: PackedVector2Array
var _speed_cols: PackedColorArray
var _speed_indices: PackedInt32Array
var _speed_last_tick: int = -1
var _speed_last_intensity: float = -1.0
var _speed_last_color: Color = Color.TRANSPARENT
var _last_power_pct: int = -1
var _last_timer_text: String = ""
var _last_warning_text: String = ""


func _ready() -> void:
	_build_cinematic_layers()
	_build_position()
	_build_stamina()
	_build_timer()
	_build_labels()
	_build_mash()
	_safe_root.resized.connect(_layout)
	PlatformService.viewport_class_changed.connect(_on_layout_changed)
	InputManager.input_device_changed.connect(_on_layout_changed)
	_layout.call_deferred()


func _process(delta: float) -> void:
	var dt := minf(delta, 0.1)
	_clock += dt
	_mash_heat = maxf(_mash_heat - dt * 2.2, 0.0)
	if _banner_left > 0.0:
		_banner_left -= dt
		if _banner_left <= 0.0:
			_banner_title.visible = false
			_banner_body.visible = false
	var reduced := bool(GameState.get_setting(&"reduced_motion"))
	if _warning_on:
		# The warning pulses in size, not just in colour (GDD 189.5).
		var pulse := 1.0 + 0.11 * sin(_clock * TAU * WARNING_PULSE_HZ)
		if reduced:
			pulse = 1.0
		_warning.pivot_offset = _warning.size * 0.5
		_warning.scale = Vector2.ONE * pulse

	# Smoothly blend anime speed-lines with match tension, burst, and pin drama.
	var wanted := 0.0 if reduced else clampf(_drama_target + _mash_heat * 0.35, 0.0, 1.0)
	_drama_intensity = lerpf(_drama_intensity, wanted, minf(dt * 9.0, 1.0))
	if _speed_lines != null:
		var was_visible := _speed_lines.visible
		var now_visible := _drama_intensity > 0.03
		_speed_lines.visible = now_visible
		if now_visible:
			var tick := int(floorf(_clock * 20.0))
			if not was_visible or tick != _speed_last_tick or absf(_drama_intensity - _speed_last_intensity) > 0.015 or _drama_color != _speed_last_color:
				_speed_lines.queue_redraw()

	# Subtle tension tremble on PositionBar during bursts, sudden grip, or near-pin.
	if _has_pos_home:
		var shake_scale := 0.0 if reduced else (0.0 if str(GameState.get_setting(&"hud_shake")) == "off" else (ReelHud.REDUCED_SHAKE_FACTOR if str(GameState.get_setting(&"hud_shake")) == "reduced" else 1.0))
		var amp := _bar_shake_amp * shake_scale
		if amp > 0.05:
			_bar_shake_phase += dt * 46.0
			var bx := sin(_bar_shake_phase) * 0.65 + sin(_bar_shake_phase * 1.41 + 1.0) * 0.35
			var by := cos(_bar_shake_phase * 0.89 + 0.5) * 0.65 + sin(_bar_shake_phase * 1.53 + 2.0) * 0.35
			_position_bar.position = _pos_bar_home + Vector2(bx, by) * amp
		elif _position_bar.position != _pos_bar_home:
			_position_bar.position = _pos_bar_home


# --- Called by the arm wrestling scene --------------------------------------

func setup(fish: FishData) -> void:
	_position_bar.set_names(TextDb.t(&"boxing.hud.player"), fish.get_display_name().to_upper())
	_position_bar.grip_band = GameData.get_arm_wrestle_config().sudden_grip_threshold
	_drama_target = 0.0
	_drama_intensity = 0.0
	_bar_shake_amp = 0.0
	show_hint("")


func refresh(snapshot: Dictionary) -> void:
	var pos := float(snapshot["position"])
	_position_bar.position_value = pos
	_stamina_bar.max_value = float(snapshot["max_stamina"])
	_stamina_bar.value = float(snapshot["stamina"])
	var power_pct := roundi(float(snapshot["power"]) * 100.0)
	if power_pct != _last_power_pct:
		_last_power_pct = power_pct
		_power_label.text = TextDb.tf(&"arm.hud.power", {"percent": power_pct})

	var label := TextDb.t(&"arm.hud.sudden_grip") if snapshot["sudden_grip"] else TextDb.tf(&"boxing.hud.timer", {"seconds": ceili(float(snapshot["time_left"]))})
	if label != _last_timer_text:
		_last_timer_text = label
		_timer_label.text = label
	var urgent: bool = snapshot["sudden_grip"] or float(snapshot["time_left"]) <= LOW_TIME_SEC
	if urgent != _timer_urgent:
		_timer_urgent = urgent
		_timer.add_theme_stylebox_override(&"panel", HudChip.timer_style(urgent))

	var warning: bool = snapshot["burst_warning"] or snapshot["bursting"]
	_warning_on = warning
	_warning.visible = warning
	if warning:
		var warn_text := TextDb.t(&"arm.hud.burst" if snapshot["bursting"] else &"arm.hud.burst_warning")
		if warn_text != _last_warning_text:
			_last_warning_text = warn_text
			_warning.text = warn_text
	elif _warning.scale != Vector2.ONE:
		_warning.scale = Vector2.ONE

	# Drive dramatic speed-lines and bar tremble only during live battle (never intro).
	var state: StringName = snapshot.get("state", ArmWrestleController.STATE_INTRO)
	var live := state != ArmWrestleController.STATE_INTRO and state != ArmWrestleController.STATE_IDLE and state != ArmWrestleController.STATE_FINISHED
	if not live:
		if state != ArmWrestleController.STATE_FINISHED:
			_drama_target = 0.0
		_bar_shake_amp = 0.0
		return
	var edge := clampf((absf(pos) - 45.0) / 55.0, 0.0, 1.0)
	var bursting := bool(snapshot["bursting"])
	var sudden := bool(snapshot["sudden_grip"]) or bool(snapshot.get("rematch", false))
	_drama_target = clampf(edge * 0.72 + (0.65 if bursting else (0.28 if warning else 0.0)) + (0.55 if sudden else 0.0), 0.0, 1.0)
	if bursting:
		_drama_color = UiTokens.RED_500
	elif warning:
		_drama_color = UiTokens.TERRACOTTA_500
	elif sudden:
		_drama_color = UiTokens.CREAM_50
	elif pos >= 0.0:
		_drama_color = UiTokens.SUN_500
	else:
		_drama_color = UiTokens.TERRACOTTA_500
	_bar_shake_amp = (2.6 if bursting else (1.8 if sudden else 0.0)) + edge * 2.2


func on_player_mash(power: float) -> void:
	_mash_heat = minf(_mash_heat + 0.34 * clampf(power, 0.4, 1.0), 1.0)


func on_burst_warning() -> void:
	_drama_color = UiTokens.TERRACOTTA_500


func on_burst_started() -> void:
	_drama_color = UiTokens.RED_500
	_trigger_flash(Color(UiTokens.RED_500.r, UiTokens.RED_500.g, UiTokens.RED_500.b, 0.22), 0.2)


func on_sudden_grip() -> void:
	_drama_color = UiTokens.CREAM_50
	_trigger_flash(Color(UiTokens.SUN_500.r, UiTokens.SUN_500.g, UiTokens.SUN_500.b, 0.28), 0.24)


func show_finish(player_won: bool) -> void:
	_bar_shake_amp = 0.0
	_drama_color = UiTokens.SUN_500 if player_won else UiTokens.RED_500
	_drama_target = 0.95
	var flash_color := Color(1.0, 0.96, 0.82, 0.42) if player_won else Color(UiTokens.RED_500.r, UiTokens.RED_500.g, UiTokens.RED_500.b, 0.32)
	_trigger_flash(flash_color, 0.32)


func show_banner(title: String, body: String, seconds: float) -> void:
	_banner_title.text = title
	UiTokens.fit_banner_title(_banner_title, _safe_root.size.x)
	_banner_title.visible = title != ""
	_banner_body.text = body
	_banner_body.visible = body != ""
	_banner_left = seconds


func show_hint(text: String) -> void:
	_hint.text = text
	_hint.visible = text != ""


func get_hint_text() -> String:
	return _hint.text if _hint.visible else ""


func is_warning_visible() -> bool:
	return _warning.visible


func get_position_bar() -> PositionBar:
	return _position_bar


## The portrait screen always shows the MASH button.
func uses_touch_layout() -> bool:
	return true


# --- Construction -----------------------------------------------------------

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
	var tick_i := int(floorf(_clock * 20.0))
	_speed_last_tick = tick_i
	_speed_last_intensity = _drama_intensity
	_speed_last_color = _drama_color
	# Focus bold manga action speed-lines radially around the showdown table!
	var center := Vector2(area.x * 0.5, area.y * 0.34)
	var outer_r := area.length() * 0.85
	var inner_base := minf(area.x, area.y) * lerpf(0.42, 0.25, _drama_intensity)
	var alpha := clampf(0.18 + _drama_intensity * 0.54, 0.0, 0.72)
	var tick := float(tick_i)
	var half_base := lerpf(4.5, 13.0, _drama_intensity)
	var inv_count := TAU / float(SPEED_LINE_COUNT)
	for index: int in SPEED_LINE_COUNT:
		var base_angle := float(index) * inv_count
		var jitter := sin(float(index) * 3.17 + tick * 1.9) * 0.05
		var angle := base_angle + jitter
		var dir := Vector2(cos(angle), sin(angle))
		var perp := Vector2(-dir.y, dir.x)
		var inner_r := inner_base * (0.78 + 0.32 * absf(sin(float(index) * 2.31 + tick * 1.3)))
		var half_w := half_base * (0.7 + 0.55 * float(index % 2))
		var p_out := center + dir * outer_r
		var base_v := index * 3
		_speed_pts[base_v] = center + dir * inner_r
		_speed_pts[base_v + 1] = p_out + perp * half_w
		_speed_pts[base_v + 2] = p_out - perp * half_w
		# Alternate punchy anime color spikes with dark cocoa-ink contrast spikes!
		var base_col := UiTokens.INK_900 if index % 3 == 0 else (_drama_color if index % 3 == 1 else UiTokens.CREAM_50)
		var spike_alpha := alpha * (0.55 if index % 3 == 0 else (0.95 if index % 3 == 1 else 0.75))
		var line_color := Color(base_col.r, base_col.g, base_col.b, spike_alpha)
		_speed_cols[base_v] = line_color
		_speed_cols[base_v + 1] = line_color
		_speed_cols[base_v + 2] = line_color
	RenderingServer.canvas_item_add_triangle_array(_speed_lines.get_canvas_item(), _speed_indices, _speed_pts, _speed_cols)


func _trigger_flash(color: Color, duration: float) -> void:
	if _impact_flash == null or bool(GameState.get_setting(&"reduced_flash")) or bool(GameState.get_setting(&"reduced_motion")):
		return
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_impact_flash.visible = true
	_impact_flash.color = color
	_flash_tween = create_tween()
	_flash_tween.tween_property(_impact_flash, ^"color:a", 0.0, duration).set_ease(Tween.EASE_OUT)
	_flash_tween.tween_callback(func() -> void: _impact_flash.visible = false)


func _build_position() -> void:
	_position_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _build_stamina() -> void:
	_stamina_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stamina_box.add_theme_constant_override(&"separation", 2)
	_power_label = Label.new()
	_power_label.name = "Power"
	_power_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiTokens.outline_text(_power_label, UiTokens.FONT_SMALL, UiTokens.CREAM_50, 6)
	_stamina_box.add_child(_power_label)
	_stamina_bar = ProgressBar.new()
	_stamina_bar.name = "Bar"
	_stamina_bar.show_percentage = false
	_stamina_bar.custom_minimum_size.y = STAMINA_HEIGHT
	_stamina_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	HudChip.style_bar(_stamina_bar, UiTokens.LAKE_500)
	_stamina_box.add_child(_stamina_bar)
	# Notches where the power bands change (GDD Section 53).
	_stamina_bar.draw.connect(func() -> void:
		for share: float in [0.1, 0.3, 0.6]:
			var x := _stamina_bar.size.x * share
			_stamina_bar.draw_line(Vector2(x, 3.0), Vector2(x, _stamina_bar.size.y - 3.0), Color(UiTokens.CREAM_50, 0.85), 3.0))


func _build_timer() -> void:
	_timer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_timer.add_theme_stylebox_override(&"panel", HudChip.timer_style(false))
	_timer_label = Label.new()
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


func _build_labels() -> void:
	_warning.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_warning.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_warning.visible = false
	UiTokens.outline_text(_warning, 30, UiTokens.SUN_500)
	_banner_title = _outlined(40)
	UiSkin.sign_text(_banner_title, 44, DioramaStyle.BUTTER, 12)
	_banner_body = _outlined(UiTokens.FONT_HEADER)
	_hint = _outlined(UiTokens.FONT_BUTTON)
	_keys = _outlined(UiTokens.FONT_SMALL)
	_banner_title.visible = false
	_banner_body.visible = false
	_hint.visible = false


func _outlined(font_size: int) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiTokens.outline_text(label, font_size)
	_safe_root.add_child(label)
	return label


func _build_mash() -> void:
	_mash.text = TextDb.t(&"arm.button.hold" if HoldAssist.is_enabled() else &"arm.button.mash")
	_mash.theme_type_variation = UiTokens.TYPE_CTA_BUTTON
	_mash.focus_mode = Control.FOCUS_NONE
	_mash.click_sfx = &""
	_mash.add_theme_font_size_override(&"font_size", 44)
	# Each touch is one press, on the way down (GDD 176.1).
	_mash.button_down.connect(InputManager.press_action.bind(&"arm_mash"))
	_mash.button_up.connect(InputManager.release_action.bind(&"arm_mash"))


func _key_name(action: StringName) -> String:
	for event: InputEvent in InputMap.action_get_events(action):
		var key := event as InputEventKey
		if key != null:
			return OS.get_keycode_string(key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode)
	return "?"


# --- Layout -----------------------------------------------------------------

func _on_layout_changed(_value: StringName = &"") -> void:
	_layout()


func _layout() -> void:
	var area := _safe_root.size
	var row := float(UiTokens.TOUCH_TARGET_PREFERRED)
	var gap := float(UiTokens.SPACE_12)

	UiTokens.anchor_at(_pause_button, Control.PRESET_TOP_RIGHT)
	_place(_timer, Rect2((area.x - 88.0) * 0.5, 0.0, 88.0, row))
	# Bottom: MASH across the full width, in reach of both thumbs.
	var mash_height := clampf(roundf(area.y * MASH_HEIGHT_PORTRAIT_SHARE), MASH_HEIGHT_RANGE.x, MASH_HEIGHT_RANGE.y)
	var mash_top := area.y - mash_height
	_place(_mash, Rect2(0.0, mash_top, area.x, mash_height))
	_mash.visible = true
	# Just above it: the position bar, then Darto's stamina, read at a glance.
	var bar_width := minf(area.x, 560.0)
	var bar_left := (area.x - bar_width) * 0.5
	var stamina_top := mash_top - gap - 46.0
	var bars_top := stamina_top - UiTokens.SPACE_8 - 60.0
	_place(_position_bar, Rect2(bar_left, bars_top, bar_width, 60.0))
	_pos_bar_home = _position_bar.position
	_has_pos_home = true
	_place(_stamina_box, Rect2(bar_left, stamina_top, bar_width * 0.66, 46.0))
	_place(_warning, Rect2(0.0, bars_top - 100.0, area.x, 48.0))
	_keys.visible = InputManager.is_keyboard_active()
	_keys.text = TextDb.tf(&"arm.keys", {"key": _key_name(&"arm_mash")})
	_place(_keys, Rect2(0.0, mash_top - 30.0, area.x, 28.0))
	_place(_hint, Rect2(0.0, bars_top - 72.0, area.x, 64.0))
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	UiTokens.place_banner(_banner_title, _banner_body, area.y * 0.12, area.x)


func _place(control: Control, rect: Rect2) -> void:
	UiTokens.place_at(control, rect)
