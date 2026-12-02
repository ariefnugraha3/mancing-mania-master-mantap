class_name FishingWorld
extends Node3D
## Everything you see at the lake: Darto, his rod and line, the float, the fish
## shadow, splashes and the catch reveal (GDD 24-27, 37, 168.4).
##
## The world only shows what FishingController decided. It has no rules of its
## own, so nothing here can change an outcome. The camera is the fixed
## diorama camera and never shakes; line stress is expressed by the rod and
## the HUD (GDD 36, 173.1). Distances are in the chibi world's metres
## (VISUAL_STYLE_GUIDE 3): Darto is 0.90 m tall.

const HAND_BONE := "hand_r"
## The rod sits in the round right hand, angled so the fishing stance points
## it out over the water instead of straight up.
const ROD_GRIP := Transform3D(Basis(Vector3(1, 0, 0), deg_to_rad(-60.0)), Vector3(0.0, -0.026, -0.006))
const FLOAT_FLIGHT_SEC := 0.57
const FLOAT_ARC_HEIGHT := 0.9
const LINE_POINTS := 10
const RIPPLE_COUNT := 4
const RIPPLE_SEC := 1.3
## Where a hooked fish is dragged to by the end of the reel, in screen terms
## from Darto's spot: a little right of him and just past the water's edge.
const PULL_ACROSS := 0.25
const PULL_OUT := 0.85
## Where a landed catch comes down on the bank, beside Darto on the screen.
const BANK_ACROSS := 0.62
const BANK_OUT := -0.12
## HUD bars (top, bottom) in reference pixels, landscape then portrait.
## HUD bars of the portrait screen (top, bottom) in canvas points.
const HUD_INSETS := Vector2(64.0, 150.0)

enum FloatMode { HIDDEN, FLYING, FLOATING, SUNK, REELING }

@onready var _lake_set: Node3D = $LakeSet
@onready var _darto: Node3D = $Darto
@onready var _rig: Node3D = $Darto/Rig
@onready var _rod_socket: Marker3D = $Darto/RodSocket
@onready var _rod: Node3D = $Darto/Rod
@onready var _rod_tip: Marker3D = $Darto/Rod/RodTip
@onready var _animation: AnimationPlayer = $Darto/AnimationPlayer
@onready var _float_root: Node3D = $FloatRoot
@onready var _bite_marker: Label3D = $FloatRoot/BiteMarker
@onready var _shadow_root: Node3D = $FishShadowRoot
@onready var _camera: DioramaCamera = $FishingCamera
@onready var _effects: Node3D = $FishingEffects
@onready var _bucket: Node3D = $Bucket

var _skeleton: Skeleton3D
var _hand_bone: int = -1
var _float_spot: Vector3
var _darto_spot: Vector3
var _float_mode: FloatMode = FloatMode.HIDDEN
var _float_time: float = 0.0
var _flight_start: Vector3
var _float_dip: float = 0.0
var _reel_ratio: float = 0.0
var _reel_stress: float = 0.0
var _clock: float = 0.0

var _line: MeshInstance3D
var _line_mesh: ImmediateMesh
var _line_has_surface: bool = false
var _ripples: Array[MeshInstance3D] = []
var _ripple_ages: Array[float] = []
var _next_ripple: int = 0
var _splash_small: CPUParticles3D
var _splash_large: CPUParticles3D
var _shadow_target: Vector3
var _shadow_visible: bool = false
var _catch: Node3D
var _catch_tween: Tween
var _escape_fish: Node3D
var _escape_tween: Tween
var _reel_was_held: bool = false
var _reel_splash_cd: float = 0.0
var _cam_shake_phase: float = 0.0
var _event_stage: FishingEventStage


