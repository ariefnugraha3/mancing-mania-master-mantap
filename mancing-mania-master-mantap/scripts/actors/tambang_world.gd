class_name TambangWorld
extends SpotDuelWorld
## The Tug of War field (revision 6.7): a grassy bank by the reservoir with
## chalk lines. Darto and the fish lean way back straining on a twanging rope
## with a fluttering red flag, kicking dirt clods, slipping into slapstick
## pratfalls with dizzy stars, and catapulting the loser across the chalk line!

## How far the tug slides at the ends of the rope range, in metres.
const SLIDE := 0.44
const FOLLOW := 11.0
const ROPE_RADIUS := 0.024
const HAND_HEIGHT := 0.42

var _across: Vector3 = Vector3.RIGHT
var _rope: MeshInstance3D
var _flag: Node3D
var _flag_cloth: MeshInstance3D
var _shown: float = 0.0
var _target: float = 0.0
var _clock: float = 0.0
var _darto_lean: float = 0.16
var _fish_lean: float = 0.16
var _rope_twang: float = 0.0
var _slip_timer: float = 0.0
var _heave_timer: float = 0.0
var _fish_hop: float = 0.0
var _fx_cd: float = 0.0
var _ended: bool = false
var _end_tween: Tween


func _hud_insets() -> Vector2:
	return Vector2(110.0, 0.46)


func _darto_idle() -> StringName:
	return &"arm_idle_grip"


func _fish_idle() -> StringName:
	return &"arm_idle"


func _fish_win() -> StringName:
	return &"arm_win"


func _fish_lose() -> StringName:
	return &"arm_lose"


func _build() -> void:
	_across = (_fish_base.origin - _darto_base.origin).slide(Vector3.UP).normalized()
	if _across.length_squared() < 0.001:
		_across = Vector3.RIGHT
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = ROPE_RADIUS
	cylinder.bottom_radius = ROPE_RADIUS
	cylinder.height = 1.0
	cylinder.radial_segments = 10
	cylinder.rings = 1
	_rope = part(cylinder, DioramaStyle.CARAMEL, "Rope")
	add_child(_rope)
	_flag = Node3D.new()
	_flag.name = "Flag"
	add_child(_flag)
	var cloth := BoxMesh.new()
	cloth.size = Vector3(0.014, 0.13, 0.15)
	_flag_cloth = part(cloth, UiTokens.RED_500, "Cloth")
	_flag_cloth.position = Vector3(0.0, -0.075, 0.0)
	_flag.add_child(_flag_cloth)
	var knot := SphereMesh.new()
	knot.radius = 0.044
	knot.height = 0.075
	_flag.add_child(part(knot, UiTokens.RED_500.darkened(0.15), "Knot"))
	_place_rope()


func _process(delta: float) -> void:
	var dt := minf(delta, 0.1)
	_clock += dt
	_step_cinematics(dt)
	_shown = lerpf(_shown, _target, minf(dt * FOLLOW, 1.0))
	if _ended:
		return

	var reduced := DioramaMotion.is_reduced()
	_darto_lean = lerpf(_darto_lean, 0.18 + clampf(_shown, 0.0, 1.0) * 0.16, minf(dt * 6.5, 1.0))
	_fish_lean = lerpf(_fish_lean, 0.18 + clampf(-_shown, 0.0, 1.0) * 0.18, minf(dt * 6.5, 1.0))
	_rope_twang = maxf(_rope_twang - dt * 4.5, 0.0)
	_slip_timer = maxf(_slip_timer - dt, 0.0)
	_heave_timer = maxf(_heave_timer - dt, 0.0)
	_fish_hop = maxf(_fish_hop - dt * 1.9, 0.0)

	var offset := -_across * _shown * SLIDE
	var urgency := absf(_shown)
	var stomp_rate := lerpf(11.0, 19.0, urgency)
	var darto_stomp := 0.0 if reduced else absf(sin(_clock * stomp_rate)) * (0.035 + urgency * 0.03)
	var fish_stomp := 0.0 if reduced else absf(sin(_clock * stomp_rate + 1.5)) * (0.035 + urgency * 0.03)
	var slip_flop := 0.0 if reduced else sin(clampf(_slip_timer / 0.45, 0.0, 1.0) * PI)
	var fish_air := 0.0 if reduced else sin(clampf(_fish_hop / 0.28, 0.0, 1.0) * PI) * 0.24

	# Darto digs heels in & leans away from the rope (or flops on a mud slip!).
	var d_pos := _darto_base.origin + offset + Vector3.UP * (darto_stomp + slip_flop * 0.08) - _across * (slip_flop * 0.12)
	var d_lean := 0.0 if reduced else (_darto_lean + slip_flop * 0.62 + sin(_clock * 28.0) * 0.035)
	_darto.position = d_pos
	_darto.basis = _darto_base.basis * Basis(Vector3.FORWARD, d_lean) * Basis(Vector3.UP, 0.0 if reduced else sin(_clock * stomp_rate) * 0.08)

	# Fish leans way back straining (or pops airborne when yanked by a PERFECT pull!).
	var f_pos := _fish_base.origin + offset + Vector3.UP * (fish_stomp + fish_air)
	var f_lean := 0.0 if reduced else (-_fish_lean + (0.45 if fish_air > 0.04 else 0.0) + sin(_clock * 26.0 + 0.9) * 0.04)
	_fish_anchor.position = f_pos
	_fish_anchor.basis = _fish_base.basis * Basis(Vector3.FORWARD, f_lean) * Basis(Vector3.UP, 0.0 if reduced else sin(_clock * stomp_rate + 1.5) * 0.1)

	# Periodic dirt clods & panic sweat while straining near the edge.
	if not reduced:
		_fx_cd -= dt
		if _fx_cd <= 0.0:
			_fx_cd = lerpf(0.42, 0.18, urgency)
			if urgency > 0.25 or _heave_timer > 0.0:
				spawn_burst(_darto.position + Vector3.UP * 0.05, DioramaStyle.BARK, 4, 1.5, 6.0, 0.04, 0.28)
				spawn_burst(_fish_anchor.position + Vector3.UP * 0.05, DioramaStyle.BARK, 4, 1.5, 6.0, 0.04, 0.28)
			if _shown < -0.42 or _heave_timer > 0.0:
				spawn_sweat(_darto, 0.78, 2)
			elif _shown > 0.42:
				spawn_sweat(_fish_anchor, 0.78, 2)

	_place_rope()


