class_name FishingEventDirector
extends Node
## Runs the small happenings at the fishing spot (revision 6.12, GDD 37.5).
## FishingEvents says which one is due; this plays it on the world's
## FishingEventStage, puts its words in the HUD's speech card and hands out
## what a bottle holds.
##
## A happening never gets in the way of the fishing: it only starts while it
## is quiet (Darto idle or waiting, nothing else on screen), and the moment a
## bite comes its words and its tap target go, and anything on the float flies
## off. A bite is never missed because of one.

## Off in the test runner and in QA quick-wait runs, so they never cover what
## a test checks; a test of the happenings turns them back on.
static var enabled: bool = true

## How long one line stays in the speech card.
const LINE_SEC := 2.6
const DRIZZLE_SEC := 14.0
const PIER_SQUALL_SEC := 12.5
const BOTTLE_SEC := 11.5
## What a bottle holds: money (one of these amounts) or a note.
const BOTTLE_CASH_CHANCE := 0.65
const BOTTLE_CASH: Array[int] = [500, 1000, 1500, 2000]
const PIER_BUOY_CASH: Array[int] = [1000, 1500, 2000, 3000]
const BOTTLE_NOTES := 4
const PIER_BUOY_NOTES := 4
## Lines per happening (text keys fishing.event.<id>.<n>).
const DARTO_LINES: Dictionary = {
	FishingEvents.FISH_JUMP: 3, &"bird": 3, &"gull": 3, FishingEvents.FROG: 2, FishingEvents.DRAGONFLY: 3,
	FishingEvents.SANDAL: 3, FishingEvents.DRIZZLE: 3, FishingEvents.DUCKS: 3,
	FishingEvents.PIER_DOLPHIN: 3, FishingEvents.PIER_GULL: 3, FishingEvents.PIER_JELLYFISH: 3,
	FishingEvents.PIER_SQUALL: 3,
}
## The comic ones: a fish's taunts (.them, then Darto's .darto), the
## collector's visits (.them, .darto, .them2; "free" once the debt is gone),
## and Darto's word to the cat/crab (an empty or a full bucket).
const HECKLES := 4
const COLLECTOR_VISITS := 3
const COLLECTOR_OVERDUE_VISITS := 2
const PIER_COLLECTOR_VISITS := 2
const PIER_COLLECTOR_OVERDUE_VISITS := 2
const PIER_SHARK_PRANKS := 3
const CAT_LINES := 2
const PIER_CRAB_LINES := 2
## Exchanges with a neighbour, the children, or a passing fisherman (keys .<n>.them / .<n>.darto).
const EXCHANGES := 3
## The family's texts follow the story: who sends each one, per stage.
const FAMILY: Dictionary = {
	&"early": [&"nisa", &"rini", &"nisa"],
	&"mid": [&"rini", &"nisa", &"rini"],
	&"late": [&"rini", &"nisa", &"rini"],
	&"free": [&"rini", &"nisa", &"rini"],
}

var _events: FishingEvents
var _stage: FishingEventStage
var _hud: FishingHud
var _camera: Camera3D
var _location: StringName
var _random := RandomNumberGenerator.new()
var _interrupted: bool = false
var _bottle: Node3D
var _bottle_open: bool = false
var _bottle_taken: bool = false
var _bottle_is_pier: bool = false
## The fishing scene's dialogue box: the family's texts and what a bottle
## holds read there, like a fish's lines. A bite closes it.
var _dialogue: DialogueBox
var _dialogue_ours: bool = false
var _run_serial: int = 0


func setup(world: FishingWorld, hud: FishingHud, dialogue: DialogueBox, location_id: StringName) -> void:
	_stage = world.get_event_stage()
	_hud = hud
	_dialogue = dialogue
	_camera = world.get_camera()
	_location = location_id
	_random.seed = RNGService.cosmetic.randi()
	_events = FishingEvents.new(location_id, _random)
	_hud.event_tapped.connect(_on_tapped)


## Called every frame by the fishing scene. `quiet`: Darto idle or waiting
## with nothing else on screen.
func update(delta: float, quiet: bool, float_in_water: bool) -> void:
	if _bottle_open and is_instance_valid(_bottle):
		_hud.place_event_tap(_camera.unproject_position(_bottle.global_position))
	if not enabled:
		return
	_events.overdue = GameState.is_debt_overdue()
	var next := _events.advance(delta, quiet, float_in_water)
	if next != &"":
		_run(next)