func _ready() -> void:
	# Away from Cempaka Lake, the spot's own set takes the lake's place.
	_lake_set = SpotSet.swap_in(_lake_set, GameState.get_current_location())
	var markers := _lake_set.get_node("Markers")
	_darto_spot = (markers.get_node("DartoSpot") as Node3D).position
	_float_spot = (markers.get_node("FloatSpot") as Node3D).position
	_darto.transform = (markers.get_node("DartoSpot") as Node3D).transform
	_bucket.transform = (markers.get_node("BucketSpot") as Node3D).transform

	_skeleton = _rig.get_node("Skeleton3D")
	_hand_bone = _skeleton.find_bone(HAND_BONE)
	var rig_player := _rig.get_node("AnimationPlayer") as AnimationPlayer
	_animation.root_node = NodePath("../Rig")
	_animation.add_animation_library(&"", rig_player.get_animation_library(&""))
	_animation.play(&"idle_fishing")

	_build_line()
	_build_ripples()
	_build_shadow()
	var p_scale := DisplaySettings.particle_scale()
	_splash_small = _build_splash(maxi(8, roundi(20.0 * p_scale)), 1.5)
	_splash_large = _build_splash(maxi(16, roundi(42.0 * p_scale)), 2.6)
	# The bite "!" speaks in the comic display face, like the duel signs. It
	# takes Chewy alone: Chewy has "!", and the heavy font's Fredoka fallback
	# would also draw it at this huge size, 4 MB of atlas for one mark.
	_bite_marker.font = load(UiTokens.FONT_DISPLAY_FILE) as FontFile
	_bite_marker.visible = false
	_float_root.visible = false
	_float_root.position = _float_spot

	_camera.set_hud_insets(HUD_INSETS)
	_camera.frame_marker(markers.get_node("CameraFocus") as Node3D)
	_warmup_particles()


func _process(delta: float) -> void:
	_clock += delta
	_update_rod()
	_update_float(delta)
	_update_line()
	_update_ripples(delta)
	_update_shadow(delta)
	_update_reel_camera_shake(delta)
	if _bite_marker.visible:
		_bite_marker.scale = Vector3.ONE * (1.0 + 0.12 * sin(_clock * 18.0))


# --- Called by the fishing scene --------------------------------------------

## The small happenings around the spot play on this stage (revision 6.12).
func get_event_stage() -> FishingEventStage:
	if _event_stage == null:
		_event_stage = FishingEventStage.new()
		_event_stage.name = "EventStage"
		add_child(_event_stage)
		_event_stage.setup(self, _darto_spot, _float_spot)
	return _event_stage


func get_float_position() -> Vector3:
	return _float_root.global_position


## True while the float sits on the water waiting for a bite.
func is_float_in_water() -> bool:
	return _float_mode == FloatMode.FLOATING


func splash_at(at: Vector3, large: bool = false) -> void:
	_burst(_splash_large if large else _splash_small, at)


func ripple_at(at: Vector3) -> void:
	_spawn_ripple(at)


func get_bucket_position() -> Vector3:
	return _bucket.global_position


## Where a catch lands on the bank beside Darto.
func get_bank_spot() -> Vector3:
	return _bank_spot()


func show_idle() -> void:
	_set_float_mode(FloatMode.HIDDEN)
	_shadow_visible = false
	_bite_marker.visible = false
	_reel_stress = 0.0
	_camera.set_shake(Vector2.ZERO)
	var current := _animation.current_animation
	if not _animation.is_playing() or current == &"reel_hold" or current == &"reel_release_relax":
		_animation.play(&"idle_fishing", 0.25)


func show_cast() -> void:
	_clear_catch()
	_clear_escape_fish()
	_camera.set_shake(Vector2.ZERO)
	_animation.play(&"cast_prepare", 0.06)
	_animation.queue(&"cast_forward")
	_animation.queue(&"cast_settle")
	_animation.queue(&"idle_fishing")


func release_float() -> void:
	_flight_start = _rod_tip.global_position
	_float_dip = 0.0
	_set_float_mode(FloatMode.FLYING)


func land_float() -> void:
	_set_float_mode(FloatMode.FLOATING)
	_spawn_ripple(_float_spot)
	_burst(_splash_small, _float_spot)


func show_nibble() -> void:
	_float_dip = -0.022
	_spawn_ripple(_float_spot)


## The shadow drifts in from the side and starts circling the float.
func show_bite_warning() -> void:
	var side := -1.0 if RNGService.cosmetic.randf() < 0.5 else 1.0
	_shadow_root.position = _float_spot + DioramaStyle.screen_right() * 1.6 * side + DioramaStyle.screen_in() * 0.9 + Vector3(0.0, 0.012, 0.0)
	_shadow_target = _float_spot + DioramaStyle.screen_right() * 0.18 * side + DioramaStyle.screen_in() * 0.12 + Vector3(0.0, 0.012, 0.0)
	_shadow_visible = true


