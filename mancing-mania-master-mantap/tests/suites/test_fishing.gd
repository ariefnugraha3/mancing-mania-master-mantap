extends "res://tests/test_suite.gd"
## Fishing rules (GDD Sections 24-37, QA matrix 180.3). The controller and the
## reel simulation are driven by hand with fixed time steps, so every case is
## exact and independent of frame rate.

const STORAGE_DIR := "user://test_tmp/fishing"
const STEP := 0.02
const ROLLS := 100000

var _controller: FishingController
var _events: Array[String] = []


func get_suite_name() -> String:
	return "fishing"


func before_all() -> void:
	remove_directory(STORAGE_DIR)
	SaveManager.configure_storage(STORAGE_DIR)


func after_all() -> void:
	await wait_until(func() -> bool: return not SceneRouter.is_transitioning(), 20.0)
	if tree.current_scene != null:
		tree.current_scene.queue_free()
		await wait_frames(2)
	InputManager.set_gameplay_input_enabled(true)
	DebugService.clear_forces()
	DebugService.clear_dev_dirty()
	GameState.clear_game()
	remove_directory(STORAGE_DIR)
	SaveManager.configure_storage()


func before_each() -> void:
	DebugService.clear_forces()
	GameState.clear_game()
	GameState.new_game()
	# Past the scripted first fish, so encounters follow the real tables.
	GameState.set_tutorial_seen(&"fishing_seen")
	GameState.set_tutorial_seen(&"reeling_seen")
	_events.clear()
	_controller = FishingController.new()
	_controller.auto_advance = false
	_controller.fishing_state_changed.connect(func(state: StringName) -> void: _events.append("state:%s" % state))
	_controller.float_released.connect(func() -> void: _events.append("float_released"))
	_controller.float_landed.connect(func() -> void: _events.append("float_landed"))
	_controller.nibbled.connect(func() -> void: _events.append("nibbled"))
	_controller.false_strike.connect(func() -> void: _events.append("false_strike"))
	_controller.fish_landed.connect(func(fish_id: StringName, _weight: float) -> void: _events.append("fish_landed:%s" % fish_id))
	_controller.trash_caught.connect(func(item_id: StringName) -> void: _events.append("trash_caught:%s" % item_id))
	_controller.fishing_failed.connect(func(reason: StringName) -> void: _events.append("failed:%s" % reason))
	_controller.catch_resolved.connect(func(outcome: Dictionary) -> void: _events.append("resolved:%s" % outcome["outcome"]))


func after_each() -> void:
	_controller.free()


# --- Helpers ----------------------------------------------------------------

## Steps the controller until it reaches `state`. Returns the simulated seconds
## it took, or -1.0 if the state never came.
func _run_until(state: StringName, limit_sec: float = 30.0) -> float:
	var elapsed := 0.0
	while _controller.get_state() != state:
		if elapsed > limit_sec:
			return -1.0
		_controller.advance(STEP)
		elapsed += STEP
	return elapsed


func _cast_forced(item_id: StringName) -> void:
	DebugService.set_forced_fish(item_id)
	_controller.start_cast()


func _count(event: String) -> int:
	return _events.count(event)


# --- Cast and waiting -------------------------------------------------------

func test_cast_timeline() -> bool:
	_cast_forced(&"catfish_bruiser")
	check_eq(_controller.get_state(), FishingController.STATE_CASTING, "cast starts")
	check_eq(GameState.get_stat(&"total_casts"), 1, "cast counted")

	var released_at := -1.0
	var landed_at := -1.0
	var elapsed := 0.0
	while _controller.get_state() == FishingController.STATE_CASTING and elapsed < 3.0:
		_controller.advance(0.01)
		elapsed += 0.01
		if released_at < 0.0 and _events.has("float_released"):
			released_at = elapsed
		if landed_at < 0.0 and _events.has("float_landed"):
			landed_at = elapsed
	# FISH-002: the float leaves the rod tip 0.48 s into the cast.
	check_near(released_at, 0.48, 0.011, "float release time")
	check_near(landed_at, 1.05, 0.011, "float landing time")
	check_near(elapsed, 1.35, 0.011, "cast duration")
	check_eq(_controller.get_state(), FishingController.STATE_WAITING, "cast ends in waiting")

	_controller.start_cast()
	check_eq(GameState.get_stat(&"total_casts"), 1, "casting again mid-cast does nothing")
	return true


# FISH-004, FISH-005
func test_wait_time_formula() -> bool:
	for roll: float in [0.0, 0.25, 0.5, 0.75, 0.999]:
		var base := EncounterRoller.wait_time(roll, 0)
		check(base >= 4.5 and base <= 9.5, "Lv0 wait %.2f is inside 4.5-9.5" % base)
	check_near(EncounterRoller.wait_time(0.0, 0), 4.5, 0.0001, "Lv0 shortest wait")
	check_near(EncounterRoller.wait_time(1.0, 0), 9.5, 0.0001, "Lv0 longest wait")
	check_near(EncounterRoller.wait_time(0.5, 1), 7.0 * 0.82, 0.0001, "Lv1 is 82%")
	check_near(EncounterRoller.wait_time(0.5, 2), 7.0 * 0.64, 0.0001, "Lv2 is 64%")
	check_near(EncounterRoller.wait_time(0.5, 3), 7.0 * 0.46, 0.0001, "Lv3 is 46%")
	check_near(EncounterRoller.wait_time(0.0, 3), 4.5 * 0.46, 0.0001, "Lv3 shortest wait")
	for level: int in 4:
		check(EncounterRoller.wait_time(0.0, level) >= 1.75, "Lv%d never drops under the 1.75 s floor" % level)
	check_eq(EncounterRoller.wait_time(0.5, 9), EncounterRoller.wait_time(0.5, 3), "bait level is clamped to 3")
	return true


func test_false_nibbles_stay_inside_the_wait() -> bool:
	for seed: int in 400:
		var encounter := EncounterRoller.roll(seed * 7919 + 13, 0)
		var nibbles: Array = encounter["nibble_times"]
		if not check(nibbles.size() <= 2, "at most two false nibbles (seed %d)" % seed):
			break
		for time: float in nibbles:
			if not check(time > 0.0 and time < float(encounter["wait_sec"]), "nibble falls inside the wait (seed %d)" % seed):
				break
	return true


# FISH-007
func test_false_strike_costs_only_a_short_delay() -> bool:
	_cast_forced(&"catfish_bruiser")
	_run_until(FishingController.STATE_WAITING)
	var wait := float(_controller.get_encounter()["wait_sec"])

	_controller.attempt_strike()
	check_eq(_count("false_strike"), 1, "false strike is signalled")
	check_eq(_controller.get_state(), FishingController.STATE_WAITING, "still waiting")
	check_eq(GameState.get_stat(&"failed_strikes"), 0, "a false strike is not a failed strike")
	check_eq(GameState.get_stat(&"successful_strikes"), 0, "nor a successful one")

	var until_bite := _run_until(FishingController.STATE_STRIKE_WINDOW)
	check_near(until_bite, wait + 0.8, STEP * 2.0, "the bite comes 0.8 s later than it would have")
	return true


func test_bite_warning_precedes_the_bite() -> bool:
	_cast_forced(&"gourami_shady")
	_run_until(FishingController.STATE_BITE_WARNING)
	check_eq(_controller.get_state(), FishingController.STATE_BITE_WARNING, "the shadow shows up first")
	var lead := _run_until(FishingController.STATE_STRIKE_WINDOW)
	check_near(lead, GameData.get_fishing_balance().bite_warning_sec, STEP * 2.0, "warning lead time")
	check_eq(_events.find("state:bite_warning") < _events.find("state:strike_window"), true, "warning comes before the strike window")
	return true


# --- Strike window ----------------------------------------------------------

