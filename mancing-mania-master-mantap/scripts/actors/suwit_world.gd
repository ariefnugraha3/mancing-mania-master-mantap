class_name SuwitWorld
extends Node3D
## The Suwit table (GDD 64, 168.10, 172.5, 185.19): Darto and the fish face
## each other across a small round table under one warm lamp. Anime courtroom
## close-up on tells, dramatic table-slam reveal with shockwaves & hit-stop,
## exaggerated shock recoils with dizzy stars & sweat drops, and victory confetti!

const HUD_INSETS := Vector2(110.0, 190.0)
const BLEND_SEC := 0.08

@onready var _set: Node3D = $SuwitSet
@onready var _darto: Node3D = $DartoSuwitPose
@onready var _fish_anchor: Node3D = $FishSuwitPose
@onready var _camera: DioramaCamera = $SuwitCamera

var _darto_rig: Node3D
var _darto_player: AnimationPlayer
var _fish_player: AnimationPlayer
var _fish: Node3D
var _darto_base: Transform3D
var _fish_base: Transform3D
var _table_mid: Vector3 = Vector3.ZERO
var _towards_fish: Vector3 = Vector3.RIGHT
var _fx_root: Node3D

var _hit_stop_left: float = 0.0
var _reveal_serial: int = 0
var _darto_tween: Tween
var _fish_tween: Tween


func _ready() -> void:
	var markers := _set.get_node("Markers")
	_darto.transform = (markers.get_node("DartoSpot") as Node3D).transform
	_fish_anchor.transform = (markers.get_node("FishSpot") as Node3D).transform
	_darto_base = _darto.transform
	_fish_base = _fish_anchor.transform
	_table_mid = (_darto_base.origin + _fish_base.origin) * 0.5 + Vector3.UP * 0.52
	_towards_fish = (_fish_base.origin - _darto_base.origin).slide(Vector3.UP).normalized()
	if _towards_fish.length_squared() < 0.001:
		_towards_fish = Vector3.RIGHT
	_darto_rig = _darto.get_node("Rig") as Node3D
	_darto_player = _darto_rig.get_node("AnimationPlayer")
	_darto_player.play(&"suwit_ready")
	_camera.set_hud_insets(HUD_INSETS)
	var focus_marker := markers.get_node("CameraFocus") as Node3D
	_camera.frame_marker(focus_marker)
	_fx_root = Node3D.new()
	_fx_root.name = "DuelFX"
	add_child(_fx_root)
	SpotDuelWorld.warmup_fx_on(_fx_root, _table_mid)


func _process(delta: float) -> void:
	var dt := minf(delta, 0.1)
	if _hit_stop_left > 0.0:
		_hit_stop_left -= dt
		if _hit_stop_left <= 0.0:
			if _darto_player != null:
				_darto_player.speed_scale = 1.0
			if _fish_player != null:
				_fish_player.speed_scale = 1.0


func setup(fish_id: StringName) -> void:
	_fish = GameData.get_fish(fish_id).model_scene.instantiate()
	_fish.name = "Rig"
	_fish_anchor.add_child(_fish)
	var gloves := _fish.get_node_or_null("AccessoryMeshes/Gloves") as Node3D
	if gloves != null:
		gloves.visible = false
	_fish_player = _fish.get_node("AnimationPlayer")
	_fish_player.play(&"suwit_ready")


func show_round_start() -> void:
	_reveal_serial += 1
	_reset_poses()
	_darto_player.play(&"suwit_ready", BLEND_SEC)
	if _fish_player != null:
		_fish_player.play(&"suwit_ready", BLEND_SEC)


func show_tell(truthful: bool) -> void:
	if _fish_player != null:
		_fish_player.play(&"suwit_tell_true" if truthful else &"suwit_tell_fake", BLEND_SEC)
	if DioramaMotion.is_reduced():
		return
	if truthful:
		if _fish != null:
			DioramaMotion.stretch(_fish, 0.12)
		SpotDuelWorld.spawn_burst_on(_fx_root, _fish_base.origin + Vector3.UP * 0.72, DioramaStyle.BUTTER, 6, 1.8, 3.0, 0.036, 0.30)
	else:
		# Shifty bluff squirm + giant anime sweat drop!
		_kill_tween(false)
		var tw := _fish_anchor.create_tween()
		_fish_tween = tw
		tw.tween_property(_fish_anchor, "basis", _fish_base.basis * Basis(Vector3.UP, 0.24), 0.12)
		tw.tween_property(_fish_anchor, "basis", _fish_base.basis * Basis(Vector3.UP, -0.24), 0.12)
		tw.tween_property(_fish_anchor, "basis", _fish_base.basis, 0.14)
		SpotDuelWorld.spawn_sweat_on(_fx_root, _fish_base.origin + Vector3.UP * 0.78, 3)