func show_bite() -> void:
	_set_float_mode(FloatMode.SUNK)
	_bite_marker.visible = true
	_spawn_ripple(_float_spot)
	_burst(_splash_small, _float_spot)


## Nothing was there: the float hops and settles back, the shadow backs off.
func show_false_strike() -> void:
	_animation.play(&"empty_pull", 0.05)
	_animation.queue(&"idle_fishing")
	_float_dip = 0.035
	_spawn_ripple(_float_spot)
	if _shadow_visible:
		_shadow_target = _shadow_root.position + DioramaStyle.screen_in() * 1.6
		_shadow_visible = false


func show_strike(is_trash: bool) -> void:
	_bite_marker.visible = false
	_spawn_ripple(_float_spot)
	if is_trash:
		_shadow_visible = false
		return
	_reel_ratio = 0.0
	_reel_stress = 0.0
	_reel_was_held = false
	_reel_splash_cd = 0.25
	_set_float_mode(FloatMode.REELING)
	_animation.play(&"reel_hold", 0.1)


## Called every frame while reeling.
func update_reel(reel: ReelSimulation, held: bool) -> void:
	_reel_ratio = reel.get_landing_ratio()
	_reel_stress = reel.get_stress_ratio()
	_shadow_target = _reel_position() + DioramaStyle.screen_in() * 0.12 + Vector3(0.0, 0.012, 0.0)
	if held != _reel_was_held:
		_reel_was_held = held
		_animation.play(&"reel_hold" if held else &"reel_release_relax", 0.12)
	elif held and reel.get_stress_band() >= 2 and _animation.current_animation == &"reel_hold" and fmod(_clock, 0.9) < 0.02:
		_animation.play(&"line_stress_jerk", 0.05)
		_animation.queue(&"reel_hold")


func show_fish_landed(fish_id: StringName) -> void:
	var origin := _reel_position()
	_set_float_mode(FloatMode.HIDDEN)
	_shadow_visible = false
	_reel_stress = 0.0
	_camera.set_shake(Vector2.ZERO)
	_burst(_splash_large, origin)
	_spawn_ripple(origin)
	_animation.play(&"land_fish", 0.08)
	_animation.queue(&"idle_fishing")

	var fish := GameData.get_fish(fish_id)
	if fish == null or fish.model_scene == null:
		return
	_clear_catch()
	_catch = fish.model_scene.instantiate()
	_effects.add_child(_catch)
	_catch.global_position = origin
	# Fish are modelled with the belly toward +X; on the bank it turns half
	# toward Darto and half toward the camera, so its face reads.
	_catch.rotation.y = PI * 0.5
	var gloves := _catch.get_node_or_null("AccessoryMeshes/Gloves") as Node3D
	if gloves != null:
		gloves.visible = false
	var player := _catch.get_node("AnimationPlayer") as AnimationPlayer
	player.play(&"fish_hooked_pull")

	var bank := _bank_spot()
	_catch_tween = create_tween()
	_catch_tween.tween_method(_arc_catch.bind(origin, bank, 1.0), 0.0, 1.0, 0.7).set_ease(Tween.EASE_OUT)
	_catch_tween.tween_callback(DioramaMotion.squash.bind(_catch, 0.16))
	_catch_tween.tween_callback(player.play.bind(&"fish_land_flop"))
	_catch_tween.tween_interval(0.75)
	# The fish gets up, and gloves it had no business owning are simply there.
	_catch_tween.tween_callback(_start_challenge.bind(player, gloves))