## A bite, a strike or anything else that needs the player: the words and the
## tap target go now.
func interrupt() -> void:
	_interrupted = true
	if _dialogue_ours and _dialogue.is_playing():
		_dialogue.skip()
	_hud.hide_event_caption()
	_close_bottle()
	_stage.interrupt()


func get_events() -> FishingEvents:
	return _events


## Starts `event_id` now, whatever the schedule says (tests, QA).
func start(event_id: StringName) -> void:
	if _events.get_running() == &"":
		_events.force(event_id)
		_run(event_id)


## Interrupts any active happening and starts `event_id` immediately (debug menu).
func force_start(event_id: StringName) -> void:
	if not FishingEvents.EVENTS.has(event_id):
		return
	_run_serial += 1
	interrupt()
	_stage.clear()
	_hud.set_gloom(0.0, 0.2)
	_events.force(event_id)
	_run(event_id, _run_serial)


# --- Happenings ----------------------------------------------------------------

func _run(event_id: StringName, serial: int = -1) -> void:
	if serial < 0:
		_run_serial += 1
		serial = _run_serial
	_interrupted = false
	GameLog.info(&"EVENT", "happening", {"id": String(event_id), "spot": String(_location)})
	match event_id:
		FishingEvents.FISH_JUMP:
			await _fish_jump(serial)
		FishingEvents.BIRD:
			await _bird(serial)
		FishingEvents.FROG:
			await _frog(serial)
		FishingEvents.DRAGONFLY:
			await _dragonfly(serial)
		FishingEvents.SANDAL:
			await _sandal(serial)
		FishingEvents.BOTTLE:
			await _bottle_drift(serial)
		FishingEvents.FAMILY:
			await _family(serial)
		FishingEvents.DRIZZLE:
			await _drizzle(serial)
		FishingEvents.MOTOR:
			await _exchange(_stage.motor_pass(), 2.0, &"motor", &"neighbour", serial)
		FishingEvents.KITES:
			await _exchange(_stage.kites(), 3.0, &"kites", &"kids", serial)
		FishingEvents.HECKLE:
			await _heckle(serial)
		FishingEvents.COLLECTOR:
			await _collector(serial)
		FishingEvents.DUCKS:
			await _ducks(serial)
		FishingEvents.CAT:
			await _cat(serial)
		FishingEvents.PIER_BOAT:
			await _exchange(_stage.pier_boat(), 2.2, &"pier_boat", &"fisherman", serial)
		FishingEvents.PIER_DOLPHIN:
			await _pier_dolphin(serial)
		FishingEvents.PIER_CRAB:
			await _pier_crab(serial)
		FishingEvents.PIER_GULL:
			await _pier_gull(serial)
		FishingEvents.PIER_SHARK_FIN:
			await _pier_shark_fin(serial)
		FishingEvents.PIER_JELLYFISH:
			await _pier_jellyfish(serial)
		FishingEvents.PIER_BUOY:
			await _pier_buoy_drift(serial)
		FishingEvents.PIER_SQUALL:
			await _pier_squall(serial)
		FishingEvents.PIER_COLLECTOR:
			await _pier_collector(serial)
	if is_inside_tree() and serial == _run_serial:
		_events.finish()


func _fish_jump(serial: int) -> void:
	var pool := GameData.get_location_fish(_location)
	var fish: FishData = pool[_random.randi() % pool.size()] if not pool.is_empty() else null
	var length := _stage.fish_jump(fish)
	await _wait(0.7)
	if serial != _run_serial:
		return
	if _random.randf() < 0.6:
		await _darto(FishingEvents.FISH_JUMP, serial)
	await _wait(maxf(length - 0.7, 0.0))


func _bird(serial: int) -> void:
	var sea := FishingEvents.is_sea(_location)
	var length := _stage.bird_dive(sea)
	await _wait(1.3)
	if serial != _run_serial:
		return
	await _darto(&"gull" if sea else &"bird", serial)
	await _wait(maxf(length - 1.3 - LINE_SEC, 0.0))


func _frog(serial: int) -> void:
	var length := _stage.frog()
	await _wait(0.6)
	if serial != _run_serial:
		return
	_say(TextDb.t(&"speaker.frog"), TextDb.t(&"fishing.event.frog.croak"), 1.3, serial)
	await _wait(1.4)
	if serial != _run_serial:
		return
	await _darto(FishingEvents.FROG, serial)
	await _wait(maxf(length - 2.0 - LINE_SEC, 0.0))