## `rope` is the match, -1 (fish's line) to 1 (Darto's line).
func set_rope(rope: float) -> void:
	_target = clampf(rope, -1.0, 1.0)


func show_pull(perfect: bool) -> void:
	play_darto(&"arm_push_hard" if perfect else &"arm_push_light", 0.04)
	_darto_player.queue(_darto_idle())
	play_fish(&"arm_idle", 0.08)
	_darto_lean = 0.56 if perfect else 0.36
	_rope_twang = 1.0 if perfect else 0.55
	if perfect:
		_fish_hop = 0.28
		trigger_hit_stop(0.06)
	if _fish != null:
		DioramaMotion.squash(_fish, 0.16 if perfect else 0.07)
	DioramaMotion.stretch(_darto_rig, 0.14 if perfect else 0.07)
	if not DioramaMotion.is_reduced():
		var flag_pos := _flag.global_position
		spawn_burst(_darto.position + Vector3.UP * 0.06, DioramaStyle.VANILLA, 10 if perfect else 6, 2.5, 6.5, 0.05, 0.35)
		if perfect:
			spawn_shockwave(flag_pos, UiTokens.SUN_500, 0.06, 0.72, 0.32, Vector3(0.0, 0.0, PI * 0.5))
			spawn_burst(flag_pos, DioramaStyle.BUTTER, 14, 3.6, 5.5, 0.048, 0.40)
			spawn_sweat(_fish_anchor, 0.80, 4)


func show_slip() -> void:
	play_darto(&"arm_recover", 0.04)
	_darto_player.queue(_darto_idle())
	_slip_timer = 0.45
	_rope_twang = 0.7
	DioramaMotion.squash(_darto_rig, 0.22)
	if not DioramaMotion.is_reduced():
		spawn_burst(_darto.position + Vector3.UP * 0.08, DioramaStyle.BARK, 12, 2.8, 7.0, 0.055, 0.42)
		spawn_dizzy_stars(_darto, 0.90, 1.1)
		spawn_sweat(_darto, 0.76, 4)


func show_heave_warning() -> void:
	_fish_lean = 0.46
	if _fish != null:
		DioramaMotion.stretch(_fish, 0.15)
	if not DioramaMotion.is_reduced():
		spawn_shockwave(_fish_anchor.position + Vector3.UP * 0.38, UiTokens.TERRACOTTA_500, 0.08, 0.68, 0.36)
		spawn_sweat(_darto, 0.78, 3)


func show_heave() -> void:
	play_fish(&"arm_burst", 0.04)
	_fish_lean = 0.62
	_heave_timer = 0.55
	_rope_twang = 1.0
	trigger_hit_stop(0.05)
	if _fish != null:
		_fish_player.queue(_fish_idle())
		DioramaMotion.stretch(_fish, 0.16)
	DioramaMotion.squash(_darto_rig, 0.14)
	if not DioramaMotion.is_reduced():
		spawn_shockwave(_flag.global_position, UiTokens.RED_500, 0.08, 0.78, 0.34, Vector3(0.0, 0.0, PI * 0.5))
		spawn_burst(_darto.position + Vector3.UP * 0.06, DioramaStyle.BARK, 12, 3.0, 6.0, 0.055, 0.4)
		spawn_sweat(_darto, 0.78, 4)