func show_trash_landed(item_id: StringName) -> void:
	var origin := _float_spot
	_set_float_mode(FloatMode.HIDDEN)
	_reel_stress = 0.0
	_camera.set_shake(Vector2.ZERO)
	_burst(_splash_small, origin)
	_spawn_ripple(origin)
	_animation.play(&"land_fish", 0.08)
	_animation.queue(&"idle_fishing")

	var trash := GameData.get_trash(item_id)
	if trash == null or trash.model_scene == null:
		return
	_clear_catch()
	_catch = trash.model_scene.instantiate()
	_effects.add_child(_catch)
	_catch.global_position = origin
	var bank := _bank_spot()
	_catch_tween = create_tween()
	_catch_tween.tween_method(_arc_catch.bind(origin, bank, 1.1), 0.0, 1.0, 0.8).set_ease(Tween.EASE_OUT)
	_catch_tween.tween_callback(DioramaMotion.squash.bind(_catch, 0.14))


## The catch goes into the bucket and Darto bends to see it in.
func show_catch_to_bucket() -> void:
	_animation.play(&"bucket_add", 0.1)
	_animation.queue(&"idle_fishing")
	if _catch == null:
		return
	if _catch_tween != null and _catch_tween.is_valid():
		_catch_tween.kill()
	var player := _catch.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if player != null and player.has_animation(&"fish_bucket_defeat"):
		player.play(&"fish_bucket_defeat", 0.1)
	var from := _catch.global_position
	var into := _bucket.global_position + Vector3(0.0, 0.16, 0.0)
	var leaving := _catch
	_catch = null
	_catch_tween = create_tween()
	_catch_tween.tween_method(_arc_node.bind(leaving, from, into, 0.45), 0.0, 1.0, 0.45)
	_catch_tween.parallel().tween_property(leaving, "scale", Vector3.ONE * 0.3, 0.45)
	_catch_tween.tween_callback(leaving.queue_free)
	_catch_tween.tween_callback(DioramaMotion.squash.bind(_bucket, 0.14))


func show_escape(reason: StringName, fish_id: StringName = &"") -> void:
	var where := _float_root.global_position
	_set_float_mode(FloatMode.HIDDEN)
	_bite_marker.visible = false
	_reel_stress = 0.0
	_camera.set_shake(Vector2.ZERO)
	_shadow_target = where + DioramaStyle.screen_in() * 2.6 + Vector3(0.0, 0.012, 0.0)
	_shadow_visible = false
	_spawn_ripple(where)
	_burst(_splash_large if reason == FishingController.REASON_LINE_BREAK else _splash_small, where)
	_animation.play(&"fish_escape_react", 0.1)
	_animation.queue(&"idle_fishing")
	if reason == FishingController.REASON_LINE_BREAK and fish_id != &"":
		_play_line_break_escape(fish_id, where)


func get_camera() -> Camera3D:
	return _camera


# --- Rod, float and line ----------------------------------------------------

func _update_rod() -> void:
	if _hand_bone < 0:
		return
	var hand := _skeleton.global_transform * _skeleton.get_bone_global_pose(_hand_bone)
	_rod_socket.global_transform = hand
	var grip := ROD_GRIP
	if _float_mode == FloatMode.REELING and not bool(GameState.get_setting(&"reduced_motion")):
		var stress := clampf(_reel_stress, 0.0, 1.0)
		var base_jitter := 0.016 if _reel_was_held else 0.005
		var tremor := base_jitter + stress * stress * 0.095
		var freq := lerpf(32.0, 74.0, stress)
		var jitter := Basis(Vector3(1, 0, 0), sin(_clock * freq) * tremor) * Basis(Vector3(0, 0, 1), cos(_clock * (freq * 0.83)) * tremor * 0.75)
		grip = Transform3D(grip.basis * jitter, grip.origin)
	_rod.global_transform = hand * grip


func _set_float_mode(mode: FloatMode) -> void:
	_float_mode = mode
	_float_time = 0.0
	_float_root.visible = mode != FloatMode.HIDDEN


