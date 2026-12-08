class_name FishingHud
extends CanvasLayer
## Fishing HUD (GDD 93, 147, 167.9, 168.4). It shows only what the moment
## needs: cash, bucket count, one contextual prompt, the reel read-out while
## reeling, and the Market and Pause buttons.
##
## Tutorial prompts appear one at a time and stop once the player has done the
## thing. The portrait screen is laid out for thumbs: the chips and Pause along
## the top, and one thumb row at the bottom with the large contextual button
## (CAST / STRIKE / REEL) and the Market button. The contextual button feeds
## the same input actions as the keyboard and mouse.

signal pause_pressed()
signal market_pressed()
signal bucket_pressed()
## The map chip: opens WHERE TO? (revision 6.7).
signal map_pressed()
## The tap target of a small happening (the drifting bottle, revision 6.12).
signal event_tapped()

## The bottom thumb row: the contextual button and the Market button.
const THUMB_ROW_HEIGHT := 84.0
const MARKET_WIDTH := 96.0
## The thumb row never gets wider than this (tablets).
const THUMB_ROW_MAX_WIDTH := 520.0
const TRACK_HEIGHT_PHONE := 300.0
const TRACK_HEIGHT_TABLET := 360.0

@onready var _safe_root: Control = $SafeRoot
@onready var _top_bar: Control = $SafeRoot/TopBar
@onready var _cash_widget: PanelContainer = $SafeRoot/TopBar/CashWidget
@onready var _bucket_widget: Button = $SafeRoot/TopBar/BucketWidget
@onready var _prompt: VBoxContainer = $SafeRoot/ContextPrompt
@onready var _reel_hud: ReelHud = $SafeRoot/ReelHUD
@onready var _action_button: GameButton = $SafeRoot/ContextActionButton
@onready var _market_button: GameButton = $SafeRoot/MarketButton
@onready var _pause_button: GameButton = $SafeRoot/PauseButton

var _cash_badge: PanelContainer
var _cash_badge_icon: UiIcon
var _cash_label: Label
var _debt_widget: PanelContainer
var _debt_icon: UiIcon
var _debt_label: Label
var _bucket_refs: Dictionary = {}
var _bucket_label: Label
var _prompt_label: Label
var _sub_label: Label
var _strike_bar: ProgressBar
var _state: StringName = FishingController.STATE_IDLE
var _banner_left: float = 0.0
var _hint_left: float = 0.0
var _market_available: bool = false
var _map_widget: GameButton
var _map_refs: Dictionary = {}
var _map_label: Label
var _tide_widget: PanelContainer
var _tide_refs: Dictionary = {}
var _tide_label: Label
var _tide_icon: UiIcon
## The small happenings (revision 6.12): who says what, the tap target that
## follows a drifting bottle, and the grey of a passing drizzle.
var _event_card: PanelContainer
var _event_speaker: Label
var _event_text: Label
var _event_left: float = 0.0
var _event_tap: GameButton
var _gloom: ColorRect
var _gloom_tween: Tween
var _info_popover: HudInfoPopover
var _prompt_base_size: int = UiTokens.FONT_HEADER
var _action_home: Vector2 = Vector2.ZERO
var _market_home: Vector2 = Vector2.ZERO
var _pause_home: Vector2 = Vector2.ZERO
var _top_bar_home: Vector2 = Vector2.ZERO
var _prompt_home: Vector2 = Vector2.ZERO
var _has_action_home: bool = false
var _action_button_held: bool = false
var _reel_shake_phase: float = 0.0
var _shake_active: bool = false
var _prompt_shown_once: bool = false
var _last_prompt_title: String = ""
var _last_prompt_subtitle: String = ""
var _last_prompt_accent: bool = false


func _ready() -> void:
	_build_top_bar()
	_build_prompt()
	_build_buttons()
	_build_event_widgets()
	_info_popover = HudInfoPopover.new()
	_safe_root.add_child(_info_popover)
	_safe_root.resized.connect(_layout)
	PlatformService.viewport_class_changed.connect(_on_layout_changed)
	InputManager.input_device_changed.connect(_on_layout_changed)
	GameState.cash_changed.connect(set_cash)
	GameState.debt_changed.connect(set_debt)
	GameState.bucket_changed.connect(set_bucket_count)
	set_cash(GameState.get_cash())
	set_debt(GameState.get_debt_paid(), GameState.get_debt_remaining())
	set_bucket_count(GameState.get_bucket_total_count())
	set_state(FishingController.STATE_IDLE)
	_layout.call_deferred()


func _process(delta: float) -> void:
	if _event_left > 0.0:
		_event_left -= delta
		if _event_left <= 0.0:
			_event_card.visible = false
	if _banner_left > 0.0:
		_banner_left -= delta
		if _banner_left <= 0.0:
			_refresh_prompt()
	if _hint_left > 0.0:
		_hint_left -= delta
		if _hint_left <= 0.0:
			_refresh_prompt()


# --- Called by the fishing scene --------------------------------------------

## The map chip names the spot Darto is at. It only appears once a second
## spot has opened; before that there is nowhere else to go.
func set_location(location_id: StringName, map_available: bool) -> void:
	_map_label.text = TextDb.t(StringName("location.%s.name" % location_id))
	_map_widget.tooltip_text = TextDb.t(&"travel.title")
	_map_widget.visible = map_available
	_layout_top_bar_safe()


## The tide chip at the estuary; hidden elsewhere.
func set_tide(shown: bool, high: bool) -> void:
	_tide_widget.visible = shown
	_tide_label.text = TextDb.t(&"fishing.tide.high" if high else &"fishing.tide.low")
	# The arrow says which way the water is, so the chip reads without colour.
	if _tide_icon != null:
		_tide_icon.icon_id = IconPainter.ARROW_UP if high else IconPainter.ARROW_DOWN
	_layout_top_bar_safe()


func get_map_widget() -> GameButton:
	return _map_widget


func get_tide_text() -> String:
	return _tide_label.text if _tide_widget.visible else ""