# FISH-008
func test_strike_windows_match_the_table() -> bool:
	var expected: Dictionary = {
		&"catfish_bruiser": 0.79, &"tilapia_gym_rat": 0.74, &"gourami_shady": 0.70,
		&"carp_golden": 0.65, &"snakehead_sergeant": 0.60, &"arowana_don": 0.55,
		&"trash_sandal": 0.90, &"trash_can": 0.90, &"trash_tyre": 0.90,
	}
	for item_id: StringName in expected:
		var encounter := EncounterRoller.roll(4242, 0, item_id)
		check_eq(encounter["item_id"], item_id, "%s is forced" % item_id)
		check_near(float(encounter["strike_window_sec"]), expected[item_id], 0.0001, "%s strike window" % item_id)

	# The window that the controller actually enforces.
	_cast_forced(&"arowana_don")
	_run_until(FishingController.STATE_STRIKE_WINDOW)
	var open_for := _run_until(FishingController.STATE_ESCAPED)
	check_near(open_for, 0.55, STEP * 2.0, "arowana window stays open for 0.55 s")
	return true


# FISH-009
func test_late_strike_lets_the_fish_escape() -> bool:
	_cast_forced(&"carp_golden")
	_run_until(FishingController.STATE_STRIKE_WINDOW)
	_run_until(FishingController.STATE_ESCAPED)
	check_eq(_count("failed:missed_strike"), 1, "missed strike is reported once")
	check_eq(GameState.get_stat(&"failed_strikes"), 1, "failed strike counted")
	check_eq(GameState.get_bucket_total_count(), 0, "nothing enters the bucket")
	check_eq(GameState.get_cash(), 10000, "nothing is lost")

	_controller.attempt_strike()
	check_eq(_controller.get_state(), FishingController.STATE_ESCAPED, "a strike after the escape does nothing")
	_run_until(FishingController.STATE_IDLE)
	check_eq(_controller.get_state(), FishingController.STATE_IDLE, "back to idle, ready to cast again")
	check_eq(_count("resolved:duel") + _count("resolved:bucket") + _count("resolved:bucket_no_duel"), 0, "no catch was resolved")
	return true


func test_slow_frame_cannot_swallow_the_strike_window() -> bool:
	_cast_forced(&"arowana_don")
	_run_until(FishingController.STATE_STRIKE_WINDOW)
	# One five-second hitch must count as a single capped step, not five seconds.
	_controller.advance(5.0)
	check_eq(_controller.get_state(), FishingController.STATE_STRIKE_WINDOW, "window survives a long frame")
	check(_controller.get_strike_window_ratio() > 0.7, "only one capped step was consumed")
	return true


# --- Trash ------------------------------------------------------------------

# FISH-010
func test_trash_goes_straight_to_the_bucket() -> bool:
	_cast_forced(&"trash_tyre")
	_run_until(FishingController.STATE_STRIKE_WINDOW)
	_controller.attempt_strike()
	check_eq(_controller.get_state(), FishingController.STATE_LANDED, "trash skips the reel")
	check_eq(_count("trash_caught:trash_tyre"), 1, "trash catch signalled")
	check_eq(_count("state:reeling"), 0, "no reel minigame for trash")

	_run_until(FishingController.STATE_IDLE)
	check_eq(_count("resolved:bucket"), 1, "resolved into the bucket")
	check_eq(GameState.get_bucket_quantity(&"trash_tyre"), 1, "tyre is in the bucket")
	check_eq(GameState.get_stat(&"trash_caught"), 1, "trash stat")
	check_eq(GameState.get_stat(&"fish_landed"), 0, "trash is not a landed fish")
	check(not SceneRouter.is_transitioning(), "no Wheel, no duel, no scene change")
	check_eq(GameState.current_fish, &"", "no duel context was created")
	check_eq(read_json(SaveManager.get_save_path())["bucket"]["trash_tyre"], 1, "catch was autosaved")
	return true


# --- Encounter distribution -------------------------------------------------

# FISH-011 (tolerances from GDD 179.2)
func test_encounter_distribution_over_100k_rolls() -> bool:
	var expected: Dictionary = {
		&"catfish_bruiser": 0.2520, &"tilapia_gym_rat": 0.2016, &"gourami_shady": 0.1680,
		&"carp_golden": 0.1176, &"snakehead_sergeant": 0.0756, &"arowana_don": 0.0252,
	}
	var counts: Dictionary = {}
	var trash_total := 0
	var trash_probability := GameData.get_fishing_balance().trash_probability
	RNGService.initialize_session(1800000)
	for _index: int in ROLLS:
		var seed := RNGService.next_encounter_seed()
		var item: StringName
		if RNGService.roll_float(&"trash", seed) < trash_probability:
			trash_total += 1
			item = EncounterRoller.pick_trash(RNGService.roll_float(&"trash_type", seed))
		else:
			item = EncounterRoller.pick_fish(RNGService.roll_float(&"fish", seed))
		counts[item] = int(counts.get(item, 0)) + 1

	check_near(float(trash_total) / ROLLS, 0.16, 0.005, "trash share")
	for fish_id: StringName in expected:
		var tolerance := 0.002 if fish_id == &"arowana_don" else 0.005
		check_near(float(counts.get(fish_id, 0)) / ROLLS, expected[fish_id], tolerance, "%s share" % fish_id)
	var total := 0
	for item: StringName in counts:
		total += int(counts[item])
	check_eq(total, ROLLS, "every roll produced exactly one result")
	return true


func test_trash_subtype_distribution_over_100k_rolls() -> bool:
	var counts: Dictionary = {&"trash_sandal": 0, &"trash_can": 0, &"trash_tyre": 0}
	for index: int in ROLLS:
		var item := EncounterRoller.pick_trash(RNGService.roll_float(&"trash_type", index * 31 + 7))
		counts[item] = int(counts[item]) + 1
	check_near(float(counts[&"trash_sandal"]) / ROLLS, 0.45, 0.0075, "sandal share")
	check_near(float(counts[&"trash_can"]) / ROLLS, 0.40, 0.0075, "can share")
	check_near(float(counts[&"trash_tyre"]) / ROLLS, 0.15, 0.0075, "tyre share")
	return true


func test_encounter_is_reproducible_from_its_seed() -> bool:
	var first := EncounterRoller.roll(918221, 1)
	var second := EncounterRoller.roll(918221, 1)
	check_eq(JSON.stringify(first), JSON.stringify(second), "same seed, same encounter")
	check(JSON.stringify(EncounterRoller.roll(918222, 1)) != JSON.stringify(first), "another seed differs")
	check_eq(EncounterRoller.pick_fish(0.0), &"catfish_bruiser", "lowest roll is the most common fish")
	check_eq(EncounterRoller.pick_fish(0.9999), &"arowana_don", "highest roll is the rarest fish")
	return true


func test_weights_stay_in_the_species_range() -> bool:
	var fish := GameData.get_fish(&"arowana_don")
	var threshold := lerpf(fish.weight_min_kg, fish.weight_max_kg, 0.9)
	for index: int in 200:
		var roll := float(index) / 200.0
		var normal := EncounterRoller.weight(fish, roll, false)
		var big := EncounterRoller.weight(fish, roll, true)
		if not check(normal >= fish.weight_min_kg and normal <= threshold + 0.01, "normal weight %.2f is below the top 10%%" % normal):
			break
		if not check(big >= threshold - 0.01 and big <= fish.weight_max_kg, "BIG ONE weight %.2f is in the top 10%%" % big):
			break
	return true


func test_first_catch_is_always_bruiser_catfish() -> bool:
	GameState.clear_game()
	GameState.new_game()
	for _attempt: int in 6:
		_controller.start_cast()
		check_eq(_controller.get_encounter().get("item_id"), &"catfish_bruiser", "first fish is scripted")
		_controller.cancel_to_idle()
	# Once a fish has been landed, the lake plays by its normal odds.
	GameState.set_tutorial_seen(&"reeling_seen")
	var others := 0
	for _attempt: int in 40:
		_controller.start_cast()
		if _controller.get_encounter().get("item_id") != &"catfish_bruiser":
			others += 1
		_controller.cancel_to_idle()
	check(others > 0, "later casts roll other results")
	return true


# --- Reel -------------------------------------------------------------------

func _reel_for(fish_id: StringName, rod_level: int = 0, line_level: int = 0) -> ReelSimulation:
	var reel := ReelSimulation.new()
	reel.setup(GameData.get_fish(fish_id), rod_level, 777, line_level)
	return reel


