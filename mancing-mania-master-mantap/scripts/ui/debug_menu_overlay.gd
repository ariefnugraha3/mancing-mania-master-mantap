class_name DebugMenuOverlay
extends OverlayPanel
## Pause-accessible QA / Debug Mode menu (debug builds only).
## Lets the tester jump straight into any duel minigame, teleport to any
## fishing spot or the Market, trigger any random fishing event, add Rp 1M cash,
## adjust debt/upgrades, toggle QA helpers, or replay story events.

## Emitted when an action needs PauseOverlay to close and route to a scene.
signal route_action_requested(action: Callable)
## Emitted when an action needs PauseOverlay to unpause and resume gameplay.
signal resume_action_requested(action: Callable)

const MILLION_CASH := 1_000_000
const DEBT_STEP := 500_000

const DUEL_ICONS: Dictionary = {
	&"boxing": IconPainter.GLOVE,
	&"arm_wrestle": IconPainter.DUEL_ARM,
	&"dance": IconPainter.MUSIC,
	&"suwit": IconPainter.SCISSORS,
	&"silat": IconPainter.DUEL_KERIS,
	&"tambang": IconPainter.DUEL_ROPE,
	&"gasing": IconPainter.DUEL_TOP,
	&"pinang": IconPainter.DUEL_POLE,
}

const FISHING_EVENT_ORDER: Array[StringName] = [
	FishingEvents.FISH_JUMP,
	FishingEvents.BIRD,
	FishingEvents.FROG,
	FishingEvents.DRAGONFLY,
	FishingEvents.SANDAL,
	FishingEvents.BOTTLE,
	FishingEvents.FAMILY,
	FishingEvents.DRIZZLE,
	FishingEvents.MOTOR,
	FishingEvents.KITES,
	FishingEvents.HECKLE,
	FishingEvents.COLLECTOR,
	FishingEvents.DUCKS,
	FishingEvents.CAT,
]

const PIER_EVENT_ORDER: Array[StringName] = [
	FishingEvents.PIER_BOAT,
	FishingEvents.PIER_DOLPHIN,
	FishingEvents.PIER_CRAB,
	FishingEvents.PIER_GULL,
	FishingEvents.PIER_SHARK_FIN,
	FishingEvents.PIER_JELLYFISH,
	FishingEvents.PIER_BUOY,
	FishingEvents.PIER_SQUALL,
	FishingEvents.PIER_COLLECTOR,
]

var _status_label: Label
var _dirty_label: Label
var _feedback_label: Label
var _fish_label: Label
var _story_label: Label
var _overdue_button: GameButton
var _fast_wait_button: GameButton
var _auto_reel_button: GameButton
var _auto_duel_button: GameButton
var _result_button: GameButton
var _force_fish_button: GameButton
var _close_button: GameButton
var _location_buttons: Dictionary[StringName, GameButton] = {}

var _fish_index: int = 0
var _story_index: int = 0


func build_content() -> void:
	layer = 60
	panel_width = 500.0
	set_title(TextDb.t(&"debug.title"))

	_build_status_card()
	_build_economy_section()
	_build_duel_section()
	_build_location_section()
	_build_event_section()
	_build_tools_section()

	_close_button = make_button(TextDb.t(&"common.close"))
	_close_button.name = "DebugCloseButton"
	_close_button.click_sfx = &"ui_back"
	_close_button.icon_id = IconPainter.CLOSE
	_close_button.pressed.connect(hide_overlay)
	footer.add_child(_close_button)


func open() -> void:
	if not DebugService.is_debug_tools_allowed():
		return
	_select_default_fish_for_spot()
	_feedback_label.text = ""
	_feedback_label.visible = false
	_refresh()
	show_overlay()
	focus_later(_close_button)


func on_cancel() -> void:
	AudioManager.play_ui(&"ui_back")
	hide_overlay()


# --- Sections ---------------------------------------------------------------