func set_cash(cash: int) -> void:
	_cash_label.text = Money.format_rp(cash)
	_layout_top_bar_safe()


## Remaining debt chip; hidden once the debt is cleared, and styled as a
## warning while CepatCash's collector is actively harassing Darto.
func set_debt(_paid: int, remaining: int) -> void:
	if _debt_widget == null:
		return
	var active := remaining > 0 and not GameState.is_postgame()
	_debt_widget.visible = active
	if active:
		var overdue := GameState.is_debt_overdue()
		_debt_label.text = ("! " if overdue else "") + Money.format_rp(remaining)
		if overdue:
			_debt_label.add_theme_color_override(&"font_color", UiTokens.RED_500.darkened(0.22))
			if _debt_icon != null:
				_debt_icon.icon_id = IconPainter.WARNING
		else:
			_debt_label.add_theme_color_override(&"font_color", UiTokens.INK_700)
			if _debt_icon != null:
				_debt_icon.icon_id = IconPainter.LEDGER
		_debt_widget.tooltip_text = TextDb.t(&"fishing.hud.debt_overdue" if overdue else &"fishing.hud.debt")
	elif _info_popover != null and _info_popover.get_target() == _debt_widget:
		_info_popover.hide_info()
	_layout_top_bar_safe()
	_refresh_prompt()


func get_debt_widget() -> PanelContainer:
	return _debt_widget


func get_debt_text() -> String:
	return _debt_label.text if _debt_widget != null and _debt_widget.visible else ""


func get_info_popover() -> HudInfoPopover:
	return _info_popover


func toggle_cash_info() -> void:
	if _info_popover == null:
		return
	_info_popover.toggle_for(_cash_widget, TextDb.t(&"hud.info.cash.title"), TextDb.t(&"hud.info.cash.body"), false)


func toggle_debt_info() -> void:
	if _info_popover == null or not _debt_widget.visible:
		return
	var remaining := Money.format_rp(GameState.get_debt_remaining())
	var overdue := GameState.is_debt_overdue()
	if overdue:
		_info_popover.toggle_for(
			_debt_widget,
			TextDb.t(&"hud.info.debt_overdue.title"),
			TextDb.tf(&"hud.info.debt_overdue.body", {
				"remaining": remaining,
				"fee": Money.format_rp(ContentIds.DEBT_REMINDER_FEE),
				"relief": Money.format_rp(ContentIds.DEBT_MIN_RELIEF_PAYMENT),
			}),
			true)
	else:
		_info_popover.toggle_for(
			_debt_widget,
			TextDb.t(&"hud.info.debt.title"),
			TextDb.tf(&"hud.info.debt.body", {
				"paid": Money.format_rp(GameState.get_debt_paid()),
				"remaining": remaining,
			}),
			false)


## The bucket chip shows the bucket badge and the count; the full wording is
## its tooltip and accessibility name.
func set_bucket_count(count: int) -> void:
	# Count over capacity (revision 6.12), in the warning colour once full.
	var capacity := GameState.get_bucket_capacity()
	_bucket_label.text = "%d/%d" % [count, capacity]
	_bucket_label.add_theme_color_override(&"font_color", UiTokens.TERRACOTTA_500 if count >= capacity else UiTokens.INK_900)
	_bucket_widget.tooltip_text = TextDb.tf(&"fishing.hud.bucket", {"count": count, "capacity": capacity})
	_layout_top_bar_safe()
	_refresh_prompt()


func set_market_available(available: bool) -> void:
	_market_available = available
	_refresh_buttons()


func set_state(state: StringName) -> void:
	var reeling_changed := (state == FishingController.STATE_REELING) != (_state == FishingController.STATE_REELING)
	_state = state
	if state != FishingController.STATE_IDLE and _info_popover != null:
		_info_popover.hide_info()
	if state == FishingController.STATE_REELING:
		_reel_hud.show_reel()
	else:
		_reel_hud.hide_reel()
		_reset_reel_shake()
	if state != FishingController.STATE_LANDED and state != FishingController.STATE_ESCAPED:
		_banner_left = 0.0
	_hint_left = 0.0
	if reeling_changed and _has_action_home:
		_layout_prompt()
	_refresh_prompt()
	_refresh_buttons()


## A banner or a hint has the prompt for now.
func is_message_showing() -> bool:
	return _banner_left > 0.0 or _hint_left > 0.0


func set_strike_ratio(ratio: float) -> void:
	_strike_bar.value = ratio


# --- Small happenings (revision 6.12) -----------------------------------------

## One line of a happening, in a speech card above the thumb row. `speaker`
## may be empty.
func show_event_caption(speaker: String, text: String, seconds: float) -> void:
	_event_speaker.text = speaker
	_event_speaker.visible = speaker != ""
	_event_text.text = text
	_event_card.visible = true
	_event_left = seconds


func hide_event_caption() -> void:
	_event_card.visible = false
	_event_left = 0.0


func get_event_caption() -> String:
	return _event_text.text if _event_card.visible else ""


## Shows the GRAB IT button over `canvas_point` (where the bottle is on
## screen), kept inside the safe area and clear of the thumb row.
func place_event_tap(canvas_point: Vector2) -> void:
	_event_tap.visible = true
	var area := _safe_root.size
	var size := _event_tap.get_combined_minimum_size()
	var local := canvas_point - _safe_root.get_global_rect().position - Vector2(size.x * 0.5, size.y + UiTokens.SPACE_32)
	local.x = clampf(local.x, 0.0, maxf(area.x - size.x, 0.0))
	local.y = clampf(local.y, _top_bar.size.y + UiTokens.SPACE_8, maxf(area.y - THUMB_ROW_HEIGHT - size.y - UiTokens.SPACE_8, 0.0))
	UiTokens.place_at(_event_tap, Rect2(local, size))


func hide_event_tap() -> void:
	_event_tap.visible = false


func is_event_tap_visible() -> bool:
	return _event_tap.visible


func get_event_tap() -> GameButton:
	return _event_tap