func test_marker_speeds() -> bool:
	var reel := _reel_for(&"catfish_bruiser")
	reel.marker = 0.5
	# After the 0.12 s ease-in the marker moves at its full speed.
	for _index: int in 20:
		reel.step(0.01, true)
	check_near(reel.marker_velocity, 0.72, 0.0001, "hold speed")
	for _index: int in 20:
		reel.step(0.01, false)
	check_near(reel.marker_velocity, -0.58, 0.0001, "release speed")

	reel.marker = 0.999
	reel.marker_velocity = 0.72
	for _index: int in 30:
		reel.step(0.01, true)
	check_eq(reel.marker, 1.0, "marker stops at the top")
	return true


func test_landing_and_stress_rates() -> bool:
	var balance := GameData.get_fishing_balance()
	var reel := _reel_for(&"tilapia_gym_rat")

	# Inside the zone and holding: landing +18/s, stress NEVER drops and rises passively (+3.5/s).
	reel.marker = reel.zone_center
	reel.marker_velocity = 0.0
	reel.stress = 50.0
	reel.landing = 10.0
	reel.step(0.1, true)
	check_near(reel.landing, 11.8, 0.001, "landing gain inside the zone")
	check_near(reel.stress, 50.0 + balance.stress_passive_per_sec * 0.1, 0.001, "stress accumulates passively inside the zone and never decreases")

	# Outside the zone and holding: landing -3/s, stress surges (passive + fish_stress * outside_scale).
	reel = _reel_for(&"tilapia_gym_rat")
	reel.zone_center = 0.2
	reel.marker = 0.95
	reel.stress = 50.0
	reel.landing = 10.0
	reel.step(0.1, true)
	check_near(reel.landing, 9.7, 0.001, "landing loss outside the zone")
	check_near(reel.stress, 50.0 + (balance.stress_passive_per_sec + 35.0 * balance.stress_outside_scale) * 0.1, 0.001, "stress surges outside the zone")

	# Outside the zone and released: landing holds, stress STILL builds passively so player cannot stall.
	reel = _reel_for(&"tilapia_gym_rat")
	reel.zone_center = 0.8
	reel.marker = 0.05
	reel.stress = 50.0
	reel.landing = 10.0
	reel.step(0.1, false)
	check_near(reel.landing, 10.0, 0.001, "landing unchanged while released")
	check_near(reel.stress, 50.0 + balance.stress_passive_per_sec * 0.1, 0.001, "stress builds slowly even when not pulling")

	# Stronger Braided Fishing Line slows down both passive and out-of-zone stress accumulation.
	var lv0 := _reel_for(&"tilapia_gym_rat", 0, 0)
	var lv3 := _reel_for(&"tilapia_gym_rat", 0, 3)
	lv0.zone_center = 0.2
	lv0.marker = 0.95
	lv3.zone_center = 0.2
	lv3.marker = 0.95
	lv0.step(0.5, true)
	lv3.step(0.5, true)
	check_near(lv3.stress, lv0.stress * UpgradeEffects.line_stress_multiplier(3), 0.001, "Lv3 line cuts stress gain to 52%")
	check(lv3.stress < lv0.stress, "upgraded line fills stress bar slower")

	# Never pulling eventually fills stress and breaks the line.
	var idle_reel := _reel_for(&"catfish_bruiser", 0, 0)
	var outcome := ReelSimulation.RESULT_NONE
	for _step: int in 400:
		outcome = idle_reel.step(0.1, false)
		if outcome != ReelSimulation.RESULT_NONE:
			break
	check_eq(outcome, ReelSimulation.RESULT_LINE_BREAK, "doing nothing eventually breaks the line")

	reel.landing = 0.0
	reel.zone_center = 0.2
	reel.marker = 0.95
	reel.step(0.1, true)
	check_eq(reel.landing, 0.0, "landing never goes below zero")
	return true


func test_cast_requires_cast_button_not_screen_tap() -> bool:
	var scene := (load("res://scenes/fishing/fishing.tscn") as PackedScene).instantiate()
	tree.root.add_child(scene)
	await wait_frames(4)
	var controller := scene.get_node("FishingController") as FishingController
	var action_btn := scene.get_node("FishingCanvas/SafeRoot/ContextActionButton") as GameButton
	check_eq(controller.get_state(), FishingController.STATE_IDLE, "starts idle")

	# Tapping/clicking empty screen space must NOT cast.
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = Vector2(20.0, 200.0)
	click.pressed = true
	Input.parse_input_event(click)
	await wait_frames(3)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.position = Vector2(20.0, 200.0)
	release.pressed = false
	Input.parse_input_event(release)
	await wait_frames(3)
	check_eq(controller.get_state(), FishingController.STATE_IDLE, "clicking empty screen does not start casting")

	# Pressing the Cast button DOES start casting.
	action_btn.button_down.emit()
	await wait_frames(2)
	action_btn.button_up.emit()
	await wait_frames(2)
	check_eq(controller.get_state(), FishingController.STATE_CASTING, "pressing Cast button starts casting")

	# Holding empty screen during reeling must NOT pull the line.
	controller._set_state(FishingController.STATE_REELING)
	controller._reel.setup(GameData.get_fish(&"catfish_bruiser"), 0, 5)
	var pointer_hold := InputEventMouseButton.new()
	pointer_hold.button_index = MOUSE_BUTTON_LEFT
	pointer_hold.position = Vector2(20.0, 200.0)
	pointer_hold.pressed = true
	Input.parse_input_event(pointer_hold)
	await wait_frames(2)
	check_eq(InputManager.get_direct_action_strength(&"fish_reel"), 0.0, "holding empty screen does not engage fish_reel")
	var pointer_up := InputEventMouseButton.new()
	pointer_up.button_index = MOUSE_BUTTON_LEFT
	pointer_up.position = Vector2(20.0, 200.0)
	pointer_up.pressed = false
	Input.parse_input_event(pointer_up)
	await wait_frames(2)

	# Holding the Reel button DOES engage fish_reel.
	action_btn.button_down.emit()
	await wait_frames(2)
	check_eq(InputManager.get_direct_action_strength(&"fish_reel"), 1.0, "holding the Reel button engages fish_reel")
	action_btn.button_up.emit()
	await wait_frames(2)
	check_eq(InputManager.get_direct_action_strength(&"fish_reel"), 0.0, "releasing the Reel button releases fish_reel")
	scene.queue_free()
	await wait_frames(2)
	return true



# FISH-016
func test_carbon_rod_widens_the_zone_up_to_the_clamp() -> bool:
	var catfish := GameData.get_fish(&"catfish_bruiser")
	var arowana := GameData.get_fish(&"arowana_don")
	check_near(ReelSimulation.half_width_for(catfish, 0), 0.175, 0.0001, "catfish Lv0")
	check_near(ReelSimulation.half_width_for(catfish, 1), 0.210, 0.0001, "catfish Lv1")
	check_near(ReelSimulation.half_width_for(catfish, 2), 0.245, 0.0001, "catfish Lv2 reaches the clamp")
	check_near(ReelSimulation.half_width_for(catfish, 3), 0.245, 0.0001, "catfish Lv3 stays clamped")
	check_near(ReelSimulation.half_width_for(arowana, 0), 0.110, 0.0001, "arowana Lv0")
	check_near(ReelSimulation.half_width_for(arowana, 3), 0.215, 0.0001, "arowana Lv3")
	for fish: FishData in GameData.get_all_fish():
		for level: int in 4:
			check(ReelSimulation.half_width_for(fish, level) <= 0.245, "%s Lv%d is within the clamp" % [fish.id, level])
	return true


func test_zone_glides_within_the_fish_speed() -> bool:
	for fish: FishData in GameData.get_all_fish():
		var reel := _reel_for(fish.id)
		var fastest := 0.0
		var in_bounds := true
		var previous := reel.zone_center
		for _index: int in 2000:
			reel.step(0.01, false)
			fastest = maxf(fastest, absf(reel.zone_center - previous) / 0.01)
			previous = reel.zone_center
			in_bounds = in_bounds and reel.zone_center >= reel.zone_half_width - 0.0001 and reel.zone_center <= 1.0 - reel.zone_half_width + 0.0001
		check(fastest <= fish.reel_move_speed + 0.0001, "%s zone never exceeds %.2f/s (peak %.3f)" % [fish.id, fish.reel_move_speed, fastest])
		check(fastest > fish.reel_move_speed * 0.5, "%s zone really moves" % fish.id)
		check(in_bounds, "%s zone stays on the track" % fish.id)
	return true


