class_name GasingWorld
extends SpotDuelWorld
## The Spinning Tops ring (revision 6.7): a wide woven tray on the estuary
## mud with Darto and the fish on either side. Dramatic throw-launch arcs,
## glowing Beyblade-style spin halos, flying clash sparks & shockwaves,
## hilarious low-spin drunk-wobbles, and an orbital knockout launch on victory!

const ORBIT_RADIUS := 0.36
const CLASH_RADIUS := 0.075
const TOP_FLOOR := 0.06
const MAX_TURNS_PER_SEC := 18.0
const ORBIT_TURNS_PER_SEC := 0.32

var _centre: Vector3 = Vector3.ZERO
var _tops: Array[Node3D] = []
var _top_bodies: Array[Node3D] = []
var _auras: Array[MeshInstance3D] = []
var _spins: Array[float] = [0.0, 0.0]
var _spin_max: float = 100.0
var _orbit: float = 0.0
var _closing: float = 1.0
var _ring_active: bool = false
var _in_play: bool = false
var _launching: bool = false
var _ended: bool = false
var _clock: float = 0.0
var _recoil: Array[float] = [0.0, 0.0]
var _spark_cd: float = 0.0
var _end_tween: Tween


func _hud_insets() -> Vector2:
	return Vector2(160.0, 0.44)


func _darto_idle() -> StringName:
	return &"idle_fishing"


func _fish_idle() -> StringName:
	return &"dance_idle"


func _build() -> void:
	_centre = marker("ArenaCentre").position if has_marker("ArenaCentre") else (_darto_base.origin + _fish_base.origin) * 0.5
	for index: int in 2:
		var stripe := UiTokens.GRASS_500 if index == 0 else UiTokens.TERRACOTTA_500
		var top := _make_top(stripe)
		top.name = "Top%d" % index
		top.visible = false
		add_child(top)
		_tops.append(top)
		_top_bodies.append(top.get_node("Body") as Node3D)
		_auras.append(top.get_node("Aura") as MeshInstance3D)


func _process(delta: float) -> void:
	var dt := minf(delta, 0.1)
	_clock += dt
	_step_cinematics(dt)
	if not _in_play or _launching:
		return

	var reduced := DioramaMotion.is_reduced()
	var orbit_speed := ORBIT_TURNS_PER_SEC * (1.0 if reduced else lerpf(1.0, 2.8, 1.0 - _closing))
	_orbit += TAU * orbit_speed * dt
	var base_radius := lerpf(CLASH_RADIUS, ORBIT_RADIUS, _closing)

	for index: int in 2:
		if _ended and ((index == 1 and _spins[1] <= 0.0) or (index == 0 and _spins[0] <= 0.0)):
			continue
		_recoil[index] = maxf(_recoil[index] - dt * 2.8, 0.0)
		var top := _tops[index]
		var angle := _orbit + PI * float(index)
		var recoil_push := 0.0 if reduced else sin(clampf(_recoil[index], 0.0, 1.0) * PI)
		var radius := base_radius + recoil_push * 0.24
		var share := clampf(_spins[index] / maxf(_spin_max, 1.0), 0.0, 1.0)
		# Frantic comical low-spin rattle-hop when below 35% spin!
		var rattle_hop := 0.0
		if not reduced and share > 0.0 and share < 0.35:
			rattle_hop = absf(sin(_clock * 22.0 + float(index) * 1.9)) * (0.35 - share) * 0.14
		var hop := recoil_push * 0.22 + rattle_hop
		top.position = _centre + Vector3(cos(angle), 0.0, sin(angle)) * radius + Vector3.UP * (TOP_FLOOR + hop)

		var body := _top_bodies[index]
		body.rotation.y += TAU * MAX_TURNS_PER_SEC * maxf(share, 0.06) * dt

		# Wobble grows dramatically (drunk top!) as the spin runs down.
		var wobble := ((1.0 - share) * 0.48 + recoil_push * 0.55) if share > 0.0 else 1.25
		if reduced:
			wobble *= 0.4
		top.rotation = Vector3(sin(_clock * 13.0 + float(index)) * wobble, 0.0, cos(_clock * 11.5 + float(index)) * wobble)

		# Glowing spin aura ring scales & pulses with spin energy.
		var aura := _auras[index]
		if aura != null:
			aura.visible = share > 0.08
			var pulse := 1.0 + (0.0 if reduced else sin(_clock * 26.0 + float(index)) * 0.08)
			aura.scale = Vector3.ONE * (0.72 + share * 0.65) * pulse
			aura.rotation.y -= TAU * 3.5 * dt

	# Periodic high-speed friction sparks & low-spin owner sweat drops.
	if not _ended and not reduced:
		var clash_urgency := clampf(1.0 - _closing, 0.0, 1.0) if _ring_active else 0.0
		_spark_cd -= dt
		if _spark_cd <= 0.0:
			_spark_cd = 0.28 if clash_urgency > 0.35 else 0.55
			if clash_urgency > 0.35:
				spawn_burst(_centre + Vector3.UP * (TOP_FLOOR + 0.06), DioramaStyle.BUTTER, 5, 2.2, 5.5, 0.032, 0.25)
			if _spins[0] > 0.0 and _spins[0] / maxf(_spin_max, 1.0) < 0.32:
				spawn_sweat(_darto, 0.78, 2)
			elif _spins[1] > 0.0 and _spins[1] / maxf(_spin_max, 1.0) < 0.32:
				spawn_sweat(_fish_anchor, 0.78, 2)


