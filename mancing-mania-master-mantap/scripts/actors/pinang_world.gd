class_name PinangWorld
extends SpotDuelWorld
## The Greased Pole (revision 6.7): two tall greased poles on the pier with
## prizes hanging from a ring at the top. Exaggerated hug-and-shimmy climbing,
## glistening grease splatters, hilarious spinning slide-downs with dizzy stars,
## upward summit-tracking cinema camera, and festive 17-an prize confetti!

const DEFAULT_CLIMB := 1.35
const FOLLOW := 12.0
const GREASE_COLOR := Color("f0c44d")

var _climb: float = DEFAULT_CLIMB
var _shown: Vector2 = Vector2.ZERO
var _target: Vector2 = Vector2.ZERO
var _grab_toggle: bool = false
var _fish_toggle: bool = false
var _clock: float = 0.0
var _darto_rock: float = 0.0
var _fish_rock: float = 0.0
var _darto_slip_timer: float = 0.0
var _fish_slip_timer: float = 0.0
var _darto_spin: float = 0.0
var _fish_spin: float = 0.0
var _sweat_cd: float = 0.0
var _ended: bool = false
var _end_tween: Tween


func _hud_insets() -> Vector2:
	return Vector2(110.0, 0.30)


func _darto_idle() -> StringName:
	return &"arm_idle_grip"


func _fish_idle() -> StringName:
	return &"arm_idle"


func _build() -> void:
	if has_marker("DartoSpot") and marker("DartoSpot").has_meta(&"climb_height"):
		_climb = float(marker("DartoSpot").get_meta(&"climb_height"))
	# Add subtle glistening oil rings along each pole so the grease reads!
	var oil_mat := StandardMaterial3D.new()
	oil_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	oil_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	oil_mat.albedo_color = Color(GREASE_COLOR.r, GREASE_COLOR.g, GREASE_COLOR.b, 0.45)
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.09
	ring_mesh.outer_radius = 0.118
	ring_mesh.rings = 14
	ring_mesh.ring_segments = 6
	for base_pos: Vector3 in [_darto_base.origin, _fish_base.origin]:
		for step: int in [1, 2, 3]:
			var sheen := MeshInstance3D.new()
			sheen.mesh = ring_mesh
			sheen.material_override = oil_mat
			sheen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			sheen.position = base_pos + Vector3.UP * (_climb * (0.22 * float(step) + 0.14))
			add_child(sheen)


func _process(delta: float) -> void:
	var dt := minf(delta, 0.1)
	_clock += dt
	_step_cinematics(dt)
	_shown = _shown.lerp(_target, minf(dt * FOLLOW, 1.0))
	if _ended:
		return

	var reduced := DioramaMotion.is_reduced()
	_darto_rock = lerpf(_darto_rock, 0.0, minf(dt * 9.0, 1.0))
	_fish_rock = lerpf(_fish_rock, 0.0, minf(dt * 9.0, 1.0))
	_darto_slip_timer = maxf(_darto_slip_timer - dt, 0.0)
	_fish_slip_timer = maxf(_fish_slip_timer - dt, 0.0)

	if _darto_slip_timer > 0.0 and not reduced:
		_darto_spin += TAU * 3.8 * dt
	else:
		_darto_spin = lerpf(_darto_spin, 0.0, minf(dt * 10.0, 1.0))
	if _fish_slip_timer > 0.0 and not reduced:
		_fish_spin += TAU * 3.8 * dt
	else:
		_fish_spin = lerpf(_fish_spin, 0.0, minf(dt * 10.0, 1.0))

	var d_flail := 0.0 if reduced else (sin(_clock * 42.0) * 0.28 if _darto_slip_timer > 0.0 else 0.0)
	var f_flail := 0.0 if reduced else (sin(_clock * 40.0 + 1.1) * 0.28 if _fish_slip_timer > 0.0 else 0.0)

	_darto.position = _darto_base.origin + Vector3.UP * _shown.x * _climb
	_darto.basis = _darto_base.basis * Basis(Vector3.UP, _darto_spin) * Basis(Vector3.FORWARD, _darto_rock + d_flail)

	_fish_anchor.position = _fish_base.origin + Vector3.UP * _shown.y * _climb
	_fish_anchor.basis = _fish_base.basis * Basis(Vector3.UP, _fish_spin) * Basis(Vector3.FORWARD, _fish_rock + f_flail)

	var leader := maxf(_shown.x, _shown.y)
	if not reduced and leader > 0.65:
		_sweat_cd -= dt
		if _sweat_cd <= 0.0:
			_sweat_cd = 0.34
			if _shown.x < _shown.y:
				spawn_sweat(_darto, 0.72, 2)
			else:
				spawn_sweat(_fish_anchor, 0.72, 2)