func _update_float(delta: float) -> void:
	_float_time += delta
	_float_dip = move_toward(_float_dip, 0.0, delta * 0.35)
	match _float_mode:
		FloatMode.FLYING:
			var progress := clampf(_float_time / FLOAT_FLIGHT_SEC, 0.0, 1.0)
			var point := _flight_start.lerp(_float_spot, progress)
			point.y += sin(progress * PI) * FLOAT_ARC_HEIGHT
			_float_root.global_position = point
		FloatMode.FLOATING:
			_float_root.global_position = _float_spot + Vector3(0.0, sin(_clock * 1.7) * 0.008 + _float_dip, 0.0)
		FloatMode.SUNK:
			_float_root.global_position = _float_spot + Vector3(sin(_clock * 31.0) * 0.008, -0.06, 0.0)
		FloatMode.REELING:
			var stress := clampf(_reel_stress, 0.0, 1.0)
			var tremble := (0.012 if _reel_was_held else 0.005) + stress * stress * 0.055
			var freq := lerpf(23.0, 48.0, stress)
			var pos := _reel_position()
			_float_root.global_position = pos + Vector3(
				sin(_clock * freq) * tremble, -0.035 + sin(_clock * 9.0) * (0.012 + stress * 0.018), cos(_clock * (freq * 0.83)) * tremble)
			_reel_splash_cd -= delta
			if _reel_splash_cd <= 0.0:
				_reel_splash_cd = lerpf(0.95, 0.24, stress)
				_spawn_ripple(pos)
				if _reel_was_held or stress >= 0.65:
					_burst(_splash_large if stress >= 0.78 else _splash_small, pos)


func _update_reel_camera_shake(delta: float) -> void:
	if _float_mode != FloatMode.REELING:
		_cam_shake_phase = 0.0
		_camera.set_shake(Vector2.ZERO)
		return
	var shake_mode := str(GameState.get_setting(&"hud_shake"))
	if bool(GameState.get_setting(&"reduced_motion")) or shake_mode == "off":
		_camera.set_shake(Vector2.ZERO)
		return
	var stress := clampf(_reel_stress, 0.0, 1.0)
	_cam_shake_phase += delta * lerpf(38.0, 58.0, stress)
	# Subtle tense camera vibration scaled to the visible frame width.
	var base_frac := 0.0006 if _reel_was_held else 0.0002
	var mid_frac := 0.0014 if _reel_was_held else 0.0010
	var surge_frac := 0.0025 if _reel_was_held else 0.0020
	var amp := (base_frac + stress * mid_frac + pow(stress, 2.2) * surge_frac) * maxf(_camera.get_frame_width(), 4.0)
	if shake_mode == "reduced":
		amp *= ReelHud.REDUCED_SHAKE_FACTOR
	var jx := sin(_cam_shake_phase) * 0.65 + sin(_cam_shake_phase * 1.37 + 1.3) * 0.35
	var jy := cos(_cam_shake_phase * 0.89 + 0.6) * 0.65 + sin(_cam_shake_phase * 1.43 + 2.4) * 0.35
	_camera.set_shake(Vector2(jx, jy) * amp)


## Spawns the hooked fish leaping out of the water and diving deeper into the
## pond with a splash when the line snaps.
func _play_line_break_escape(fish_id: StringName, origin: Vector3) -> void:
	var fish := GameData.get_fish(fish_id)
	if fish == null or fish.model_scene == null:
		return
	_clear_escape_fish()
	_escape_fish = fish.model_scene.instantiate()
	_effects.add_child(_escape_fish)
	var gloves := _escape_fish.get_node_or_null("AccessoryMeshes/Gloves") as Node3D
	if gloves != null:
		gloves.visible = false
	var shadow := _escape_fish.get_node_or_null("ShadowBlob") as Node3D
	if shadow != null:
		shadow.visible = false
	var away := DioramaStyle.screen_in().normalized()
	_escape_fish.global_position = Vector3(origin.x, _float_spot.y + 0.02, origin.z)
	_escape_fish.rotation.y = atan2(-away.z, away.x)
	var player := _escape_fish.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if player != null and player.has_animation(&"fish_hooked_pull"):
		player.play(&"fish_hooked_pull")
	var start := _escape_fish.global_position
	var dive_to := Vector3(origin.x + away.x * 1.35, _float_spot.y - 0.35, origin.z + away.z * 1.35)
	var splash_pt := Vector3(dive_to.x, _float_spot.y, dive_to.z)
	var leaving := _escape_fish
	_escape_tween = create_tween()
	_escape_tween.tween_method(_arc_node.bind(leaving, start, dive_to, 0.72), 0.0, 1.0, 0.72).set_ease(Tween.EASE_IN_OUT)
	_escape_tween.parallel().tween_property(leaving, "rotation:z", -0.55, 0.72)
	_escape_tween.tween_callback(func() -> void:
		if is_inside_tree():
			_burst(_splash_large, splash_pt)
			_spawn_ripple(splash_pt)
			AudioManager.play_sfx(&"sfx_large_splash", -5.0)
		_clear_escape_fish())