func test_reel_is_deterministic() -> bool:
	var a := _reel_for(&"snakehead_sergeant")
	var b := _reel_for(&"snakehead_sergeant")
	for index: int in 600:
		var held := index % 40 < 22
		a.step(0.016, held)
		b.step(0.016, held)
	check_eq(a.zone_center, b.zone_center, "same seed and input give the same zone path")
	check_eq(a.landing, b.landing, "and the same landing progress")
	check_eq(a.stress, b.stress, "and the same stress")
	return true


func test_stress_bands() -> bool:
	var reel := _reel_for(&"catfish_bruiser")
	for case: Array in [[0.0, 0], [39.9, 0], [40.0, 1], [69.9, 1], [70.0, 2], [89.9, 2], [90.0, 3], [100.0, 3]]:
		reel.stress = case[0]
		check_eq(reel.get_stress_band(), case[1], "stress %.1f is band %d" % [case[0], case[1]])
	return true


# FISH-012
func test_line_breaks_at_full_stress() -> bool:
	_cast_forced(&"snakehead_sergeant")
	_run_until(FishingController.STATE_STRIKE_WINDOW)
	_controller.attempt_strike()
	check_eq(_controller.get_state(), FishingController.STATE_REELING, "a successful strike starts the reel")
	check_eq(GameState.get_stat(&"successful_strikes"), 1, "successful strike counted")

	var reel := _controller.get_reel()
	reel.zone_center = 0.2
	reel.marker = 0.95
	reel.stress = 99.5
	_controller.set_reel_held(true)
	_controller.advance(STEP)
	check_eq(_controller.get_state(), FishingController.STATE_ESCAPED, "line break ends the reel")
	check_eq(_count("failed:line_break"), 1, "line break reported once")
	check_eq(GameState.get_stat(&"lines_broken"), 1, "line break counted")
	check_eq(GameState.get_stat(&"fish_landed"), 0, "no fish landed")
	check_eq(GameState.get_bucket_total_count(), 0, "bucket untouched")

	_run_until(FishingController.STATE_IDLE)
	check_eq(_controller.get_state(), FishingController.STATE_IDLE, "player returns to fishing")
	return true


# FISH-013
func test_fish_lands_exactly_once() -> bool:
	_cast_forced(&"gourami_shady")
	_run_until(FishingController.STATE_STRIKE_WINDOW)
	_controller.attempt_strike()
	var reel := _controller.get_reel()
	reel.marker = reel.zone_center
	reel.marker_velocity = 0.0
	reel.landing = 99.9
	_controller.set_reel_held(true)
	_controller.advance(STEP)
	check_eq(_controller.get_state(), FishingController.STATE_LANDED, "landing reaches 100")
	check_eq(_count("fish_landed:gourami_shady"), 1, "fish_landed emitted once")
	check_eq(GameState.get_stat(&"fish_landed"), 1, "landed stat")
	check_eq(GameState.get_fish_book_entry(&"gourami_shady")["encounters"], 1, "encounter recorded")
	check(not GameState.is_fish_discovered(&"gourami_shady"), "landing alone does not discover the fish")

	_run_until(FishingController.STATE_IDLE, 10.0)
	_controller.advance(1.0)
	check_eq(_count("fish_landed:gourami_shady"), 1, "still emitted only once")
	check_eq(GameState.get_stat(&"fish_landed"), 1, "still counted only once")
	if SceneRouter.has_scene(SceneRouter.SCENE_WHEEL) or _has_any_duel():
		check_eq(_count("resolved:duel"), 1, "the fish is routed to its duel")
	else:
		check_eq(_count("resolved:bucket_no_duel"), 1, "without duel scenes the fish goes to the bucket")
		check_eq(GameState.get_bucket_quantity(&"gourami_shady"), 1, "exactly one fish in the bucket")
	return true


func _has_any_duel() -> bool:
	for duel_id: StringName in ContentIds.DUEL_IDS:
		if SceneRouter.has_scene(duel_id):
			return true
	return false


# --- Whole flow -------------------------------------------------------------

func test_cancel_returns_to_idle_without_penalty() -> bool:
	_cast_forced(&"carp_golden")
	_run_until(FishingController.STATE_WAITING)
	_controller.cancel_to_idle()
	check_eq(_controller.get_state(), FishingController.STATE_IDLE, "cancelled to idle")
	check(_controller.get_encounter().is_empty(), "encounter dropped")
	check_eq(GameState.get_stat(&"failed_strikes"), 0, "no failure recorded")
	_controller.attempt_strike()
	_controller.set_reel_held(true)
	_controller.advance(1.0)
	check_eq(_controller.get_state(), FishingController.STATE_IDLE, "idle ignores strike and reel input")
	return true


func test_play_time_accumulates_at_the_lake() -> bool:
	for _index: int in 50:
		_controller.advance(STEP)
	check_near(float(GameState.get_stat(&"play_time_sec")), 1.0, 0.001, "idle time at the lake counts")
	_cast_forced(&"catfish_bruiser")
	for _index: int in 50:
		_controller.advance(STEP)
	check_near(float(GameState.get_stat(&"play_time_sec")), 2.0, 0.001, "so does time spent fishing")
	# A long hitch is still one capped step.
	_controller.advance(60.0)
	check_near(float(GameState.get_stat(&"play_time_sec")), 2.1, 0.001, "a slow frame adds at most one step")
	return true


func test_full_loop_with_a_simple_player() -> bool:
	# A player who holds while the marker is below the zone centre lands a
	# Bruiser Catfish, which is the intended early-game experience.
	_cast_forced(&"catfish_bruiser")
	_run_until(FishingController.STATE_STRIKE_WINDOW)
	_controller.attempt_strike()
	var elapsed := 0.0
	while _controller.get_state() == FishingController.STATE_REELING and elapsed < 40.0:
		var reel := _controller.get_reel()
		_controller.set_reel_held(reel.marker < reel.zone_center)
		_controller.advance(STEP)
		elapsed += STEP
	check_eq(_controller.get_state(), FishingController.STATE_LANDED, "the catfish is landed")
	check(elapsed > 5.5 and elapsed < 20.0, "landing took %.1f s (at least 100/18 s of reeling)" % elapsed)
	check_eq(_events.find("state:casting") < _events.find("state:waiting"), true, "casting before waiting")
	check_eq(_events.find("state:strike_window") < _events.find("state:reeling"), true, "strike before reeling")
	check_eq(_events.find("state:reeling") < _events.find("state:landed"), true, "reeling before landing")
	return true


# --- Small happenings (revision 6.12) ------------------------------------------

func _happenings(location_id: StringName, seed: int = 7) -> FishingEvents:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	return FishingEvents.new(location_id, rng)


## Only quiet fishing counts: the first one comes 3-6 s in, the next ones
## 8-16 s after the last one ended so happenings show while waiting for a bite.
func test_happenings_come_often_and_only_when_quiet() -> bool:
	var events := _happenings(&"cempaka")
	var first := events.get_quiet_left()
	check(first >= FishingEvents.FIRST_GAP_SEC.x and first <= FishingEvents.FIRST_GAP_SEC.y, "the first comes %.1f s in" % first)
	check_eq(events.advance(first + 5.0, false, false), &"", "nothing while it is not quiet")
	check_near(events.get_quiet_left(), first, 0.001, "and the wait does not run down")
	var started := events.advance(first + 0.1, true, false)
	check(started != &"", "one starts once the quiet has lasted")
	check_eq(events.advance(60.0, true, false), &"", "only one at a time")
	events.finish()
	var gap := events.get_quiet_left()
	check(gap >= FishingEvents.GAP_SEC.x and gap <= FishingEvents.GAP_SEC.y, "the next is %.1f s away" % gap)

	# Ten minutes of quiet fishing, each happening about 8 s long.
	var count := 0
	var clock := 0.0
	events = _happenings(&"cempaka", 11)
	while clock < 600.0:
		clock += 0.5
		if events.advance(0.5, true, true) != &"":
			count += 1
			clock += 8.0
			events.finish()
	check(count >= 24 and count <= 42, "%d happenings in ten minutes" % count)
	return true