func _dragonfly(serial: int) -> void:
	var length := _stage.dragonfly()
	await _wait(1.3)
	if serial != _run_serial:
		return
	await _darto(FishingEvents.DRAGONFLY, serial)
	await _wait(maxf(length - 1.3 - LINE_SEC, 0.0))


func _sandal(serial: int) -> void:
	_stage.drift(FishingEvents.SANDAL)
	await _wait(3.0)
	if serial != _run_serial:
		return
	await _darto(FishingEvents.SANDAL, serial)
	await _wait(11.0 - 3.0 - LINE_SEC)


## A bottle drifts past within reach: GRAB IT follows it until it is tapped
## or gone.
func _bottle_drift(serial: int) -> void:
	_bottle = _stage.drift(FishingEvents.BOTTLE)
	_bottle_is_pier = false
	_bottle_open = true
	_bottle_taken = false
	_say(_darto_name(), TextDb.t(&"fishing.event.bottle.spotted"), LINE_SEC, serial)
	var left := BOTTLE_SEC
	while left > 0.0 and _bottle_open and serial == _run_serial and is_inside_tree():
		await get_tree().process_frame
		if is_inside_tree() and not get_tree().paused:
			left -= get_process_delta_time()
	if serial != _run_serial:
		return
	if _bottle_taken:
		await _wait(0.2)
		await _until_read()
		return
	_close_bottle()
	if not _interrupted and serial == _run_serial:
		await _say_and_wait(_darto_name(), TextDb.t(&"fishing.event.bottle.missed"), serial)


func _on_tapped() -> void:
	if not _bottle_open:
		return
	_bottle_taken = true
	_close_bottle()
	_stage.collect(_bottle)
	_hud.hide_event_caption()
	_open_bottle()


## What the bottle or sea buoy held: money (kept, and saved) or a note, read
## in the dialogue box.
func _open_bottle() -> void:
	var prefix := "fishing.event.pier_buoy" if _bottle_is_pier else "fishing.event.bottle"
	var cash_pool := PIER_BUOY_CASH if _bottle_is_pier else BOTTLE_CASH
	var note_count := PIER_BUOY_NOTES if _bottle_is_pier else BOTTLE_NOTES
	var title := TextDb.t(StringName("%s.title" % prefix))
	var text := ""
	if _random.randf() < BOTTLE_CASH_CHANCE:
		var amount: int = cash_pool[_random.randi() % cash_pool.size()]
		GameState.add_cash(amount)
		AudioManager.play_sfx(&"event_coin")
		SaveManager.save_game(&"bottle")
		GameLog.info(&"EVENT", "drift treasure held money", {"amount": amount, "pier": _bottle_is_pier})
		text = TextDb.tf(StringName("%s.cash" % prefix), {"amount": Money.format_rp(amount)})
	else:
		AudioManager.play_ui(&"ui_click")
		text = TextDb.t(StringName("%s.note.%d" % [prefix, 1 + _random.randi() % note_count]))
	_read(title, text)


func _close_bottle() -> void:
	_bottle_open = false
	_hud.hide_event_tap()


## A text from Rini or Nisa, like the CepatCash notices, that follows the story.
func _family(serial: int) -> void:
	var stage := family_stage()
	var senders: Array = FAMILY[stage]
	var index := _random.randi() % senders.size()
	var sender: StringName = senders[index]
	var title := TextDb.tf(&"fishing.event.family.title", {"name": TextDb.t(StringName("speaker.%s" % sender))})
	AudioManager.play_ui(&"ui_click")
	_read(title, TextDb.t(StringName("fishing.event.family.%s.%d" % [stage, index + 1])), serial)
	await _until_read()


## Where the story is: early, mid (from Rini's "I saw the payment"), late (from
## "You're past halfway") or free (the debt is gone). The thresholds are those
## story events' own, so the family's texts move with the milestones.
static func family_stage() -> StringName:
	if GameState.get_debt_remaining() <= 0:
		return &"free"
	var paid := GameState.get_debt_paid()
	if paid >= _milestone(&"story_debt_1000k", 1_100_000):
		return &"late"
	if paid >= _milestone(&"story_debt_300k", 350_000):
		return &"mid"
	return &"early"