## Greys the screen a little for a drizzle; 0 clears it.
func set_gloom(amount: float, seconds: float) -> void:
	if _gloom_tween != null:
		_gloom_tween.kill()
	_gloom_tween = create_tween()
	_gloom_tween.tween_property(_gloom, ^"color:a", amount, seconds)


func _build_event_widgets() -> void:
	_gloom = ColorRect.new()
	_gloom.name = "Gloom"
	_gloom.color = Color(0.32, 0.38, 0.46, 0.0)
	_gloom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gloom.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_gloom)
	move_child(_gloom, 0)

	_event_card = PanelContainer.new()
	_event_card.name = "EventCaption"
	_event_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_event_card.add_theme_stylebox_override(&"panel", UiSkin.card(UiTokens.CREAM_50, 20, UiTokens.SPACE_12, 3))
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override(&"separation", UiTokens.SPACE_4)
	_event_card.add_child(column)
	_event_speaker = Label.new()
	_event_speaker.theme_type_variation = UiTokens.TYPE_NAME_TAG
	_event_speaker.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_event_speaker.resized.connect(func() -> void:
		_event_speaker.pivot_offset = _event_speaker.size * 0.5
		_event_speaker.rotation = deg_to_rad(-2.0))
	column.add_child(_event_speaker)
	_event_text = Label.new()
	_event_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_event_text.add_theme_font_size_override(&"font_size", DisplaySettings.text_size(UiTokens.FONT_BODY))
	column.add_child(_event_text)
	_event_card.visible = false
	_safe_root.add_child(_event_card)

	_event_tap = GameButton.new()
	_event_tap.name = "EventTapButton"
	_event_tap.theme_type_variation = UiTokens.TYPE_CTA_BUTTON
	_event_tap.text = TextDb.t(&"fishing.event.tap")
	_event_tap.focus_mode = Control.FOCUS_NONE
	_event_tap.custom_minimum_size = Vector2(132.0, float(UiTokens.TOUCH_TARGET_PREFERRED))
	_event_tap.pressed.connect(func() -> void: event_tapped.emit())
	_event_tap.visible = false
	_safe_root.add_child(_event_tap)


## The speech card: centred above the thumb row, growing upward with its text.
func _place_event_card(row_top: float) -> void:
	var area := _safe_root.size
	var width := minf(area.x, 440.0)
	_event_card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	UiTokens.place_at(_event_card, Rect2((area.x - width) * 0.5, row_top - UiTokens.SPACE_12 - 1.0, width, 1.0))


func update_reel(reel: ReelSimulation, held: bool, delta: float) -> void:
	_reel_hud.update_reel(reel, held, delta)
	_apply_reel_shake(reel, held, delta)
	if GameState.is_tutorial_seen(&"reeling_seen") or _banner_left > 0.0:
		return
	# First reel: teach one thing at a time, in the order it matters.
	if reel.get_stress_band() >= 2:
		_show(TextDb.t(&"fishing.prompt.release"), "", false)
	elif not held:
		_show(TextDb.t(_by_device(&"fishing.prompt.reel_keyboard", &"fishing.prompt.reel_touch")), "", false)
	else:
		_show(TextDb.t(&"fishing.prompt.zone"), "", false)


func _apply_reel_shake(reel: ReelSimulation, held: bool, delta: float) -> void:
	if not _has_action_home and _safe_root != null and _safe_root.size.x > 0.0:
		_layout()
	var reduced_motion := bool(GameState.get_setting(&"reduced_motion"))
	var shake_scale := 1.0
	if reduced_motion:
		shake_scale = 0.0
	else:
		match str(GameState.get_setting(&"hud_shake")):
			"off":
				shake_scale = 0.0
			"reduced":
				shake_scale = ReelHud.REDUCED_SHAKE_FACTOR
	if shake_scale <= 0.0:
		if _shake_active:
			_reset_reel_shake()
		return
	_shake_active = true
	var stress := clampf(reel.get_stress_ratio(), 0.0, 1.0)
	# Integrate phase smoothly at a crisp vibration rate (6-9.2 Hz) so UI
	# elements visibly tremble in place without wild swinging or aliasing.
	_reel_shake_phase += delta * lerpf(38.0, 58.0, stress)

	# Subtle whole-screen HUD tremble synchronized with the 3D camera vibration.
	var screen_base := 0.25 if held else 0.08
	var screen_amp := (screen_base + stress * 0.45 + pow(stress, 2.0) * 0.6) * shake_scale
	var sp := _reel_shake_phase * 0.94
	var sx := sin(sp) * 0.65 + sin(sp * 1.37 + 1.1) * 0.35
	var sy := cos(sp * 0.89 + 0.4) * 0.65 + sin(sp * 1.43 + 2.5) * 0.35
	offset = Vector2(sx, sy) * screen_amp

	# Gentle tactile vibration on every fishing HUD button, prompt, and top-bar chip.
	if _has_action_home:
		# Main REEL ("TAHAN GULUNG") button — soft tight buzz under the thumb.
		var act_amp := ((0.55 if held else 0.2) + stress * 0.75 + pow(stress, 2.0) * 0.95) * shake_scale
		var act_tilt := ((0.12 if held else 0.04) + stress * 0.16 + pow(stress, 2.0) * 0.2) * shake_scale
		_shake_control(_action_button, _action_home, 1.0, 0.7, act_amp, act_tilt)

		# WARUNG button — gentle independent tremor.
		var mkt_amp := ((0.4 if held else 0.15) + stress * 0.55 + pow(stress, 2.0) * 0.7) * shake_scale
		var mkt_tilt := ((0.14 if held else 0.05) + stress * 0.18 + pow(stress, 2.0) * 0.22) * shake_scale
		_shake_control(_market_button, _market_home, 0.93, 2.1, mkt_amp, mkt_tilt)

		# PAUSE button — gentle independent tremor.
		var pause_amp := ((0.38 if held else 0.14) + stress * 0.52 + pow(stress, 2.0) * 0.65) * shake_scale
		var pause_tilt := ((0.16 if held else 0.06) + stress * 0.2 + pow(stress, 2.0) * 0.24) * shake_scale
		_shake_control(_pause_button, _pause_home, 0.97, 3.8, pause_amp, pause_tilt)

		# Prompt text column — gentle matching vibration.
		var prompt_amp := ((0.3 if held else 0.12) + stress * 0.4 + pow(stress, 2.0) * 0.5) * shake_scale
		var prompt_tilt := ((0.1 if held else 0.04) + stress * 0.12 + pow(stress, 2.0) * 0.14) * shake_scale
		_shake_control(_prompt, _prompt_home, 0.88, 4.9, prompt_amp, prompt_tilt)

	# Gently shake TopBar cluster (keeping Cash/Debt + CashBadge in sync).
		if _top_bar != null:
			var top_amp := ((0.35 if held else 0.14) + stress * 0.5 + pow(stress, 2.0) * 0.6) * shake_scale
			var tp := _reel_shake_phase * 0.91
			var tx := sin(tp + 1.5) * 0.65 + sin(tp * 1.37 + 0.4) * 0.35
			var ty := cos(tp * 0.85 + 2.6) * 0.65 + sin(tp * 1.43 + 1.9) * 0.35
			_top_bar.position = _top_bar_home + Vector2(tx, ty) * top_amp
			var chip_tilt := ((0.12 if held else 0.05) + stress * 0.16 + pow(stress, 2.0) * 0.2) * shake_scale
			var cluster_wobble := sin(_reel_shake_phase * 0.78 + 1.1)
			var chip_index := 1
			for child: Node in _top_bar.get_children():
				if child is Control and (child as Control).visible:
					var chip := child as Control
					chip.pivot_offset = chip.size * 0.5
					var wobble := cluster_wobble
					if chip != _cash_widget and chip != _debt_widget and chip != _cash_badge:
						var phase := 1.1 + float(chip_index) * 1.43
						wobble = sin(_reel_shake_phase * (0.78 + 0.06 * float(chip_index % 3)) + phase)
						chip_index += 1
					chip.rotation = deg_to_rad(wobble * chip_tilt)