## Never the same one twice running; the rare ones keep others between them;
## each spot only gets what fits it.
func test_happenings_vary_and_fit_the_spot() -> bool:
	for location_id: StringName in ContentIds.LOCATION_IDS:
		var events := _happenings(location_id, location_id.hash())
		var seen: Dictionary = {}
		for round: int in 400:
			var next := events.advance(100.0, true, round % 2 == 0)
			if next == &"":
				continue
			seen[next] = true
			var spots: Array = FishingEvents.EVENTS[next]["spots"]
			check(spots.is_empty() or spots.has(location_id), "%s fits %s" % [next, location_id])
			if next == FishingEvents.DRAGONFLY:
				check(round % 2 == 0, "the dragonfly only comes to a float in the water")
			var history := events.get_history()
			var spacing := int(FishingEvents.EVENTS[next]["spacing"])
			var before := history.slice(maxi(history.size() - 1 - spacing, 0), history.size() - 1)
			check(not before.has(next), "%s keeps %d others between (%s)" % [next, spacing, before])
			events.finish()
		var expected := 0
		for event_id: StringName in FishingEvents.EVENTS:
			var spots: Array = FishingEvents.EVENTS[event_id]["spots"]
			if spots.is_empty() or spots.has(location_id):
				expected += 1
		check_eq(seen.size(), expected, "%s gets every happening that fits it" % location_id)
	var mawar_candidates := _happenings(&"mawar").candidates(true)
	check(mawar_candidates.size() == 9, "Dermaga Mawar has its own 9 ocean/pier happenings (%d)" % mawar_candidates.size())
	for event_id: StringName in mawar_candidates:
		check(FishingEvents.is_pier_event(event_id), "Dermaga Mawar only rolls pier-exclusive events (%s)" % event_id)
	for forbidden: StringName in [FishingEvents.FROG, FishingEvents.DRAGONFLY, FishingEvents.DUCKS, FishingEvents.MOTOR,
			FishingEvents.KITES, FishingEvents.COLLECTOR, FishingEvents.CAT, FishingEvents.SANDAL, FishingEvents.BOTTLE,
			FishingEvents.FAMILY, FishingEvents.DRIZZLE, FishingEvents.FISH_JUMP, FishingEvents.BIRD, FishingEvents.HECKLE]:
		check(not mawar_candidates.has(forbidden), "Dermaga Mawar never rolls inland event %s" % forbidden)
	for land_spot: StringName in FishingEvents.LAND_SPOTS:
		for candidate: StringName in _happenings(land_spot).candidates(true):
			check(not FishingEvents.is_pier_event(candidate), "%s never rolls pier-only event %s" % [land_spot, candidate])
	check(FishingEvents.is_sea(&"mawar") and FishingEvents.is_sea(&"anggrek") and not FishingEvents.is_sea(&"cempaka"), "gulls by the sea, kingfishers inland")
	return true


## Every line a happening can show exists in English and Indonesian.
func test_happening_lines_exist_in_both_languages() -> bool:
	var keys: Array[String] = ["fishing.event.tap", "fishing.event.frog.croak", "fishing.event.bottle.spotted",
		"fishing.event.bottle.missed", "fishing.event.bottle.title", "fishing.event.bottle.cash", "fishing.event.family.title",
		"speaker.neighbour", "speaker.kids", "speaker.frog",
		"speaker.fisherman", "speaker.crab", "speaker.gull",
		"fishing.event.pier_crab.snap", "fishing.event.pier_gull.squawk",
		"fishing.event.pier_buoy.spotted", "fishing.event.pier_buoy.missed",
		"fishing.event.pier_buoy.title", "fishing.event.pier_buoy.cash",
		"debug.section.pier_events"]
	for event_id: StringName in FishingEvents.EVENTS:
		keys.append("debug.event.%s" % event_id)
	for pool: StringName in FishingEventDirector.DARTO_LINES:
		for line: int in int(FishingEventDirector.DARTO_LINES[pool]):
			keys.append("fishing.event.%s.%d" % [pool, line + 1])
	for kind: String in ["motor", "kites", "pier_boat"]:
		for line: int in FishingEventDirector.EXCHANGES:
			keys.append("fishing.event.%s.%d.them" % [kind, line + 1])
			keys.append("fishing.event.%s.%d.darto" % [kind, line + 1])
	for line: int in FishingEventDirector.HECKLES:
		keys.append("fishing.event.heckle.%d.them" % (line + 1))
		keys.append("fishing.event.heckle.%d.darto" % (line + 1))
	for prank: int in FishingEventDirector.PIER_SHARK_PRANKS:
		keys.append("fishing.event.pier_shark_fin.panic.%d" % (prank + 1))
		keys.append("fishing.event.pier_shark_fin.prank.%d.them" % (prank + 1))
		keys.append("fishing.event.pier_shark_fin.prank.%d.darto" % (prank + 1))
	var visits: Array[String] = ["free"]
	for visit: int in FishingEventDirector.COLLECTOR_VISITS:
		visits.append(str(visit + 1))
	for visit: int in FishingEventDirector.COLLECTOR_OVERDUE_VISITS:
		visits.append("overdue.%d" % (visit + 1))
	for visit: String in visits:
		for part: String in ["them", "darto", "them2"]:
			keys.append("fishing.event.collector.%s.%s" % [visit, part])
	var pier_visits: Array[String] = ["free"]
	for visit: int in FishingEventDirector.PIER_COLLECTOR_VISITS:
		pier_visits.append(str(visit + 1))
	for visit: int in FishingEventDirector.PIER_COLLECTOR_OVERDUE_VISITS:
		pier_visits.append("overdue.%d" % (visit + 1))
	for visit: String in pier_visits:
		for part: String in ["them", "darto", "them2"]:
			keys.append("fishing.event.pier_collector.%s.%s" % [visit, part])
	for kind: String in ["empty", "full"]:
		for line: int in FishingEventDirector.CAT_LINES:
			keys.append("fishing.event.cat.%s.%d" % [kind, line + 1])
		for line: int in FishingEventDirector.PIER_CRAB_LINES:
			keys.append("fishing.event.pier_crab.%s.%d" % [kind, line + 1])
	keys.append_array(["fishing.event.cat.meow", "fishing.event.ducks.quack", "fishing.event.ducks.late",
		"speaker.collector", "speaker.duck", "speaker.cat"])
	for note: int in FishingEventDirector.BOTTLE_NOTES:
		keys.append("fishing.event.bottle.note.%d" % (note + 1))
	for note: int in FishingEventDirector.PIER_BUOY_NOTES:
		keys.append("fishing.event.pier_buoy.note.%d" % (note + 1))
	for stage: StringName in FishingEventDirector.FAMILY:
		var senders: Array = FishingEventDirector.FAMILY[stage]
		for index: int in senders.size():
			keys.append("fishing.event.family.%s.%d" % [stage, index + 1])
			keys.append("speaker.%s" % senders[index])
	var english := TextDb.get_table(TextDb.ENGLISH)
	var indonesian := TextDb.get_table(TextDb.INDONESIAN)
	var missing := PackedStringArray()
	for key: String in keys:
		if not english.has(key) or not indonesian.has(key):
			missing.append(key)
	check_empty(missing, "every happening line is in both tables")
	check(TextDb.tf(&"fishing.event.bottle.cash", {"amount": "Rp 1.000"}).contains("Rp 1.000"), "the bottle names its money")
	check(TextDb.tf(&"fishing.event.pier_buoy.cash", {"amount": "Rp 2.000"}).contains("Rp 2.000"), "the sea buoy names its money")
	return true


