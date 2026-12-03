extends Node
## Root of wheel.tscn (GDD 38, 168.6): the fish that was landed stands on the
## bank, the Wheel of Fate spins to the duel chosen before it moved, and the
## duel scene takes over. After the first Wheel, holding the action for 0.6 s
## skips to the reveal.

const POINTER_SIZE := 54.0
const MAX_TIME_STEP_SEC := 0.1
const RESPIN_REVEAL_SEC := 3.6
const AD_BAR_HEIGHT := 52.0

@onready var _controller: WheelController = $WheelController
@onready var _fish_anchor: Node3D = $World/FishDisplayAnchor
@onready var _camera: DioramaCamera = $World/WheelCamera
@onready var _safe_root: Control = $WheelCanvas/SafeRoot
@onready var _title: Label = $WheelCanvas/SafeRoot/FishTitle
@onready var _wheel: WheelGraphic = $WheelCanvas/SafeRoot/WheelGraphic
@onready var _pointer: Control = $WheelCanvas/SafeRoot/Pointer
@onready var _result: Label = $WheelCanvas/SafeRoot/ResultLabel
@onready var _skip: ProgressBar = $WheelCanvas/SafeRoot/SkipHoldIndicator

var _fish_id: StringName
var _catch_seed: int = 0
var _hold: float = 0.0
var _touch_held: bool = false
var _leaving: bool = false
var _last_segment: int = -1
var _respin_used: bool = false
var _ad_busy: bool = false
var _ad_bar: HBoxContainer
var _respin_button: GameButton
var _fight_button: GameButton


func _ready() -> void:
	_fish_id = SceneRouter.get_context().get("fish_id", GameState.current_fish)
	if GameData.get_fish(_fish_id) == null:
		_fish_id = &"catfish_bruiser"
	var fish := GameData.get_fish(_fish_id)
	var model: Node3D = fish.model_scene.instantiate()
	_fish_anchor.add_child(model)
	(model.get_node("AnimationPlayer") as AnimationPlayer).play(&"box_idle")
	_stage_fish()
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_title.text = fish.get_display_name().to_upper()
	UiSkin.sign_text(_title, UiTokens.FONT_SCREEN_TITLE + 6, UiTokens.CREAM_50, 12)
	_result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_result.grow_vertical = Control.GROW_DIRECTION_BEGIN
	UiSkin.sign_text(_result, 52, DioramaStyle.BUTTER, 14)
	_result.visible = false
	_pointer.draw.connect(_draw_pointer)
	_skip.show_percentage = false
	_skip.max_value = WheelController.SKIP_HOLD_SEC
	_skip.visible = false
	_build_ad_bar()
	_safe_root.resized.connect(_layout)
	_layout.call_deferred()
	_controller.wheel_resolved.connect(_on_resolved)
	AudioManager.set_music_state(&"silence")
	var allow_skip := GameState.is_tutorial_seen(&"wheel_seen")
	# The spin comes from the catch's own encounter seed, so the same catch
	# always lands on the same duel.
	var seed := int(GameState.current_catch.get("seed", 0))
	if seed == 0:
		seed = RNGService.next_duel_seed()
	_catch_seed = seed
	_controller.start_wheel(_fish_id, seed, allow_skip)
	_wheel.segments = _controller.segments


func _process(delta: float) -> void:
	if _leaving or _ad_busy:
		return
	_wheel.turns = _controller.get_rotation_turns()
	var segment := _controller.get_segment_under_pointer()
	if segment != _last_segment and _controller.get_state() == WheelController.STATE_SPINNING:
		_last_segment = segment
		AudioManager.play_sfx(&"sfx_reel_tick", -10.0)
	var holding := _touch_held or InputManager.get_action_strength_safe(&"fish_cast") > 0.0 or Input.is_action_pressed(InputActions.UI_CONFIRM)
	if GameState.is_tutorial_seen(&"wheel_seen") and _controller.get_state() == WheelController.STATE_SPINNING and holding:
		_hold += minf(delta, MAX_TIME_STEP_SEC)
		_skip.visible = true
		_skip.value = _hold
		if _hold >= WheelController.SKIP_HOLD_SEC:
			_controller.request_skip()
	else:
		_hold = 0.0
		_skip.visible = false
	if _controller.get_state() == WheelController.STATE_REVEAL and not _result.visible:
		_wheel.highlight = _controller.get_segment()
		_result.text = TextDb.tf(&"wheel.result", {"duel": TextDb.t(StringName("duel.%s.upper" % _controller.get_preselected_duel_id()))})
		_fit_labels()
		_result.visible = true
		AudioManager.play_ui(&"ui_purchase")
		_maybe_offer_respin()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch or event is InputEventMouseButton:
		_touch_held = event.is_pressed()