func _build_status_card() -> void:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override(&"panel", UiSkin.well(UiTokens.PAPER_200, 14, UiTokens.SPACE_12))
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 4)
	card.add_child(box)

	_status_label = make_label("", UiTokens.TYPE_SMALL)
	_status_label.add_theme_color_override(&"font_color", UiTokens.INK_900)
	box.add_child(_status_label)

	_dirty_label = make_label(TextDb.t(&"debug.dirty_note"), UiTokens.TYPE_SMALL)
	_dirty_label.add_theme_color_override(&"font_color", UiTokens.TERRACOTTA_500.darkened(0.2))
	_dirty_label.visible = false
	box.add_child(_dirty_label)

	_feedback_label = make_label("", UiTokens.TYPE_SMALL)
	_feedback_label.add_theme_color_override(&"font_color", UiTokens.GRASS_500.darkened(0.25))
	_feedback_label.visible = false
	box.add_child(_feedback_label)
	content.add_child(card)


func _build_economy_section() -> void:
	_add_section_header(TextDb.t(&"debug.section.economy"))

	var million := make_button(TextDb.t(&"debug.add_million"), UiTokens.TYPE_CTA_BUTTON)
	million.name = "DebugAddMillionButton"
	million.icon_id = IconPainter.CASH
	million.pressed.connect(_on_add_million)
	content.add_child(million)

	var grid := _make_grid()
	_add_grid_button(grid, "DebugDebtMinusButton", TextDb.t(&"debug.debt_minus"), IconPainter.LEDGER, _on_reduce_debt)
	_add_grid_button(grid, "DebugDebtClearButton", TextDb.t(&"debug.debt_clear"), IconPainter.CHECK, _on_clear_debt)
	_overdue_button = _add_grid_button(grid, "DebugOverdueButton", "", IconPainter.WARNING, _on_toggle_overdue)
	_add_grid_button(grid, "DebugMaxUpgradesButton", TextDb.t(&"debug.max_upgrades"), IconPainter.SPARKLE, _on_max_upgrades)
	_add_grid_button(grid, "DebugAddFishButton", TextDb.t(&"debug.add_fish_bucket"), IconPainter.BUCKET, _on_add_fish_to_bucket)
	_add_grid_button(grid, "DebugSaveStateButton", TextDb.t(&"debug.save_state"), IconPainter.CHECK, _on_save_debug_state)


func _build_duel_section() -> void:
	_add_section_header(TextDb.t(&"debug.section.duels"))
	_fish_label = _add_selector_row("DebugFish", _on_prev_fish, _on_next_fish)

	var grid := _make_grid()
	for duel_id: StringName in ContentIds.DUEL_IDS:
		var title := TextDb.t(StringName("duel.%s" % duel_id))
		var icon_id: StringName = DUEL_ICONS.get(duel_id, IconPainter.SPARKLE)
		_add_grid_button(grid, "DebugDuel_%s" % duel_id, title, icon_id, _on_launch_duel.bind(duel_id))

	var wheel := make_button(TextDb.t(&"debug.wheel"))
	wheel.name = "DebugWheelButton"
	wheel.icon_id = IconPainter.SPARKLE
	wheel.pressed.connect(_on_launch_wheel)
	content.add_child(wheel)


func _build_location_section() -> void:
	_add_section_header(TextDb.t(&"debug.section.locations"))

	var grid := _make_grid()
	for location_id: StringName in ContentIds.LOCATION_IDS:
		var btn := _add_grid_button(
			grid,
			"DebugSpot_%s" % location_id,
			TextDb.t(StringName("location.%s.name" % location_id)),
			IconPainter.MAP,
			_on_teleport_location.bind(location_id)
		)
		_location_buttons[location_id] = btn
	_add_grid_button(grid, "DebugSpot_market", TextDb.t(&"debug.goto_market"), IconPainter.MARKET, _on_goto_market)

	var unlock_all := make_button(TextDb.t(&"debug.unlock_all_spots"))
	unlock_all.name = "DebugUnlockSpotsButton"
	unlock_all.icon_id = IconPainter.MAP
	unlock_all.pressed.connect(_on_unlock_all_locations)
	content.add_child(unlock_all)

	var unlock_pg := make_button(TextDb.t(&"debug.unlock_postgame"), UiTokens.TYPE_ACCENT_BUTTON)
	unlock_pg.name = "DebugUnlockPostgameButton"
	unlock_pg.icon_id = IconPainter.TROPHY
	unlock_pg.pressed.connect(_on_unlock_postgame)
	content.add_child(unlock_pg)