func test_overdue_debt_slows_bites_and_increases_collector_visits() -> bool:
	var normal_wait := EncounterRoller.wait_time(0.5, 0, null, 1.0)
	var overdue_wait := EncounterRoller.wait_time(0.5, 0, null, ContentIds.DEBT_HARASS_WAIT_MULTIPLIER)
	check_near(overdue_wait, normal_wait * ContentIds.DEBT_HARASS_WAIT_MULTIPLIER, 0.001, "overdue debt slows bite wait by 1.45x")

	var calm_events := _happenings(&"cempaka", 77)
	var overdue_events := _happenings(&"cempaka", 77)
	overdue_events.overdue = true
	var calm_visits := 0
	var overdue_visits := 0
	for _i: int in 250:
		if calm_events.advance(100.0, true, true) == FishingEvents.COLLECTOR:
			calm_visits += 1
		calm_events.finish()
		if overdue_events.advance(100.0, true, true) == FishingEvents.COLLECTOR:
			overdue_visits += 1
		overdue_events.finish()
	check(overdue_visits > calm_visits * 2, "overdue collector visits much more often (%d vs %d)" % [overdue_visits, calm_visits])

	# On Dermaga Mawar, overdue debt boosts the speedboat collector (never the land NMAX).
	var calm_pier := _happenings(&"mawar", 77)
	var overdue_pier := _happenings(&"mawar", 77)
	overdue_pier.overdue = true
	var calm_pier_visits := 0
	var overdue_pier_visits := 0
	for _i: int in 250:
		var calm_pick := calm_pier.advance(100.0, true, true)
		check(calm_pick != FishingEvents.COLLECTOR, "land collector never rolls on Dermaga Mawar")
		if calm_pick == FishingEvents.PIER_COLLECTOR:
			calm_pier_visits += 1
		calm_pier.finish()
		var overdue_pick := overdue_pier.advance(100.0, true, true)
		check(overdue_pick != FishingEvents.COLLECTOR, "overdue land collector never rolls on Dermaga Mawar")
		if overdue_pick == FishingEvents.PIER_COLLECTOR:
			overdue_pier_visits += 1
		overdue_pier.finish()
	check(overdue_pier_visits > calm_pier_visits * 2, "overdue speedboat collector visits Dermaga Mawar much more often (%d vs %d)" % [overdue_pier_visits, calm_pier_visits])

	var original_size := tree.root.size
	tree.root.size = Vector2i(720, 1280)
	var scene: Node = (load("res://scenes/fishing/fishing.tscn") as PackedScene).instantiate()
	tree.root.add_child(scene)
	await wait_frames(4)
	var hud := scene.get_node("FishingCanvas") as FishingHud
	var cash_rect := (scene.get_node("FishingCanvas/SafeRoot/TopBar/CashWidget") as Control).get_global_rect()
	var bucket_rect := (scene.get_node("FishingCanvas/SafeRoot/TopBar/BucketWidget") as Control).get_global_rect()
	var debt_rect := hud.get_debt_widget().get_global_rect()
	var pause_rect := (scene.get_node("FishingCanvas/SafeRoot/PauseButton") as Control).get_global_rect()
	check(hud.get_debt_widget().visible, "debt chip shows while debt remains")
	check(absf(bucket_rect.position.y - cash_rect.position.y) <= 8.0, "bucket chip shares top row with cash (%.1f vs %.1f)" % [bucket_rect.position.y, cash_rect.position.y])
	check(absf(bucket_rect.get_center().y - pause_rect.get_center().y) <= 12.0, "bucket chip aligns with pause button")
	check(debt_rect.size.y < cash_rect.size.y - 6.0, "debt chip is compact (%.1f < %.1f)" % [debt_rect.size.y, cash_rect.size.y])
	check(not hud.get_debt_text().begins_with("! "), "calm debt chip has no warning prefix")
	var popover := hud.get_info_popover()
	check(popover != null and not popover.visible, "info popover starts hidden")
	hud.toggle_cash_info()
	await wait_frames(2)
	check(popover.visible and popover.get_title_text() == TextDb.t(&"hud.info.cash.title"), "tapping cash shows cash floating info")
	check(popover.get_global_rect().position.y >= cash_rect.end.y - 1.0, "cash info sits under the cash chip")
	hud.toggle_debt_info()
	await wait_frames(2)
	check(popover.visible and popover.get_title_text() == TextDb.t(&"hud.info.debt.title"), "tapping debt switches to debt floating info")
	hud.toggle_debt_info()
	check(not popover.visible, "tapping debt again hides the floating info")
	GameState.record_unpaid_sale()
	GameState.record_unpaid_sale()
	await wait_frames(1)
	check(hud.get_debt_text().begins_with("! "), "overdue debt chip shows warning prefix")
	hud.toggle_debt_info()
	check(popover.visible and popover.get_title_text() == TextDb.t(&"hud.info.debt_overdue.title"), "overdue debt info warns about the collector")
	GameState.debug_set_debt_remaining(0)
	await wait_frames(1)
	check(not hud.get_debt_widget().visible, "debt chip hides once debt is cleared")
	check(not popover.visible, "debt info hides once debt is cleared")
	scene.queue_free()
	tree.root.size = original_size
	await wait_frames(2)
	return true


func test_reeling_shakes_button_screen_and_camera_and_resets_cleanly() -> bool:
	var scene: Node = (load("res://scenes/fishing/fishing.tscn") as PackedScene).instantiate()
	tree.root.add_child(scene)
	await wait_frames(4)
	var hud := scene.get_node("FishingCanvas") as FishingHud
	var world := scene.get_node("World") as FishingWorld
	var camera := world.get_camera() as DioramaCamera
	var button := scene.get_node("FishingCanvas/SafeRoot/ContextActionButton") as GameButton
	var market_btn := scene.get_node("FishingCanvas/SafeRoot/MarketButton") as GameButton
	var pause_btn := scene.get_node("FishingCanvas/SafeRoot/PauseButton") as GameButton
	var cash_chip := scene.get_node("FishingCanvas/SafeRoot/TopBar/CashWidget") as Control
	var btn_home := button.position
	var market_home := market_btn.position
	var pause_home := pause_btn.position
	var cam_home := camera.global_position

	var reel := ReelSimulation.new()
	reel.setup(GameData.get_fish(&"catfish_bruiser"), 0, 7)
	GameState.set_setting(&"hud_shake", "on")
	GameState.set_setting(&"reduced_motion", false)
	hud.set_state(FishingController.STATE_REELING)
	world.show_strike(false)

	# Low stress while pulling: screen, every UI button/chip, and camera all shake visibly.
	reel.stress = 10.0
	var low_screen := 0.0
	var low_btn := 0.0
	var low_rot := 0.0
	var low_mkt := 0.0
	var low_pause := 0.0
	var low_chip_rot := 0.0
	var low_cam := 0.0
	for _i: int in 35:
		world.update_reel(reel, true)
		world._process(0.016)
		hud.update_reel(reel, true, 0.016)
		low_screen = maxf(low_screen, hud.offset.length())
		low_btn = maxf(low_btn, (button.position - btn_home).length())
		low_rot = maxf(low_rot, absf(button.rotation))
		low_mkt = maxf(low_mkt, (market_btn.position - market_home).length())
		low_pause = maxf(low_pause, (pause_btn.position - pause_home).length())
		low_chip_rot = maxf(low_chip_rot, absf(cash_chip.rotation))
		low_cam = maxf(low_cam, (camera.global_position - cam_home).length())

	# High stress near line break: every shake escalates dramatically.
	reel.stress = 94.0
	var high_screen := 0.0
	var high_btn := 0.0
	var high_rot := 0.0
	var high_mkt := 0.0
	var high_pause := 0.0
	var high_chip_rot := 0.0
	var high_cam := 0.0
	for _i: int in 35:
		world.update_reel(reel, true)
		world._process(0.016)
		hud.update_reel(reel, true, 0.016)
		high_screen = maxf(high_screen, hud.offset.length())
		high_btn = maxf(high_btn, (button.position - btn_home).length())
		high_rot = maxf(high_rot, absf(button.rotation))
		high_mkt = maxf(high_mkt, (market_btn.position - market_home).length())
		high_pause = maxf(high_pause, (pause_btn.position - pause_home).length())
		high_chip_rot = maxf(high_chip_rot, absf(cash_chip.rotation))
		high_cam = maxf(high_cam, (camera.global_position - cam_home).length())

	check(low_screen > 0.15 and high_screen > low_screen * 2.5 and high_screen < 2.2, "whole HUD screen vibrates gently and escalates (%.1f -> %.1f px)" % [low_screen, high_screen])
	check(low_btn > 0.3 and high_btn > low_btn * 2.5 and high_btn < 3.5, "REEL button vibrates gently and escalates (%.1f -> %.1f px)" % [low_btn, high_btn])
	check(low_rot > 0.001 and high_rot > low_rot * 2.0 and high_rot < 0.015, "REEL button micro-tilts gently near break")
	check(low_mkt > 0.2 and high_mkt > low_mkt * 2.5 and high_mkt < 2.8, "Market button vibrates gently and escalates (%.1f -> %.1f px)" % [low_mkt, high_mkt])
	check(low_pause > 0.2 and high_pause > low_pause * 2.5 and high_pause < 2.6, "Pause button vibrates gently and escalates (%.1f -> %.1f px)" % [low_pause, high_pause])
	check(low_chip_rot > 0.001 and high_chip_rot > low_chip_rot * 2.0 and high_chip_rot < 0.015, "Top-bar UI chips vibrate gently near break")
	check(low_cam > 0.0025 and high_cam > low_cam * 3.0 and high_cam < 0.065, "3D camera vibrates gently and escalates (%.3f -> %.3f m)" % [low_cam, high_cam])
	check_eq(button.modulate, Color.WHITE, "REEL button stays natural color without red flashing")
	check(hud.get_node_or_null("TensionFrame") == null, "no red flashing TensionFrame overlay")

	# OFF removes all shake cleanly.
	GameState.set_setting(&"hud_shake", "off")
	world.update_reel(reel, true)
	world._process(0.016)
	hud.update_reel(reel, true, 0.016)
	check_eq(hud.offset.length(), 0.0, "OFF stops screen HUD shake")
	check((button.position - btn_home).length() < 0.01 and absf(button.rotation) < 0.001, "OFF stops REEL button shake")
	check((market_btn.position - market_home).length() < 0.01 and absf(market_btn.rotation) < 0.001, "OFF stops Market button shake")
	check((pause_btn.position - pause_home).length() < 0.01 and absf(pause_btn.rotation) < 0.001, "OFF stops Pause button shake")
	check(absf(cash_chip.rotation) < 0.001, "OFF stops top-bar chip wobble")
	check((camera.global_position - cam_home).length() < 0.001, "OFF stops 3D camera shake")

	# Leaving reeling resets every shake and visual state cleanly.
	GameState.set_setting(&"hud_shake", "on")
	hud.update_reel(reel, true, 0.016)
	hud.set_state(FishingController.STATE_IDLE)
	world.show_escape(FishingController.REASON_LINE_BREAK)
	check_eq(hud.offset.length(), 0.0, "leaving reeling resets screen HUD offset")
	check((button.position - btn_home).length() < 0.01 and absf(button.rotation) < 0.001, "leaving reeling resets REEL button transform")
	check((market_btn.position - market_home).length() < 0.01 and absf(market_btn.rotation) < 0.001, "leaving reeling resets Market button transform")
	check((pause_btn.position - pause_home).length() < 0.01 and absf(pause_btn.rotation) < 0.001, "leaving reeling resets Pause button transform")
	check(absf(cash_chip.rotation) < 0.001, "leaving reeling resets top-bar chip rotation")
	check((camera.global_position - cam_home).length() < 0.001, "leaving reeling resets 3D camera")

	scene.queue_free()
	await wait_frames(2)
	return true



