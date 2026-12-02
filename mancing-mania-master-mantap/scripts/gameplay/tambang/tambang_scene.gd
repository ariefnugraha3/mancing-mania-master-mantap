extends SpotDuelScene
## Root of tambang.tscn. PULL (Space, or the big button) in the green zone.

var _tambang: TambangController
var _tambang_world: TambangWorld


func _connect_duel() -> void:
	_tambang = _controller as TambangController
	_tambang_world = _world as TambangWorld
	(_hud as TambangHud).setup(_fish)
	_tambang.pulled.connect(_on_pulled)
	_tambang.slipped.connect(_on_slipped)
	_tambang.heave_warned.connect(_on_heave_warned)
	_tambang.heave_started.connect(_on_heave_started)


func _read_input() -> void:
	if InputManager.consume_action_once(&"arm_mash"):
		_tambang.pull()


## The QA bot pulls when the marker is near the zone's centre.
func _play_bot(_delta: float) -> void:
	var snapshot := _tambang.get_snapshot()
	if snapshot["state"] != TambangController.STATE_PULL or snapshot["zone_spent"] or snapshot["stunned"]:
		return
	if absf(float(snapshot["marker"]) - TambangController.ZONE_CENTRE) <= float(snapshot["zone_half"]) * 0.3:
		_tambang.pull()


func _update_world(snapshot: Dictionary) -> void:
	if snapshot.has("rope"):
		var rope := float(snapshot["rope"])
		_tambang_world.set_rope(rope)
		var edge := clampf((absf(rope) - 0.45) / 0.55, 0.0, 1.0)
		var drama_col := UiTokens.SUN_500 if rope >= 0.0 else UiTokens.RED_500
		_hud.set_drama(edge * 0.72, drama_col)


func _on_pulled(quality: StringName) -> void:
	var perfect := quality == TambangController.QUALITY_PERFECT
	_tambang_world.show_pull(perfect)
	if perfect:
		_hud.show_callout("BETOT MANG!!", "MEGA YANK!!", UiTokens.SUN_500, 50, -7.0, 0.65)
		_hud.pulse_drama(0.9, UiTokens.SUN_500)
		_hud.trigger_flash(Color(1.0, 0.96, 0.80, 0.30), 0.22)
		AudioManager.play_sfx(&"box_hit_heavy")
	else:
		_hud.show_callout("TARIK!!", "HEAVE!!", DioramaStyle.BUTTER, 38, 6.0, 0.48)
		_hud.pulse_drama(0.45, UiTokens.SUN_500)
		AudioManager.play_sfx(&"arm_strain", -2.0)


func _on_slipped() -> void:
	_tambang_world.show_slip()
	_hud.show_callout("KEPLESET!!", "MUD SLIP!!", UiTokens.RED_500.lightened(0.28), 46, 9.0, 0.68)
	_hud.pulse_drama(0.65, UiTokens.RED_500)
	_hud.trigger_flash(Color(UiTokens.RED_500.r, UiTokens.RED_500.g, UiTokens.RED_500.b, 0.24), 0.20)
	AudioManager.play_sfx(&"box_dodge", -1.0)


func _on_heave_warned() -> void:
	_tambang_world.show_heave_warning()
	_hud.show_callout("AWAS HENTAK!!", "WATCH OUT!!", UiTokens.TERRACOTTA_500.lightened(0.2), 40, -6.0, 0.55)
	_hud.pulse_drama(0.55, UiTokens.TERRACOTTA_500)
	AudioManager.play_sfx(&"arm_burst_warning")


func _on_heave_started() -> void:
	_tambang_world.show_heave()
	_hud.show_callout("BUSEET KUAT!!", "MEGA FISH PULL!!", UiTokens.RED_500.lightened(0.24), 46, 7.0, 0.62)
	_hud.pulse_drama(0.82, UiTokens.RED_500)
	_hud.trigger_flash(Color(UiTokens.RED_500.r, UiTokens.RED_500.g, UiTokens.RED_500.b, 0.22), 0.20)
	AudioManager.play_sfx(&"box_hit_light")


func _on_finished_fx(player_won: bool) -> void:
	if player_won:
		_hud.show_callout("MENANG 17-AN!!", "TUG CHAMPION!!", UiTokens.SUN_500, 52, -6.0, 1.3)
		_hud.set_drama(0.92, UiTokens.SUN_500)
		_hud.trigger_flash(Color(1.0, 0.96, 0.82, 0.42), 0.32)
		AudioManager.play_sfx(&"arm_win")
	else:
		_hud.show_callout("KEBABLASAN!!", "FACEPLANT!!", UiTokens.RED_500.lightened(0.28), 48, 7.0, 1.3)
		_hud.set_drama(0.75, UiTokens.RED_500)
		_hud.trigger_flash(Color(UiTokens.RED_500.r, UiTokens.RED_500.g, UiTokens.RED_500.b, 0.30), 0.28)
		AudioManager.play_sfx(&"arm_lose")