func _shake_control(ctrl: Control, home: Vector2, rate: float, phase: float, pos_amp: float, tilt_deg: float) -> void:
	if ctrl == null:
		return
	var p := _reel_shake_phase * rate + phase
	var bx := sin(p) * 0.65 + sin(p * 1.37 + 1.3) * 0.35
	var by := cos(p * 0.89 + 0.7) * 0.65 + sin(p * 1.43 + 0.5) * 0.35
	ctrl.position = home + Vector2(bx, by) * pos_amp
	ctrl.pivot_offset = ctrl.size * 0.5
	ctrl.rotation = deg_to_rad(sin(p * 0.76) * tilt_deg)


func _reset_reel_shake() -> void:
	_shake_active = false
	_reel_shake_phase = 0.0
	offset = Vector2.ZERO
	if _has_action_home:
		if _action_button != null:
			_action_button.position = _action_home
		if _market_button != null:
			_market_button.position = _market_home
		if _pause_button != null:
			_pause_button.position = _pause_home
		if _top_bar != null:
			_top_bar.position = _top_bar_home
		if _prompt != null:
			_prompt.position = _prompt_home
	for ctrl: Control in [_action_button, _market_button, _pause_button, _prompt]:
		if ctrl != null:
			ctrl.rotation = 0.0
	if _top_bar != null:
		for child: Node in _top_bar.get_children():
			if child is Control:
				(child as Control).rotation = 0.0
	if _action_button != null:
		_action_button.modulate = Color.WHITE


## A headline that takes over the prompt for a few seconds (catch reveal,
## escape). `accent` uses the large critical-prompt size.
func show_banner(title: String, subtitle: String, seconds: float, accent: bool = true) -> void:
	_banner_left = seconds
	_show(title, subtitle, accent)
	_strike_bar.visible = false


## A short tutorial line that gives way to the normal prompt afterwards.
func show_hint(text: String, seconds: float) -> void:
	if _banner_left > 0.0:
		return
	_hint_left = seconds
	_show(text, "", false)


# --- Prompt -----------------------------------------------------------------

func _refresh_prompt() -> void:
	if _banner_left > 0.0 or _hint_left > 0.0:
		return
	_strike_bar.visible = _state == FishingController.STATE_STRIKE_WINDOW
	var learning := not GameState.is_tutorial_seen(&"fishing_seen")
	match _state:
		FishingController.STATE_IDLE:
			if GameState.is_bucket_full():
				_show(TextDb.t(&"fishing.prompt.bucket_full"), TextDb.t(&"fishing.prompt.bucket_full_sub"), false)
			elif learning:
				_show(TextDb.t(_by_device(&"fishing.prompt.cast_keyboard", &"fishing.prompt.cast_touch")), "", false)
			elif GameState.is_debt_overdue():
				_show(TextDb.t(&"fishing.prompt.debt_overdue"), TextDb.t(&"fishing.prompt.debt_overdue_sub"), false)
			else:
				_show("", "", false)
		FishingController.STATE_WAITING:
			_show(TextDb.t(&"fishing.prompt.wait") if learning else "", "", false)
		FishingController.STATE_BITE_WARNING:
			_show(TextDb.t(&"fishing.prompt.warning"), "", false)
		FishingController.STATE_STRIKE_WINDOW:
			_show(TextDb.t(&"fishing.prompt.strike"), "", true)
		_:
			_show("", "", false)


func _show(title: String, subtitle: String, accent: bool) -> void:
	if _prompt_shown_once and title == _last_prompt_title and subtitle == _last_prompt_subtitle and accent == _last_prompt_accent:
		return
	_prompt_shown_once = true
	_last_prompt_title = title
	_last_prompt_subtitle = subtitle
	_last_prompt_accent = accent
	_prompt_label.text = title
	_prompt_label.visible = title != ""
	_prompt_base_size = 34 if accent else UiTokens.FONT_HEADER
	_fit_prompt()
	_sub_label.text = subtitle
	_sub_label.visible = subtitle != ""


