class_name SilatWorld
extends SpotDuelWorld
## The Silat stage (revision 6.7): a bamboo platform by the river with Darto
## and the fish face to face. Exaggerated martial-arts poses, mid-air flips,
## flying dragon-palm counters, slapstick trips with spinning dizzy stars,
## and shockwave bursts on a steady fixed diorama camera.

const STEP := 0.22
const STEP_SEC := 0.22

var _jab_toggle: bool = false
var _darto_tween: Tween
var _fish_tween: Tween
var _towards_fish: Vector3 = Vector3.RIGHT


func _hud_insets() -> Vector2:
	return Vector2(110.0, 0.40)


func _build() -> void:
	_towards_fish = (_fish_base.origin - _darto_base.origin).slide(Vector3.UP).normalized()
	if _towards_fish.length_squared() < 0.001:
		_towards_fish = Vector3.RIGHT


func show_move(move: StringName) -> void:
	play_fish(&"box_block", 0.04)
	_perform_jurus(_fish_anchor, _fish_base, _fish, move, false)
	if not DioramaMotion.is_reduced():
		var pos := _fish_base.origin + Vector3.UP * 0.35
		spawn_shockwave(pos, UiTokens.LAKE_500, 0.06, 0.48, 0.28, Vector3(PI * 0.5, 0.0, 0.0))
		spawn_burst(_fish_base.origin + Vector3.UP * 0.06, DioramaStyle.VANILLA, 8, 2.0, 5.5, 0.05, 0.32)


func show_answer(move: StringName, correct: bool) -> void:
	if correct:
		_jab_toggle = not _jab_toggle
		play_darto(&"box_jab" if _jab_toggle else &"box_cross", 0.04)
		_perform_jurus(_darto, _darto_base, _darto_rig, move, true)
		if not DioramaMotion.is_reduced():
			var pos := _darto_base.origin + _towards_fish * 0.24 + Vector3.UP * 0.42
			spawn_shockwave(pos, UiTokens.SUN_500, 0.06, 0.52, 0.26, Vector3(PI * 0.5, 0.0, 0.0))
			spawn_burst(pos, DioramaStyle.BUTTER, 10, 2.8, 5.0, 0.045, 0.32)
	else:
		play_darto(&"box_hit_left", 0.04)
		_play_slapstick_trip(_darto, _darto_base, _darto_rig)
		if not DioramaMotion.is_reduced():
			spawn_sweat(_darto, 0.78, 4)
			spawn_dizzy_stars(_darto, 0.94, 1.2)


func show_round(outcome: StringName) -> void:
	var mid := (_darto_base.origin + _fish_base.origin) * 0.5 + Vector3.UP * 0.42
	if outcome == SilatController.OUTCOME_COUNTER:
		play_darto(&"box_cross", 0.03)
		play_fish(&"box_hit", 0.03)
		trigger_hit_stop(0.09)
		_play_flying_finisher(_darto, _darto_base, _fish_anchor, _fish_base, _fish, _towards_fish)
		if not DioramaMotion.is_reduced():
			spawn_shockwave(mid, UiTokens.SUN_500, 0.10, 0.95, 0.38, Vector3(PI * 0.5, 0.0, 0.0))
			spawn_shockwave(mid, UiTokens.CREAM_50, 0.06, 0.72, 0.30, Vector3.ZERO)
			spawn_burst(mid, DioramaStyle.BUTTER, 18, 4.2, 5.5, 0.055, 0.48)
			spawn_sweat(_fish_anchor, 0.78, 4)
			spawn_dizzy_stars(_fish_anchor, 0.95, 1.35)
	else:
		play_fish(&"arm_burst", 0.03)
		play_darto(&"box_hit_left", 0.03)
		trigger_hit_stop(0.07)
		_play_flying_finisher(_fish_anchor, _fish_base, _darto, _darto_base, _darto_rig, -_towards_fish)
		if not DioramaMotion.is_reduced():
			spawn_shockwave(mid, UiTokens.TERRACOTTA_500, 0.08, 0.82, 0.34, Vector3(PI * 0.5, 0.0, 0.0))
			spawn_burst(mid, UiTokens.RED_500, 14, 3.6, 6.0, 0.05, 0.44)
			spawn_sweat(_darto, 0.78, 4)
			spawn_dizzy_stars(_darto, 0.95, 1.35)
	queue_idle()


