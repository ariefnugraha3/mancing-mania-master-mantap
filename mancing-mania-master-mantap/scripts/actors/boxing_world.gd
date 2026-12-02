class_name BoxingWorld
extends Node3D
## Everything you see in the ring (GDD 41-49, 168.7, 172.2, 172.6, 185.16):
## Darto in the near half with his back to the diorama camera, the fish on its
## low stool in the far half facing him, and the hits between them.
##
## The world only shows what BoxingController decided. The fish's wind-up is
## its attack clip played at exactly the speed that fills the telegraph time,
## so what the player sees is what the rules are counting down. An attack
## animation is never interrupted before its impact: an unreadable attack
## would break the one promise this duel makes (GDD 176.14).

## HUD bars of the portrait screen (top, bottom) in canvas points.
const HUD_INSETS := Vector2(170.0, 230.0)
const BLEND_SEC := 0.05
const IDLE_CLIP := &"box_idle"
const MIRROR_SUFFIX := "_mirror"
const ATTACK_VARIANTS: Array[String] = ["a", "b", "c"]
## Normalized time of the impact inside every fish attack clip.
const ATTACK_IMPACT_TIME := 1.0
const SPARK_SEC := 0.22
## Head and chest heights of the chibi fighters, for hit sparks and dizzy stars.
const DARTO_HEAD_Y := 0.72
const FISH_CHEST_Y := 0.45

@onready var _set: Node3D = $BoxingSet
@onready var _darto: Node3D = $DartoFighter
@onready var _fish_anchor: Node3D = $FishFighter
@onready var _camera: DioramaCamera = $BoxingCamera

var _darto_player: AnimationPlayer
var _fish_player: AnimationPlayer
var _fish: Node3D
var _darto_base: Transform3D
var _fish_base: Transform3D
var _ring_forward: Vector3 = Vector3.FORWARD
var _ring_right: Vector3 = Vector3.RIGHT
var _mat: Node3D
var _mat_base_scale: Vector3 = Vector3.ONE
var _fx_root: Node3D
var _dizzy_halo: Node3D
var _telegraphing: bool = false
var _holding_dodge: bool = false
var _finished: bool = false
var _freeze_left: float = 0.0
var _sparks: Array[MeshInstance3D] = []
var _spark_ages: Array[float] = []
var _particle_pool: Array[CPUParticles3D] = []
var _next_particle: int = 0
var _darto_offset: Vector3 = Vector3.ZERO
var _fish_offset: Vector3 = Vector3.ZERO
var _darto_offset_tween: Tween
var _fish_offset_tween: Tween
var _mat_tween: Tween

static var _dizzy_star_mesh: BoxMesh
static var _dizzy_star_mat: StandardMaterial3D


func _ready() -> void:
	var markers := _set.get_node("Markers")
	_darto_base = (markers.get_node("DartoSpot") as Node3D).transform
	_fish_base = (markers.get_node("FishSpot") as Node3D).transform
	_darto.transform = _darto_base
	_fish_anchor.transform = _fish_base

	var to_fish := (_fish_base.origin - _darto_base.origin).slide(Vector3.UP)
	_ring_forward = to_fish.normalized() if to_fish.length_squared() > 0.001 else DioramaStyle.screen_in()
	_ring_right = _ring_forward.cross(Vector3.UP).normalized()
	_mat = _set.get_node_or_null("Props/Mat") as Node3D
	if _mat != null:
		_mat_base_scale = _mat.scale

	var gloves := _darto.get_node_or_null("Rig/AccessoryMeshes/BoxingGloves") as Node3D
	if gloves != null:
		gloves.visible = true
	_darto_player = _darto.get_node("Rig/AnimationPlayer")
	_darto_player.animation_finished.connect(_on_darto_clip_finished)
	_darto_player.play(IDLE_CLIP)

	_fx_root = Node3D.new()
	_fx_root.name = "BoxingFx"
	add_child(_fx_root)
	for index: int in 4:
		_sparks.append(_make_spark())
		_spark_ages.append(SPARK_SEC)
	_build_particle_pool()
	_camera.set_hud_insets(HUD_INSETS)
	_camera.frame_marker(markers.get_node("CameraFocus") as Node3D)
	_warmup_particles()