func _build_event_section() -> void:
	_add_section_header(TextDb.t(&"debug.section.events"))

	var random_btn := make_button(TextDb.t(&"debug.event_random"), UiTokens.TYPE_CTA_BUTTON)
	random_btn.name = "DebugRandomEventButton"
	random_btn.icon_id = IconPainter.SPARKLE
	random_btn.pressed.connect(_on_trigger_event.bind(&""))
	content.add_child(random_btn)

	var grid := _make_grid()
	for event_id: StringName in FISHING_EVENT_ORDER:
		_add_grid_button(
			grid,
			"DebugEvent_%s" % event_id,
			TextDb.t(StringName("debug.event.%s" % event_id)),
			&"",
			_on_trigger_event.bind(event_id)
		)

	_add_section_header(TextDb.t(&"debug.section.pier_events"))
	var pier_grid := _make_grid()
	for event_id: StringName in PIER_EVENT_ORDER:
		_add_grid_button(
			pier_grid,
			"DebugEvent_%s" % event_id,
			TextDb.t(StringName("debug.event.%s" % event_id)),
			&"",
			_on_trigger_event.bind(event_id)
		)


func _build_tools_section() -> void:
	_add_section_header(TextDb.t(&"debug.section.tools"))

	var grid := _make_grid()
	_fast_wait_button = _add_grid_button(grid, "DebugFastWaitButton", "", &"", _on_toggle_fast_wait)
	_auto_reel_button = _add_grid_button(grid, "DebugAutoReelButton", "", &"", _on_toggle_auto_reel)
	_auto_duel_button = _add_grid_button(grid, "DebugAutoDuelButton", "", &"", _on_toggle_auto_duel)
	_result_button = _add_grid_button(grid, "DebugForceResultButton", "", &"", _on_cycle_forced_result)
	_force_fish_button = _add_grid_button(grid, "DebugForceFishButton", "", IconPainter.FISH, _on_toggle_force_fish)
	_add_grid_button(grid, "DebugTechOverlayButton", TextDb.t(&"debug.tech_overlay"), IconPainter.GEAR, _on_toggle_tech_overlay)

	_story_label = _add_selector_row("DebugStory", _on_prev_story, _on_next_story)
	var story_grid := _make_grid()
	_add_grid_button(story_grid, "DebugPlayStoryButton", TextDb.t(&"debug.play_story"), IconPainter.PLAY, _on_play_story)
	_add_grid_button(story_grid, "DebugPlayCreditsButton", TextDb.t(&"debug.play_credits"), IconPainter.TROPHY, _on_play_credits)


# --- Helpers ----------------------------------------------------------------

func _add_section_header(text: String) -> void:
	var header := make_label(text, UiTokens.TYPE_HEADER)
	header.add_theme_font_size_override(&"font_size", DisplaySettings.text_size(UiTokens.FONT_BODY))
	header.add_theme_color_override(&"font_color", UiTokens.INK_700)
	content.add_child(header)


func _make_grid() -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override(&"h_separation", UiTokens.SPACE_8)
	grid.add_theme_constant_override(&"v_separation", UiTokens.SPACE_8)
	content.add_child(grid)
	return grid


func _add_grid_button(grid: GridContainer, node_name: String, label_text: String, icon_id: StringName, callback: Callable) -> GameButton:
	var button := GameButton.new()
	button.name = node_name
	button.text = label_text
	button.min_height = UiTokens.TOUCH_TARGET_MIN
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.add_theme_font_size_override(&"font_size", DisplaySettings.text_size(UiTokens.FONT_SMALL - 1))
	button.set_side_padding(6.0)
	if icon_id != &"":
		button.icon_pixels = 18
		button.icon_id = icon_id
	button.pressed.connect(callback)
	grid.add_child(button)
	return button


func _add_selector_row(prefix: String, on_prev: Callable, on_next: Callable) -> Label:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override(&"separation", UiTokens.SPACE_8)
	content.add_child(row)

	var prev_btn := GameButton.new()
	prev_btn.name = "%sPrev" % prefix
	prev_btn.min_height = UiTokens.TOUCH_TARGET_MIN
	prev_btn.custom_minimum_size.x = float(UiTokens.TOUCH_TARGET_MIN)
	prev_btn.icon_pixels = 20
	prev_btn.icon_id = IconPainter.ARROW_LEFT
	prev_btn.set_side_padding(6.0)
	prev_btn.pressed.connect(on_prev)
	row.add_child(prev_btn)

	var label := make_label("", UiTokens.TYPE_SMALL)
	label.name = "%sLabel" % prefix
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_child(label)

	var next_btn := GameButton.new()
	next_btn.name = "%sNext" % prefix
	next_btn.min_height = UiTokens.TOUCH_TARGET_MIN
	next_btn.custom_minimum_size.x = float(UiTokens.TOUCH_TARGET_MIN)
	next_btn.icon_pixels = 20
	next_btn.icon_id = IconPainter.ARROW_RIGHT
	next_btn.set_side_padding(6.0)
	next_btn.pressed.connect(on_next)
	row.add_child(next_btn)
	return label