func show_end(player_won: bool) -> void:
	_kill_tween(true)
	_kill_tween(false)
	_darto.transform = _darto_base
	_fish_anchor.transform = _fish_base
	if player_won:
		play_darto(&"box_win")
		play_fish(&"box_ko")
		DioramaMotion.stretch(_darto_rig, 0.16)
		if not DioramaMotion.is_reduced():
			var jump := _darto.create_tween()
			jump.tween_property(_darto, "position", _darto_base.origin + Vector3.UP * 0.34, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			jump.tween_property(_darto, "position", _darto_base.origin, 0.20).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
			_darto_tween = jump
			spawn_confetti(_darto_base.origin + Vector3.UP * 0.75, 42)
			spawn_shockwave(_darto_base.origin + Vector3.UP * 0.12, UiTokens.SUN_500, 0.12, 1.1, 0.5)
			spawn_dizzy_stars(_fish_anchor, 0.75, 2.2)
	else:
		play_darto(&"box_ko")
		play_fish(&"dance_win")
		if _fish != null:
			DioramaMotion.stretch(_fish, 0.16)
		if not DioramaMotion.is_reduced():
			spawn_dizzy_stars(_darto, 0.75, 2.2)
			spawn_sweat(_darto, 0.65, 4)


## Exaggerated martial-arts jurus: side dashes with lean, acrobatic 360 jump
## flips on UP, and comical pancake matrix-ducks on DOWN.
func _perform_jurus(node: Node3D, base: Transform3D, rig: Node3D, move: StringName, is_darto: bool) -> void:
	_kill_tween(is_darto)
	node.transform = base
	var reduced := DioramaMotion.is_reduced()
	var step := STEP * (0.35 if reduced else 1.0)
	var tween := node.create_tween()
	if is_darto:
		_darto_tween = tween
	else:
		_fish_tween = tween

	match move:
		SilatController.LEFT, SilatController.RIGHT:
			var side := -1.0 if move == SilatController.LEFT else 1.0
			var offset := DioramaStyle.screen_right() * side * step + Vector3.UP * (0.06 if not reduced else 0.0)
			var lean_rot := base.basis * Basis(Vector3.FORWARD, side * (0.0 if reduced else 0.38))
			tween.set_parallel(true)
			tween.tween_property(node, "position", base.origin + offset, STEP_SEC * 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tween.tween_property(node, "basis", lean_rot, STEP_SEC * 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tween.chain().set_parallel(true)
			tween.tween_property(node, "position", base.origin, STEP_SEC * 0.65).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
			tween.tween_property(node, "basis", base.basis, STEP_SEC * 0.65).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
			if rig != null:
				DioramaMotion.stretch(rig, 0.12)
		SilatController.UP:
			var jump_h := 0.14 if reduced else 0.38
			var base_rot := base.basis.get_euler()
			var spin_rot := base_rot + (Vector3(0.0, TAU, 0.0) if is_darto else Vector3(-TAU, 0.0, 0.0))
			if reduced:
				spin_rot = base_rot
			tween.set_parallel(true)
			tween.tween_property(node, "position", base.origin + Vector3.UP * jump_h, STEP_SEC * 0.52).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tween.tween_property(node, "rotation", spin_rot, STEP_SEC * 1.05).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tween.chain().tween_property(node, "position", base.origin, STEP_SEC * 0.55).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
			tween.tween_callback(func() -> void: node.transform = base)
			if rig != null:
				DioramaMotion.stretch(rig, 0.16)
		SilatController.DOWN:
			var drop := Vector3.DOWN * (0.04 if reduced else 0.10)
			tween.tween_property(node, "position", base.origin + drop, STEP_SEC * 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tween.tween_property(node, "position", base.origin, STEP_SEC * 0.7).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
			if rig != null:
				DioramaMotion.squash(rig, 0.24 if not reduced else 0.08)


## Comical sandal-trip wobble when Darto presses the wrong silat move.
func _play_slapstick_trip(node: Node3D, base: Transform3D, rig: Node3D) -> void:
	_kill_tween(true)
	node.transform = base
	if DioramaMotion.is_reduced():
		if rig != null:
			DioramaMotion.squash(rig, 0.1)
		return
	var tween := node.create_tween()
	_darto_tween = tween
	var tip_left := base.basis * Basis(Vector3.FORWARD, 0.52) * Basis(Vector3.UP, 0.35)
	var tip_right := base.basis * Basis(Vector3.FORWARD, -0.36) * Basis(Vector3.UP, -0.25)
	tween.set_parallel(true)
	tween.tween_property(node, "position", base.origin - _towards_fish * 0.16 + Vector3.UP * 0.12, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(node, "basis", tip_left, 0.14)
	tween.chain().set_parallel(true)
	tween.tween_property(node, "position", base.origin - _towards_fish * 0.10, 0.16).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	tween.tween_property(node, "basis", tip_right, 0.16)
	tween.chain().set_parallel(true)
	tween.tween_property(node, "position", base.origin, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(node, "basis", base.basis, 0.22)
	if rig != null:
		DioramaMotion.squash(rig, 0.22)


## Attacker leaps across the bamboo deck; defender cartwheels backward in shock!
func _play_flying_finisher(attacker: Node3D, att_base: Transform3D, defender: Node3D, def_base: Transform3D, def_rig: Node3D, dir: Vector3) -> void:
	_kill_tween(true)
	_kill_tween(false)
	attacker.transform = att_base
	defender.transform = def_base
	if DioramaMotion.is_reduced():
		if def_rig != null:
			DioramaMotion.squash(def_rig, 0.14)
		return

	var att_is_darto := attacker == _darto
	var lunge_spot := att_base.origin.lerp(def_base.origin, 0.62) + Vector3.UP * 0.22
	var a_tw := attacker.create_tween()
	if att_is_darto:
		_darto_tween = a_tw
	else:
		_fish_tween = a_tw
	a_tw.tween_property(attacker, "position", lunge_spot, 0.15).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	a_tw.tween_interval(0.14)
	a_tw.tween_property(attacker, "position", att_base.origin, 0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)

	var knock_spot := def_base.origin + dir * 0.48 + Vector3.UP * 0.26
	var bounce_spot := def_base.origin + dir * 0.32
	var def_euler := def_base.basis.get_euler()
	var tumble_euler := def_euler + Vector3(0.0, 0.0, -TAU if att_is_darto else TAU)
	var d_tw := defender.create_tween()
	if att_is_darto:
		_fish_tween = d_tw
	else:
		_darto_tween = d_tw
	d_tw.tween_interval(0.08)
	d_tw.set_parallel(true)
	d_tw.tween_property(defender, "position", knock_spot, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	d_tw.tween_property(defender, "rotation", tumble_euler, 0.38).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	d_tw.chain().tween_property(defender, "position", bounce_spot, 0.20).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	d_tw.tween_property(defender, "position", def_base.origin, 0.30).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	d_tw.tween_callback(func() -> void: defender.transform = def_base)
	if def_rig != null:
		DioramaMotion.squash(def_rig, 0.26)


func _kill_tween(is_darto: bool) -> void:
	var tw := _darto_tween if is_darto else _fish_tween
	if tw != null and tw.is_valid():
		tw.kill()
	if is_darto:
		_darto_tween = null
	else:
		_fish_tween = null