func _process(delta: float) -> void:
	var dt := minf(delta, 0.1)
	if _freeze_left > 0.0:
		_freeze_left -= dt
		if _freeze_left <= 0.0:
			_set_speed(1.0)
	# A dodge that answers a telegraph leans out and waits there for the punch.
	if _holding_dodge and _darto_player.is_playing() and _darto_player.current_animation_position >= _lean_peak():
		_darto_player.pause()

	_darto.position = _darto_base.origin + _darto_offset
	_fish_anchor.position = _fish_base.origin + _fish_offset

	if _dizzy_halo != null and is_instance_valid(_dizzy_halo) and not _reduced():
		_dizzy_halo.rotate_y(dt * 4.8)

	for index: int in _sparks.size():
		if _spark_ages[index] >= SPARK_SEC:
			continue
		_spark_ages[index] += dt
		var progress := clampf(_spark_ages[index] / SPARK_SEC, 0.0, 1.0)
		_sparks[index].scale = Vector3.ONE * lerpf(0.65, 2.2, ease(progress, 0.45))
		var material := _sparks[index].material_override as StandardMaterial3D
		material.albedo_color.a = 1.0 - progress
		_sparks[index].visible = progress < 1.0


# --- Set up -----------------------------------------------------------------

## Puts `fish_id` on the stool, gloves on, in its guard.
func setup(fish_id: StringName) -> void:
	if _fish != null:
		_fish_anchor.remove_child(_fish)
		_fish.queue_free()
	_fish = GameData.get_fish(fish_id).model_scene.instantiate()
	_fish.name = "Rig"
	_fish_anchor.add_child(_fish)
	var gloves := _fish.get_node_or_null("AccessoryMeshes/Gloves") as Node3D
	if gloves != null:
		gloves.visible = true
	_fish_player = _fish.get_node("AnimationPlayer")
	_fish_player.animation_finished.connect(_on_fish_clip_finished)
	reset()


## Both fighters back in their guard, before a round starts.
func reset() -> void:
	_finished = false
	_telegraphing = false
	_holding_dodge = false
	_freeze_left = 0.0
	_darto_offset = Vector3.ZERO
	_fish_offset = Vector3.ZERO
	_darto.transform = _darto_base
	_fish_anchor.transform = _fish_base
	if _mat != null:
		_mat.scale = _mat_base_scale
	_clear_dizzy_halo()
	_set_speed(1.0)
	_darto_player.play(IDLE_CLIP)
	if _fish_player != null:
		_fish_player.play(IDLE_CLIP)


# --- Called by the boxing scene ---------------------------------------------

## The fish winds up. The clip's telegraph part lasts exactly `telegraph_sec`.
func show_telegraph(direction: StringName, variant: int, telegraph_sec: float) -> void:
	_telegraphing = true
	_fish_player.play(get_attack_clip(direction, variant), BLEND_SEC, ATTACK_IMPACT_TIME / maxf(telegraph_sec, 0.05))


## The punch arrives: it either lands on Darto or sails past him.
func show_impact(outcome: StringName, direction: StringName) -> void:
	_telegraphing = false
	_holding_dodge = false
	# From the impact on the clip runs at normal speed, from the exact pose.
	if _fish_player.current_animation.begins_with("box_attack"):
		_fish_player.play(_fish_player.current_animation, -1.0, 1.0)
		_fish_player.seek(ATTACK_IMPACT_TIME, true)
	if outcome == BoxingController.OUTCOME_HIT:
		_darto_player.play(&"box_hit_left" if direction == BoxingController.DIRECTION_LEFT else &"box_hit_right", BLEND_SEC)
		var hit_at := _darto.global_position + Vector3(0, DARTO_HEAD_Y, 0)
		_spark(hit_at, UiTokens.RED_500)
		if not _reduced():
			_freeze(0.06)
			DioramaMotion.squash(_darto.get_node("Rig") as Node3D, 0.24)
			var side := -1.0 if direction == BoxingController.DIRECTION_LEFT else 1.0
			_knock_darto(-_ring_forward * 0.20 + _ring_right * (0.10 * side) + Vector3(0.0, 0.07, 0.0), 0.34)
			_burst_particles(hit_at, UiTokens.RED_500, 10, 2.3)
			_burst_particles(hit_at + Vector3(0, 0.06, 0), UiTokens.BLUE_400, 7, 2.0)
			_thump_mat(0.05)
		return
	# Dodged: Darto finishes the lean he was holding.
	if _darto_player.current_animation.begins_with("box_dodge"):
		_darto_player.play()
	if outcome == BoxingController.OUTCOME_PERFECT:
		_freeze(GameData.get_boxing_config().perfect_freeze_sec)
		var spark_at := _darto.global_position + Vector3(0, DARTO_HEAD_Y + 0.08, 0)
		_spark(spark_at, UiTokens.SUN_500)
		if not _reduced():
			DioramaMotion.stretch(_darto.get_node("Rig") as Node3D, 0.16)
			_burst_particles(spark_at, UiTokens.SUN_500, 12, 2.2)
	elif not _reduced():
		_burst_particles(_darto.global_position + Vector3(0, DARTO_HEAD_Y * 0.7, 0), UiTokens.CREAM_50, 5, 1.3)


