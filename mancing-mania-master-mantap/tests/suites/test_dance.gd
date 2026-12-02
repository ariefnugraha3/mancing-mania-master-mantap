extends "res://tests/test_suite.gd"
## Joget Koplo rules and the procedural music they run on (GDD 57-63, 175.10;
## QA matrix DANCE-001..011, AUD-011).

const STORAGE_DIR := "user://test_tmp/dance"
const SEED := 777

var _dance: DanceController
var _clock: RhythmClock
var _judged: Array[Dictionary] = []
var _events: Array[String] = []


func get_suite_name() -> String:
	return "dance"


func before_all() -> void:
	remove_directory(STORAGE_DIR)
	SaveManager.configure_storage(STORAGE_DIR)


func after_all() -> void:
	DebugService.clear_forces()
	DebugService.clear_dev_dirty()
	GameState.clear_game()
	remove_directory(STORAGE_DIR)
	SaveManager.configure_storage()


func before_each() -> void:
	DebugService.clear_forces()
	GameState.clear_game()
	GameState.new_game()
	_judged.clear()
	_events.clear()
	_clock = RhythmClock.new()
	_clock.source = RhythmClock.SOURCE_MANUAL
	_dance = DanceController.new()
	_dance.clock = _clock
	_dance.note_judged.connect(func(index: int, judgment: StringName, lane: int, delta_ms: float) -> void:
		_judged.append({"index": index, "judgment": judgment, "lane": lane, "delta": delta_ms}))
	_dance.encore_started.connect(func() -> void: _events.append("encore"))
	_dance.duel_finished.connect(func(_result: Dictionary) -> void: _events.append("finished"))


func after_each() -> void:
	_dance.free()
	_clock.free()


## Runs the song to its end with the clock in `step` second frames, pressing
## each note `offset_sec` late (null = never pressing).
func _play(offset_sec: Variant, step: float = 1.0 / 60.0) -> Dictionary:
	var notes := _dance.get_notes()
	var next := 0
	for _frame: int in roundi(60.0 / step):
		if _dance.get_state() == DanceController.STATE_FINISHED:
			break
		_clock.advance(step)
		var now := _clock.get_time()
		while offset_sec != null and next < notes.size() and float(notes[next]["time"]) + float(offset_sec) <= now:
			_dance.submit_lane(int(notes[next]["lane"]), float(notes[next]["time"]) + float(offset_sec))
			next += 1
		_dance.advance(step)
		notes = _dance.get_notes()
	return _dance.get_result()


# --- Tests ------------------------------------------------------------------

# DANCE-001, DANCE-002
func test_tempo_and_length_stay_in_range() -> bool:
	var config := GameData.get_dance_config()
	var tempos := {}
	for seed: int in 200:
		var chart := ChartGenerator.generate(&"carp_golden", seed * 7919)
		var bpm: float = chart["bpm"]
		var duration: float = chart["duration_sec"]
		check(bpm >= config.bpm_min and bpm <= config.bpm_max, "seed %d: %d BPM is in 132-156" % [seed, bpm])
		check(duration >= config.duration_min_sec - 0.001 and duration <= config.duration_max_sec + 0.001, "seed %d: %.2f s is in 36-44" % [seed, duration])
		tempos[bpm] = true
		var notes: Array = chart["notes"]
		check(notes.size() >= 40, "seed %d has a real chart (%d notes)" % [seed, notes.size()])
		check(float(notes[0]["time"]) >= float(chart["beat_sec"]) * 4.0 - 0.001, "seed %d: no note during the count-in" % seed)
	check(tempos.size() >= 15, "tempos vary across seeds (%d different)" % tempos.size())
	return true