func _clear_escape_fish() -> void:
	if _escape_tween != null and _escape_tween.is_valid():
		_escape_tween.kill()
	if is_instance_valid(_escape_fish):
		_escape_fish.queue_free()
	_escape_fish = null


## Where the hooked fish is right now: it comes in as landing progress grows.
func _reel_position() -> Vector3:
	var near := _darto_spot + DioramaStyle.screen_right() * PULL_ACROSS + DioramaStyle.screen_in() * PULL_OUT
	near.y = _float_spot.y
	return _float_spot.lerp(near, _reel_ratio)


## Where a landed catch comes down: on the bank, to Darto's right on screen.
func _bank_spot() -> Vector3:
	return _darto_spot + DioramaStyle.screen_right() * BANK_ACROSS + DioramaStyle.screen_in() * BANK_OUT


func _build_line() -> void:
	_line_mesh = ImmediateMesh.new()
	_line = MeshInstance3D.new()
	_line.name = "Line"
	_line.mesh = _line_mesh
	_line.material_override = load("res://generated/materials/mat_fishing_line.tres")
	_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_effects.add_child(_line)


func _update_line() -> void:
	if _float_mode == FloatMode.HIDDEN:
		if _line_has_surface:
			_line_mesh.clear_surfaces()
			_line_has_surface = false
		return
	_line_mesh.clear_surfaces()
	var from := _rod_tip.global_position
	var to := _float_root.global_position + Vector3(0.0, 0.1, 0.0)
	# A waiting line hangs slack; a fighting one is pulled straight.
	var sag := 0.03 if _float_mode == FloatMode.REELING or _float_mode == FloatMode.FLYING else 0.16
	_line_mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for index: int in LINE_POINTS + 1:
		var along := float(index) / float(LINE_POINTS)
		var point := from.lerp(to, along)
		point.y -= sin(along * PI) * sag
		_line_mesh.surface_add_vertex(_line.to_local(point))
	_line_mesh.surface_end()
	_line_has_surface = true


# --- Water effects ----------------------------------------------------------

func _build_ripples() -> void:
	var ring := TorusMesh.new()
	ring.inner_radius = 0.43
	ring.outer_radius = 0.5
	ring.rings = 20
	ring.ring_segments = 3
	var base: StandardMaterial3D = load("res://generated/materials/mat_water_ripple.tres")
	for index: int in RIPPLE_COUNT:
		var ripple := MeshInstance3D.new()
		ripple.name = "Ripple%d" % index
		ripple.mesh = ring
		ripple.material_override = base.duplicate()
		ripple.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ripple.visible = false
		# Parented to the effects node: ripples outlive the float being hidden.
		_effects.add_child(ripple)
		_ripples.append(ripple)
		_ripple_ages.append(RIPPLE_SEC)


func _spawn_ripple(at: Vector3) -> void:
	var ripple := _ripples[_next_ripple]
	_ripple_ages[_next_ripple] = 0.0
	_next_ripple = (_next_ripple + 1) % RIPPLE_COUNT
	ripple.global_position = Vector3(at.x, _float_spot.y + 0.012, at.z)
	ripple.visible = true


func _update_ripples(delta: float) -> void:
	for index: int in RIPPLE_COUNT:
		if not _ripples[index].visible:
			continue
		_ripple_ages[index] += delta
		var progress := _ripple_ages[index] / RIPPLE_SEC
		if progress >= 1.0:
			_ripples[index].visible = false
			continue
		var spread := lerpf(0.14, 0.95, ease(progress, 0.5))
		_ripples[index].scale = Vector3(spread, 0.04, spread)
		var material := _ripples[index].material_override as StandardMaterial3D
		material.albedo_color.a = 0.65 * (1.0 - progress)