func show_dodge(direction: StringName, answering: bool) -> void:
	_holding_dodge = answering
	_darto_player.play(&"box_dodge_left" if direction == BoxingController.DIRECTION_LEFT else &"box_dodge_right", BLEND_SEC)
	if not _reduced():
		var side := -1.0 if direction == BoxingController.DIRECTION_LEFT else 1.0
		_knock_darto(_ring_right * (0.10 * side), 0.26)


func show_player_attack(attack_id: StringName) -> void:
	var heavy := attack_id != BoxingController.ATTACK_JAB
	_darto_player.play(&"box_cross" if heavy else &"box_jab", BLEND_SEC)
	if not _reduced():
		_knock_darto(_ring_forward * (0.16 if heavy else 0.09) + Vector3(0.0, 0.04 if heavy else 0.0, 0.0), 0.32 if heavy else 0.20)


## Darto's punch arrived. A blocked punch never interrupts a wind-up.
func show_player_hit(blocked: bool, heavy: bool = false, counter: bool = false) -> void:
	var hit_at := _fish_anchor.global_position + Vector3(0, FISH_CHEST_Y + 0.1, 0)
	_spark(hit_at, UiTokens.CREAM_50 if blocked else (UiTokens.TERRACOTTA_500 if counter else UiTokens.SUN_500))
	if _telegraphing or _finished:
		if blocked and not _reduced():
			_burst_particles(hit_at, UiTokens.CREAM_50, 6, 1.4)
		return
	_fish_player.play(&"box_block" if blocked else &"box_hit", BLEND_SEC)
	if _reduced():
		return
	if blocked:
		DioramaMotion.squash(_fish, 0.10)
		_knock_fish(_ring_forward * 0.08, 0.20)
		_burst_particles(hit_at, UiTokens.CREAM_50, 6, 1.4)
	else:
		var power := 1.35 if counter else (1.15 if heavy else 0.75)
		_freeze(0.06 if (heavy or counter) else 0.03)
		DioramaMotion.squash(_fish, 0.26 if (heavy or counter) else 0.18)
		_knock_fish(_ring_forward * (0.24 * power) + Vector3(0.0, 0.12 * power, 0.0), 0.32)
		_burst_particles(hit_at, UiTokens.SUN_500, 12 if (heavy or counter) else 7, 2.4 * power)
		_burst_particles(hit_at + Vector3(0, 0.08, 0), UiTokens.BLUE_400, 8 if (heavy or counter) else 4, 2.0)
		if heavy or counter:
			_thump_mat(0.06)


## The fight is over: cartoon KO with orbiting dizzy stars and joyful celebration!
func show_finish(player_won: bool) -> void:
	_finished = true
	_telegraphing = false
	_holding_dodge = false
	_freeze_left = 0.0
	_set_speed(1.0)
	if player_won:
		_fish_player.play(&"box_ko", BLEND_SEC)
		_darto_player.play(&"box_win", BLEND_SEC * 2.0)
		DioramaMotion.stretch(_darto.get_node("Rig") as Node3D, 0.22)
		if not _reduced():
			_freeze(0.11)
			var ko_at := _fish_anchor.global_position + Vector3(0, FISH_CHEST_Y + 0.15, 0)
			_spark(ko_at, UiTokens.SUN_500)
			_burst_particles(ko_at, UiTokens.SUN_500, 18, 3.0)
			_burst_particles(ko_at, UiTokens.BLUE_400, 10, 2.4)
			_thump_mat(0.08)
			_spawn_dizzy_halo(_fish_anchor.global_position + _ring_forward * 0.22 + Vector3(0.0, 0.44, 0.0))
	else:
		_darto_player.play(&"box_ko", BLEND_SEC)
		if _fish_player.has_animation(&"dance_win"):
			_fish_player.play(&"dance_win", BLEND_SEC * 2.0)
		else:
			_fish_player.play(IDLE_CLIP, BLEND_SEC * 2.0)
		DioramaMotion.stretch(_fish, 0.22)
		if not _reduced():
			_freeze(0.11)
			var ko_at := _darto.global_position + Vector3(0, DARTO_HEAD_Y, 0)
			_spark(ko_at, UiTokens.RED_500)
			_burst_particles(ko_at, UiTokens.RED_500, 16, 2.8)
			_burst_particles(ko_at, UiTokens.SUN_500, 12, 2.4)
			_thump_mat(0.08)
			_spawn_dizzy_halo(_darto.global_position - _ring_forward * 0.18 + Vector3(0.0, 0.42, 0.0))