## Darto winds up while aiming.
func show_aim() -> void:
	play_darto(&"cast_prepare", 0.1)
	play_fish(&"fish_challenge", 0.1)


func show_throw(player_spin: float, fish_spin: float, spin_max: float) -> void:
	play_darto(&"cast_forward", 0.04)
	_darto_player.queue(&"lean_forward")
	_spin_max = spin_max
	_spins = [player_spin, fish_spin]
	_in_play = true
	_closing = 1.0
	_ended = false
	for top: Node3D in _tops:
		top.visible = true

	if DioramaMotion.is_reduced():
		for top: Node3D in _tops:
			DioramaMotion.squash(top, 0.16)
		return

	# Parabolic anime launch arcs from Darto & Fish hands onto the woven tray!
	_launching = true
	var starts: Array[Vector3] = [
		_darto_base.origin + Vector3.UP * 0.55,
		_fish_base.origin + Vector3.UP * 0.55,
	]
	var lands: Array[Vector3] = [
		_centre + Vector3(ORBIT_RADIUS, TOP_FLOOR, 0.0),
		_centre + Vector3(-ORBIT_RADIUS, TOP_FLOOR, 0.0),
	]
	var tween := create_tween()
	tween.set_parallel(true)
	for index: int in 2:
		var top := _tops[index]
		top.position = starts[index]
		var apex := starts[index].lerp(lands[index], 0.48) + Vector3.UP * 0.52
		var body := top.get_node("Body") as Node3D
		tween.tween_property(top, "position", apex, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tween.tween_property(body, "rotation:y", body.rotation.y + TAU * 3.0, 0.24)
	tween.chain().set_parallel(true)
	for index: int in 2:
		tween.tween_property(_tops[index], "position", lands[index], 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(func() -> void:
		_launching = false
		for index: int in 2:
			DioramaMotion.squash(_tops[index], 0.26)
			var col := UiTokens.SUN_500 if index == 0 else UiTokens.TERRACOTTA_500
			spawn_shockwave(lands[index], col, 0.05, 0.48, 0.30)
			spawn_burst(lands[index], DioramaStyle.BUTTER, 10, 2.8, 6.0, 0.042, 0.34))


func set_spins(player_spin: float, fish_spin: float) -> void:
	_spins = [player_spin, fish_spin]


## `ring` is 1 when the ring appears and 0 at impact.
func set_ring(ring: float, active: bool) -> void:
	_ring_active = active
	var target := clampf(ring, 0.0, 1.0) if active else 1.0
	_closing = lerpf(_closing, target, 0.35)


func show_clash(hit: StringName) -> void:
	_closing = 1.0
	_ring_active = false
	for top: Node3D in _tops:
		DioramaMotion.squash(top, 0.28)
	var mid := _centre + Vector3.UP * (TOP_FLOOR + 0.08)
	match hit:
		GasingController.HIT_PERFECT, GasingController.HIT_GOOD:
			var perfect := hit == GasingController.HIT_PERFECT
			play_darto(&"small_laugh" if perfect else &"lean_forward", 0.04)
			play_fish(&"dance_miss", 0.04)
			_recoil[1] = 1.0 if perfect else 0.65
			_recoil[0] = 0.25
			if perfect:
				trigger_hit_stop(0.08)
			if not DioramaMotion.is_reduced():
				spawn_shockwave(mid, UiTokens.SUN_500, 0.08, 0.92 if perfect else 0.68, 0.36)
				spawn_shockwave(mid, UiTokens.CREAM_50, 0.05, 0.65, 0.26, Vector3(PI * 0.5, 0.0, 0.0))
				spawn_burst(mid, DioramaStyle.BUTTER, 20 if perfect else 12, 4.4, 5.5, 0.05, 0.45)
				spawn_sweat(_fish_anchor, 0.78, 4 if perfect else 2)
		_:
			play_darto(&"fish_escape_react", 0.04)
			play_fish(&"dance_win", 0.04)
			_recoil[0] = 1.0
			_recoil[1] = 0.2
			trigger_hit_stop(0.06)
			if not DioramaMotion.is_reduced():
				spawn_shockwave(mid, UiTokens.RED_500, 0.08, 0.74, 0.32)
				spawn_burst(mid, UiTokens.TERRACOTTA_500, 14, 3.6, 6.0, 0.048, 0.40)
				spawn_dizzy_stars(_tops[0], 0.24, 1.0)
				spawn_sweat(_darto, 0.78, 4)
	_darto_player.queue(&"lean_forward")
	if _fish_player != null:
		_fish_player.queue(_fish_idle())


func show_end(player_won: bool) -> void:
	_ended = true
	_launching = false
	super.show_end(player_won)
	var loser_idx := 1 if player_won else 0
	var winner_idx := 0 if player_won else 1
	var loser := _tops[loser_idx]
	var winner := _tops[winner_idx]
	_spins[loser_idx] = 0.0
	if _auras[loser_idx] != null:
		_auras[loser_idx].visible = false
	trigger_hit_stop(0.09)

	if DioramaMotion.is_reduced():
		loser.rotation = Vector3(1.2, 0.0, 0.0)
		return

	if _end_tween != null and _end_tween.is_valid():
		_end_tween.kill()
	if player_won:
		# HILARIOUS BEYBLADE KNOCKOUT: fish's top launches spinning out of the tray!
		var out_dir := (_fish_base.origin - _centre).slide(Vector3.UP).normalized()
		if out_dir.length_squared() < 0.001:
			out_dir = Vector3.RIGHT
		var apex := loser.position + out_dir * 0.55 + Vector3.UP * 0.88
		var crash := _centre + out_dir * 1.15 + Vector3.UP * 0.04
		_end_tween = create_tween()
		_end_tween.set_parallel(true)
		_end_tween.tween_property(loser, "position", apex, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_end_tween.tween_property(loser, "rotation", Vector3(TAU * 2.25, 0.0, TAU * 1.5), 0.62)
		_end_tween.tween_property(winner, "position", _centre + Vector3.UP * TOP_FLOOR, 0.28).set_trans(Tween.TRANS_QUAD)
		_end_tween.chain().tween_property(loser, "position", crash, 0.34).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		_end_tween.chain().tween_callback(func() -> void:
			spawn_burst(crash, DioramaStyle.BARK, 12, 2.6, 6.5, 0.055, 0.42)
			spawn_dizzy_stars(loser, 0.22, 2.2)
			spawn_dizzy_stars(_fish_anchor, 0.85, 2.2))
		spawn_shockwave(_centre + Vector3.UP * 0.12, UiTokens.SUN_500, 0.10, 1.15, 0.5)
		spawn_confetti(_darto_base.origin + Vector3.UP * 0.8, 44)
	else:
		# Darto's top hops pathetically, flops on its side & sprouts dizzy stars!
		_end_tween = create_tween()
		_end_tween.tween_property(loser, "position:y", TOP_FLOOR + 0.18, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_end_tween.parallel().tween_property(loser, "rotation", Vector3(1.45, 0.4, 0.35), 0.26)
		_end_tween.tween_property(loser, "position:y", 0.04, 0.22).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		_end_tween.tween_callback(func() -> void:
			spawn_dizzy_stars(loser, 0.20, 2.2)
			spawn_dizzy_stars(_darto, 0.85, 2.2)
			spawn_sweat(_darto, 0.72, 4))


func _make_top(stripe: Color) -> Node3D:
	var top := Node3D.new()
	var body := Node3D.new()
	body.name = "Body"
	top.add_child(body)
	var cone := CylinderMesh.new()
	cone.top_radius = 0.082
	cone.bottom_radius = 0.008
	cone.height = 0.098
	cone.radial_segments = 16
	var lower := part(cone, DioramaStyle.PINE, "Cone")
	lower.position = Vector3(0.0, 0.049, 0.0)
	body.add_child(lower)
	var band := CylinderMesh.new()
	band.top_radius = 0.086
	band.bottom_radius = 0.086
	band.height = 0.028
	band.radial_segments = 16
	var ring := part(band, stripe, "Band")
	ring.position = Vector3(0.0, 0.106, 0.0)
	body.add_child(ring)
	var cap := SphereMesh.new()
	cap.radius = 0.054
	cap.height = 0.054
	cap.is_hemisphere = true
	var crown := part(cap, DioramaStyle.CARAMEL, "Cap")
	crown.position = Vector3(0.0, 0.12, 0.0)
	body.add_child(crown)
	var mark := BoxMesh.new()
	mark.size = Vector3(0.11, 0.014, 0.020)
	var notch := part(mark, DioramaStyle.FLOUR, "Mark")
	notch.position = Vector3(0.0, 0.122, 0.0)
	body.add_child(notch)

	# Glowing Beyblade-style energy halo orbiting the wooden rim!
	var aura := MeshInstance3D.new()
	aura.name = "Aura"
	var torus := TorusMesh.new()
	torus.inner_radius = 0.105
	torus.outer_radius = 0.135
	torus.rings = 18
	torus.ring_segments = 6
	aura.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(stripe.lightened(0.32), 0.72)
	aura.material_override = mat
	aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	aura.position = Vector3(0.0, 0.095, 0.0)
	top.add_child(aura)
	return top
