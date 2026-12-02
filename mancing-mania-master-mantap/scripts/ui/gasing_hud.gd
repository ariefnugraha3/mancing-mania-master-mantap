class_name GasingHud
extends SpotDuelHud
## Spinning Tops HUD (revision 6.7): both tops' spin bars, the aim needle and
## the power bar while throwing, the closing ring during the clashes, and one
## big button (THROW, then HIT) across the bottom.

var _player_bar: ProgressBar
var _fish_bar: ProgressBar
var _player_label: Label
var _fish_label: Label
var _aim: TimingMeter
var _power: TimingMeter
var _ring: ClashRing
var _button: GameButton
var _last_player_spin: int = -1
var _last_button_key: StringName = &""


func _build() -> void:
	_player_label = _outlined(UiTokens.FONT_SMALL)
	_player_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_player_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_player_label.clip_text = true
	_player_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_fish_label = _outlined(UiTokens.FONT_SMALL)
	_fish_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_fish_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_fish_label.clip_text = true
	_fish_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_player_bar = _spin_bar("PlayerSpin", UiTokens.GRASS_500)
	_fish_bar = _spin_bar("FishSpin", UiTokens.TERRACOTTA_500)
	_fish_bar.fill_mode = ProgressBar.FILL_END_TO_BEGIN
	_aim = TimingMeter.new()
	_aim.name = "AimMeter"
	_aim.zone_centre = 0.5
	_aim.zone_half = 0.12
	_safe_root.add_child(_aim)
	_power = TimingMeter.new()
	_power.name = "PowerMeter"
	_power.zone_centre = 0.92
	_power.zone_half = 0.08
	_power.perfect_share = 0.0
	_safe_root.add_child(_power)
	_ring = ClashRing.new()
	_ring.name = "ClashRing"
	_safe_root.add_child(_ring)
	_button = _action_button("TapButton", TextDb.t(&"gasing.button.throw"), &"", &"arm_mash")
	_button.add_theme_font_size_override(&"font_size", 44)


func setup(fish: FishData) -> void:
	_fish_label.text = fish.get_display_name().to_upper()
	_fit_spin_labels()
	_aim.caption = TextDb.t(&"gasing.aim")
	_power.caption = TextDb.t(&"gasing.power")


func refresh(snapshot: Dictionary) -> void:
	if not snapshot.has("aim"):
		return
	var state: StringName = snapshot["state"]
	var throwing := state == GasingController.STATE_AIM or state == GasingController.STATE_POWER
	_aim.visible = throwing
	_power.visible = state == GasingController.STATE_POWER
	if throwing:
		_aim.value = (float(snapshot["aim"]) + 1.0) * 0.5
		_aim.dimmed = state != GasingController.STATE_AIM
	if _power.visible:
		_power.value = float(snapshot["power"])
	var spinning := state == GasingController.STATE_SPIN or state == GasingController.STATE_LAUNCH or state == &"finished"
	var spin_max := float(snapshot["spin_max"])
	_player_bar.visible = spinning
	_fish_bar.visible = spinning
	_player_label.visible = spinning
	_fish_label.visible = spinning
	if spinning:
		if _player_bar.max_value != spin_max:
			_player_bar.max_value = spin_max
			_fish_bar.max_value = spin_max
		var player_spin := float(snapshot["player_spin"])
		_player_bar.value = player_spin
		_fish_bar.value = float(snapshot["fish_spin"])
		var spin_int := roundi(player_spin)
		if spin_int != _last_player_spin:
			_last_player_spin = spin_int
			_player_label.text = "%s  %s" % [TextDb.t(&"boxing.hud.player"), TextDb.tf(&"gasing.spin", {"value": spin_int})]
			_fit_player_label()
	var ring_on := bool(snapshot["ring_active"])
	_ring.visible = ring_on
	if ring_on:
		_ring.progress = float(snapshot["ring"])
	var btn_key := &"gasing.button.hit" if spinning else &"gasing.button.throw"
	if btn_key != _last_button_key:
		_last_button_key = btn_key
		_button.text = TextDb.t(btn_key)
	_button.disabled = not (throwing or state == GasingController.STATE_SPIN)


func get_tap_button() -> GameButton:
	return _button


func get_ring() -> ClashRing:
	return _ring


func _spin_bar(node_name: String, fill: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.name = node_name
	bar.show_percentage = false
	bar.step = 0.0
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	HudChip.style_bar(bar, fill)
	bar.visible = false
	_safe_root.add_child(bar)
	return bar


func _keys_text() -> String:
	return TextDb.tf(&"gasing.keys", {"key": _key(&"arm_mash")})


func _button_height(area: Vector2) -> float:
	return clampf(roundf(area.y * 0.22), 130.0, 200.0)


func _keys_bottom(area: Vector2) -> float:
	return area.y - _button_height(area)


func _arrange(area: Vector2, top: float) -> void:
	var height := _button_height(area)
	var button_top := area.y - height
	_place(_button, Rect2(0.0, button_top, area.x, height))
	# Spin bars along the top, Darto's on the left, the fish's on the right.
	var half := (minf(area.x, 600.0) - UiTokens.SPACE_16) * 0.5
	var left := (area.x - (half * 2.0 + UiTokens.SPACE_16)) * 0.5
	_fit_spin_labels(half)
	var label_h := maxf(24.0, ceilf(maxf(_player_label.get_combined_minimum_size().y, _fish_label.get_combined_minimum_size().y)))
	_place(_player_label, Rect2(left, top, half, label_h))
	_place(_fish_label, Rect2(left + half + UiTokens.SPACE_16, top, half, label_h))
	_place(_player_bar, Rect2(left, top + label_h + 2.0, half, 22.0))
	_place(_fish_bar, Rect2(left + half + UiTokens.SPACE_16, top + label_h + 2.0, half, 22.0))
	var width := minf(area.x - UiTokens.SPACE_16 * 2.0, 480.0)
	var meter_left := (area.x - width) * 0.5
	_place(_power, Rect2(meter_left, button_top - 40.0 - 52.0, width, 52.0))
	_place(_aim, Rect2(meter_left, button_top - 40.0 - 52.0 - 84.0, width, 52.0))
	var ring_size := minf(220.0, area.x * 0.55)
	_place(_ring, Rect2((area.x - ring_size) * 0.5, button_top - 40.0 - ring_size, ring_size, ring_size))


func _fit_spin_labels(width: float = -1.0) -> void:
	if _fish_label == null or _safe_root == null:
		return
	var half := width if width > 0.0 else (minf(_safe_root.size.x, 600.0) - float(UiTokens.SPACE_16)) * 0.5
	if half <= 0.0:
		return
	UiSkin.fit_single_line(_player_label, half, UiTokens.FONT_SMALL, 10)
	UiSkin.fit_single_line(_fish_label, half, UiTokens.FONT_SMALL, 10)


func _fit_player_label() -> void:
	if _player_label == null or _safe_root == null:
		return
	var half := (minf(_safe_root.size.x, 600.0) - float(UiTokens.SPACE_16)) * 0.5
	if half > 0.0:
		UiSkin.fit_single_line(_player_label, half, UiTokens.FONT_SMALL, 10)