static func _milestone(event_id: StringName, fallback: int) -> int:
	var event := StoryDirector.get_event(event_id)
	return int(event.trigger_value) if event != null else fallback


func _drizzle(serial: int) -> void:
	_stage.drizzle(DRIZZLE_SEC)
	_hud.set_gloom(0.16, 1.6)
	await _wait(2.5)
	if serial != _run_serial:
		return
	await _darto(FishingEvents.DRIZZLE, serial)
	await _wait(DRIZZLE_SEC - 2.5 - LINE_SEC - 1.5)
	if serial != _run_serial:
		return
	_hud.set_gloom(0.0, 1.5)
	await _wait(1.5)


## The neighbour or the children call out, and Darto answers.
func _exchange(length: float, delay: float, event_key: StringName, speaker: StringName, serial: int) -> void:
	var line := 1 + _random.randi() % EXCHANGES
	await _wait(delay)
	if serial != _run_serial:
		return
	await _say_and_wait(TextDb.t(StringName("speaker.%s" % speaker)), TextDb.t(StringName("fishing.event.%s.%d.them" % [event_key, line])), serial)
	if serial != _run_serial:
		return
	await _say_and_wait(_darto_name(), TextDb.t(StringName("fishing.event.%s.%d.darto" % [event_key, line])), serial)
	await _wait(maxf(length - delay - LINE_SEC * 2.0, 0.0))


# --- The comic ones ----------------------------------------------------------

## A fish of this spot pops up to mock the bait; Darto answers; it gloats and
## dives.
func _heckle(serial: int) -> void:
	var pool := GameData.get_location_fish(_location)
	if pool.is_empty():
		return
	var fish: FishData = pool[_random.randi() % pool.size()]
	var line := 1 + _random.randi() % HECKLES
	var length := _stage.heckle(fish, 0.5 + LINE_SEC * 2.0 - 0.4)
	await _wait(0.5)
	if serial != _run_serial:
		return
	await _say_and_wait(FishDialogue.speaker_name(fish.id), TextDb.t(StringName("fishing.event.heckle.%d.them" % line)), serial)
	if serial != _run_serial:
		return
	await _say_and_wait(_darto_name(), TextDb.t(StringName("fishing.event.heckle.%d.darto" % line)), serial)
	await _wait(maxf(length - 0.5 - LINE_SEC * 2.0, 0.0))


## CepatCash's collector stops behind Darto. Once the debt is gone he offers
## a new loan instead; while Darto is overdue he blasts his megaphone louder.
func _collector(serial: int) -> void:
	var visit := "free"
	if GameState.get_debt_remaining() > 0:
		if GameState.is_debt_overdue():
			visit = "overdue.%d" % (1 + _random.randi() % COLLECTOR_OVERDUE_VISITS)
		else:
			visit = str(1 + _random.randi() % COLLECTOR_VISITS)
	var length := _stage.collector(LINE_SEC * 3.0 + 0.4)
	var collector := TextDb.t(&"speaker.collector")
	await _wait(2.2)
	if serial != _run_serial:
		return
	await _say_and_wait(collector, TextDb.t(StringName("fishing.event.collector.%s.them" % visit)), serial)
	if serial != _run_serial:
		return
	await _say_and_wait(_darto_name(), TextDb.t(StringName("fishing.event.collector.%s.darto" % visit)), serial)
	if serial != _run_serial:
		return
	await _say_and_wait(collector, TextDb.t(StringName("fishing.event.collector.%s.them2" % visit)), serial)
	await _wait(maxf(length - 2.2 - LINE_SEC * 3.0, 0.0))


## The ducks parade past; the last duckling panics.
func _ducks(serial: int) -> void:
	var length := _stage.ducks()
	var duck := TextDb.t(&"speaker.duck")
	await _wait(2.0)
	if serial != _run_serial:
		return
	await _say_and_wait(duck, TextDb.t(&"fishing.event.ducks.quack"), serial)
	if serial != _run_serial:
		return
	await _darto(FishingEvents.DUCKS, serial)
	await _wait(0.6)
	if serial != _run_serial:
		return
	await _say_and_wait(duck, TextDb.t(&"fishing.event.ducks.late"), serial)
	await _wait(maxf(length - 2.6 - LINE_SEC * 3.0, 0.0))