func _on_resolved(duel_id: StringName) -> void:
	_leaving = true
	if is_instance_valid(_ad_bar):
		_ad_bar.visible = false
	GameState.set_tutorial_seen(&"wheel_seen")
	GameState.current_duel = duel_id
	SceneRouter.goto_duel(duel_id, _fish_id)


func _build_ad_bar() -> void:
	_ad_bar = HBoxContainer.new()
	_ad_bar.name = "WheelAdBar"
	_ad_bar.visible = false
	_ad_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	_ad_bar.add_theme_constant_override(&"separation", UiTokens.SPACE_8)
	_safe_root.add_child(_ad_bar)

	_respin_button = GameButton.new()
	_respin_button.name = "RespinAdButton"
	_respin_button.text = TextDb.t(&"wheel.ad.respin")
	_respin_button.theme_type_variation = UiTokens.TYPE_ACCENT_BUTTON
	_respin_button.icon_id = IconPainter.RETRY
	_respin_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_respin_button.size_flags_stretch_ratio = 1.65
	_respin_button.custom_minimum_size = Vector2(0.0, AD_BAR_HEIGHT)
	_respin_button.add_theme_font_size_override(&"font_size", UiTokens.FONT_SMALL)
	_make_compact_button(_respin_button, 10)
	_respin_button.pressed.connect(_on_respin_pressed)
	_ad_bar.add_child(_respin_button)

	_fight_button = GameButton.new()
	_fight_button.name = "FightNowButton"
	_fight_button.text = TextDb.t(&"wheel.ad.fight")
	_fight_button.theme_type_variation = UiTokens.TYPE_CTA_BUTTON
	_fight_button.icon_id = IconPainter.PLAY
	_fight_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fight_button.size_flags_stretch_ratio = 1.0
	_fight_button.custom_minimum_size = Vector2(0.0, AD_BAR_HEIGHT)
	_fight_button.add_theme_font_size_override(&"font_size", UiTokens.FONT_SMALL)
	_make_compact_button(_fight_button, 10)
	_fight_button.pressed.connect(_on_fight_pressed)
	_ad_bar.add_child(_fight_button)


static func _make_compact_button(button: Button, side_margin: int) -> void:
	var type_name := button.theme_type_variation if button.theme_type_variation != &"" else &"Button"
	for state: StringName in [&"normal", &"hover", &"pressed", &"disabled"]:
		var box := button.get_theme_stylebox(state, type_name)
		if box is StyleBoxFlat:
			var copy := box.duplicate() as StyleBoxFlat
			copy.content_margin_left = side_margin
			copy.content_margin_right = side_margin
			button.add_theme_stylebox_override(state, copy)


func _can_offer_respin() -> bool:
	if _respin_used or not GameState.is_tutorial_seen(&"wheel_seen"):
		return false
	if WheelController.distinct_duel_count(_fish_id) < 2:
		return false
	return AdManager.can_offer_wheel_respin(_catch_seed)


func _maybe_offer_respin() -> void:
	if not _can_offer_respin():
		return
	_ad_bar.visible = true
	_respin_button.disabled = false
	_fight_button.disabled = false
	_controller.extend_reveal(RESPIN_REVEAL_SEC)
	_layout()


func _on_respin_pressed() -> void:
	if _leaving or _ad_busy or not _can_offer_respin():
		return
	_ad_busy = true
	_touch_held = false
	_respin_button.disabled = true
	_fight_button.disabled = true
	_controller.set_reveal_paused(true)
	var earned := await AdManager.show_rewarded(&"wheel_respin")
	if not is_inside_tree():
		return
	_ad_busy = false
	if not earned:
		_respin_button.disabled = false
		_fight_button.disabled = false
		_controller.set_reveal_paused(false)
		_controller.extend_reveal(2.0)
		return
	_respin_used = true
	AdManager.mark_wheel_respin_used(_catch_seed)
	_ad_bar.visible = false
	_result.visible = false
	_wheel.highlight = -1
	_last_segment = -1
	_controller.set_reveal_paused(false)
	var prev_duel := _controller.get_preselected_duel_id()
	_controller.respin(_fish_id, RNGService.next_duel_seed(), true, prev_duel)
	_wheel.segments = _controller.segments
	_layout()