# DANCE-003, AUD-011
func test_same_seed_same_track_and_chart() -> bool:
	var first := ChartGenerator.generate(&"tilapia_gym_rat", SEED)
	var second := ChartGenerator.generate(&"tilapia_gym_rat", SEED)
	check_eq(second["notes"], first["notes"], "the same seed gives the same chart")
	check_eq(second["schedule"]["events"], first["schedule"]["events"], "and the same music schedule")
	check(ChartGenerator.generate(&"tilapia_gym_rat", SEED + 1)["notes"] != first["notes"], "another duel gives another chart")
	check(ChartGenerator.generate(&"carp_golden", SEED)["notes"] != first["notes"], "another fish gives another chart")

	var notes: Array = first["notes"]
	var beat: float = first["beat_sec"]
	var gaps_ok := true
	var on_grid := true
	var lanes := {}
	for index: int in notes.size():
		lanes[notes[index]["lane"]] = true
		var steps := float(notes[index]["time"]) / (beat / 4.0)
		on_grid = on_grid and absf(steps - roundf(steps)) < 0.001
		if index > 0:
			gaps_ok = gaps_ok and float(notes[index]["time"]) - float(notes[index - 1]["time"]) >= beat * 0.5 - 0.001
	check(on_grid, "every note sits on the music's sixteenth-note grid")
	check(gaps_ok, "no two notes are closer than an eighth note")
	check_eq(lanes.size(), 4, "all four lanes are used")
	# Every note is something in the track: a drum or melody hit at that time.
	var hits := {}
	for event: Dictionary in first["schedule"]["events"]:
		if int(event["lane_hint"]) >= 0:
			hits[snappedf(event["t"], 0.0001)] = true
	var heard := 0
	for note: Dictionary in notes:
		if hits.has(snappedf(note["time"], 0.0001)):
			heard += 1
	check_eq(heard, notes.size(), "every note lands on a hit you can hear")

	# The rendered audio is the same too.
	var short := MusicSequencer.build_koplo(SEED, 140.0, 3)
	var audio_a := MusicRenderer.new()
	audio_a.start(short)
	audio_a.render_all()
	var audio_b := MusicRenderer.new()
	audio_b.start(short)
	audio_b.render_all()
	check_eq(audio_a.get_samples(), audio_b.get_samples(), "the same schedule renders the same samples")
	check(not SynthDsp.has_invalid_samples(audio_a.get_samples()), "the track has no NaN or Inf")
	check(SynthDsp.peak(audio_a.get_samples()) <= 1.0, "and never clips")
	return true


# DANCE-004..006
func test_judgment_windows() -> bool:
	check_eq(DanceController.judge(0.0), DanceController.PERFECT, "on time: PERFECT")
	check_eq(DanceController.judge(0.055), DanceController.PERFECT, "55 ms: PERFECT")
	check_eq(DanceController.judge(-0.055), DanceController.PERFECT, "55 ms early: PERFECT")
	check_eq(DanceController.judge(0.056), DanceController.GREAT, "56 ms: GREAT")
	check_eq(DanceController.judge(-0.1), DanceController.GREAT, "100 ms early: GREAT")
	check_eq(DanceController.judge(0.101), DanceController.GOOD, "101 ms: GOOD")
	check_eq(DanceController.judge(0.175), DanceController.GOOD, "175 ms: GOOD")
	check_eq(DanceController.judge(0.176), DanceController.MISS, "176 ms: MISS")

	_dance.start_duel(&"catfish_bruiser", SEED)
	var notes := _dance.get_notes()
	var note: Dictionary = notes[0]
	_clock.set_time(float(note["time"]) + 0.08)
	_dance.submit_lane(int(note["lane"]), float(note["time"]) + 0.08)
	check_eq(_judged[0]["judgment"], DanceController.GREAT, "a press 80 ms late is GREAT")
	_dance.submit_lane(int(note["lane"]), float(note["time"]) + 0.08)
	check_eq(_judged.size(), 1, "a note is judged once")
	var wrong_lane := (int(notes[1]["lane"]) + 1) % 4
	_dance.submit_lane(wrong_lane, float(notes[1]["time"]))
	check_eq(_judged.size(), 1, "a press in another lane does not take the note")
	_clock.set_time(float(notes[1]["time"]) + 0.2)
	_dance.advance()
	check_eq(_judged[1]["judgment"], DanceController.MISS, "a note nobody hit becomes MISS after the GOOD window")
	return true


