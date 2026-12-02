extends SpotDuelScene
## Root of pinang.tscn. LEFT and RIGHT in turn (A and D, or the buttons).

const BOT_INTERVAL_SEC := 0.2

var _pinang: PinangController
var _pinang_world: PinangWorld
var _bot_wait: float = 0.0
var _bot_side: StringName = PinangController.LEFT
var _climb_steps: int = 0


func _connect_duel() -> void:
	_pinang = _controller as PinangController
	_pinang_world = _world as PinangWorld
	(_hud as PinangHud).setup(_fish)
	_pinang.climbed.connect(_on_climbed)
	_pinang.player_slipped.connect(_on_slipped)
	_pinang.fish_climbed.connect(func(_height: float) -> void: _pinang_world.show_fish_climb())
	_pinang.fish_slipped.connect(_on_fish_slipped)


func _read_input() -> void:
	if InputManager.consume_action_once(&"box_dodge_left"):
		_pinang.press(PinangController.LEFT)
	if InputManager.consume_action_once(&"box_dodge_right"):
		_pinang.press(PinangController.RIGHT)


## The QA bot climbs at a steady rhythm.
func _play_bot(delta: float) -> void:
	if _pinang.get_state() != PinangController.STATE_CLIMB:
		return
	_bot_wait -= delta
	if _bot_wait <= 0.0:
		_bot_wait = BOT_INTERVAL_SEC
		var expected := _pinang.get_expected_side()
		_bot_side = expected if expected != &"" else _bot_side
		_pinang.press(_bot_side)


func _update_world(snapshot: Dictionary) -> void:
	if snapshot.has("height"):
		var ph := float(snapshot["height"])
		var fh := float(snapshot["fish_height"])
		_pinang_world.set_heights(ph, fh)
		var leader := maxf(ph, fh)
		var heat := clampf((leader - 0.60) / 0.40, 0.0, 1.0)
		_hud.set_drama(heat * 0.72, UiTokens.SUN_500 if ph >= fh else UiTokens.TERRACOTTA_500)


func _on_climbed(_height: float) -> void:
	_pinang_world.show_climb()
	_climb_steps += 1
	AudioManager.play_sfx(&"arm_mash_click", -5.0)
	if _climb_steps % 4 == 0:
		var tilt := -6.0 if _climb_steps % 8 == 0 else 6.0
		_hud.show_callout("NAIK TERUS!", "KEEP CLIMBING!", DioramaStyle.BUTTER, 36, tilt, 0.42)
		_hud.pulse_drama(0.45, UiTokens.SUN_500)


func _on_slipped(reason: StringName) -> void:
	_pinang_world.show_slip()
	_climb_steps = 0
	var is_grease := reason == PinangController.SLIP_GREASE
	var body := TextDb.t(&"pinang.grease") if is_grease else ""
	_hud.show_banner(TextDb.t(&"pinang.slip"), body, 0.8)
	if is_grease:
		_hud.show_callout("LICIN WOI!!", "SO GREASY!!", UiTokens.SUN_500, 46, 9.0, 0.72)
	else:
		_hud.show_callout("MELOROT!!", "SLIPPED!!", UiTokens.RED_500.lightened(0.28), 46, -9.0, 0.68)
	_hud.pulse_drama(0.68, UiTokens.RED_500)
	_hud.trigger_flash(Color(UiTokens.RED_500.r, UiTokens.RED_500.g, UiTokens.RED_500.b, 0.22), 0.20)
	AudioManager.play_sfx(&"box_dodge")


func _on_fish_slipped() -> void:
	_pinang_world.show_fish_slip()
	_hud.show_callout("IKAN MELOROT!!", "FISH SLIPPED!!", UiTokens.GRASS_500.lightened(0.32), 40, -7.0, 0.60)
	_hud.pulse_drama(0.42, UiTokens.GRASS_500)
	AudioManager.play_sfx(&"event_frog_croak", -4.0)


func _on_finished_fx(player_won: bool) -> void:
	if player_won:
		_hud.show_callout("DAPET HADIAH!!", "PRIZE GRABBED!!", UiTokens.SUN_500, 52, -6.0, 1.3)
		_hud.set_drama(0.95, UiTokens.SUN_500)
		_hud.trigger_flash(Color(1.0, 0.96, 0.82, 0.42), 0.32)
		AudioManager.play_sfx(&"arm_win")
	else:
		_hud.show_callout("YAH MELOROT...", "SLID DOWN...", UiTokens.RED_500.lightened(0.28), 48, 7.0, 1.3)
		_hud.set_drama(0.75, UiTokens.RED_500)
		_hud.trigger_flash(Color(UiTokens.RED_500.r, UiTokens.RED_500.g, UiTokens.RED_500.b, 0.30), 0.28)
		AudioManager.play_sfx(&"arm_lose")