func show_charm() -> void:
	if not DioramaMotion.is_reduced():
		SpotDuelWorld.spawn_shockwave_on(_fx_root, _table_mid, UiTokens.SUN_500, 0.08, 0.90, 0.38)
		SpotDuelWorld.spawn_burst_on(_fx_root, _table_mid, DioramaStyle.BUTTER, 16, 3.4, 4.0, 0.048, 0.48)


func show_reveal(outcome: Dictionary) -> void:
	_reveal_serial += 1
	var my_serial := _reveal_serial
	_reset_poses()
	_darto_player.play(StringName("suwit_%s" % outcome["player"]), BLEND_SEC)
	if _fish_player != null:
		_fish_player.play(&"suwit_reveal", BLEND_SEC)

	# Phase 1: Dramatic table-slam clash with hit-stop, shockwave & sparks!
	_trigger_hit_stop(0.07)
	if not DioramaMotion.is_reduced():
		_lunge_both_over_table()
		SpotDuelWorld.spawn_shockwave_on(_fx_root, _table_mid, UiTokens.SUN_500, 0.08, 0.85, 0.34)
		SpotDuelWorld.spawn_shockwave_on(_fx_root, _table_mid, UiTokens.CREAM_50, 0.05, 0.62, 0.26, Vector3(PI * 0.5, 0.0, 0.0))
		SpotDuelWorld.spawn_burst_on(_fx_root, _table_mid, DioramaStyle.BUTTER, 16, 3.8, 5.5, 0.048, 0.42)

	await get_tree().create_timer(0.45).timeout
	if not is_inside_tree() or my_serial != _reveal_serial:
		return

	# Phase 2: Hilarious slapstick win/loss/draw reactions!
	match outcome["outcome"]:
		SuwitController.OUTCOME_WIN:
			_darto_player.play(&"suwit_win", BLEND_SEC)
			if _fish_player != null:
				_fish_player.play(&"suwit_lose", BLEND_SEC)
			DioramaMotion.stretch(_darto_rig, 0.18)
			if not DioramaMotion.is_reduced():
				_play_win_hop(_darto, _darto_base, true)
				_play_shock_recoil(_fish_anchor, _fish_base, _fish, _towards_fish, false)
				SpotDuelWorld.spawn_shockwave_on(_fx_root, _darto_base.origin + Vector3.UP * 0.3, UiTokens.GRASS_500, 0.08, 0.72, 0.34)
				SpotDuelWorld.spawn_dizzy_stars_on(_fish_anchor, 0.88, 1.15)
				SpotDuelWorld.spawn_sweat_on(_fx_root, _fish_base.origin + Vector3.UP * 0.78, 4)
		SuwitController.OUTCOME_LOSS:
			_darto_player.play(&"suwit_lose", BLEND_SEC)
			if _fish_player != null:
				_fish_player.play(&"suwit_win", BLEND_SEC)
			if _fish != null:
				DioramaMotion.stretch(_fish, 0.18)
			if not DioramaMotion.is_reduced():
				_play_win_hop(_fish_anchor, _fish_base, false)
				_play_shock_recoil(_darto, _darto_base, _darto_rig, -_towards_fish, true)
				SpotDuelWorld.spawn_dizzy_stars_on(_darto, 0.88, 1.15)
				SpotDuelWorld.spawn_sweat_on(_fx_root, _darto_base.origin + Vector3.UP * 0.78, 4)
		_:
			# Synchronized cartoon double-take shock!
			_darto_player.play(&"suwit_draw", BLEND_SEC)
			if _fish_player != null:
				_fish_player.play(&"suwit_draw", BLEND_SEC)
			if not DioramaMotion.is_reduced():
				_play_shock_recoil(_darto, _darto_base, _darto_rig, -_towards_fish * 0.55, true)
				_play_shock_recoil(_fish_anchor, _fish_base, _fish, _towards_fish * 0.55, false)
				SpotDuelWorld.spawn_sweat_on(_fx_root, _darto_base.origin + Vector3.UP * 0.78, 3)
				SpotDuelWorld.spawn_sweat_on(_fx_root, _fish_base.origin + Vector3.UP * 0.78, 3)