## The cat looks into the bucket, then at Darto.
func _cat(serial: int) -> void:
	var length := _stage.cat(_location == &"mawar")
	await _wait(4.3)
	if serial != _run_serial:
		return
	var kind := "full" if GameState.get_bucket_total_count() > 0 else "empty"
	await _say_and_wait(_darto_name(), TextDb.t(StringName("fishing.event.cat.%s.%d" % [kind, 1 + _random.randi() % CAT_LINES])), serial)
	if serial != _run_serial:
		return
	_say(TextDb.t(&"speaker.cat"), TextDb.t(&"fishing.event.cat.meow"), LINE_SEC, serial)
	await _wait(maxf(length - 4.3 - LINE_SEC, 0.0))


# --- Dermaga Mawar ocean & pier happenings -----------------------------------

func _pier_dolphin(serial: int) -> void:
	var length := _stage.pier_dolphin()
	await _wait(1.0)
	if serial != _run_serial:
		return
	await _darto(FishingEvents.PIER_DOLPHIN, serial)
	await _wait(maxf(length - 1.0 - LINE_SEC, 0.0))


## A cheeky sea crab scuttles along the pier planks to inspect Darto's bucket
## and snaps its claws before hopping back into the waves.
func _pier_crab(serial: int) -> void:
	var length := _stage.pier_crab(_location == &"mawar")
	await _wait(2.3)
	if serial != _run_serial:
		return
	_say(TextDb.t(&"speaker.crab"), TextDb.t(&"fishing.event.pier_crab.snap"), 1.3, serial)
	await _wait(1.4)
	if serial != _run_serial:
		return
	var kind := "full" if GameState.get_bucket_total_count() > 0 else "empty"
	await _say_and_wait(_darto_name(), TextDb.t(StringName("fishing.event.pier_crab.%s.%d" % [kind, 1 + _random.randi() % PIER_CRAB_LINES])), serial)
	await _wait(maxf(length - 3.7 - LINE_SEC, 0.0))


## A bold seagull perches on the pier bollard eyeing Darto's bucket, squawks,
## and swoops off over the ocean grabbing a fish on the way out.
func _pier_gull(serial: int) -> void:
	var length := _stage.pier_gull(_location == &"mawar")
	await _wait(1.6)
	if serial != _run_serial:
		return
	_say(TextDb.t(&"speaker.gull"), TextDb.t(&"fishing.event.pier_gull.squawk"), 1.3, serial)
	await _wait(1.4)
	if serial != _run_serial:
		return
	await _darto(FishingEvents.PIER_GULL, serial)
	await _wait(maxf(length - 3.0 - LINE_SEC, 0.0))


## A menacing shark fin slices past the pier... then ducks under so one of
## Mawar Pier's own sea fish pops up laughing at Darto's panic.
func _pier_shark_fin(serial: int) -> void:
	var pool := GameData.get_location_fish(&"mawar")
	if pool.is_empty():
		pool = GameData.get_location_fish(_location)
	if pool.is_empty():
		return
	var fish: FishData = pool[_random.randi() % pool.size()]
	var prank := 1 + _random.randi() % PIER_SHARK_PRANKS
	var reveal_at := 2.9
	var length := _stage.pier_shark_fin(fish, reveal_at)
	await _wait(0.6)
	if serial != _run_serial:
		return
	_say(_darto_name(), TextDb.t(StringName("fishing.event.pier_shark_fin.panic.%d" % prank)), 2.1, serial)
	await _wait(reveal_at - 0.6 + 0.25)
	if serial != _run_serial:
		return
	await _say_and_wait(FishDialogue.speaker_name(fish.id), TextDb.t(StringName("fishing.event.pier_shark_fin.prank.%d.them" % prank)), serial)
	if serial != _run_serial:
		return
	await _say_and_wait(_darto_name(), TextDb.t(StringName("fishing.event.pier_shark_fin.prank.%d.darto" % prank)), serial)
	await _wait(maxf(length - (reveal_at + 0.25) - LINE_SEC * 2.0, 0.0))


## Glowing pastel jellyfish drift lazily past the pier planks.
func _pier_jellyfish(serial: int) -> void:
	var length := _stage.pier_jellyfish()
	await _wait(1.6)
	if serial != _run_serial:
		return
	await _darto(FishingEvents.PIER_JELLYFISH, serial)
	await _wait(maxf(length - 1.6 - LINE_SEC, 0.0))