func test_kite_kids_step_their_legs_and_swing_arms() -> bool:
	for prop_name: String in ["prop_event_kid_a", "prop_event_kid_b"]:
		var kid := (load("res://generated/scenes/props/%s.tscn" % prop_name) as PackedScene).instantiate() as Node3D
		check(kid.has_node("LegL") and kid.has_node("LegR"), "%s has separate pivoting LegL and LegR" % prop_name)
		check(kid.has_node("ArmL") and kid.has_node("Arm"), "%s has pivoting ArmL and Arm" % prop_name)
		kid.free()

	var scene: Node = (load("res://scenes/fishing/fishing.tscn") as PackedScene).instantiate()
	tree.root.add_child(scene)
	await wait_frames(4)
	var director: FishingEventDirector = scene.get_event_director()
	var stage := director.get_node_or_null("Stage") as FishingEventStage
	if stage == null:
		for child: Node in scene.get_node("World").get_children():
			if child is FishingEventStage:
				stage = child as FishingEventStage
				break
	check(stage != null, "FishingEventStage is mounted")
	if stage != null:
		stage.kites()
		var kids: Array[Node3D] = []
		for child: Node in stage.get_children():
			if child is Node3D and child.has_node("LegL") and child.has_node("LegR"):
				kids.append(child as Node3D)
		check_eq(kids.size(), 2, "kites event spawns two stepping kids")
		var min_leg := 0.0
		var max_leg := 0.0
		var opposite_ok := true
		var upright_ok := true
		for _step: int in 90:
			stage._process(0.05)
			for kid: Node3D in kids:
				if kid.global_transform.basis.y.normalized().y < 0.98:
					upright_ok = false
				var ll := (kid.get_node("LegL") as Node3D).rotation.z
				var lr := (kid.get_node("LegR") as Node3D).rotation.z
				min_leg = minf(min_leg, ll)
				max_leg = maxf(max_leg, ll)
				if absf(ll + lr) > 0.001:
					opposite_ok = false
		check(upright_ok, "kids stay cleanly upright every frame (no accumulating tumble/spin)")
		check(max_leg > 0.5 and min_leg < -0.5, "kids take full forward and backward leg strides (%.2f .. %.2f rad)" % [min_leg, max_leg])
		check(opposite_ok, "left and right legs swing cleanly in opposite phase")
		stage.clear()
		stage.collector(4.0)
		var nmax := stage.get_node_or_null("PropEventNmax") as Node3D
		check(nmax != null, "collector rides the white NMAX maxi-scooter prop")
		if nmax != null:
			var has_label := false
			for descendant: Node in nmax.get_children():
				if descendant is Label3D:
					has_label = true
			check(not has_label, "collector's NMAX has no floating text label")
	scene.queue_free()
	await wait_frames(2)
	return true


func test_reel_hud_clears_thumb_row_with_all_estuary_chips() -> bool:
	var prev_lang := TextDb.get_language()
	TextDb.set_language(TextDb.INDONESIAN)
	GameState.debug_open_location(&"anggrek")
	GameState.debug_set_unpaid_sales(ContentIds.DEBT_FEE_AFTER_SALES)

	var scene: Node = (load("res://scenes/fishing/fishing.tscn") as PackedScene).instantiate()
	tree.root.add_child(scene)
	await wait_frames(4)

	var hud := scene.get_node("FishingCanvas") as FishingHud
	var safe_root := hud.get_node("SafeRoot") as Control
	var reel_hud := hud.get_node("SafeRoot/ReelHUD") as ReelHud
	var action_btn := hud.get_node("SafeRoot/ContextActionButton") as Control
	var pause_btn := hud.get_node("SafeRoot/PauseButton") as Control
	var landing_bar := reel_hud.get_node("LandingProgress") as Control

	hud.set_location(&"anggrek", true)
	hud.set_tide(true, false)
	hud.set_state(FishingController.STATE_REELING)

	safe_root.set_anchors_preset(Control.PRESET_TOP_LEFT)
	# Test both standard portrait phone height and a short / zoomed viewport.
	for viewport_size: Vector2 in [Vector2(366.0, 670.0), Vector2(366.0, 520.0)]:
		safe_root.size = viewport_size
		hud.call("_layout")
		await wait_frames(2)
		var landing_bottom := reel_hud.position.y + landing_bar.position.y + landing_bar.size.y
		check(reel_hud.position.y >= pause_btn.position.y + pause_btn.size.y + 8.0,
			"reel HUD starts clear below Pause at %s (reel_y=%.1f, pause_end=%.1f)" % [viewport_size, reel_hud.position.y, pause_btn.position.y + pause_btn.size.y])
		check(landing_bottom <= action_btn.position.y - 8.0,
			"landing progress bar stays well above TAHAN GULUNG at %s (landing_bottom=%.1f, action_top=%.1f)" % [viewport_size, landing_bottom, action_btn.position.y])

	scene.queue_free()
	await wait_frames(2)
	TextDb.set_language(prev_lang)
	return true


