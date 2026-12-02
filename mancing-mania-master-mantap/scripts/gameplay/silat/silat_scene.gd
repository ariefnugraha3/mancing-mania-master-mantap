extends SpotDuelScene
## Root of silat.tscn. The four arrows (S D J K, or the buttons) answer the
## fish's sequence.

const ACTIONS: Dictionary[StringName, StringName] = {
	&"dance_lane_1": SilatController.LEFT,
	&"dance_lane_2": SilatController.DOWN,
	&"dance_lane_3": SilatController.UP,
	&"dance_lane_4": SilatController.RIGHT,
}
const BOT_DELAY_SEC := 0.25
const OUTCOME_TEXT: Dictionary[StringName, StringName] = {
	SilatController.OUTCOME_COUNTER: &"silat.counter",
	SilatController.OUTCOME_WRONG: &"silat.wrong",
	SilatController.OUTCOME_SLOW: &"silat.slow",
}
const FISH_CALLS_ID: Array[String] = ["HIYAA!", "WUSS!", "CESS!", "HAAP!"]
const FISH_CALLS_EN: Array[String] = ["HIYAA!", "WHOOSH!", "SWISH!", "HUP!"]
const DARTO_CALLS_ID: Array[String] = ["CIAAT!", "WUSHH!", "HAP!", "MANTAP!"]
const DARTO_CALLS_EN: Array[String] = ["KIAI!", "WHAM!", "SNAP!", "SLICK!"]

var _silat: SilatController
var _silat_world: SilatWorld
var _bot_wait: float = 0.0
var _step_counter: int = 0


func _connect_duel() -> void:
	_silat = _controller as SilatController
	_silat_world = _world as SilatWorld
	_silat.show_step.connect(_on_fish_move)
	_silat.input_checked.connect(_on_input)
	_silat.round_resolved.connect(_on_round)


func _read_input() -> void:
	for action: StringName in ACTIONS:
		if InputManager.consume_action_once(action):
			_silat.press(ACTIONS[action])


## The QA bot matches each shown move a quarter second after it appears.
func _play_bot(delta: float) -> void:
	if _silat.get_state() != SilatController.STATE_INPUT:
		_bot_wait = BOT_DELAY_SEC
		return
	_bot_wait -= delta
	if _bot_wait <= 0.0:
		_bot_wait = BOT_DELAY_SEC
		var move := _silat.get_current_move()
		if move != &"":
			_silat.press(move)


func _on_fish_move(move: StringName) -> void:
	_silat_world.show_move(move)
	var snap := _silat.get_snapshot()
	var opening_move := int(snap.get("input_index", 0)) == 0
	if opening_move:
		# Clear any lingering fish-name intro banner the instant Round 1 begins
		# so the fighters, IKUTI JURUS!, and comic callout never overlap it.
		if int(snap.get("round", 0)) == 1 and _hud.get_banner_text() != "":
			_hud.show_banner("", "", 0.0)
		var idx := _step_counter % FISH_CALLS_ID.size()
		_step_counter += 1
		var tilt := -6.0 if idx % 2 == 0 else 6.0
		_hud.show_callout(FISH_CALLS_ID[idx], FISH_CALLS_EN[idx], UiTokens.LAKE_500.lightened(0.42), 34, tilt, 0.36)
		_hud.pulse_drama(0.28, UiTokens.LAKE_500)
	AudioManager.play_sfx(&"box_glove_swing", -6.0)


func _on_input(move: StringName, correct: bool) -> void:
	_silat_world.show_answer(move, correct)
	if correct:
		var idx := _step_counter % DARTO_CALLS_ID.size()
		_step_counter += 1
		var tilt := 7.0 if idx % 2 == 0 else -7.0
		_hud.show_callout(DARTO_CALLS_ID[idx], DARTO_CALLS_EN[idx], DioramaStyle.BUTTER, 38, tilt, 0.38)
		_hud.pulse_drama(0.48, UiTokens.SUN_500)
		AudioManager.play_sfx(&"box_dodge", -2.0)
	else:
		_hud.show_callout("SALAH JURUS?!", "WHOOPS?!", UiTokens.RED_500.lightened(0.26), 44, 9.0, 0.65)
		_hud.pulse_drama(0.65, UiTokens.RED_500)
		_hud.trigger_flash(Color(UiTokens.RED_500.r, UiTokens.RED_500.g, UiTokens.RED_500.b, 0.24), 0.2)
		AudioManager.play_sfx(&"box_hit_light", -2.0)


func _on_round(outcome: Dictionary) -> void:
	var result: StringName = outcome["outcome"]
	_silat_world.show_round(result)
	_hud.show_banner(TextDb.t(OUTCOME_TEXT[result]), "", SilatController.REVEAL_SEC)
	if result == SilatController.OUTCOME_COUNTER:
		_hud.show_callout("JEDERR!!", "DRAGON PALM!!", UiTokens.SUN_500, 54, -8.0, 0.85)
		_hud.pulse_drama(0.95, UiTokens.SUN_500)
		_hud.trigger_flash(Color(1.0, 0.96, 0.80, 0.36), 0.26)
		AudioManager.play_sfx(&"box_hit_heavy")
	elif result == SilatController.OUTCOME_SLOW:
		_hud.show_callout("KELAMAAN!!", "TOO SLOW!!", UiTokens.RED_500.lightened(0.25), 46, 8.0, 0.8)
		_hud.pulse_drama(0.75, UiTokens.RED_500)
		_hud.trigger_flash(Color(UiTokens.RED_500.r, UiTokens.RED_500.g, UiTokens.RED_500.b, 0.26), 0.22)
		AudioManager.play_sfx(&"box_hit_heavy", -3.0)
	else:
		_hud.show_callout("PLAK!!", "SMACK!!", UiTokens.RED_500.lightened(0.25), 48, 8.0, 0.8)
		_hud.pulse_drama(0.75, UiTokens.RED_500)
		_hud.trigger_flash(Color(UiTokens.RED_500.r, UiTokens.RED_500.g, UiTokens.RED_500.b, 0.26), 0.22)
		AudioManager.play_sfx(&"box_hit_heavy", -3.0)


func _on_finished_fx(player_won: bool) -> void:
	if player_won:
		_hud.show_callout("PENDEKAR EMPANG!!", "SILAT MASTER!!", UiTokens.SUN_500, 54, -6.0, 1.3)
		_hud.set_drama(0.9, UiTokens.SUN_500)
		_hud.trigger_flash(Color(1.0, 0.96, 0.82, 0.42), 0.32)
		AudioManager.play_sfx(&"box_ko")
	else:
		_hud.show_callout("AMPUN SUHU...", "OUT-KUNG-FU'D...", UiTokens.RED_500.lightened(0.28), 46, 6.0, 1.3)
		_hud.set_drama(0.7, UiTokens.RED_500)
		_hud.trigger_flash(Color(UiTokens.RED_500.r, UiTokens.RED_500.g, UiTokens.RED_500.b, 0.30), 0.28)
		AudioManager.play_sfx(&"arm_lose")