func show_end(player_won: bool) -> void:
	_ended = true
	_target = 1.0 if player_won else -1.0
	_shown = _target
	play_darto(&"arm_win" if player_won else &"arm_lose")
	play_fish(_fish_lose() if player_won else _fish_win())
	trigger_hit_stop(0.08)
	if _end_tween != null and _end_tween.is_valid():
		_end_tween.kill()

	var offset := -_across * _target * SLIDE
	if DioramaMotion.is_reduced():
		_darto.position = _darto_base.origin + offset
		_fish_anchor.position = _fish_base.origin + offset
		_place_rope()
		return

	_rope.visible = false
	_flag.visible = false
	if player_won:
		# Fish catapults head-over-tail across Darto's chalk line while Darto leaps!
		var d_end := _darto_base.origin + offset
		var f_start := _fish_anchor.position
		var f_land := _darto_base.origin + _across * 0.18
		var f_apex := f_start.lerp(f_land, 0.5) + Vector3.UP * 0.75
		_end_tween = create_tween()
		_end_tween.set_parallel(true)
		_end_tween.tween_property(_darto, "position", d_end + Vector3.UP * 0.30, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_end_tween.tween_property(_darto, "basis", _darto_base.basis, 0.22)
		_end_tween.tween_property(_fish_anchor, "position", f_apex, 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_end_tween.tween_property(_fish_anchor, "rotation", _fish_base.basis.get_euler() + Vector3(0.0, 0.0, TAU * 1.25), 0.56)
		_end_tween.chain().set_parallel(true)
		_end_tween.tween_property(_darto, "position", d_end, 0.22).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		_end_tween.tween_property(_fish_anchor, "position", f_land, 0.30).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		_end_tween.chain().tween_callback(func() -> void:
			spawn_burst(f_land + Vector3.UP * 0.08, DioramaStyle.BARK, 14, 2.8, 6.5, 0.06, 0.45)
			spawn_dizzy_stars(_fish_anchor, 0.62, 2.2))
		spawn_confetti(d_end + Vector3.UP * 0.8, 44)
		spawn_shockwave(d_end + Vector3.UP * 0.2, UiTokens.SUN_500, 0.12, 1.1, 0.5)
	else:
		# Darto slides flat across the fish's line in a cloud of mud & dizzy stars!
		var f_end := _fish_base.origin + offset
		var d_land := _fish_base.origin - _across * 0.22
		var d_apex := _darto.position.lerp(d_land, 0.5) + Vector3.UP * 0.45
		_end_tween = create_tween()
		_end_tween.set_parallel(true)
		_end_tween.tween_property(_fish_anchor, "position", f_end + Vector3.UP * 0.24, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_end_tween.tween_property(_fish_anchor, "basis", _fish_base.basis, 0.22)
		_end_tween.tween_property(_darto, "position", d_apex, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_end_tween.tween_property(_darto, "rotation", _darto_base.basis.get_euler() + Vector3(0.0, 0.0, -PI * 0.55), 0.42)
		_end_tween.chain().set_parallel(true)
		_end_tween.tween_property(_fish_anchor, "position", f_end, 0.22).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		_end_tween.tween_property(_darto, "position", d_land, 0.26).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		_end_tween.chain().tween_callback(func() -> void:
			spawn_burst(d_land + Vector3.UP * 0.08, DioramaStyle.BARK, 14, 2.8, 6.5, 0.06, 0.45)
			spawn_dizzy_stars(_darto, 0.62, 2.2))


func get_shown_rope() -> float:
	return _shown


func _place_rope() -> void:
	if _rope == null or not _rope.visible:
		return
	var twang := 0.0 if DioramaMotion.is_reduced() else sin(_clock * 54.0) * _rope_twang * 0.045
	var from := _darto.position + Vector3.UP * (HAND_HEIGHT + twang * 0.4) + _across * 0.16
	var to := _fish_anchor.position + Vector3.UP * (HAND_HEIGHT - twang * 0.4) - _across * 0.12
	var length := maxf(from.distance_to(to), 0.05)
	var middle := (from + to) * 0.5 + Vector3.UP * twang
	var direction := (to - from).normalized()
	var basis := Basis(Quaternion(Vector3.UP, direction))
	_rope.transform = Transform3D(basis * Basis.from_scale(Vector3(1.0, length, 1.0)), middle)
	_flag.position = middle
	var flutter := 0.0 if DioramaMotion.is_reduced() else sin(_clock * 22.0) * (0.22 + _rope_twang * 0.55)
	_flag.rotation = Vector3(flutter * 0.6, atan2(-direction.z, direction.x), flutter)