# DANCE-007
func test_score_and_combo_bonus() -> bool:
	check_eq(DanceController.points(DanceController.PERFECT, 1), 1000, "PERFECT 1000")
	check_eq(DanceController.points(DanceController.GREAT, 1), 700, "GREAT 700")
	check_eq(DanceController.points(DanceController.GOOD, 1), 350, "GOOD 350")
	check_eq(DanceController.points(DanceController.MISS, 1), 0, "MISS 0")
	check_eq(DanceController.points(DanceController.PERFECT, 9), 1000, "combo 9: no bonus yet")
	check_eq(DanceController.points(DanceController.PERFECT, 10), 1100, "combo 10: +10%")
	check_eq(DanceController.points(DanceController.GREAT, 29), 840, "combo 29: +20%")
	check_eq(DanceController.points(DanceController.PERFECT, 50), 1500, "combo 50: +50%")
	check_eq(DanceController.points(DanceController.PERFECT, 120), 1500, "the bonus stops at +50%")

	_dance.start_duel(&"catfish_bruiser", SEED)
	var result := _play(0.0)
	var count: int = result["metrics"]["notes"]
	var expected := 0
	for combo: int in range(1, count + 1):
		expected += DanceController.points(DanceController.PERFECT, combo)
	check_eq(result["metrics"]["player_score"], expected, "a perfect run scores exactly the formula")
	check_eq(result["metrics"]["player_max_combo"], count, "full combo")

	# A miss resets the combo.
	_dance.start_duel(&"catfish_bruiser", SEED)
	_clock.reset()
	var notes := _dance.get_notes()
	for index: int in 12:
		if index == 10:
			continue
		_clock.set_time(float(notes[index]["time"]))
		_dance.submit_lane(int(notes[index]["lane"]), float(notes[index]["time"]))
		_dance.advance()
	_clock.set_time(float(notes[12]["time"]) - 0.3)
	_dance.advance()
	check_eq(_dance.get_snapshot()["player_combo"], 1, "the combo restarts after the missed note")
	check_eq(_dance.get_snapshot()["player_max_combo"], 10, "max combo remembers the run")
	return true


# DANCE-008
func test_coffee_changes_only_the_visual_speed() -> bool:
	var times: Array[float] = []
	var expected: Array[float] = [1.25, 1.25 / 0.88, 1.25 / 0.76, 1.25 / 0.64]
	var charts: Array = []
	for level: int in 4:
		GameState.debug_set_upgrade_level(&"coffee", level)
		check_near(DanceController.approach_sec(), expected[level], 0.0001, "Coffee Lv%d note travel time" % level)
		times.append(DanceController.approach_sec())
		_dance.start_duel(&"gourami_shady", SEED)
		charts.append(_dance.get_notes().duplicate(true))
		check_eq(_dance.get_chart()["bpm"], ChartGenerator.generate(&"gourami_shady", SEED)["bpm"], "Coffee Lv%d does not change the tempo" % level)
	for level: int in range(1, 4):
		check_eq(charts[level], charts[0], "Coffee Lv%d does not move a single note" % level)
		check(times[level] > times[level - 1], "slower notes appear earlier at Lv%d" % level)
	return true


# DANCE-009
func test_judgment_does_not_depend_on_frame_rate() -> bool:
	var outcomes: Array = []
	for step: float in [1.0 / 30.0, 1.0 / 60.0, 1.0 / 144.0]:
		_dance.start_duel(&"snakehead_sergeant", SEED)
		_clock.reset()
		_judged.clear()
		var result := _play(0.03, step)
		var judgments: Array = []
		for entry: Dictionary in _judged:
			judgments.append(entry["judgment"])
		outcomes.append({"judgments": judgments, "score": result["metrics"]["player_score"], "fish": result["metrics"]["fish_score"]})
	check_eq(outcomes[1], outcomes[0], "30 FPS and 60 FPS judge the same presses the same")
	check_eq(outcomes[2], outcomes[0], "and so does 144 FPS")
	check(not (outcomes[0]["judgments"] as Array).has(DanceController.MISS), "30 ms late is never a miss, even at 30 FPS")
	return true


func test_calibration_offset_shifts_the_reference() -> bool:
	GameState.set_setting(&"rhythm_input_offset_ms", 80)
	_dance.start_duel(&"catfish_bruiser", SEED)
	var result := _play(0.08)
	check_eq(int(result["metrics"]["player_counts"][DanceController.PERFECT]), int(result["metrics"]["notes"]), "with an 80 ms offset, presses 80 ms late are all PERFECT")
	GameState.set_setting(&"rhythm_input_offset_ms", 0)
	return true