func _selected_fish_id() -> StringName:
	return ContentIds.FISH_IDS[posmod(_fish_index, ContentIds.FISH_IDS.size())]


func _selected_story_id() -> StringName:
	return ContentIds.STORY_EVENT_IDS[posmod(_story_index, ContentIds.STORY_EVENT_IDS.size())]


func _select_default_fish_for_spot() -> void:
	var forced := DebugService.get_forced_fish()
	if forced != &"" and ContentIds.FISH_IDS.has(forced):
		_fish_index = ContentIds.FISH_IDS.find(forced)
		return
	var spot_fish := ContentIds.fish_of_location(GameState.get_current_location())
	if not spot_fish.is_empty():
		var idx := ContentIds.FISH_IDS.find(spot_fish[0])
		if idx >= 0:
			_fish_index = idx


func _show_feedback(message: String) -> void:
	_feedback_label.text = message
	_feedback_label.visible = message != ""
	_refresh()


func _refresh() -> void:
	var spot_id := GameState.get_current_location()
	var spot_name := TextDb.t(StringName("location.%s.name" % spot_id))
	_status_label.text = TextDb.tf(&"debug.status", {
		"cash": Money.format_rp(GameState.get_cash()),
		"debt": Money.format_rp(GameState.get_debt_remaining()),
		"spot": spot_name,
		"bucket": "%d/%d" % [GameState.get_bucket_total_count(), GameState.get_bucket_capacity()],
	})
	_dirty_label.visible = DebugService.is_dev_dirty()

	var fish_id := _selected_fish_id()
	var fish_name := GameData.get_item_display_name(fish_id)
	_fish_label.text = TextDb.tf(&"debug.fish_label", {"fish": fish_name})
	_story_label.text = TextDb.tf(&"debug.story_label", {"id": String(_selected_story_id()).trim_prefix("story_")})

	_overdue_button.text = TextDb.t(&"debug.overdue_on" if GameState.is_debt_overdue() else &"debug.overdue_off")
	_fast_wait_button.text = TextDb.t(&"debug.fast_wait_on" if DebugService.is_fast_wait_enabled() else &"debug.fast_wait_off")
	_auto_reel_button.text = TextDb.t(&"debug.auto_reel_on" if DebugService.is_auto_reel_enabled() else &"debug.auto_reel_off")
	_auto_duel_button.text = TextDb.t(&"debug.auto_duel_on" if DebugService.is_auto_duel_enabled() else &"debug.auto_duel_off")
	match DebugService.get_forced_result():
		&"win":
			_result_button.text = TextDb.t(&"debug.result_win")
		&"loss":
			_result_button.text = TextDb.t(&"debug.result_loss")
		_:
			_result_button.text = TextDb.t(&"debug.result_normal")
	var forcing_this := DebugService.get_forced_fish() == fish_id
	_force_fish_button.text = TextDb.t(&"debug.force_fish_on" if forcing_this else &"debug.force_fish_off")

	for loc_id: StringName in _location_buttons:
		var btn := _location_buttons[loc_id]
		var loc_name := TextDb.t(StringName("location.%s.name" % loc_id))
		btn.text = "* %s" % loc_name if loc_id == spot_id else loc_name


# --- Actions ----------------------------------------------------------------

func _on_add_million() -> void:
	DebugService.add_cash(MILLION_CASH)
	_show_feedback(TextDb.tf(&"debug.feedback.cash", {"amount": Money.format_rp(MILLION_CASH)}))


func _on_reduce_debt() -> void:
	DebugService.set_debt_remaining(GameState.get_debt_remaining() - DEBT_STEP)
	_show_feedback(TextDb.tf(&"debug.feedback.debt", {"amount": Money.format_rp(GameState.get_debt_remaining())}))


