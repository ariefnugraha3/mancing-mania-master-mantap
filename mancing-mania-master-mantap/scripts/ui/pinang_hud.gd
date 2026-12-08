class_name PinangHud
extends SpotDuelHud
## Greased Pole HUD (revision 6.7): two climb gauges (Darto left, the fish
## right), the grease bar with its warning, the clock, and LEFT and RIGHT
## borderless arrow controls across the bottom. The next valid arrow turns
## green; the forbidden side turns red.

const LOW_TIME_SEC := 8.0
const GREASE_WARNING := 0.5

var _player_gauge: ClimbGauge
var _fish_gauge: ClimbGauge
var _grease: ProgressBar
var _grease_label: Label
var _warning: Label
var _timer_chip: PanelContainer
var _timer_label: Label
var _timer_urgent: bool = false
var _left: GameButton
var _right: GameButton
var _left_icon: UiIcon
var _right_icon: UiIcon
var _expected: StringName = &"-"
var _left_red: bool = false
var _right_red: bool = false
var _arrows_enabled: bool = false
var _last_timer_sec: int = -1


func _build() -> void:
	_player_gauge = ClimbGauge.new()
	_player_gauge.name = "PlayerGauge"
	_player_gauge.fill = UiTokens.GRASS_500
	_safe_root.add_child(_player_gauge)
	_fish_gauge = ClimbGauge.new()
	_fish_gauge.name = "FishGauge"
	_fish_gauge.fill = UiTokens.TERRACOTTA_500
	_fish_gauge.align_right = true
	_safe_root.add_child(_fish_gauge)
	_grease = ProgressBar.new()
	_grease.name = "Grease"
	_grease.show_percentage = false
	_grease.max_value = 1.0
	_grease.step = 0.0
	_grease.mouse_filter = Control.MOUSE_FILTER_IGNORE
	HudChip.style_bar(_grease, UiTokens.SUN_500)
	_safe_root.add_child(_grease)
	# The bar is named, so its job is clear before it ever fills.
	_grease_label = _outlined(UiTokens.FONT_SMALL)
	_grease_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_grease_label.text = TextDb.t(&"pinang.grease_label")
	_warning = _outlined(26, UiTokens.SUN_500)
	_warning.text = TextDb.t(&"pinang.grease")
	_warning.visible = false
	var chip := _make_timer_chip()
	_timer_chip = chip[0]
	_timer_label = chip[1]
	var left_pair := _arrow_button("LeftButton", IconPainter.ARROW_LEFT_GREEN, &"box_dodge_left")
	_left = left_pair[0]
	_left_icon = left_pair[1]
	var right_pair := _arrow_button("RightButton", IconPainter.ARROW_RIGHT_GREEN, &"box_dodge_right")
	_right = right_pair[0]
	_right_icon = right_pair[1]


func _arrow_button(node_name: String, icon_id: StringName, action: StringName) -> Array:
	var button := _action_button(node_name, "", &"", action, false)
	var empty := StyleBoxEmpty.new()
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
		button.add_theme_stylebox_override(state, empty)
	var icon := UiIcon.new()
	icon.icon_id = icon_id
	icon.tint = Color(1.0, 1.0, 1.0, 0.45)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(icon)
	return [button, icon]


func setup(fish: FishData) -> void:
	_player_gauge.caption = TextDb.t(&"boxing.hud.player")
	_fish_gauge.caption = fish.get_display_name().to_upper()


func refresh(snapshot: Dictionary) -> void:
	if not snapshot.has("height"):
		return
	_player_gauge.value = float(snapshot["height"])
	_fish_gauge.value = float(snapshot["fish_height"])
	var grease := float(snapshot["grease"])
	_grease.value = grease
	_warning.visible = grease >= GREASE_WARNING
	var running: bool = snapshot["state"] == PinangController.STATE_CLIMB
	var sec := ceili(float(snapshot["time_left"]))
	if sec != _last_timer_sec:
		_last_timer_sec = sec
		_timer_label.text = TextDb.tf(&"boxing.hud.timer", {"seconds": sec})
	var urgent := running and float(snapshot["time_left"]) <= LOW_TIME_SEC
	if urgent != _timer_urgent:
		_timer_urgent = urgent
		_timer_chip.add_theme_stylebox_override(&"panel", HudChip.timer_style(urgent))
	var stunned: bool = snapshot["stunned"]
	var enabled := running and not stunned
	_left.disabled = not enabled
	_right.disabled = not enabled
	var expected: StringName = snapshot["expected_side"]
	var left_red := (expected == PinangController.RIGHT) or (running and stunned)
	var right_red := (expected == PinangController.LEFT) or (running and stunned)
	if expected != _expected or left_red != _left_red or right_red != _right_red or enabled != _arrows_enabled:
		_expected = expected
		_left_red = left_red
		_right_red = right_red
		_arrows_enabled = enabled
		_left_icon.icon_id = IconPainter.ARROW_LEFT_RED if left_red else IconPainter.ARROW_LEFT_GREEN
		_right_icon.icon_id = IconPainter.ARROW_RIGHT_RED if right_red else IconPainter.ARROW_RIGHT_GREEN
		var tint := Color.WHITE if enabled else Color(1.0, 1.0, 1.0, 0.45)
		_left_icon.tint = tint
		_right_icon.tint = tint


func get_side_button(side: StringName) -> GameButton:
	return _left if side == PinangController.LEFT else _right


func _keys_text() -> String:
	return TextDb.tf(&"pinang.keys", {"left": _key(&"box_dodge_left"), "right": _key(&"box_dodge_right")})


func _button_height(area: Vector2) -> float:
	return clampf(roundf(area.y * 0.22), 130.0, 200.0)


func _keys_bottom(area: Vector2) -> float:
	return area.y - _button_height(area)


func _callout_y(area: Vector2) -> float:
	return area.y * 0.50


func _arrange(area: Vector2, top: float) -> void:
	var row := float(UiTokens.TOUCH_TARGET_PREFERRED)
	_place(_timer_chip, Rect2((area.x - 88.0) * 0.5, 0.0, 88.0, row))
	var height := _button_height(area)
	var gap := float(UiTokens.SPACE_16)
	var half := (area.x - gap) * 0.5
	_place(_left, Rect2(0.0, area.y - height, half, height))
	_place(_right, Rect2(half + gap, area.y - height, half, height))
	var icon_side := clampf(minf(half, height) * 0.72, 76.0, 128.0)
	var icon_rect := Rect2((half - icon_side) * 0.5, (height - icon_side) * 0.5, icon_side, icon_side)
	_place(_left_icon, icon_rect)
	_place(_right_icon, icon_rect)
	# The gauges stand at the screen edges, beside the poles.
	var gauge_top := top
	var gauge_height := maxf(area.y - height - 60.0 - gauge_top - 50.0, 160.0)
	_place(_player_gauge, Rect2(0.0, gauge_top, 64.0, gauge_height))
	_place(_fish_gauge, Rect2(area.x - 64.0, gauge_top, 64.0, gauge_height))
	var grease_width := minf(area.x * 0.5, 260.0)
	var grease_top := area.y - height - 40.0 - 22.0
	_place(_grease, Rect2((area.x - grease_width) * 0.5, grease_top, grease_width, 22.0))
	_place(_grease_label, Rect2(0.0, grease_top - 3.0, (area.x - grease_width) * 0.5 - UiTokens.SPACE_8, 28.0))
	_place(_warning, Rect2(0.0, grease_top - 44.0, area.x, 40.0))