func _fit_prompt(max_width: float = -1.0) -> void:
	if _prompt_label == null or _safe_root == null:
		return
	var width := max_width if max_width > 0.0 else (_prompt.size.x if _prompt != null and _prompt.size.x > 0.0 else minf(_safe_root.size.x, 560.0))
	if width <= 0.0:
		_prompt_label.add_theme_font_size_override(&"font_size", DisplaySettings.text_size(_prompt_base_size))
		return
	UiSkin.fit_wrapped(_prompt_label, maxf(width - float(UiTokens.SPACE_24), 1.0), _prompt_base_size, 16, 3)


func _by_device(keyboard_key: StringName, touch_key: StringName) -> StringName:
	return keyboard_key if InputManager.is_keyboard_active() else touch_key


## The portrait screen always shows the touch controls; keyboard wording is
## used only while a keyboard is the active device.
func _uses_touch_layout() -> bool:
	return true


# --- Buttons ----------------------------------------------------------------

func _refresh_buttons() -> void:
	var idle := _state == FishingController.STATE_IDLE
	_market_button.disabled = not (idle and _market_available)
	_action_button.visible = _uses_touch_layout()
	match _state:
		FishingController.STATE_IDLE:
			_set_action(&"fishing.action.cast", false)
		FishingController.STATE_WAITING, FishingController.STATE_BITE_WARNING, FishingController.STATE_STRIKE_WINDOW:
			_set_action(&"fishing.action.strike", false)
		FishingController.STATE_REELING:
			_set_action(&"fishing.action.reel", false)
		_:
			_set_action(&"fishing.action.wait", true)


func _set_action(text_key: StringName, disabled: bool) -> void:
	_action_button.text = TextDb.t(text_key)
	_action_button.disabled = disabled
	if disabled and _action_button_held:
		_on_action_up()


func _on_action_down() -> void:
	_action_button_held = true
	InputManager.press_action(&"fish_cast")
	InputManager.press_action(&"fish_reel")


func _on_action_up() -> void:
	_action_button_held = false
	InputManager.release_action(&"fish_cast")
	InputManager.release_action(&"fish_reel")


# --- Construction -----------------------------------------------------------

func _build_top_bar() -> void:
	_top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Cluster A (bottom -> top z-order): Debt Pill -> Cash Pill -> Shared Cash Badge.
	_debt_widget = PanelContainer.new()
	_debt_widget.name = "DebtWidget"
	_debt_widget.z_index = 0
	_debt_widget.mouse_filter = Control.MOUSE_FILTER_STOP
	_debt_widget.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_debt_widget.gui_input.connect(_on_debt_chip_input)
	_debt_widget.add_theme_stylebox_override(&"panel", HudChip.make_compact_style(false))
	var debt_row := HBoxContainer.new()
	debt_row.name = "Row"
	debt_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	debt_row.alignment = BoxContainer.ALIGNMENT_CENTER
	debt_row.add_theme_constant_override(&"separation", 4)
	_debt_widget.add_child(debt_row)
	_debt_icon = UiIcon.new()
	_debt_icon.name = "Icon"
	_debt_icon.icon_id = IconPainter.LEDGER
	_debt_icon.icon_size = HudChip.DEBT_MINI_ICON_SIZE
	_debt_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	debt_row.add_child(_debt_icon)
	_debt_label = Label.new()
	_debt_label.name = "ValueLabel"
	_debt_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_debt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_debt_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_debt_label.clip_text = true
	_debt_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_debt_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_debt_label.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_debt_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_debt_label.add_theme_font_override(&"font", UiSkin.bold_font())
	_debt_label.add_theme_color_override(&"font_color", UiTokens.INK_700)
	debt_row.add_child(_debt_label)
	_top_bar.add_child(_debt_widget)

	_cash_widget.z_index = 1
	_cash_widget.add_theme_stylebox_override(&"panel", HudChip.make_pill_style())
	_cash_widget.mouse_filter = Control.MOUSE_FILTER_STOP
	_cash_widget.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_cash_widget.gui_input.connect(_on_cash_chip_input)
	_cash_label = Label.new()
	_cash_label.name = "ValueLabel"
	_cash_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cash_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cash_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_cash_label.clip_text = true
	_cash_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_cash_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_cash_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cash_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_cash_label.add_theme_font_override(&"font", UiSkin.bold_font())
	_cash_label.add_theme_color_override(&"font_color", UiTokens.INK_900)
	_cash_widget.add_child(_cash_label)

	_cash_badge = HudChip.make_hud_badge(UiIcon.ICON_CASH, HudChip.HUD_STACK_BADGE_SIZE)
	_cash_badge.name = "CashBadge"
	_cash_badge.z_index = 2
	_cash_badge.mouse_filter = Control.MOUSE_FILTER_STOP
	_cash_badge.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_cash_badge.gui_input.connect(_on_cash_badge_input)
	_cash_badge_icon = _cash_badge.get_child(0) as UiIcon
	_top_bar.add_child(_cash_badge)

	# Widget B: Bucket pill with protruding left circle badge.
	_bucket_widget.z_index = 1
	_bucket_refs = HudChip.build_badged_button(_bucket_widget, UiIcon.ICON_BUCKET, HudChip.HUD_BADGE_SIZE)
	_bucket_label = _bucket_refs["label"] as Label
	_bucket_widget.pressed.connect(func() -> void: bucket_pressed.emit())

	# Widget D: Fishing spot / map pill anchored below Cluster A.
	_map_widget = GameButton.new()
	_map_widget.name = "MapWidget"
	_map_widget.z_index = 1
	_map_refs = HudChip.build_badged_button(_map_widget, IconPainter.MAP, HudChip.HUD_BADGE_SIZE)
	_map_label = _map_refs["label"] as Label
	_map_widget.pressed.connect(func() -> void: map_pressed.emit())
	_map_widget.visible = false
	_top_bar.add_child(_map_widget)

	# Tidal status pill (Muara Anggrek only).
	_tide_widget = PanelContainer.new()
	_tide_widget.name = "TideWidget"
	_tide_widget.z_index = 1
	_tide_widget.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tide_refs = HudChip.build_badged_panel(_tide_widget, IconPainter.ARROW_UP, HudChip.HUD_BADGE_SIZE)
	_tide_label = _tide_refs["label"] as Label
	_tide_icon = _tide_refs["icon"] as UiIcon
	_tide_widget.visible = false
	_top_bar.add_child(_tide_widget)

	# Ensure Cash stays visually above Debt within TopBar regardless of .tscn node order.
	_top_bar.move_child(_debt_widget, 0)
	_top_bar.move_child(_cash_widget, 1)
	_top_bar.move_child(_cash_badge, 2)