# --- Read by tests and the debug overlay ------------------------------------

func get_fish_clip() -> StringName:
	return StringName(_fish_player.current_animation) if _fish_player != null else &""


func get_darto_clip() -> StringName:
	return StringName(_darto_player.current_animation)


func get_fish_rig() -> Node3D:
	return _fish


## The clip for an attack. The plain clip is the "dodge left" attack and the
## mirrored one is "dodge right".
static func get_attack_clip(direction: StringName, variant: int) -> StringName:
	var letter := ATTACK_VARIANTS[clampi(variant, 0, ATTACK_VARIANTS.size() - 1)]
	var suffix := "" if direction == BoxingController.DIRECTION_LEFT else MIRROR_SUFFIX
	return StringName("box_attack_%s%s" % [letter, suffix])


## A flat fan facing +Z, opaque in the middle and clear at the rim.
static func burst_disc(radius: float, segments: int) -> ArrayMesh:
	var vertices := PackedVector3Array([Vector3.ZERO])
	var colors := PackedColorArray([Color(1, 1, 1, 1)])
	var indices := PackedInt32Array()
	for index: int in segments:
		var angle := TAU * float(index) / float(segments)
		vertices.append(Vector3(cos(angle), sin(angle), 0.0) * radius)
		colors.append(Color(1, 1, 1, 0))
		indices.append_array(PackedInt32Array([0, index + 1, (index + 1) % segments + 1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


# --- Internals --------------------------------------------------------------

func _on_darto_clip_finished(clip: StringName) -> void:
	if not _finished and clip != IDLE_CLIP:
		_darto_player.play(IDLE_CLIP, BLEND_SEC * 2.0)


func _on_fish_clip_finished(clip: StringName) -> void:
	if not _finished and clip != IDLE_CLIP:
		_fish_player.play(IDLE_CLIP, BLEND_SEC * 2.0, 1.0)


func _lean_peak() -> float:
	var animation := _darto_player.get_animation(_darto_player.current_animation)
	return animation.get_marker_time(&"lean_peak") if animation != null and animation.has_marker(&"lean_peak") else 0.1


## The short hold after a Perfect Dodge or heavy blow: both fighters pause.
func _freeze(seconds: float) -> void:
	_freeze_left = maxf(_freeze_left, seconds)
	_set_speed(0.0)


func _set_speed(speed: float) -> void:
	_darto_player.speed_scale = speed
	if _fish_player != null:
		_fish_player.speed_scale = speed


func _knock_darto(impulse: Vector3, duration: float) -> void:
	if _darto_offset_tween != null and _darto_offset_tween.is_valid():
		_darto_offset_tween.kill()
	_darto_offset_tween = create_tween()
	_darto_offset_tween.tween_property(self, "_darto_offset", impulse, duration * 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_darto_offset_tween.tween_property(self, "_darto_offset", Vector3.ZERO, duration * 0.72).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _knock_fish(impulse: Vector3, duration: float) -> void:
	if _fish_offset_tween != null and _fish_offset_tween.is_valid():
		_fish_offset_tween.kill()
	_fish_offset_tween = create_tween()
	_fish_offset_tween.tween_property(self, "_fish_offset", impulse, duration * 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_fish_offset_tween.tween_property(self, "_fish_offset", Vector3.ZERO, duration * 0.72).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _thump_mat(amount: float) -> void:
	if _mat == null:
		return
	if _mat_tween != null and _mat_tween.is_valid():
		_mat_tween.kill()
	_mat_tween = create_tween()
	var squashed := Vector3(_mat_base_scale.x * (1.0 + amount * 0.35), _mat_base_scale.y * (1.0 - amount), _mat_base_scale.z * (1.0 + amount * 0.35))
	_mat_tween.tween_property(_mat, "scale", squashed, 0.06).set_ease(Tween.EASE_OUT)
	_mat_tween.tween_property(_mat, "scale", _mat_base_scale, 0.18).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


## Three cartoon golden stars orbiting above the knocked-out fighter's head!
func _spawn_dizzy_halo(centre: Vector3) -> void:
	_clear_dizzy_halo()
	if _dizzy_star_mesh == null:
		_dizzy_star_mesh = BoxMesh.new()
		_dizzy_star_mesh.size = Vector3(0.055, 0.055, 0.055)
	if _dizzy_star_mat == null:
		_dizzy_star_mat = DioramaStyle.unshaded_transparent(UiTokens.SUN_500, false)
	_dizzy_halo = Node3D.new()
	_dizzy_halo.name = "DizzyHalo"
	_fx_root.add_child(_dizzy_halo)
	_dizzy_halo.global_position = centre
	for index: int in 3:
		var angle := TAU * float(index) / 3.0
		var star := MeshInstance3D.new()
		star.mesh = _dizzy_star_mesh
		star.material_override = _dizzy_star_mat
		star.position = Vector3(cos(angle) * 0.20, sin(angle * 2.0) * 0.03, sin(angle) * 0.20)
		star.rotation_degrees = Vector3(45.0, 45.0, 45.0)
		star.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_dizzy_halo.add_child(star)


func _clear_dizzy_halo() -> void:
	if _dizzy_halo != null and is_instance_valid(_dizzy_halo):
		_dizzy_halo.queue_free()
	_dizzy_halo = null


func _build_particle_pool() -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 0.022
	mesh.height = 0.044
	mesh.radial_segments = 6
	mesh.rings = 3
	var mat := DioramaStyle.unshaded_transparent(Color.WHITE, true)
	var pool_amount := maxi(5, roundi(10.0 * DisplaySettings.particle_scale()))
	for index: int in 3:
		var particles := CPUParticles3D.new()
		particles.name = "HitPool%d" % index
		particles.mesh = mesh
		particles.material_override = mat
		particles.amount = pool_amount
		particles.one_shot = true
		particles.emitting = false
		particles.explosiveness = 0.95
		particles.lifetime = 0.45
		particles.direction = Vector3.UP
		particles.spread = 80.0
		particles.initial_velocity_min = 1.2
		particles.initial_velocity_max = 2.4
		particles.gravity = Vector3(0.0, -7.2, 0.0)
		particles.scale_amount_min = 0.65
		particles.scale_amount_max = 1.4
		particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		particles.position = Vector3(0.0, -100.0, 0.0)
		_fx_root.add_child(particles)
		_particle_pool.append(particles)


func _warmup_particles() -> void:
	if _particle_pool.is_empty() or DisplayServer.get_name() == "headless" or _reduced():
		return
	var p := _particle_pool[0]
	p.global_position = (_darto_base.origin + _fish_base.origin) * 0.5 + Vector3.UP * 0.5
	p.scale = Vector3(0.001, 0.001, 0.001)
	p.restart()
	p.emitting = true
	var tw := create_tween()
	tw.tween_interval(0.08)
	tw.tween_callback(func() -> void:
		if is_instance_valid(p) and p.scale.x < 0.01:
			p.emitting = false
			p.scale = Vector3.ONE
			p.position = Vector3(0.0, -100.0, 0.0))


func _burst_particles(at: Vector3, color: Color, _amount: int, speed: float) -> void:
	if GameState.get_setting(&"reduced_flash") or _particle_pool.is_empty():
		return
	var particles := _particle_pool[_next_particle]
	_next_particle = (_next_particle + 1) % _particle_pool.size()
	particles.scale = Vector3.ONE
	particles.color = Color(color, 0.94)
	particles.initial_velocity_min = speed * 0.55
	particles.initial_velocity_max = speed
	particles.global_position = at
	particles.restart()
	particles.emitting = true


## A small flat burst where a punch landed. It is a shape and a size change,
## not a screen flash, and it is skipped when Reduce Flash is on.
func _spark(at: Vector3, color: Color) -> void:
	if GameState.get_setting(&"reduced_flash"):
		return
	var index := 0
	for candidate: int in _sparks.size():
		if _spark_ages[candidate] > _spark_ages[index]:
			index = candidate
	_spark_ages[index] = 0.0
	_sparks[index].global_position = at
	(_sparks[index].material_override as StandardMaterial3D).albedo_color = color
	_sparks[index].visible = true


func _make_spark() -> MeshInstance3D:
	# A soft round burst: a disc whose vertex alpha fades to the rim. No
	# texture is involved (VISUAL_STYLE_GUIDE 5.1).
	var material := DioramaStyle.unshaded_transparent(Color.WHITE, true)
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.no_depth_test = true
	var spark := MeshInstance3D.new()
	spark.mesh = burst_disc(0.14, 16)
	spark.material_override = material
	spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spark.visible = false
	add_child(spark)
	return spark


static func _reduced() -> bool:
	return bool(GameState.get_setting(&"reduced_motion"))