func show_end(player_won: bool) -> void:
	_reveal_serial += 1
	_reset_poses()
	if player_won:
		_darto_player.play(&"suwit_win", BLEND_SEC)
		if _fish_player != null:
			_fish_player.play(&"suwit_lose", BLEND_SEC)
		DioramaMotion.stretch(_darto_rig, 0.18)
		if not DioramaMotion.is_reduced():
			_play_win_hop(_darto, _darto_base, true)
			_play_shock_recoil(_fish_anchor, _fish_base, _fish, _towards_fish, false)
			SpotDuelWorld.spawn_confetti_on(_fx_root, _table_mid + Vector3.UP * 0.4, 44)
			SpotDuelWorld.spawn_shockwave_on(_fx_root, _table_mid, UiTokens.SUN_500, 0.12, 1.1, 0.5)
			SpotDuelWorld.spawn_dizzy_stars_on(_fish_anchor, 0.82, 2.2)
	else:
		_darto_player.play(&"suwit_lose", BLEND_SEC)
		if _fish_player != null:
			_fish_player.play(&"suwit_win", BLEND_SEC)
		if _fish != null:
			DioramaMotion.stretch(_fish, 0.18)
		if not DioramaMotion.is_reduced():
			_play_win_hop(_fish_anchor, _fish_base, false)
			_play_shock_recoil(_darto, _darto_base, _darto_rig, -_towards_fish, true)
			SpotDuelWorld.spawn_dizzy_stars_on(_darto, 0.82, 2.2)
			SpotDuelWorld.spawn_sweat_on(_fx_root, _darto_base.origin + Vector3.UP * 0.72, 4)


func get_fish_clip() -> StringName:
	return StringName(_fish_player.current_animation) if _fish_player != null else &""


# --- Internals --------------------------------------------------------------

func _trigger_hit_stop(seconds: float) -> void:
	if DioramaMotion.is_reduced():
		return
	_hit_stop_left = maxf(_hit_stop_left, seconds)
	if _darto_player != null:
		_darto_player.speed_scale = 0.08
	if _fish_player != null:
		_fish_player.speed_scale = 0.08


func _lunge_both_over_table() -> void:
	_kill_tween(true)
	_kill_tween(false)
	var d_tw := _darto.create_tween()
	_darto_tween = d_tw
	d_tw.set_parallel(true)
	d_tw.tween_property(_darto, "position", _darto_base.origin + _towards_fish * 0.16 + Vector3.UP * 0.08, 0.12).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	d_tw.tween_property(_darto, "basis", _darto_base.basis * Basis(Vector3.FORWARD, -0.22), 0.12)
	d_tw.chain().set_parallel(true)
	d_tw.tween_property(_darto, "position", _darto_base.origin, 0.24).set_trans(Tween.TRANS_QUAD)
	d_tw.tween_property(_darto, "basis", _darto_base.basis, 0.24)

	var f_tw := _fish_anchor.create_tween()
	_fish_tween = f_tw
	f_tw.set_parallel(true)
	f_tw.tween_property(_fish_anchor, "position", _fish_base.origin - _towards_fish * 0.16 + Vector3.UP * 0.08, 0.12).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	f_tw.tween_property(_fish_anchor, "basis", _fish_base.basis * Basis(Vector3.FORWARD, 0.22), 0.12)
	f_tw.chain().set_parallel(true)
	f_tw.tween_property(_fish_anchor, "position", _fish_base.origin, 0.24).set_trans(Tween.TRANS_QUAD)
	f_tw.tween_property(_fish_anchor, "basis", _fish_base.basis, 0.24)


func _play_win_hop(node: Node3D, base: Transform3D, is_darto: bool) -> void:
	_kill_tween(is_darto)
	var tw := node.create_tween()
	if is_darto:
		_darto_tween = tw
	else:
		_fish_tween = tw
	tw.tween_property(node, "position", base.origin + Vector3.UP * 0.28, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(node, "position", base.origin, 0.22).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)


func _play_shock_recoil(node: Node3D, base: Transform3D, rig: Node3D, back_dir: Vector3, is_darto: bool) -> void:
	_kill_tween(is_darto)
	var tw := node.create_tween()
	if is_darto:
		_darto_tween = tw
	else:
		_fish_tween = tw
	var tilt := Basis(Vector3.FORWARD, 0.52 if is_darto else -0.52)
	tw.set_parallel(true)
	tw.tween_property(node, "position", base.origin + back_dir * 0.24 + Vector3.UP * 0.14, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(node, "basis", base.basis * tilt, 0.16)
	tw.chain().set_parallel(true)
	tw.tween_property(node, "position", base.origin + back_dir * 0.14, 0.22).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	tw.tween_property(node, "basis", base.basis * Basis(Vector3.FORWARD, 0.25 if is_darto else -0.25), 0.22)
	if rig != null:
		DioramaMotion.squash(rig, 0.22)


func _reset_poses() -> void:
	_kill_tween(true)
	_kill_tween(false)
	_darto.transform = _darto_base
	_fish_anchor.transform = _fish_base


func _kill_tween(is_darto: bool) -> void:
	var tw := _darto_tween if is_darto else _fish_tween
	if tw != null and tw.is_valid():
		tw.kill()
	if is_darto:
		_darto_tween = null
	else:
		_fish_tween = null
