class_name SpotDuelHud
extends CanvasLayer
## Shared parts of the four spot-duel HUDs (revision 6.7): the Pause button,
## the big two-line banner, the key hint, score dots and the helpers that
## place controls on the portrait screen. Each duel's HUD builds its own
## widgets in `_build()` and arranges them in `_arrange(area)`.

signal pause_pressed()

const SPEED_LINE_COUNT := 24

@onready var _safe_root: Control = $SafeRoot

var _banner: Label
var _banner_body: Label
var _banner_left: float = 0.0
var _keys: Label
var _pause_button: GameButton
var _dots: HBoxContainer
var _player_dots: Array[Panel] = []
var _fish_dots: Array[Panel] = []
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
var _speed_pts: PackedVector2Array
var _speed_cols: PackedColorArray
var _speed_indices: PackedInt32Array
var _speed_last_tick: int = -1
var _speed_last_intensity: float = -1.0
var _speed_last_color: Color = Color.TRANSPARENT


func _ready() -> void:
	_build_cinematic_layers()
	_build()
	_banner = _outlined(40)
	UiSkin.sign_text(_banner, 44, DioramaStyle.BUTTER, 12)
	_banner_body = _outlined(UiTokens.FONT_HEADER)
	_banner.visible = false
	_banner_body.visible = false
	_comic_callout = _outlined(40)
	UiSkin.sign_text(_comic_callout, 42, DioramaStyle.BUTTER, 12)
	_comic_callout.name = "ComicCallout"
	_comic_callout.visible = false
	_keys = _outlined(UiTokens.FONT_SMALL)
	_keys.visible = false
	_pause_button = GameButton.new()
	_pause_button.name = "PauseButton"
	HudChip.make_pause_button(_pause_button)
	_pause_button.pressed.connect(func() -> void: pause_pressed.emit())
	_safe_root.add_child(_pause_button)
	_safe_root.resized.connect(_layout)
	PlatformService.viewport_class_changed.connect(func(_c: StringName) -> void: _layout())
	InputManager.input_device_changed.connect(func(_d: StringName) -> void: _layout())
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


func show_banner(title: String, body: String, seconds: float) -> void:
	_banner.text = title
	UiTokens.fit_banner_title(_banner, _safe_root.size.x)
	_banner.visible = title != ""
	_banner_body.text = body
	_banner_body.visible = body != ""
	_banner_left = seconds


func get_banner_text() -> String:
	return _banner.text if _banner.visible else ""


## Sets sustained radial manga speed-lines intensity (0..1) and tint.
func set_drama(intensity: float, color: Color = UiTokens.SUN_500) -> void:
	_drama_target = clampf(intensity, 0.0, 1.0)
	_drama_color = color


## Bursts anime speed-lines briefly on an impact, pull, clash, or slip.
func pulse_drama(boost: float, color: Color = UiTokens.SUN_500) -> void:
	_drama_pulse = maxf(_drama_pulse, clampf(boost, 0.0, 1.0))
	_drama_color = color


## Brief full-screen impact flash (honors reduced_flash & reduced_motion).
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


## Pops a slapstick comic-book sound word ("CIAAT!!", "KEPLESET!!", "DUAR!!")
## with springy scale punch and tilt over the action.
func show_callout(text_id: String, text_en: String, tint: Color = DioramaStyle.BUTTER, size: int = 42, tilt_deg: float = -7.0, duration: float = 0.62) -> void:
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


# --- For subclasses -----------------------------------------------------------

func _build() -> void:
	pass


## Places the duel's own widgets. `top` is the first free row under Pause.
func _arrange(_area: Vector2, _top: float) -> void:
	pass


## The key hint shown while a keyboard is in use.
func _keys_text() -> String:
	return ""


## Bottom edge of the key hint's row (just above the buttons).
func _keys_bottom(area: Vector2) -> float:
	return area.y


## Vertical anchor for slapstick comic callouts (below fighters & banners).
func _callout_y(area: Vector2) -> float:
	return area.y * 0.56


# --- Helpers ------------------------------------------------------------------