func _build_splash(amount: int, speed: float) -> CPUParticles3D:
	var drop := SphereMesh.new()
	drop.radius = 0.016
	drop.height = 0.032
	drop.radial_segments = 8
	drop.rings = 4
	var particles := CPUParticles3D.new()
	particles.mesh = drop
	particles.material_override = load("res://generated/materials/mat_water_ripple.tres")
	particles.amount = amount
	particles.one_shot = true
	particles.emitting = false
	particles.explosiveness = 0.92
	particles.lifetime = 0.75
	particles.direction = Vector3.UP
	particles.spread = 38.0
	particles.initial_velocity_min = speed * 0.55
	particles.initial_velocity_max = speed
	particles.gravity = Vector3(0.0, -9.8, 0.0)
	particles.scale_amount_min = 0.6
	particles.scale_amount_max = 1.5
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_effects.add_child(particles)
	return particles


func _warmup_particles() -> void:
	if _splash_small == null or DisplayServer.get_name() == "headless" or bool(GameState.get_setting(&"reduced_motion")):
		return
	_splash_small.global_position = _float_spot + Vector3(0.0, 0.05, 0.0)
	_splash_small.scale = Vector3(0.001, 0.001, 0.001)
	_splash_small.restart()
	_splash_small.emitting = true
	var tw := create_tween()
	tw.tween_interval(0.08)
	tw.tween_callback(func() -> void:
		if is_instance_valid(_splash_small) and _splash_small.scale.x < 0.01:
			_splash_small.emitting = false
			_splash_small.scale = Vector3.ONE)


func _burst(particles: CPUParticles3D, at: Vector3) -> void:
	particles.scale = Vector3.ONE
	particles.global_position = Vector3(at.x, _float_spot.y + 0.02, at.z)
	particles.restart()
	particles.emitting = true


# --- Fish shadow ------------------------------------------------------------

func _build_shadow() -> void:
	var material: Material = load("res://generated/materials/mat_water_shadow.tres")
	var disc := CylinderMesh.new()
	disc.top_radius = 0.5
	disc.bottom_radius = 0.5
	disc.height = 0.004
	disc.radial_segments = 14
	disc.rings = 1
	for part: Array in [[Vector3(0.0, 0.0, 0.0), Vector3(0.5, 1.0, 0.2)], [Vector3(-0.31, 0.0, 0.0), Vector3(0.22, 1.0, 0.14)]]:
		var piece := MeshInstance3D.new()
		piece.mesh = disc
		piece.material_override = material
		piece.position = part[0]
		piece.scale = part[1]
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_shadow_root.add_child(piece)
	_shadow_root.visible = false
	_shadow_target = _float_spot


func _update_shadow(delta: float) -> void:
	var here := _shadow_root.position
	var to_target := _shadow_target - here
	if _shadow_visible:
		_shadow_root.visible = true
		# Circle the target instead of parking on it.
		var orbit := Vector3(cos(_clock * 1.4), 0.0, sin(_clock * 1.4)) * 0.2
		to_target += orbit
	elif to_target.length() < 0.2:
		_shadow_root.visible = false
		return
	var travel := minf(to_target.length(), 1.5 * delta)
	if to_target.length() > 0.001:
		_shadow_root.position = here + to_target.normalized() * travel
		_shadow_root.rotation.y = lerp_angle(_shadow_root.rotation.y, atan2(-to_target.z, to_target.x), 6.0 * delta)


# --- Catch reveal -----------------------------------------------------------

func _start_challenge(player: AnimationPlayer, gloves: Node3D) -> void:
	if not is_instance_valid(player):
		return
	if gloves != null:
		gloves.visible = true
	player.play(&"fish_challenge", 0.1)
	if is_instance_valid(_catch):
		DioramaMotion.stretch(_catch, 0.14)


func _arc_catch(progress: float, from: Vector3, to: Vector3, height: float) -> void:
	_arc_node(progress, _catch, from, to, height)


func _arc_node(progress: float, node: Node3D, from: Vector3, to: Vector3, height: float) -> void:
	if not is_instance_valid(node):
		return
	var point := from.lerp(to, progress)
	point.y += sin(progress * PI) * height
	node.global_position = point


func _clear_catch() -> void:
	if _catch_tween != null and _catch_tween.is_valid():
		_catch_tween.kill()
	if is_instance_valid(_catch):
		_catch.queue_free()
	_catch = null