# DANCE-010
func test_fish_dances_note_by_note_from_the_seed() -> bool:
	var fish := GameData.get_fish(&"carp_golden")
	var plan_a := DanceController.plan_fish(fish, 99, 300)
	check_eq(DanceController.plan_fish(fish, 99, 300), plan_a, "the same seed gives the same note-by-note dance")
	check(DanceController.plan_fish(fish, 100, 300) != plan_a, "another seed gives another dance")

	var shown: Array[StringName] = []
	_dance.fish_note_judged.connect(func(_index: int, judgment: StringName, _lane: int) -> void: shown.append(judgment))
	_dance.start_duel(&"carp_golden", SEED)
	var notes := _dance.get_notes()
	_clock.set_time(float(notes[4]["time"]))
	_dance.advance()
	check_eq(shown.size(), 5, "the fish dances each note as the song reaches it, not all at once")

	# Higher tiers dance better.
	var previous := -1.0
	# Cempaka Lake's tier ladder; the spot fish are checked for their odds too.
	for fish_data: FishData in GameData.get_location_fish(ContentIds.START_LOCATION):
		var plan := DanceController.plan_fish(fish_data, 5, 4000)
		var perfect := float(plan.count(DanceController.PERFECT)) / 4000.0
		var odds := DanceController.fish_odds(fish_data)
		check_near(perfect, odds[DanceController.PERFECT], 0.025, "%s PERFECT share follows its odds" % fish_data.id)
		check(perfect >= previous - 0.02, "%s dances at least as well as the tier below" % fish_data.id)
		previous = perfect
	for fish_data: FishData in GameData.get_all_fish():
		var plan := DanceController.plan_fish(fish_data, 5, 4000)
		var odds := DanceController.fish_odds(fish_data)
		check_near(float(plan.count(DanceController.PERFECT)) / 4000.0, odds[DanceController.PERFECT], 0.025, "%s PERFECT share follows its odds" % fish_data.id)
	return true


# DANCE-011
func test_level_scores_go_to_the_tiebreaks() -> bool:
	# The fish copies the player exactly: level on every count, so an encore.
	_dance.start_duel(&"catfish_bruiser", SEED)
	var all_perfect: Array[StringName] = []
	for _note: int in _dance.get_notes().size() + ChartGenerator.ENCORE_NOTES:
		all_perfect.append(DanceController.PERFECT)
	_dance.debug_set_fish_plan(all_perfect)
	var result := _play(0.0)
	check(_events.has("encore"), "a dead level dance plays the four-note encore")
	check_eq(int(result["metrics"]["notes"]), int(_dance.get_chart()["notes"].size()) + 4, "four extra notes")
	check(result["player_won"], "a level encore goes to the player")

	# Same score, more PERFECTs wins. GREAT at combo 1 is 700: 7 x 1000 = 10 x 700.
	_events.clear()
	_dance.start_duel(&"catfish_bruiser", SEED)
	_clock.reset()
	var notes := _dance.get_notes()
	var plan: Array[StringName] = []
	for index: int in notes.size() + 4:
		plan.append(DanceController.MISS)
	_dance.debug_set_fish_plan(plan)
	# Player: GREAT, MISS alternating for 20 notes (10 x 700); fish below is set to
	# PERFECT, MISS for 14 notes (7 x 1000). Everything else misses for both.
	for index: int in 20:
		plan[index] = DanceController.MISS
	for index: int in 7:
		plan[index * 2] = DanceController.PERFECT
	_dance.debug_set_fish_plan(plan)
	for index: int in 20:
		_clock.set_time(float(notes[index]["time"]) + 0.08)
		if index % 2 == 0:
			_dance.submit_lane(int(notes[index]["lane"]), float(notes[index]["time"]) + 0.08)
		_dance.advance()
	var rest := _play(null)
	check_eq(rest["metrics"]["player_score"], rest["metrics"]["fish_score"], "both scored 7000")
	check(not rest["player_won"], "the fish has more PERFECTs, so the fish wins")
	check(not _events.has("encore"), "no encore was needed")
	return true


func test_every_fish_can_be_out_danced() -> bool:
	for fish: FishData in GameData.get_all_fish():
		_dance.start_duel(fish.id, SEED + fish.tier)
		_clock.reset()
		var great := _play(0.07)
		check(great["player_won"], "%s: an all-GREAT dance wins" % fish.id)
		_dance.start_duel(fish.id, SEED + fish.tier)
		_clock.reset()
		check(not _play(null)["player_won"], "%s beats a player who never presses" % fish.id)
	return true