func test_mawar_pier_events_play_and_buoy_pays_out() -> bool:
	var original_size := tree.root.size
	tree.root.size = Vector2i(720, 1280)
	GameState.debug_open_location(&"mawar")
	var scene: Node = (load("res://scenes/fishing/fishing.tscn") as PackedScene).instantiate()
	tree.root.add_child(scene)
	await wait_frames(4)

	var director := scene.get_node("EventDirector") as FishingEventDirector
	var hud := scene.get_node("FishingCanvas") as FishingHud
	var dialogue := scene.get_node("DialogueBox") as DialogueBox
	var stage := (scene.get_node("World") as FishingWorld).get_event_stage()
	Engine.time_scale = 8.0

	var pier_ids: Array[StringName] = [
		FishingEvents.PIER_BOAT,
		FishingEvents.PIER_DOLPHIN,
		FishingEvents.PIER_CRAB,
		FishingEvents.PIER_GULL,
		FishingEvents.PIER_SHARK_FIN,
		FishingEvents.PIER_JELLYFISH,
		FishingEvents.PIER_SQUALL,
		FishingEvents.PIER_COLLECTOR,
	]
	for event_id: StringName in pier_ids:
		director.force_start(event_id)
		await wait_frames(2)
		check(stage.is_busy(), "%s spawns sea/pier actor on Dermaga Mawar" % event_id)
		var deadline := Time.get_ticks_msec() + 12000
		while director.get_events().get_running() != &"" and Time.get_ticks_msec() < deadline:
			if dialogue.is_playing():
				dialogue.advance()
			await tree.process_frame
		check_eq(director.get_events().get_running(), &"", "%s finishes cleanly on Dermaga Mawar" % event_id)
		check(await wait_until(func() -> bool: return not stage.is_busy(), 4.0), "%s leaves nothing behind" % event_id)

	# Interactive sea buoy: tap GRAB IT -> pays sea cash or opens sea note.
	var cash_before := GameState.get_cash()
	director.force_start(FishingEvents.PIER_BUOY)
	check(await wait_until(hud.is_event_tap_visible, 3.0), "GRAB IT follows the sea buoy")
	hud.get_event_tap().pressed.emit()
	await wait_frames(3)
	check(not hud.is_event_tap_visible(), "tapping collects the sea buoy")
	var gained := GameState.get_cash() - cash_before
	check(gained == 0 or FishingEventDirector.PIER_BUOY_CASH.has(gained), "sea buoy held a note or sea cash (Rp %d)" % gained)
	check(await wait_until(dialogue.is_playing, 2.0), "sea buoy opens dialogue")
	check_eq(str(dialogue.get_current_line().get("speaker", "")), TextDb.t(&"fishing.event.pier_buoy.title"), "under sea buoy title")
	dialogue.skip()
	await wait_frames(3)

	Engine.time_scale = 1.0
	scene.queue_free()
	await wait_frames(2)
	tree.root.size = original_size
	return true


func test_hud_top_layout_consistency_and_long_numbers_never_wrap() -> bool:
	var prev_lang := TextDb.get_language()
	var prev_ui := float(GameState.get_setting(&"ui_scale"))
	var prev_text := float(GameState.get_setting(&"text_scale"))
	var original_size := tree.root.size
	TextDb.set_language(TextDb.INDONESIAN)

	for scale_case: Array in [[1.0, 1.0, Vector2i(720, 1280)], [1.3, 1.5, Vector2i(720, 1280)], [1.0, 1.0, Vector2i(1536, 2048)]]:
		GameState.set_setting(&"ui_scale", float(scale_case[0]))
		GameState.set_setting(&"text_scale", float(scale_case[1]))
		DisplaySettings.apply_all(tree)
		tree.root.size = scale_case[2]
		GameState.debug_open_location(&"mawar")
		GameState.debug_set_cash(50000)
		GameState.debug_set_debt_remaining(1500000)
		GameState.debug_set_unpaid_sales(0)

		var scene: Node = (load("res://scenes/fishing/fishing.tscn") as PackedScene).instantiate()
		tree.root.add_child(scene)
		await wait_frames(4)
		var hud := scene.get_node("FishingCanvas") as FishingHud
		var safe_root := hud.get_node("SafeRoot") as Control
		var badge := hud.get_node("SafeRoot/TopBar/CashBadge") as Control
		var cash := hud.get_node("SafeRoot/TopBar/CashWidget") as Control
		var debt := hud.get_debt_widget() as Control
		var bucket := hud.get_node("SafeRoot/TopBar/BucketWidget") as Control
		var map := hud.get_map_widget() as Control
		var pause := hud.get_node("SafeRoot/PauseButton") as Control
		hud.set_location(&"anggrek", true)
		hud.set_tide(true, true)
		await wait_frames(2)

		var bounds := safe_root.get_global_rect().grow(1.5)
		var tag := "%s ui=%.1f tx=%.1f" % [scale_case[2], float(scale_case[0]), float(scale_case[1])]
		var b_rect_initial := bucket.get_global_rect()
		var p_rect_initial := pause.get_global_rect()
		var d_rect_initial := map.get_global_rect()

		# Long cash + overdue debt + 20/20 bucket never wraps B or shifts C/D.
		GameState.debug_set_cash(999999999)
		GameState.debug_set_debt_remaining(3500000)
		GameState.debug_set_unpaid_sales(3)
		GameState.debug_set_upgrade_level(&"bucket", 3)
		hud.set_bucket_count(20)
		await wait_frames(2)

		var badge_r := badge.get_global_rect()
		var cash_r := cash.get_global_rect()
		var debt_r := debt.get_global_rect()
		var bucket_r := bucket.get_global_rect()
		var map_r := map.get_global_rect()
		var pause_r := pause.get_global_rect()

		check(bounds.encloses(badge_r) and bounds.encloses(cash_r) and bounds.encloses(debt_r), "%s: Cluster A inside safe root" % tag)
		check(bounds.encloses(bucket_r) and bounds.encloses(pause_r) and bounds.encloses(map_r), "%s: B/C/D inside safe root" % tag)
		check(absf(badge_r.position.x - safe_root.get_global_rect().position.x) <= 1.5, "%s: Circle A anchored top-left" % tag)
		check(badge_r.intersects(cash_r) and badge_r.intersects(debt_r), "%s: Circle A overlaps both Cash and Debt bars" % tag)
		check(debt_r.position.y >= cash_r.end.y - 6.0 and debt_r.end.y > cash_r.end.y, "%s: Debt bar tucked beneath Cash bar" % tag)
		check(cash_r.end.x <= bucket_r.position.x - 4.0, "%s: Cash never overlaps Bucket" % tag)
		check(bucket_r.end.x <= pause_r.position.x - 4.0, "%s: Bucket never overlaps Pause" % tag)
		check(absf(bucket_r.position.y - b_rect_initial.position.y) <= 0.5, "%s: Bucket never wraps down on long numbers" % tag)
		check(absf(bucket_r.position.x - b_rect_initial.position.x) <= 0.5, "%s: Bucket keeps consistent X" % tag)
		check(absf(pause_r.position.x - p_rect_initial.position.x) <= 0.5, "%s: Pause keeps consistent X" % tag)
		check(absf(map_r.position.x - badge_r.position.x) <= 1.5, "%s: Map D aligns directly below Circle A" % tag)
		check(map_r.position.y >= debt_r.end.y + 2.0, "%s: Map D clears bottom of Debt bar" % tag)
		check(absf(map_r.position.y - d_rect_initial.position.y) <= 0.5, "%s: Map D keeps consistent Y" % tag)

		# Clearing debt hides Debt bar without shifting Map D or Bucket B.
		GameState.debug_set_debt_remaining(0)
		await wait_frames(2)
		check(not debt.visible, "%s: Debt bar hides at zero debt" % tag)
		check(absf(map.get_global_rect().position.y - d_rect_initial.position.y) <= 0.5, "%s: Map D stays fixed when Debt hides" % tag)
		check(absf(bucket.get_global_rect().position.y - b_rect_initial.position.y) <= 0.5, "%s: Bucket B stays fixed when Debt hides" % tag)

		scene.queue_free()
		await wait_frames(2)

	tree.root.size = original_size
	GameState.set_setting(&"ui_scale", prev_ui)
	GameState.set_setting(&"text_scale", prev_text)
	DisplaySettings.apply_all(tree)
	TextDb.set_language(prev_lang)
	await wait_frames(2)
	return true