func _on_clear_debt() -> void:
	DebugService.set_debt_remaining(0)
	_show_feedback(TextDb.tf(&"debug.feedback.debt", {"amount": Money.format_rp(0)}))


func _on_toggle_overdue() -> void:
	DebugService.set_debt_overdue(not GameState.is_debt_overdue())
	_show_feedback(TextDb.t(&"debug.feedback.overdue"))


func _on_max_upgrades() -> void:
	DebugService.max_all_upgrades()
	_show_feedback(TextDb.t(&"debug.feedback.upgrades"))


func _on_add_fish_to_bucket() -> void:
	var fish_id := _selected_fish_id()
	if not DebugService.add_bucket_item(fish_id, 1):
		_show_feedback(TextDb.t(&"debug.feedback.bucket_full"))
		return
	_show_feedback(TextDb.tf(&"debug.feedback.bucket", {"fish": GameData.get_item_display_name(fish_id)}))


func _on_save_debug_state() -> void:
	if DebugService.save_debug_state():
		_show_feedback(TextDb.t(&"debug.feedback.saved"))


func _on_prev_fish() -> void:
	_fish_index = posmod(_fish_index - 1, ContentIds.FISH_IDS.size())
	_refresh()


func _on_next_fish() -> void:
	_fish_index = posmod(_fish_index + 1, ContentIds.FISH_IDS.size())
	_refresh()


func _on_launch_duel(duel_id: StringName) -> void:
	var fish_id := _selected_fish_id()
	route_action_requested.emit(func() -> void: DebugService.launch_duel(duel_id, fish_id))


func _on_launch_wheel() -> void:
	var fish_id := _selected_fish_id()
	route_action_requested.emit(func() -> void: DebugService.launch_wheel(fish_id))


func _on_teleport_location(location_id: StringName) -> void:
	route_action_requested.emit(func() -> void: DebugService.teleport_to_location(location_id))


func _on_goto_market() -> void:
	route_action_requested.emit(func() -> void:
		if not GameState.has_active_game():
			GameState.new_game()
		SceneRouter.goto_market())


func _on_unlock_all_locations() -> void:
	DebugService.unlock_all_locations()
	_show_feedback(TextDb.t(&"debug.feedback.spots"))


func _on_unlock_postgame() -> void:
	DebugService.unlock_postgame()
	_show_feedback(TextDb.t(&"debug.feedback.postgame"))


func _on_trigger_event(event_id: StringName) -> void:
	var scene := get_tree().current_scene
	if scene != null and scene.has_method(&"get_event_director"):
		resume_action_requested.emit(func() -> void: DebugService.trigger_fishing_event(event_id))
	else:
		route_action_requested.emit(func() -> void: DebugService.trigger_fishing_event(event_id))


func _on_toggle_fast_wait() -> void:
	DebugService.set_fast_wait(not DebugService.is_fast_wait_enabled())
	_refresh()


func _on_toggle_auto_reel() -> void:
	DebugService.set_auto_reel(not DebugService.is_auto_reel_enabled())
	_refresh()


func _on_toggle_auto_duel() -> void:
	DebugService.set_auto_duel(not DebugService.is_auto_duel_enabled())
	_refresh()


func _on_cycle_forced_result() -> void:
	match DebugService.get_forced_result():
		&"":
			DebugService.set_forced_result(&"win")
		&"win":
			DebugService.set_forced_result(&"loss")
		_:
			DebugService.set_forced_result(&"")
	_refresh()


func _on_toggle_force_fish() -> void:
	var fish_id := _selected_fish_id()
	DebugService.set_forced_fish(&"" if DebugService.get_forced_fish() == fish_id else fish_id)
	_refresh()


func _on_toggle_tech_overlay() -> void:
	DebugService.toggle_overlay()
	_refresh()


func _on_prev_story() -> void:
	_story_index = posmod(_story_index - 1, ContentIds.STORY_EVENT_IDS.size())
	_refresh()


func _on_next_story() -> void:
	_story_index = posmod(_story_index + 1, ContentIds.STORY_EVENT_IDS.size())
	_refresh()


func _on_play_story() -> void:
	var event_id := _selected_story_id()
	route_action_requested.emit(func() -> void: DebugService.trigger_story_event(event_id))


func _on_play_credits() -> void:
	route_action_requested.emit(func() -> void: SceneRouter.goto_credits(false))