func test_result_contract_and_shared_commit() -> bool:
	_dance.start_duel(&"tilapia_gym_rat", 55)
	var result := _play(0.0)
	for key: String in ["duel_id", "fish_id", "player_won", "duration_sec", "seed", "metrics"]:
		check(result.has(key), "result has %s (GDD 169.14)" % key)
	check_eq(result["duel_id"], &"dance", "duel id")
	check_eq(_events.count("finished"), 1, "duel_finished fires once")
	GameState.record_encounter(&"tilapia_gym_rat")
	DuelOutcome.commit(result)
	check_eq(GameState.get_stat(&"dance_wins"), 1, "dance wins are counted")

	DebugService.set_forced_result(&"loss")
	_dance.start_duel(&"tilapia_gym_rat", 55)
	_clock.reset()
	_clock.advance(0.6)
	_dance.advance()
	check(not _dance.get_result()["player_won"], "a forced loss ends the duel")
	return true


# The state music (GDD 175.11, Section 115 tones, revision 6.9).
func test_music_loops_render_cleanly() -> bool:
	for style: StringName in MusicSequencer.PIECE_STYLES:
		for take: int in MusicSequencer.takes(style):
			var label := "%s take %d" % [style, take]
			var schedule := MusicSequencer.build_piece(style, 12, take)
			var renderer := MusicRenderer.new()
			renderer.start(schedule)
			var stream := renderer.render_all()
			var samples := renderer.get_samples()
			check(not SynthDsp.has_invalid_samples(samples) and SynthDsp.peak(samples) <= 1.0, "%s renders without NaN or clipping" % label)
			check(SynthDsp.peak(samples) > 0.05, "%s is audible" % label)
			if schedule["loop"]:
				check_eq(stream.loop_mode, AudioStreamWAV.LOOP_FORWARD, "%s loops" % label)
				check_near(float(samples.size()) / MusicRenderer.RATE, float(schedule["length_sec"]), 0.01, "%s loop length" % label)
			else:
				check_eq(stream.loop_mode, AudioStreamWAV.LOOP_DISABLED, "%s plays once" % label)
				check(float(schedule["rest_sec"]) > 0.0, "%s is followed by quiet" % label)
	check(not MusicSequencer.build_piece(MusicSequencer.STYLE_FISHING, 12)["loop"], "the water's takes play once")
	check_eq(MusicSequencer.takes(MusicSequencer.STYLE_FISHING), 2, "and alternate between two")

	# The water leaves long silences (GDD 175.11): each take and the quiet after it.
	var quiet := 0
	var points := 0
	for take: int in MusicSequencer.takes(MusicSequencer.STYLE_FISHING):
		var schedule := MusicSequencer.build_piece(MusicSequencer.STYLE_FISHING, 31337, take)
		var fishing := MusicRenderer.new()
		fishing.start(schedule)
		fishing.render_all()
		var samples := fishing.get_samples()
		for index: int in range(0, samples.size(), 2205):
			points += 1
			if absf(samples[index]) < 0.005:
				quiet += 1
		var rest_points := int(float(schedule["rest_sec"]) * MusicRenderer.RATE / 2205.0)
		quiet += rest_points
		points += rest_points
	check(float(quiet) / float(points) > 0.4, "fishing music is mostly quiet (%d%% silent)" % roundi(100.0 * float(quiet) / float(points)))

	# Every music state has its own piece, and a seed always gives the same one.
	for state: StringName in [&"menu", &"fishing", &"boxing", &"arm_wrestle", &"suwit", &"silat", &"gasing", &"tambang", &"pinang"]:
		check(MusicSequencer.PIECE_STYLES.has(MusicEngine.STATE_STYLES.get(state, &"")), "%s has a piece" % state)
	check_eq(MusicSequencer.build_piece(MusicSequencer.STYLE_MENU, 5)["events"], MusicSequencer.build_piece(MusicSequencer.STYLE_MENU, 5)["events"], "a seed always gives the same piece")

	# Rendering in small slices gives exactly the samples of one long render.
	var piece := MusicSequencer.build_piece(MusicSequencer.STYLE_SUWIT, 3)
	var whole := MusicRenderer.new()
	whole.start(piece)
	whole.render_all()
	var sliced := MusicRenderer.new()
	sliced.start(piece)
	var slices := 0
	while not sliced.step(1):
		slices += 1
	check(slices > 3, "a piece renders over several slices (%d)" % slices)
	check_eq(sliced.get_samples(), whole.get_samples(), "and the slices add up to the same samples")
	check_eq(sliced.get_stream().data, whole.get_stream().data, "and the same stream")

	var clicks := MusicSequencer.build_click_track(100.0, 12)
	check_eq((clicks["events"] as Array).size(), 12, "the calibration click track has one click per beat")
	return true