func set_heights(player_height: float, fish_height: float) -> void:
	_target = Vector2(clampf(player_height, 0.0, 1.0), clampf(fish_height, 0.0, 1.0))


func show_climb() -> void:
	_grab_toggle = not _grab_toggle
	play_darto(&"arm_push_light" if _grab_toggle else &"arm_recover", 0.03)
	_darto_rock = 0.24 if _grab_toggle else -0.24
	DioramaMotion.stretch(_darto_rig, 0.11)
	if not DioramaMotion.is_reduced():
		spawn_burst(_darto.position + Vector3.UP * 0.25, GREASE_COLOR, 5, 1.9, 6.5, 0.036, 0.30)


func show_slip() -> void:
	play_darto(&"line_stress_jerk", 0.04)
	_darto_player.queue(_darto_idle())
	_darto_slip_timer = 0.48
	DioramaMotion.squash(_darto_rig, 0.24)
	if not DioramaMotion.is_reduced():
		spawn_burst(_darto.position + Vector3.UP * 0.32, GREASE_COLOR, 14, 3.0, 7.0, 0.05, 0.44)
		spawn_shockwave(_darto.position + Vector3.UP * 0.3, GREASE_COLOR, 0.06, 0.56, 0.30)
		spawn_dizzy_stars(_darto, 0.90, 1.05)
		spawn_sweat(_darto, 0.78, 4)


func show_fish_climb() -> void:
	_fish_toggle = not _fish_toggle
	_fish_rock = 0.26 if _fish_toggle else -0.26
	if _fish != null:
		DioramaMotion.stretch(_fish, 0.09)
		if get_fish_clip() != _fish_idle():
			play_fish(_fish_idle(), 0.05)
	if not DioramaMotion.is_reduced():
		spawn_burst(_fish_anchor.position + Vector3.UP * 0.22, GREASE_COLOR, 4, 1.6, 6.5, 0.032, 0.26)


func show_fish_slip() -> void:
	play_fish(&"dance_miss", 0.04)
	_fish_slip_timer = 0.48
	if _fish != null:
		_fish_player.queue(_fish_idle())
		DioramaMotion.squash(_fish, 0.24)
	if not DioramaMotion.is_reduced():
		spawn_burst(_fish_anchor.position + Vector3.UP * 0.32, GREASE_COLOR, 14, 2.8, 7.0, 0.05, 0.44)
		spawn_dizzy_stars(_fish_anchor, 0.88, 1.05)
		spawn_sweat(_fish_anchor, 0.78, 3)


func show_end(player_won: bool) -> void:
	_ended = true
	super.show_end(player_won)
	trigger_hit_stop(0.08)
	if _end_tween != null and _end_tween.is_valid():
		_end_tween.kill()

	var winner := _darto if player_won else _fish_anchor
	var winner_base := _darto_base if player_won else _fish_base
	var loser := _fish_anchor if player_won else _darto
	var loser_base := _fish_base if player_won else _darto_base
	var summit := winner_base.origin + Vector3.UP * _climb

	if DioramaMotion.is_reduced():
		winner.position = summit
		winner.basis = winner_base.basis
		return

	# Winner hops at the summit prize ring while the loser comically melorots all the way down!
	_end_tween = create_tween()
	_end_tween.set_parallel(true)
	_end_tween.tween_property(winner, "position", summit + Vector3.UP * 0.16, 0.20).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_end_tween.tween_property(winner, "basis", winner_base.basis, 0.18)
	_end_tween.tween_property(loser, "position", loser_base.origin, 0.58).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_end_tween.tween_property(loser, "rotation", loser_base.basis.get_euler() + Vector3(0.0, TAU * 2.5, 0.35), 0.58)
	_end_tween.chain().tween_property(winner, "position", summit, 0.22).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	_end_tween.chain().tween_callback(func() -> void:
		spawn_burst(loser_base.origin + Vector3.UP * 0.1, GREASE_COLOR, 14, 2.8, 6.5, 0.055, 0.45)
		spawn_dizzy_stars(loser, 0.78, 2.2))

	spawn_shockwave(summit + Vector3.UP * 0.25, UiTokens.SUN_500, 0.10, 1.05, 0.5)
	if player_won:
		spawn_confetti(summit + Vector3.UP * 0.45, 48)


func get_shown_heights() -> Vector2:
	return _shown