func _layout() -> void:
	var area := _safe_root.size
	if area.x <= 0.0 or area.y <= 0.0:
		return
	UiTokens.anchor_at(_pause_button, Control.PRESET_TOP_RIGHT)
	var top := float(UiTokens.TOUCH_TARGET_PREFERRED) + UiTokens.SPACE_8
	if _dots != null:
		_dots.reset_size()
		var dots_size := _dots.get_combined_minimum_size()
		_place(_dots, Rect2((area.x - dots_size.x) * 0.5, top, dots_size.x, 40.0))
		top += 48.0
	_arrange(area, top)
	UiTokens.place_banner(_banner, _banner_body, area.y * 0.2, area.x)
	if _comic_callout != null:
		_place(_comic_callout, Rect2(0.0, _callout_y(area), area.x, 86.0))
		_comic_callout.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_keys.text = _keys_text()
	_keys.visible = InputManager.is_keyboard_active() and _keys.text != ""
	_place(_keys, Rect2(0.0, _keys_bottom(area) - 30.0, area.x, 28.0))


## Score dots like Suwit's: filled for a point won, hollow for one to go.
func _build_dots(count: int) -> void:
	_dots = HBoxContainer.new()
	_dots.name = "ScoreDots"
	_dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dots.add_theme_constant_override(&"separation", UiTokens.SPACE_8)
	_safe_root.add_child(_dots)
	for side: int in 2:
		var label := Label.new()
		label.text = TextDb.t(&"boxing.hud.player" if side == 0 else &"suwit.hud.fish")
		UiTokens.outline_text(label, UiTokens.FONT_SMALL, UiTokens.CREAM_50, 6)
		if side == 1:
			var spacer := Control.new()
			spacer.custom_minimum_size.x = 24.0
			_dots.add_child(spacer)
		_dots.add_child(label)
		for index: int in count:
			var dot := Panel.new()
			dot.name = "Dot%d_%d" % [side, index]
			dot.custom_minimum_size = Vector2(26.0, 26.0)
			dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_dots.add_child(dot)
			(_player_dots if side == 0 else _fish_dots).append(dot)
			_style_dot(dot, false, UiTokens.GRASS_500)


func _refresh_dots(player_points: int, fish_points: int) -> void:
	for index: int in _player_dots.size():
		_style_dot(_player_dots[index], index < player_points, UiTokens.GRASS_500)
		_style_dot(_fish_dots[index], index < fish_points, UiTokens.TERRACOTTA_500)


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


## A big thumb button that fires `action` on the way down, like MASH.
func _action_button(node_name: String, text: String, icon_id: StringName, action: StringName, cta: bool = true) -> GameButton:
	var button := GameButton.new()
	button.name = node_name
	button.focus_mode = Control.FOCUS_NONE
	button.click_sfx = &""
	if icon_id != &"":
		button.icon_pixels = 40
		button.icon_id = icon_id
		button.expand_icon = false
		button.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.text = text
	button.theme_type_variation = UiTokens.TYPE_CTA_BUTTON if cta else &""
	button.add_theme_font_size_override(&"font_size", UiTokens.FONT_BUTTON)
	# Narrow side padding: four arrows share one phone-wide row, and a wider
	# minimum size would push the buttons into each other.
	button.set_side_padding(UiTokens.SPACE_4)
	button.clip_text = true
	button.button_down.connect(InputManager.press_action.bind(action))
	button.button_up.connect(InputManager.release_action.bind(action))
	_safe_root.add_child(button)
	return button


## A timer chip like the boxing and arm wrestling ones.
func _make_timer_chip() -> Array:
	var chip := PanelContainer.new()
	chip.name = "Timer"
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_theme_stylebox_override(&"panel", HudChip.timer_style(false))
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.custom_minimum_size.x = 64.0
	label.add_theme_font_size_override(&"font_size", UiTokens.FONT_HEADER)
	label.add_theme_font_override(&"font", UiSkin.heavy_font())
	chip.add_child(label)
	_safe_root.add_child(chip)
	return [chip, label]


func _outlined(font_size: int, color: Color = UiTokens.CREAM_50) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiTokens.outline_text(label, font_size, color)
	_safe_root.add_child(label)
	return label


func _key(action: StringName) -> String:
	for event: InputEvent in InputMap.action_get_events(action):
		var key := event as InputEventKey
		if key != null:
			return OS.get_keycode_string(key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode)
	return "?"


func _place(control: Control, rect: Rect2) -> void:
	UiTokens.place_at(control, rect)
