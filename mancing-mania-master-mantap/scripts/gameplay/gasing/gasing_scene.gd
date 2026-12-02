extends SpotDuelScene
## Root of gasing.tscn. One button (Space, or the big button): aim, power,
## then a hit each time the ring closes.

const HIT_TEXT: Dictionary[StringName, StringName] = {
	GasingController.HIT_PERFECT: &"gasing.perfect",
	GasingController.HIT_GOOD: &"gasing.good",
	GasingController.HIT_EARLY: &"gasing.early",
	GasingController.HIT_MISS: &"gasing.miss",
}

var _gasing: GasingController
var _gasing_world: GasingWorld
var _aim_shown: bool = false


func _connect_duel() -> void:
	_gasing = _controller as GasingController
	_gasing_world = _world as GasingWorld
	(_hud as GasingHud).setup(_fish)
	_gasing.thrown.connect(_on_thrown)
	_gasing.ring_started.connect(_on_ring_started)
	_gasing.clash_resolved.connect(_on_clash)


func _read_input() -> void:
	if InputManager.consume_action_once(&"arm_mash"):
		_gasing.tap()


## The QA bot locks a straight aim and a strong throw, then taps on impact.
func _play_bot(_delta: float) -> void:
	var snapshot := _gasing.get_snapshot()
	match snapshot["state"]:
		GasingController.STATE_AIM:
			if absf(float(snapshot["aim"])) < 0.08:
				_gasing.tap()
		GasingController.STATE_POWER:
			if float(snapshot["power"]) > 0.93:
				_gasing.tap()
		GasingController.STATE_SPIN:
			if snapshot["ring_active"] and absf(float(snapshot["impact_in"])) <= 0.03:
				_gasing.tap()


func _update_world(snapshot: Dictionary) -> void:
	if not snapshot.has("aim"):
		return
	if snapshot["state"] == GasingController.STATE_AIM and not _aim_shown:
		_aim_shown = true
		_gasing_world.show_aim()
	_gasing_world.set_spins(float(snapshot["player_spin"]), float(snapshot["fish_spin"]))
	var active := bool(snapshot["ring_active"])
	var ring := float(snapshot["ring"])
	_gasing_world.set_ring(ring, active)
	if active:
		_hud.set_drama(clampf(1.0 - ring, 0.0, 1.0) * 0.72, UiTokens.SUN_500)
	else:
		_hud.set_drama(0.0, UiTokens.SUN_500)


func _on_thrown(player_spin: float, fish_spin: float) -> void:
	_gasing_world.show_throw(player_spin, fish_spin, GasingController.SPIN_MIN + GasingController.SPIN_RANGE)
	_hud.show_callout("PUTER TERUS!!", "LET IT SPIN!!", UiTokens.SUN_500, 46, -7.0, 0.65)
	_hud.pulse_drama(0.85, UiTokens.SUN_500)
	_hud.trigger_flash(Color(1.0, 0.96, 0.80, 0.28), 0.22)
	AudioManager.play_sfx(&"sfx_cast_whoosh")
	AudioManager.play_sfx(&"box_hit_light", -3.0)


func _on_ring_started() -> void:
	_hud.show_banner("", TextDb.t(&"gasing.clash"), 0.5)
	_hud.show_callout("SIAP ADU!!", "CLASH INCOMING!!", DioramaStyle.BUTTER, 36, 5.0, 0.45)
	AudioManager.play_sfx(&"arm_burst_warning", -4.0)


func _on_clash(outcome: Dictionary) -> void:
	var hit: StringName = outcome["hit"]
	_gasing_world.show_clash(hit)
	_hud.show_banner(TextDb.t(HIT_TEXT[hit]), "", 0.9)
	match hit:
		GasingController.HIT_PERFECT:
			_hud.show_callout("KLOTAK DUAR!!", "SUPER CLASH!!", UiTokens.SUN_500, 54, -8.0, 0.75)
			_hud.pulse_drama(0.95, UiTokens.SUN_500)
			_hud.trigger_flash(Color(1.0, 0.96, 0.82, 0.36), 0.26)
			AudioManager.play_sfx(&"box_hit_heavy")
		GasingController.HIT_GOOD:
			_hud.show_callout("TRAK!!", "CRACK!!", DioramaStyle.BUTTER, 44, 7.0, 0.6)
			_hud.pulse_drama(0.68, UiTokens.SUN_500)
			AudioManager.play_sfx(&"box_hit_light")
		GasingController.HIT_EARLY:
			_hud.show_callout("KECEPETAN!!", "TOO EARLY!!", UiTokens.RED_500.lightened(0.28), 44, 8.0, 0.62)
			_hud.pulse_drama(0.55, UiTokens.RED_500)
			_hud.trigger_flash(Color(UiTokens.RED_500.r, UiTokens.RED_500.g, UiTokens.RED_500.b, 0.22), 0.20)
			AudioManager.play_sfx(&"box_block")
		_:
			_hud.show_callout("MLESET BONK!!", "WHIFF!!", UiTokens.RED_500.lightened(0.28), 46, -8.0, 0.65)
			_hud.pulse_drama(0.60, UiTokens.RED_500)
			_hud.trigger_flash(Color(UiTokens.RED_500.r, UiTokens.RED_500.g, UiTokens.RED_500.b, 0.24), 0.20)
			AudioManager.play_sfx(&"box_dodge")


func _on_finished_fx(player_won: bool) -> void:
	if player_won:
		_hud.show_callout("GASING JUARA!!", "SPIN CHAMPION!!", UiTokens.SUN_500, 52, -6.0, 1.3)
		_hud.set_drama(0.92, UiTokens.SUN_500)
		_hud.trigger_flash(Color(1.0, 0.96, 0.82, 0.42), 0.32)
		AudioManager.play_sfx(&"box_ko")
	else:
		_hud.show_callout("MOGOK!!", "TOPPLED!!", UiTokens.RED_500.lightened(0.28), 48, 7.0, 1.3)
		_hud.set_drama(0.72, UiTokens.RED_500)
		_hud.trigger_flash(Color(UiTokens.RED_500.r, UiTokens.RED_500.g, UiTokens.RED_500.b, 0.30), 0.28)
		AudioManager.play_sfx(&"arm_lose")