func _on_fight_pressed() -> void:
	if _leaving or _ad_busy:
		return
	_ad_bar.visible = false
	_controller.finish_reveal_now()


## A crust pin pointing down into the wheel: a round head and a tip, with a
## cocoa outline and a cream dot.
func _draw_pointer() -> void:
	var w := _pointer.size
	var head := Vector2(w.x * 0.5, w.x * 0.36)
	var radius := w.x * 0.34
	var tip := Vector2(w.x * 0.5, w.y)
	var shape := PackedVector2Array()
	var reach := acos(clampf(radius / maxf(head.distance_to(tip), 0.01), 0.0, 1.0))
	var start := PI * 0.5 + reach
	var finish := PI * 0.5 - reach + TAU
	for step: int in 25:
		var angle := lerpf(start, finish, float(step) / 24.0)
		shape.append(head + Vector2(cos(angle), sin(angle)) * radius)
	shape.append(tip)
	var shadow := PackedVector2Array()
	for point: Vector2 in shape:
		shadow.append(point + Vector2(0.0, 3.0))
	_pointer.draw_colored_polygon(shadow, Color(UiTokens.INK_900, 0.3))
	_pointer.draw_colored_polygon(shape, UiTokens.TERRACOTTA_500)
	_pointer.draw_polyline(shape + PackedVector2Array([shape[0]]), UiTokens.INK_900, 3.0, true)
	_pointer.draw_circle(head, radius * 0.38, UiTokens.CREAM_50)
	_pointer.draw_arc(head, radius * 0.38, 0.0, TAU, 20, UiSkin.edge_of(UiTokens.TERRACOTTA_500), 2.0, true)


func _layout() -> void:
	var area := _safe_root.size
	if area.x <= 0.0 or area.y <= 0.0:
		return
	var margin := float(UiTokens.SPACE_12)
	var text_width := maxf(area.x - margin * 2.0, 1.0)
	# The fish stands in the upper part of the screen; the wheel fills the
	# lower part, leaving room at the bottom for the optional re-spin bar.
	var has_ad_bar := is_instance_valid(_ad_bar) and _ad_bar.visible
	var bottom_reserve := AD_BAR_HEIGHT + 22.0 if has_ad_bar else 48.0
	var diameter := minf(minf(area.x * (0.90 if has_ad_bar else 0.94), area.y * (0.48 if has_ad_bar else 0.52)), 540.0)
	var centre := Vector2(area.x * 0.5, area.y - diameter * 0.5 - bottom_reserve)
	_fit_labels(text_width)
	_place(_wheel, Rect2(centre - Vector2.ONE * diameter * 0.5, Vector2.ONE * diameter))
	_place(_pointer, Rect2(centre.x - POINTER_SIZE * 0.5, centre.y - diameter * 0.5 - POINTER_SIZE * 0.45, POINTER_SIZE, POINTER_SIZE))
	_place(_title, Rect2(margin, 0.0, text_width, 96.0))
	_place(_result, Rect2(margin, centre.y - diameter * 0.5 - POINTER_SIZE - 108.0, text_width, 100.0))
	_place(_skip, Rect2(centre.x - 110.0, area.y - 20.0, 220.0, 14.0))
	if is_instance_valid(_ad_bar):
		var bar_w := minf(text_width, 420.0)
		_place(_ad_bar, Rect2((area.x - bar_w) * 0.5, area.y - AD_BAR_HEIGHT - 12.0, bar_w, AD_BAR_HEIGHT))


func _fit_labels(width: float = -1.0) -> void:
	var text_width := width if width > 0.0 else maxf(_safe_root.size.x - float(UiTokens.SPACE_12) * 2.0, 1.0)
	UiSkin.fit_sign_line_or_wrap(_title, text_width, UiTokens.FONT_SCREEN_TITLE + 6, 22, 18, 2)
	UiSkin.fit_sign_line_or_wrap(_result, text_width, 52, 26, 20, 2)


## The landed fish stands in the middle of the ring, turned three-quarters to
## the camera so its face reads, above the wheel.
func _stage_fish() -> void:
	var toward := (-DioramaStyle.screen_in() + DioramaStyle.screen_right()).normalized()
	_fish_anchor.transform = Transform3D(Basis(Vector3.UP, atan2(-toward.z, toward.x)), Vector3(0.0, 0.03, 0.0))
	_camera.frame(_fish_anchor.position + Vector3(0.0, -0.9, 0.0), 5.6)


func _place(control: Control, rect: Rect2) -> void:
	UiTokens.place_at(control, rect)