## A red-and-white coastal buoy with a strapped message capsule drifts past
## the pier: GRAB IT follows it until tapped or carried out to sea.
func _pier_buoy_drift(serial: int) -> void:
	_bottle = _stage.pier_buoy()
	_bottle_is_pier = true
	_bottle_open = true
	_bottle_taken = false
	_say(_darto_name(), TextDb.t(&"fishing.event.pier_buoy.spotted"), LINE_SEC, serial)
	var left := BOTTLE_SEC
	while left > 0.0 and _bottle_open and serial == _run_serial and is_inside_tree():
		await get_tree().process_frame
		if is_inside_tree() and not get_tree().paused:
			left -= get_process_delta_time()
	if serial != _run_serial:
		return
	if _bottle_taken:
		await _wait(0.2)
		await _until_read()
		return
	_close_bottle()
	if not _interrupted and serial == _run_serial:
		await _say_and_wait(_darto_name(), TextDb.t(&"fishing.event.pier_buoy.missed"), serial)


## A brisk ocean squall sweeps wind-slanted rain across the pier and waves.
func _pier_squall(serial: int) -> void:
	_stage.pier_squall(PIER_SQUALL_SEC)
	_hud.set_gloom(0.22, 1.4)
	await _wait(2.0)
	if serial != _run_serial:
		return
	await _darto(FishingEvents.PIER_SQUALL, serial)
	await _wait(PIER_SQUALL_SEC - 2.0 - LINE_SEC - 1.4)
	if serial != _run_serial:
		return
	_hud.set_gloom(0.0, 1.4)
	await _wait(1.4)


## CepatCash's collector pulls right up beside the pier on a pearl-white
## speedboat with a megaphone. Overdue debt brings him out to sea far more often.
func _pier_collector(serial: int) -> void:
	var visit := "free"
	if GameState.get_debt_remaining() > 0:
		if GameState.is_debt_overdue():
			visit = "overdue.%d" % (1 + _random.randi() % PIER_COLLECTOR_OVERDUE_VISITS)
		else:
			visit = str(1 + _random.randi() % PIER_COLLECTOR_VISITS)
	var length := _stage.pier_collector(LINE_SEC * 3.0 + 0.4)
	var collector := TextDb.t(&"speaker.collector")
	await _wait(2.1)
	if serial != _run_serial:
		return
	await _say_and_wait(collector, TextDb.t(StringName("fishing.event.pier_collector.%s.them" % visit)), serial)
	if serial != _run_serial:
		return
	await _say_and_wait(_darto_name(), TextDb.t(StringName("fishing.event.pier_collector.%s.darto" % visit)), serial)
	if serial != _run_serial:
		return
	await _say_and_wait(collector, TextDb.t(StringName("fishing.event.pier_collector.%s.them2" % visit)), serial)
	await _wait(maxf(length - 2.1 - LINE_SEC * 3.0, 0.0))


# --- Words -------------------------------------------------------------------

## A text-only happening in the dialogue box, with TAP TO CONTINUE.
func _read(title: String, text: String, serial: int = -1) -> void:
	if _interrupted or _dialogue.is_playing() or (serial >= 0 and serial != _run_serial):
		return
	_dialogue_ours = true
	_dialogue.play([{"speaker": title, "text": text}] as Array[Dictionary])


## Until the player taps it away, or a bite closes it.
func _until_read() -> void:
	while _dialogue_ours and _dialogue.is_playing() and is_inside_tree():
		await get_tree().process_frame
	_dialogue_ours = false


func _darto(pool: StringName, serial: int = -1) -> void:
	var count := int(DARTO_LINES.get(pool, 0))
	if count <= 0:
		return
	var key := StringName("fishing.event.%s.%d" % [pool, 1 + _random.randi() % count])
	await _say_and_wait(_darto_name(), TextDb.t(key), serial)


func _say(speaker: String, text: String, seconds: float, serial: int = -1) -> void:
	if not _interrupted and (serial < 0 or serial == _run_serial):
		_hud.show_event_caption(speaker, text, seconds)


func _say_and_wait(speaker: String, text: String, serial: int = -1) -> void:
	if serial >= 0 and serial != _run_serial:
		return
	_say(speaker, text, LINE_SEC, serial)
	await _wait(LINE_SEC)


func _darto_name() -> String:
	return TextDb.t(&"speaker.darto")


## Waits game time: a paused game pauses the happening too.
func _wait(seconds: float) -> void:
	if seconds <= 0.0 or not is_inside_tree():
		return
	await get_tree().create_timer(seconds, false).timeout