func _build_prompt() -> void:
	_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt.alignment = BoxContainer.ALIGNMENT_BEGIN
	_prompt.add_theme_constant_override(&"separation", UiTokens.SPACE_8)

	_prompt_label = _outlined_label(UiTokens.FONT_HEADER)
	UiSkin.sign_text(_prompt_label, UiTokens.FONT_HEADER + 4, UiTokens.CREAM_50, 11)
	_prompt.add_child(_prompt_label)
	_sub_label = _outlined_label(UiTokens.FONT_BODY)
	_prompt.add_child(_sub_label)

	# The reaction bar drains while the strike window is open.
	_strike_bar = ProgressBar.new()
	_strike_bar.name = "StrikeBar"
	_strike_bar.max_value = 1.0
	_strike_bar.show_percentage = false
	_strike_bar.custom_minimum_size = Vector2(240.0, 18.0)
	_strike_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_strike_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strike_bar.visible = false
	# High Contrast makes the track opaque and its rim heavier (GDD 189.4).
	HudChip.style_bar(_strike_bar, UiTokens.SUN_500, 9)
	_prompt.add_child(_strike_bar)


func _outlined_label(font_size: int) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiTokens.outline_text(label, font_size)
	return label


func _build_buttons() -> void:
	_action_button.custom_minimum_size = Vector2(0.0, THUMB_ROW_HEIGHT)
	_action_button.theme_type_variation = UiTokens.TYPE_CTA_BUTTON
	_action_button.focus_mode = Control.FOCUS_NONE
	_action_button.click_sfx = &""
	_action_button.add_theme_font_size_override(&"font_size", 26)
	_action_button.button_down.connect(_on_action_down)
	_action_button.button_up.connect(_on_action_up)

	_market_button.focus_mode = Control.FOCUS_NONE
	_market_button.custom_minimum_size = Vector2(MARKET_WIDTH, THUMB_ROW_HEIGHT)
	var market_label := HudChip.add_stacked_content(_market_button, UiIcon.ICON_MARKET)
	market_label.text = TextDb.t(&"fishing.hud.market")
	_market_button.pressed.connect(func() -> void: market_pressed.emit())

	HudChip.make_pause_button(_pause_button)
	_pause_button.pressed.connect(func() -> void: pause_pressed.emit())


# --- Layout -----------------------------------------------------------------

func _on_layout_changed(_value: StringName) -> void:
	_layout()
	_refresh_prompt()
	_refresh_buttons()


## Places every block on the portrait screen. Positions come from the safe
## area and the tokens only, never from fixed screen coordinates.
func _layout() -> void:
	var area := _safe_root.size
	var tablet := PlatformService.is_tablet()

	# Top: C (Pause) anchored top-right, with A (Cash+Debt), B (Bucket), and D (Map)
	# placed in consistent slots that adapt font scale instead of wrapping down.
	UiTokens.anchor_at(_pause_button, Control.PRESET_TOP_RIGHT)
	_pause_home = _pause_button.position
	_pause_button.pivot_offset = _pause_button.size * 0.5
	_layout_top_bar(area)
	_top_bar_home = _top_bar.position

	# Bottom: the thumb row. The Market button sits on the side away from the
	# main thumb; Left-handed swaps it (GDD 189.12).
	var row_width := minf(area.x, THUMB_ROW_MAX_WIDTH)
	var row := Rect2((area.x - row_width) * 0.5, area.y - THUMB_ROW_HEIGHT, row_width, THUMB_ROW_HEIGHT)
	var action_width := row.size.x - MARKET_WIDTH - UiTokens.SPACE_12
	var left_handed := UiTokens.is_left_handed()
	_place(_market_button, Rect2(row.position.x + (row.size.x - MARKET_WIDTH if left_handed else 0.0), row.position.y, MARKET_WIDTH, row.size.y))
	_market_home = _market_button.position
	_market_button.pivot_offset = _market_button.size * 0.5
	_place(_action_button, Rect2(row.position.x + (0.0 if left_handed else MARKET_WIDTH + UiTokens.SPACE_12), row.position.y, action_width, row.size.y))
	_action_home = _action_button.position
	_has_action_home = true
	_action_button.pivot_offset = _action_button.size * 0.5

	# Reel read-out: right edge, centred in the space above the thumb row.
	# Only clear chips that actually reach the reel's right-hand column (plus
	# Pause), so left-stacked chips (debt, map, tide at Muara Anggrek) never
	# push the reel track down into the thumb row.
	var target_track := TRACK_HEIGHT_TABLET if tablet else TRACK_HEIGHT_PHONE
	_reel_hud.set_track_height(target_track)
	var reel_width := _reel_hud.custom_minimum_size.x
	var reel_left := area.x - reel_width - 20.0
	var right_obstacle := maxf(_pause_button.position.y + _pause_button.size.y, _top_bar_bottom_at_x(reel_left))
	var free_top := right_obstacle + UiTokens.SPACE_16
	var free_bottom := row.position.y - UiTokens.SPACE_16
	var max_track := maxf(free_bottom - free_top - 92.0, 140.0)
	if max_track < target_track:
		_reel_hud.set_track_height(max_track)
	var reel_size := _reel_hud.custom_minimum_size
	var reel_y := clampf((free_top + free_bottom - reel_size.y) * 0.5, free_top, maxf(free_top, free_bottom - reel_size.y))
	_place_event_card(row.position.y)
	_reel_hud.set_home(Vector2(area.x - reel_size.x, reel_y))

	# Prompt: centred under the top bar, or tucked beside the reel bar while reeling.
	_layout_prompt()
	if _info_popover != null:
		_info_popover.reposition()