# The koplo band of revision 6.9 (suling, kecrek, keys, gong) adds sound
# but no chart notes, and keeps the main events in their order.
func test_koplo_band_leaves_the_chart_alone() -> bool:
	var schedule := MusicSequencer.build_koplo(SEED, 140.0, 12, 2)
	var events: Array = schedule["events"]
	var band: Array[StringName] = [MusicVoices.SULING, MusicVoices.SHAKER, MusicVoices.KEYS, MusicVoices.GONG]
	var voices := {}
	var in_order := true
	var band_lanes := 0
	var melody: Array = []
	var doubled: Array = []
	for index: int in events.size():
		var event: Dictionary = events[index]
		voices[event["voice"]] = true
		if index > 0 and float(event["t"]) < float(events[index - 1]["t"]):
			in_order = false
		if band.has(event["voice"]) and int(event["lane_hint"]) >= 0:
			band_lanes += 1
		if event["voice"] == MusicVoices.PLUCK:
			melody.append([event["t"], event["hz"]])
		elif event["voice"] == MusicVoices.SULING:
			doubled.append([event["t"], event["hz"]])
	for voice: StringName in band:
		check(voices.has(voice), "the band has a %s" % voice)
	check_eq(band_lanes, 0, "no band note suggests a lane")
	check(in_order, "the schedule stays in time order")
	check_eq(doubled, melody, "the suling doubles every melody note")
	# The chart reads only lane events, and the band adds none, so the
	# Dance chart of a seed is what it was before the band joined.
	var lanes := 0
	for event: Dictionary in events:
		if int(event["lane_hint"]) >= 0:
			lanes += 1
	check(lanes > 0, "the lane hints are all there (%d)" % lanes)
	return true


func test_dance_warmup_keeps_particle_buffers_fixed_and_resets_hud() -> bool:
	var scene: Node = (load("res://scenes/dance/dance.tscn") as PackedScene).instantiate()
	GameState.current_fish = &"catfish_bruiser"
	tree.root.add_child(scene)
	await wait_frames(4)
	var world := scene.get_node("World") as DanceWorld
	var hud := scene.get_node("DanceCanvas") as DanceHud
	var spark_pool: Array = world.get(&"_spark_pool")
	var confetti_pool: Array = world.get(&"_confetti_pool")
	check(spark_pool.size() >= 2 and confetti_pool.size() >= 2, "particle pools pre-allocated")
	var spark_amount: int = (spark_pool[0] as CPUParticles3D).amount
	var confetti_amount: int = (confetti_pool[0] as CPUParticles3D).amount

	# Hitting varied judgments/combos never mutates particle buffer sizes mid-song.
	world.end_warmup()
	world.show_player_note(DanceController.PERFECT, 0, 1)
	world.show_player_note(DanceController.GREAT, 1, 2)
	world.show_player_note(DanceController.PERFECT, 2, 5)
	world.show_player_note(DanceController.PERFECT, 3, 10)
	world.show_fish_note(DanceController.PERFECT)
	world.show_fish_note(DanceController.GREAT)
	for p: CPUParticles3D in spark_pool:
		check_eq(p.amount, spark_amount, "spark pool keeps constant buffer amount (no GPU reallocation)")
		check(p.scale.is_equal_approx(Vector3.ONE), "active spark pool uses full scale")
	for c: CPUParticles3D in confetti_pool:
		check_eq(c.amount, confetti_amount, "confetti pool keeps constant buffer amount (no GPU reallocation)")
		check(c.scale.is_equal_approx(Vector3.ONE), "active confetti pool uses full scale")

	# HUD warmup cleans back to hidden judgment and zero score before song start.
	hud.begin_warmup()
	hud.end_warmup()
	var judgment_label := hud.get_node("SafeRoot/JudgmentLabel") as Label
	check(not judgment_label.visible and is_equal_approx(judgment_label.modulate.a, 1.0), "HUD warmup resets judgment cleanly")
	var player_score := hud.get_node("SafeRoot/ScoreWidget/Row/Player/Score") as Label
	check_eq(player_score.text, "0", "HUD warmup resets score text to 0")

	AudioManager.stop_music()
	scene.queue_free()
	await wait_frames(2)
	return true