func _layout_top_bar_safe() -> void:
	if is_inside_tree() and _safe_root != null and _safe_root.size.x > 0.0:
		_layout()
	else:
		_layout.call_deferred()


## Lays out TopBar widgets in consistent fixed rows matching the HUD blueprint:
## Row 1: [Circle A + Cash & Debt]   [Circle B + Bucket]   [Pause C]
## Row 2: [Circle D + Spot Map]      ([Tide] beside D on tablet or below D on phone)
func _layout_top_bar(area: Vector2) -> void:
	if _top_bar == null or area.x <= 0.0:
		return
	var narrow := area.x <= 320.0
	var tablet := PlatformService.is_tablet()
	var pause_size := _pause_button.size if _pause_button.size.x > 0.0 else _pause_button.custom_minimum_size
	var gap_bc := 6.0 if narrow else (14.0 if tablet else 10.0)
	var gap_ab := 6.0 if narrow else (16.0 if tablet else 10.0)
	var row1_avail := maxf(area.x - pause_size.x - gap_bc, 160.0)

	var cash_base_font := 17 if narrow else (19 if tablet else 18)
	var debt_base_font := 13 if narrow else 14
	var map_base_font := 15 if narrow else (17 if tablet else 16)
	var badge_single := 38.0 if narrow else (46.0 if tablet else 44.0)
	var pill_h := clampf(float(DisplaySettings.text_size(cash_base_font)) + 16.0, 36.0, 44.0)
	var debt_h := clampf(float(DisplaySettings.text_size(debt_base_font)) + 9.0, 23.0, pill_h - 8.0)

	var debt_visible := _debt_widget != null and _debt_widget.visible
	var stack_h := (pill_h + debt_h - 3.0) if debt_visible else pill_h
	var badge_a := clampf(stack_h + 1.0, 46.0 if narrow else 54.0, 50.0 if narrow else 58.0) if debt_visible else badge_single
	var button_outer_h := maxf(float(UiTokens.TOUCH_TARGET_MIN), badge_single)
	var button_y := clampf(roundf((pause_size.y - button_outer_h) * 0.5) - 1.0, 2.0, 8.0)
	var pill_local_y := roundf((button_outer_h - pill_h) * 0.5)
	var badge_local_y := roundf((button_outer_h - badge_single) * 0.5)
	var cash_y := button_y + pill_local_y

	# B: Bucket widget keeps a fixed width & X across all bucket upgrades and fills.
	var bold_font := UiSkin.bold_font()
	var sample_bucket := "20/20"
	var b_natural := HudChip.measure_badged_width(sample_bucket, badge_single, bold_font, DisplaySettings.text_size(cash_base_font))
	var b_w := clampf(b_natural, 74.0 if narrow else 90.0, row1_avail * (0.36 if narrow else 0.38))
	var a_slot_cap := 248.0 if tablet else row1_avail
	var b_x := row1_avail - b_w if row1_avail <= 360.0 else minf(row1_avail - b_w, a_slot_cap + gap_ab + 28.0)

	# A: Cash + Debt stacked behind Circle A, capped cleanly left of B.
	var a_max_w := maxf(b_x - gap_ab, 108.0)
	var a_min_w := minf(a_max_w, 124.0 if narrow else 156.0)
	var cash_x := roundf(badge_a * 0.42)
	var debt_x := cash_x + 2.0
	var cash_left_pad := maxf((badge_a - cash_x) + 6.0, 14.0)
	var debt_left_pad := maxf((badge_a - debt_x) + 5.0, 14.0)
	var border_pad := float(UiTokens.hud_border(UiTokens.BORDER_WIDTH) * 2)

	var cash_text_w := bold_font.get_string_size(_cash_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, DisplaySettings.text_size(cash_base_font)).x
	var cash_needed := cash_x + cash_left_pad + cash_text_w + 14.0 + border_pad + 4.0
	var debt_needed := 0.0
	if debt_visible:
		var debt_text_w := bold_font.get_string_size(_debt_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, DisplaySettings.text_size(debt_base_font)).x
		debt_needed = debt_x + debt_left_pad + HudChip.DEBT_MINI_ICON_SIZE + 4.0 + debt_text_w + 12.0 + border_pad + 4.0

	var a_w := clampf(maxf(cash_needed, debt_needed + (8.0 if debt_visible else 0.0)), a_min_w, a_max_w)
	var cash_pill_w := maxf(a_w - cash_x, cash_left_pad + 28.0)
	_cash_widget.add_theme_stylebox_override(&"panel", HudChip.make_pill_style(UiSkin.STATE_NORMAL, pill_h, cash_left_pad, 12.0))
	HudChip.fit_label_single_line(_cash_label, cash_pill_w - cash_left_pad - 12.0, cash_base_font, 9 if narrow else 10)
	_place(_cash_widget, Rect2(cash_x, cash_y, cash_pill_w, pill_h))

	var debt_y := cash_y + pill_h - 3.0
	if debt_visible:
		var overdue := GameState.is_debt_overdue()
		var debt_style := HudChip.make_compact_style(overdue)
		debt_style.content_margin_left = debt_left_pad
		debt_style.content_margin_top = 4.0
		_debt_widget.add_theme_stylebox_override(&"panel", debt_style)
		var debt_pill_w := clampf(debt_needed - debt_x, minf(cash_pill_w - 8.0, 90.0), maxf(cash_pill_w - 6.0, 60.0))
		var debt_text_room := maxf(debt_pill_w - debt_left_pad - HudChip.DEBT_MINI_ICON_SIZE - 16.0, 16.0)
		var debt_fitted := HudChip.fit_label_single_line(_debt_label, debt_text_room, debt_base_font, 9)
		var fitted_debt_w := bold_font.get_string_size(_debt_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, debt_fitted).x
		_debt_label.custom_minimum_size.x = minf(ceilf(fitted_debt_w) + 2.0, debt_text_room)
		_place(_debt_widget, Rect2(debt_x, debt_y, debt_pill_w, debt_h))

	var stack_bottom := (debt_y + debt_h) if debt_visible else (cash_y + pill_h)
	var badge_y := roundf(cash_y + ((stack_bottom - cash_y) - badge_a) * 0.5)
	var badge_fill: Color = (HudChip.BADGE_COLORS[UiIcon.ICON_CASH] as Color).lerp(UiTokens.CREAM_50, 0.42)
	_cash_badge.add_theme_stylebox_override(&"panel", HudChip.make_badge_style(badge_fill, badge_a))
	_cash_badge_icon.icon_size = badge_a * 0.66
	_cash_badge_icon.custom_minimum_size = Vector2(_cash_badge_icon.icon_size, _cash_badge_icon.icon_size)
	_place(_cash_badge, Rect2(0.0, badge_y, badge_a, badge_a))

	# Layout B (Bucket) at fixed b_x aligned on Row 1.
	_place(_bucket_widget, Rect2(b_x, button_y, b_w, button_outer_h))
	HudChip.layout_badged(_bucket_refs, b_w, button_outer_h, badge_single, pill_h, cash_base_font, 10, pill_local_y, badge_local_y)

	# Row 2: D (MapWidget) sits cleanly below Row 1 on the left, keeping consistent X=0 & Y
	# whether Debt is visible or cleared, and clear of the ReelHud right column.
	var max_debt_stack_bottom := cash_y + pill_h + debt_h - 3.0
	var row1_floor := maxf(pause_size.y, maxf(max_debt_stack_bottom, button_y + button_outer_h))
	var row2_y := roundf(row1_floor + (6.0 if narrow else 8.0))
	var reel_clear_limit := maxf(area.x - 148.0, 120.0)
	var max_d_w := minf(reel_clear_limit, area.x * (0.62 if tablet else 0.58))
	var top_bar_bottom := maxf(stack_bottom, maxf(badge_y + badge_a, button_y + button_outer_h))

	var d_w := 0.0
	if _map_widget.visible:
		var d_natural := HudChip.measure_badged_width(_map_label.text, badge_single, bold_font, DisplaySettings.text_size(map_base_font))
		d_w = clampf(d_natural, minf(max_d_w, 120.0), max_d_w)
		_place(_map_widget, Rect2(0.0, row2_y, d_w, button_outer_h))
		HudChip.layout_badged(_map_refs, d_w, button_outer_h, badge_single, pill_h, map_base_font, 10, pill_local_y, badge_local_y)
		top_bar_bottom = maxf(top_bar_bottom, row2_y + button_outer_h)

	if _tide_widget.visible:
		var tide_font := 14 if narrow else 15
		var tide_natural := HudChip.measure_badged_width(_tide_label.text, badge_single, bold_font, DisplaySettings.text_size(tide_font))
		var row2_start := (d_w + gap_ab) if _map_widget.visible else 0.0
		var fits_beside_d := (row2_start + tide_natural) <= reel_clear_limit
		var tide_x := row2_start if fits_beside_d else 0.0
		var tide_y := row2_y if fits_beside_d else ((row2_y + button_outer_h + 6.0) if _map_widget.visible else row2_y)
		var tide_max_w := (reel_clear_limit - tide_x) if fits_beside_d else max_d_w
		var tide_w := clampf(tide_natural, minf(tide_max_w, 96.0), maxf(tide_max_w, 96.0))
		_place(_tide_widget, Rect2(tide_x, tide_y, tide_w, badge_single))
		HudChip.layout_badged(_tide_refs, tide_w, badge_single, badge_single, pill_h, tide_font, 10)
		top_bar_bottom = maxf(top_bar_bottom, tide_y + badge_single)

	_top_bar.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_top_bar.position = Vector2.ZERO
	_top_bar.size = Vector2(area.x, top_bar_bottom)


func _layout_prompt() -> void:
	if _safe_root == null or _prompt == null:
		return
	var area := _safe_root.size
	var row_top := area.y - THUMB_ROW_HEIGHT
	var prompt_width := minf(area.x, 560.0)
	var prompt_x := (area.x - prompt_width) * 0.5
	if _state == FishingController.STATE_REELING and _reel_hud != null:
		var reel_left := area.x - _reel_hud.custom_minimum_size.x - 20.0
		prompt_width = maxf(reel_left - float(UiTokens.SPACE_8), 120.0)
		prompt_x = 0.0
	_fit_prompt(prompt_width)
	_prompt.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_prompt.position = Vector2(prompt_x, minf(_top_bar.size.y + UiTokens.SPACE_16, maxf(0.0, row_top - 140.0)))
	_prompt.size = Vector2(prompt_width, 180.0)
	_prompt_home = _prompt.position
	_prompt.pivot_offset = _prompt.size * 0.5


## Lowest bottom Y among visible top-bar widgets whose right edge reaches `min_x`.
func _top_bar_bottom_at_x(min_x: float) -> float:
	var bottom := 0.0
	for child: Node in _top_bar.get_children():
		var ctrl := child as Control
		if ctrl == null or not ctrl.visible:
			continue
		if ctrl.position.x + ctrl.size.x > min_x:
			bottom = maxf(bottom, ctrl.position.y + ctrl.size.y)
	return bottom


func _on_cash_chip_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_cash_widget.accept_event()
		toggle_cash_info()


func _on_cash_badge_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_cash_badge.accept_event()
		if _debt_widget != null and _debt_widget.visible and event.global_position.y >= _cash_widget.get_global_rect().end.y:
			toggle_debt_info()
		else:
			toggle_cash_info()


func _on_debt_chip_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_debt_widget.accept_event()
		toggle_debt_info()


func _place(control: Control, rect: Rect2) -> void:
	UiTokens.place_at(control, rect)
