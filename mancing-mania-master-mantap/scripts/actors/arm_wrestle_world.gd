class_name ArmWrestleWorld
extends Node3D
## Everything you see at the arm wrestling table (GDD 50-56, 168.8, 172.3,
## 185.17): Darto on the left of the screen leaning over the table, the fish
## on the right, and the two hands locked over the middle.
##
## The match position is shown by the locked hands: they lean toward Darto's
## left as he wins and toward his right as the fish wins, the same way the
## position bar moves. Dramatic camera zoom, hit-stop, table squash, clash
## energy rings, sparks, sweat droplets, and overhead spotlight amplify every
## push, burst, sudden grip, and pin slam while keeping the real match position
## unmistakably readable.

## HUD bars of the portrait screen: top in canvas points, bottom as a share
## of the screen height (MASH and the bars scale with it).
const HUD_INSETS := Vector2(110.0, 0.46)
const BLEND_SEC := 0.12
## Lean of the locked forearms at the ends of the position range, in degrees.
const MAX_LEAN_DEG := 72.0
## How quickly the shown lean follows the match, per second.
const LEAN_FOLLOW := 16.0
const GRIP_SKIN := Color("dca982")
## Brief dramatic freeze-frame right as the hand slams the table pad.
const FINISH_HITSTOP_SEC := 0.11
## Seconds after the pin impact before the winner detaches their arm to roar.
const DETACH_AFTER_PIN_SEC := 0.24
const WAVE_DURATION_SEC := 0.42
const CONFETTI_COLORS: Array[Color] = [
	UiTokens.SUN_500, UiTokens.TERRACOTTA_500, UiTokens.LAKE_500,
	UiTokens.GRASS_500, DioramaStyle.STRAWBERRY, UiTokens.CREAM_50,
]

@onready var _set: Node3D = $ArmWrestleSet
@onready var _darto: Node3D = $DartoArmRig
@onready var _fish_anchor: Node3D = $FishArmRig
@onready var _camera: DioramaCamera = $ArmCamera

var _darto_player: AnimationPlayer
var _darto_skeleton: Skeleton3D
var _forearm: int = -1
var _darto_base: Transform3D
var _fish: Node3D
var _fish_player: AnimationPlayer
var _fish_base: Transform3D
## From Darto toward the fish, on the floor: the axis the fish tilts around.
var _across: Vector3 = Vector3.RIGHT
var _table: Node3D
var _table_base: Transform3D
var _pad_darto: Node3D
var _pad_fish: Node3D
var _base_focus: Vector3 = Vector3.ZERO
var _base_width: float = DioramaStyle.WIDTH_DEFAULT
var _grip_marker_pos: Vector3 = Vector3(0.0, 0.48, 0.0)
var _cam_focus: Vector3 = Vector3.ZERO
var _cam_zoom: float = 1.0
var _cam_pitch: float = 0.0
var _cam_yaw: float = 0.0
var _cam_roll: float = 0.0

var _grip: Node3D
var _fist: MeshInstance3D
var _fin_cuff: MeshInstance3D
var _fin_arm: MeshInstance3D
var _fish_skeleton: Skeleton3D
var _fish_fin: int = -1

var _fx_root: Node3D
var _spot_light: OmniLight3D
var _clash_core: MeshInstance3D
var _clash_ring: MeshInstance3D
var _darto_aura: MeshInstance3D
var _fish_aura: MeshInstance3D
var _wave_rings: Array[MeshInstance3D] = []
var _wave_ages: Array[float] = []
var _wave_max_scales: Array[float] = []
var _next_wave: int = 0
var _spark_particles: CPUParticles3D
var _sweat_darto: CPUParticles3D
var _sweat_fish: CPUParticles3D
var _dust_particles: CPUParticles3D
var _confetti_particles: CPUParticles3D

var _shown_lean: float = 0.0
var _target_lean: float = 0.0
var _finished: bool = false
var _player_won: bool = false
var _match_live: bool = false
var _pressing: bool = false
var _burst_warning: bool = false
var _bursting: bool = false
var _sudden_grip: bool = false
var _stamina_ratio: float = 1.0
var _tension: float = 0.0
var _push_heat: float = 0.0
var _darto_lunge: float = 0.0
var _fish_lunge: float = 0.0
var _cam_impulse: float = 0.0
var _table_squash: float = 0.0
var _freeze_left: float = 0.0
var _finish_elapsed: float = 0.0
var _sweat_darto_cd: float = 0.0
var _sweat_fish_cd: float = 0.0
var _burst_spark_cd: float = 0.0
var _clock: float = 0.0
var _shake_phase: float = 0.0


func _ready() -> void:
	var markers := _set.get_node("Markers")
	_darto_base = (markers.get_node("DartoSpot") as Node3D).transform
	_fish_base = (markers.get_node("FishSpot") as Node3D).transform
	_darto.transform = _darto_base
	_fish_anchor.transform = _fish_base
	_across = (_fish_base.origin - _darto_base.origin).slide(Vector3.UP).normalized()

	_table = _set.get_node_or_null("Props/Table") as Node3D
	if _table != null:
		_table_base = _table.transform
	_pad_darto = _set.get_node_or_null("Props/PadDarto") as Node3D
	_pad_fish = _set.get_node_or_null("Props/PadFish") as Node3D
	var grip_marker := markers.get_node_or_null("GripPoint") as Node3D
	if grip_marker != null:
		_grip_marker_pos = grip_marker.global_position

	var rig := _darto.get_node("Rig")
	_darto_player = rig.get_node("AnimationPlayer")
	# The lean is written after each animation step, so the player is stepped here.
	_darto_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_darto_skeleton = rig.get_node("Skeleton3D")
	_forearm = _darto_skeleton.find_bone("forearm_r")
	_darto_player.play(&"arm_idle_grip")
	_build_grip()
	_build_cinematic_fx()

	var focus_marker := markers.get_node("CameraFocus") as Node3D
	_base_focus = DioramaCamera.marker_focus(focus_marker)
	_base_width = DioramaCamera.marker_width(focus_marker)
	_cam_focus = _base_focus
	_cam_zoom = 1.0
	_cam_pitch = 0.0
	_cam_yaw = 0.0
	_cam_roll = 0.0
	_camera.set_hud_insets(HUD_INSETS)
	_camera.reset_cinematic_pose()
	_camera.frame_marker(focus_marker)


func _process(delta: float) -> void:
	var dt := minf(delta, 0.1)
	_clock += dt
	_push_heat = maxf(_push_heat - dt * 1.6, 0.0)
	_darto_lunge = lerpf(_darto_lunge, 0.0, minf(dt * 12.0, 1.0))
	_fish_lunge = lerpf(_fish_lunge, 0.0, minf(dt * 10.0, 1.0))
	_cam_impulse = maxf(_cam_impulse - dt * 0.28, 0.0)
	_table_squash = lerpf(_table_squash, 0.0, minf(dt * 11.0, 1.0))

	var follow_rate := LEAN_FOLLOW * (2.6 if _finished else 1.0)
	_shown_lean = lerpf(_shown_lean, _target_lean, minf(dt * follow_rate, 1.0))

	# Dramatic anime hit-stop right on the pin slam!
	var frozen := _freeze_left > 0.0
	if frozen:
		_freeze_left -= dt
		if _freeze_left <= 0.0 and _fish_player != null:
			_fish_player.speed_scale = 1.0
	else:
		_darto_player.advance(dt)
		if _finished:
			_finish_elapsed += dt

	_update_tension(dt)
	_apply_stage_motion(dt)
	_apply_lean()
	_stretch_fin_arm()
	_update_cinematic_fx(dt)
	_update_camera(dt)


# --- Called by the arm wrestling scene --------------------------------------

func setup(fish_id: StringName) -> void:
	if _fish != null:
		_fish_anchor.remove_child(_fish)
		_fish.queue_free()
	_fish = GameData.get_fish(fish_id).model_scene.instantiate()
	_fish.name = "Rig"
	_fish_anchor.add_child(_fish)
	var gloves := _fish.get_node_or_null("AccessoryMeshes/Gloves") as Node3D
	if gloves != null:
		gloves.visible = false
	_fish_player = _fish.get_node("AnimationPlayer")
	_fish_skeleton = _fish.get_node("Skeleton3D")
	_fish_fin = _fish_skeleton.find_bone("fin_left")
	var color := _fin_color(fish_id)
	(_fin_arm.material_override as StandardMaterial3D).albedo_color = color
	(_fin_cuff.material_override as StandardMaterial3D).albedo_color = color
	reset()


func reset() -> void:
	_finished = false
	_player_won = false
	_match_live = false
	_pressing = false
	_burst_warning = false
	_bursting = false
	_sudden_grip = false
	_stamina_ratio = 1.0
	_shown_lean = 0.0
	_target_lean = 0.0
	_tension = 0.0
	_push_heat = 0.0
	_darto_lunge = 0.0
	_fish_lunge = 0.0
	_cam_impulse = 0.0
	_table_squash = 0.0
	_freeze_left = 0.0
	_finish_elapsed = 0.0
	_darto.transform = _darto_base
	_fish_anchor.transform = _fish_base
	if _table != null:
		_table.transform = _table_base
	if _fist != null:
		_fist.visible = true
	if _fin_cuff != null:
		_fin_cuff.visible = true
	if _fin_arm != null:
		_fin_arm.visible = true
	if _clash_core != null:
		_clash_core.visible = false
	if _clash_ring != null:
		_clash_ring.visible = false
	if _darto_aura != null:
		_darto_aura.visible = false
	if _fish_aura != null:
		_fish_aura.visible = false
	_cam_focus = _base_focus
	_cam_zoom = 1.0
	_cam_pitch = 0.0
	_cam_yaw = 0.0
	_cam_roll = 0.0
	_camera.set_shake(Vector2.ZERO)
	_camera.reset_cinematic_pose()
	_camera.frame(_base_focus, _base_width)
	_darto_player.play(&"arm_idle_grip", BLEND_SEC)
	if _fish_player != null:
		_fish_player.speed_scale = 1.0
		_fish_player.play(&"arm_idle", BLEND_SEC)


## Shows the match: where the hands are, and how hard each side is working.
func show_state(snapshot: Dictionary, pressing: bool) -> void:
	if _finished:
		return
	var state: StringName = snapshot.get("state", ArmWrestleController.STATE_INTRO)
	_match_live = state != ArmWrestleController.STATE_INTRO and state != ArmWrestleController.STATE_IDLE
	_pressing = pressing
	_burst_warning = bool(snapshot.get("burst_warning", false))
	_bursting = bool(snapshot.get("bursting", false))
	_sudden_grip = bool(snapshot.get("sudden_grip", false)) or bool(snapshot.get("rematch", false))
	_stamina_ratio = clampf(float(snapshot.get("stamina_ratio", 1.0)), 0.0, 1.0)

	var config := GameData.get_arm_wrestle_config()
	_target_lean = clampf(float(snapshot["position"]) / config.position_max, -1.0, 1.0)
	var clip := &"arm_idle_grip"
	if _stamina_ratio < 0.1 and not pressing:
		clip = &"arm_recover"
	elif pressing:
		clip = &"arm_push_hard" if float(snapshot["power"]) >= 0.85 else &"arm_push_light"
	if _darto_player.current_animation != clip:
		_darto_player.play(clip, BLEND_SEC)
	var fish_clip := &"arm_burst" if _bursting or _burst_warning else &"arm_idle"
	if _fish_player.current_animation != fish_clip:
		_fish_player.play(fish_clip, BLEND_SEC)


## Tactile burst of energy on every accepted MASH press.
func on_player_mash(power: float) -> void:
	if _finished:
		return
	var p := clampf(power, 0.35, 1.0)
	_push_heat = minf(_push_heat + 0.32 * p, 1.0)
	if _reduced():
		return
	_darto_lunge = maxf(_darto_lunge, 0.045 * p)
	_table_squash = maxf(_table_squash, 0.032 * p)
	_cam_impulse = maxf(_cam_impulse, 0.032 * p)
	var origin := _clash_position()
	_emit_sparks(origin, UiTokens.SUN_500 if p >= 0.85 else UiTokens.CREAM_50, 7 if p >= 0.85 else 4)
	if p >= 0.85:
		_spawn_wave(origin, UiTokens.SUN_500, 0.58)


## Telegraph flash as the fish winds up its power surge.
func on_burst_warning() -> void:
	if _finished or _reduced():
		return
	_fish_lunge = -0.04
	_spawn_wave(_clash_position(), UiTokens.TERRACOTTA_500, 0.65)


## Explosive crimson surge when the fish burst actually hits!
func on_burst_started() -> void:
	if _finished or _reduced():
		return
	_fish_lunge = 0.085
	_table_squash = maxf(_table_squash, 0.075)
	_cam_impulse = maxf(_cam_impulse, 0.075)
	var origin := _clash_position()
	_spawn_wave(origin, UiTokens.RED_500, 1.05)
	_emit_sparks(origin, UiTokens.RED_500, 14)
	_emit_sweat(_sweat_darto, _darto.global_position + Vector3(0.0, 0.68, 0.0), 6)


## Dramatic clash flare when Sudden Grip or Boss Rematch triggers!
func on_sudden_grip() -> void:
	if _finished or _reduced():
		return
	_cam_impulse = maxf(_cam_impulse, 0.085)
	_table_squash = maxf(_table_squash, 0.065)
	var origin := _clash_position()
	_spawn_wave(origin, UiTokens.SUN_500, 1.2)
	_emit_sparks(origin, UiTokens.CREAM_50, 18)


func on_rematch() -> void:
	on_sudden_grip()


func show_finish(player_won: bool) -> void:
	_finished = true
	_player_won = player_won
	_finish_elapsed = 0.0
	_target_lean = 1.0 if player_won else -1.0
	_shown_lean = 0.88 if player_won else -0.88
	_darto_player.play(&"arm_win" if player_won else &"arm_lose", 0.06)
	_fish_player.play(&"arm_lose" if player_won else &"arm_win", 0.06)
	if not _reduced():
		_freeze_left = FINISH_HITSTOP_SEC
		if _fish_player != null:
			_fish_player.speed_scale = 0.0
		_table_squash = 0.14
		_cam_impulse = 0.125
		var slam_pos := (_pad_darto.global_position if player_won else _pad_fish.global_position) if _pad_darto != null and _pad_fish != null else _clash_position()
		slam_pos.y += 0.06
		var ring_color := UiTokens.SUN_500 if player_won else UiTokens.RED_500
		_spawn_wave(slam_pos, ring_color, 1.45)
		_spawn_wave(slam_pos + Vector3(0.0, 0.04, 0.0), UiTokens.CREAM_50, 0.95)
		_emit_sparks(slam_pos, ring_color, 26)
		_emit_dust(slam_pos)
		var winner_pos := _darto.global_position if player_won else _fish_anchor.global_position
		_emit_confetti(winner_pos + Vector3(0.0, 0.82, 0.0))
	DioramaMotion.stretch((_darto.get_node("Rig") as Node3D) if player_won else _fish, 0.14)


func get_darto_clip() -> StringName:
	return StringName(_darto_player.current_animation)


func get_fish_clip() -> StringName:
	return StringName(_fish_player.current_animation) if _fish_player != null else &""


func get_fish_rig_node() -> Node3D:
	return _fish


## The lean shown right now, -1 (fish's side) to +1 (Darto's side).
func get_shown_lean() -> float:
	return _shown_lean


# --- Stage motion & lean ----------------------------------------------------

func _update_tension(dt: float) -> void:
	var wanted := 0.0
	if _finished:
		wanted = 1.0
	elif _match_live:
		var edge := clampf((absf(_shown_lean) - 0.12) / 0.88, 0.0, 1.0)
		wanted = edge * 0.72 + _push_heat * 0.35
		if _burst_warning:
			wanted += 0.3
		if _bursting:
			wanted += 0.6
		if _sudden_grip:
			wanted += 0.55
		wanted = clampf(wanted, 0.0, 1.0)
	_tension = lerpf(_tension, wanted, minf(dt * 7.5, 1.0))


func _apply_stage_motion(dt: float) -> void:
	if _reduced():
		_darto.transform = _darto_base
		return
	var shake_speed := lerpf(32.0, 56.0, _tension)
	_shake_phase += dt * shake_speed

	# Darto lunges into every push and trembles visibly under heavy clash force!
	var darto_tremor := 0.0
	if _match_live and not _finished:
		darto_tremor = (0.008 if _pressing else 0.003) + _tension * 0.014 + (0.012 if _bursting else 0.0)
	var dj := Vector3(sin(_shake_phase * 1.13), 0.0, cos(_shake_phase * 0.91)) * darto_tremor
	var darto_lean_shift := -_across * (_shown_lean * 0.055)
	var darto_pos := _darto_base.origin + _across * _darto_lunge + darto_lean_shift + dj
	var darto_tilt := Basis(_across, -deg_to_rad(10.0) * _shown_lean * (0.0 if _finished else 1.0))
	_darto.transform = Transform3D(darto_tilt * _darto_base.basis, darto_pos)

	# Table groans, squashes, and vibrates under clash force and pin slam!
	if _table != null:
		var tbl_j := Vector3.ZERO
		if (_match_live and _tension > 0.25) or _table_squash > 0.01:
			var tbl_amp := (_tension * 0.009 if _match_live else 0.0) + _table_squash * 0.06
			tbl_j = Vector3(sin(_shake_phase * 1.31) * tbl_amp, 0.0, cos(_shake_phase * 1.07) * tbl_amp)
		var sq := _table_squash + (_tension * 0.02 if _match_live and not _finished else 0.0)
		var sx := 1.0 + sq * 0.55
		var sy := maxf(0.84, 1.0 - sq)
		_table.transform = Transform3D(_table_base.basis.scaled(Vector3(sx, sy, sx)), _table_base.origin + tbl_j)


## Darto's forearm rolls toward his left for a positive position; the fish's
## whole body leans the same way, pivoting dramatically on the table.
func _apply_lean() -> void:
	var detach := _finished and _finish_elapsed >= DETACH_AFTER_PIN_SEC
	var lean_weight := 0.0 if detach else 1.0
	var angle := deg_to_rad(MAX_LEAN_DEG) * _shown_lean * lean_weight
	# Add micro-strain quiver right on the locked forearm during peak battle.
	var strain_jitter := 0.0
	if _match_live and not _finished and not _reduced():
		strain_jitter = deg_to_rad((1.4 if _pressing or _bursting else 0.5) + _tension * 3.2) * sin(_shake_phase * 1.23)
	if _forearm >= 0 and lean_weight > 0.0:
		var pose := _darto_skeleton.get_bone_pose_rotation(_forearm)
		_darto_skeleton.set_bone_pose_rotation(_forearm, pose * Quaternion(Vector3.FORWARD, -(angle + strain_jitter)))

	# The fish pivots dramatically around the table axis and lunges during bursts!
	var fish_tremor := Vector3.ZERO
	if _match_live and not _finished and not _reduced():
		var f_amp := (0.016 if _bursting else 0.005) + _tension * 0.012
		fish_tremor = Vector3(sin(_shake_phase * 1.37 + 1.0), 0.0, cos(_shake_phase * 1.19 + 0.4)) * f_amp
	var tilt := Basis(_across, -angle * 0.46)
	var fish_pos := _fish_base.origin - _across * _fish_lunge + fish_tremor
	_fish_anchor.transform = Transform3D(tilt * _fish_base.basis, fish_pos)


func _update_camera(dt: float) -> void:
	if not _match_live and not _finished:
		return
	var reduced := _reduced()
	if not reduced:
		var target_focus := _base_focus
		var target_zoom := 1.0
		var target_pitch := 0.0
		var target_yaw := 0.0
		var target_roll := 0.0
		if _finished:
			var winner_pos := _darto.global_position if _player_won else _fish_anchor.global_position
			target_focus = _grip_marker_pos.lerp(winner_pos + Vector3(0.0, 0.36, 0.0), 0.36)
			target_zoom = 0.35
			target_pitch = -17.5
			target_yaw = 14.0 if _player_won else -14.0
			target_roll = -3.8 if _player_won else 3.8
		else:
			# Swoop down from the tabletop overview into a dramatic close-up face-off!
			var intensity := clampf(_tension * 0.85 + (0.28 if _sudden_grip else 0.0), 0.0, 1.0)
			target_zoom = lerpf(0.49, 0.37, intensity)
			if _bursting:
				target_zoom = minf(target_zoom, 0.38)
			target_pitch = lerpf(-13.0, -17.0, intensity)
			target_yaw = _shown_lean * 13.0 + (-9.0 if _bursting else 0.0)
			target_roll = -_shown_lean * 4.2 + (2.5 if _bursting else 0.0)
			var lean_bias := _across * (-_shown_lean * 0.12)
			target_focus = _grip_marker_pos + Vector3(0.0, -0.04, 0.0) + lean_bias
		var speed := 9.0 if _finished else 5.2
		var t := minf(dt * speed, 1.0)
		_cam_focus = _cam_focus.lerp(target_focus, t)
		_cam_zoom = lerpf(_cam_zoom, target_zoom, t)
		_cam_pitch = lerpf(_cam_pitch, target_pitch, t)
		_cam_yaw = lerpf(_cam_yaw, target_yaw, t)
		_cam_roll = lerpf(_cam_roll, target_roll, t)

	# Crisp, tasteful camera shake gated by hud_shake and reduced_motion.
	var shake := Vector2.ZERO
	var shake_scale := _shake_scale()
	if shake_scale > 0.0:
		var steady := 0.0
		if _match_live and not _finished:
			if _bursting:
				steady = 0.022
			elif _sudden_grip or absf(_shown_lean) > 0.62:
				steady = 0.012 * _tension
		var amp := (steady + _cam_impulse * 0.72) * shake_scale
		if amp > 0.0005:
			var jx := sin(_shake_phase * 1.05) * 0.65 + sin(_shake_phase * 1.49 + 1.2) * 0.35
			var jy := cos(_shake_phase * 0.93 + 0.6) * 0.65 + sin(_shake_phase * 1.57 + 2.1) * 0.35
			shake = Vector2(jx, jy) * amp
	if not reduced:
		_camera.set_cinematic_frame(_cam_focus, _base_width, _cam_zoom, _cam_pitch, _cam_yaw, _cam_roll, shake)
	else:
		_camera.set_shake(shake)


# --- Grip & Cinematic VFX ---------------------------------------------------

## The locked hands: Darto's fist wrapped by a fish fin-cuff, riding on hand_r.
func _build_grip() -> void:
	var attachment := BoneAttachment3D.new()
	attachment.name = "Grip"
	_darto.get_node("Rig").add_child(attachment)
	attachment.set_use_external_skeleton(true)
	attachment.set_external_skeleton(NodePath("../Skeleton3D"))
	attachment.bone_name = "hand_r"
	var fist := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.048
	sphere.height = 0.096
	sphere.radial_segments = 12
	sphere.rings = 6
	fist.mesh = sphere
	fist.material_override = DioramaStyle.material(GRIP_SKIN, DioramaStyle.ROUGHNESS_ROUND)
	fist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fist.position = Vector3(0.0, -0.03, -0.006)
	attachment.add_child(fist)
	_grip = attachment
	_fist = fist

	# Fish fin-hand clasping around Darto's fist for a clear hand-vs-fin clash!
	var cuff := MeshInstance3D.new()
	cuff.name = "FinCuff"
	var cuff_mesh := SphereMesh.new()
	cuff_mesh.radius = 0.042
	cuff_mesh.height = 0.064
	cuff_mesh.radial_segments = 10
	cuff_mesh.rings = 6
	cuff.mesh = cuff_mesh
	cuff.material_override = DioramaStyle.material(Color.WHITE, DioramaStyle.ROUGHNESS_ROUND)
	cuff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cuff.position = Vector3(0.018, -0.032, 0.016)
	attachment.add_child(cuff)
	_fin_cuff = cuff

	# The fish's arm: a fin stretched from its shoulder to Darto's fist.
	_fin_arm = MeshInstance3D.new()
	_fin_arm.name = "FinArm"
	var tube := CylinderMesh.new()
	tube.top_radius = 0.028
	tube.bottom_radius = 0.044
	tube.height = 1.0
	tube.radial_segments = 10
	tube.rings = 1
	_fin_arm.mesh = tube
	_fin_arm.material_override = DioramaStyle.material(Color.WHITE, DioramaStyle.ROUGHNESS_ROUND)
	_fin_arm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_fin_arm)


func _build_cinematic_fx() -> void:
	_fx_root = Node3D.new()
	_fx_root.name = "ArmWrestleFx"
	add_child(_fx_root)

	# Overhead dramatic showdown spotlight above the wooden panco table
	# (skipped on phones/LOW to stay in the single-directional-light shader pass).
	if not DisplaySettings.runs_on_phone() and str(GameState.get_setting(&"quality_preset")) != "low":
		_spot_light = OmniLight3D.new()
		_spot_light.name = "ClashLight"
		_spot_light.position = _grip_marker_pos + Vector3(0.0, 1.35, 0.0)
		_spot_light.light_color = UiTokens.SUN_500
		_spot_light.light_energy = 0.25
		_spot_light.omni_range = 4.2
		_spot_light.shadow_enabled = false
		_fx_root.add_child(_spot_light)

	# Glowing clash core + pulsing energy halo right between the locked hands.
	_clash_core = MeshInstance3D.new()
	var core_sphere := SphereMesh.new()
	core_sphere.radius = 0.075
	core_sphere.height = 0.15
	core_sphere.radial_segments = 12
	core_sphere.rings = 6
	_clash_core.mesh = core_sphere
	_clash_core.material_override = _unshaded_fx_material(UiTokens.SUN_500, 0.55)
	_clash_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_clash_core.visible = false
	_fx_root.add_child(_clash_core)

	_clash_ring = MeshInstance3D.new()
	var halo := TorusMesh.new()
	halo.inner_radius = 0.095
	halo.outer_radius = 0.135
	halo.rings = 18
	halo.ring_segments = 8
	_clash_ring.mesh = halo
	_clash_ring.material_override = _unshaded_fx_material(UiTokens.SUN_500, 0.72)
	_clash_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_clash_ring.visible = false
	_fx_root.add_child(_clash_ring)

	# Glowing anime power aura rings around Darto (golden surge) & Fish (crimson burst)!
	var fighter_halo := TorusMesh.new()
	fighter_halo.inner_radius = 0.22
	fighter_halo.outer_radius = 0.30
	fighter_halo.rings = 20
	fighter_halo.ring_segments = 8
	_darto_aura = MeshInstance3D.new()
	_darto_aura.name = "DartoAura"
	_darto_aura.mesh = fighter_halo
	_darto_aura.material_override = _unshaded_fx_material(UiTokens.SUN_500, 0.0)
	_darto_aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_darto_aura.visible = false
	_fx_root.add_child(_darto_aura)

	_fish_aura = MeshInstance3D.new()
	_fish_aura.name = "FishAura"
	_fish_aura.mesh = fighter_halo
	_fish_aura.material_override = _unshaded_fx_material(UiTokens.RED_500, 0.0)
	_fish_aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fish_aura.visible = false
	_fx_root.add_child(_fish_aura)

	# Pool of 4 expanding anime shockwave rings for mashes, bursts, and pin slam!
	var wave_mesh := TorusMesh.new()
	wave_mesh.inner_radius = 0.16
	wave_mesh.outer_radius = 0.23
	wave_mesh.rings = 20
	wave_mesh.ring_segments = 8
	for index: int in 4:
		var ring := MeshInstance3D.new()
		ring.name = "WaveRing%d" % index
		ring.mesh = wave_mesh
		ring.material_override = _unshaded_fx_material(UiTokens.SUN_500, 0.0)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.visible = false
		_fx_root.add_child(ring)
		_wave_rings.append(ring)
		_wave_ages.append(WAVE_DURATION_SEC)
		_wave_max_scales.append(1.0)

	var p_scale := DisplaySettings.particle_scale()
	_spark_particles = _make_burst_particles("ClashSparks", maxi(6, roundi(14.0 * p_scale)), 0.34, 2.2, 3.8, 0.032, UiTokens.SUN_500, Vector3(0.0, -3.2, 0.0))
	_sweat_darto = _make_burst_particles("SweatDarto", maxi(4, roundi(6.0 * p_scale)), 0.44, 0.9, 1.75, 0.022, Color("8fd6ff"), Vector3(0.0, -5.2, 0.0))
	_sweat_fish = _make_burst_particles("SweatFish", maxi(4, roundi(6.0 * p_scale)), 0.44, 0.9, 1.75, 0.022, Color("8fd6ff"), Vector3(0.0, -5.2, 0.0))
	_dust_particles = _make_burst_particles("SlamDust", maxi(6, roundi(14.0 * p_scale)), 0.36, 0.9, 2.0, 0.042, Color(UiTokens.CREAM_100.r, UiTokens.CREAM_100.g, UiTokens.CREAM_100.b, 0.62), Vector3(0.0, 0.4, 0.0))
	var dust_curve := Curve.new()
	dust_curve.add_point(Vector2(0.0, 1.0))
	dust_curve.add_point(Vector2(0.6, 0.75))
	dust_curve.add_point(Vector2(1.0, 0.0))
	_dust_particles.scale_amount_curve = dust_curve
	_confetti_particles = _make_confetti_particles(maxi(12, roundi(30.0 * p_scale)))
	_warmup_particles()


func _warmup_particles() -> void:
	if DisplayServer.get_name() == "headless" or _reduced():
		return
	var list: Array[CPUParticles3D] = [_spark_particles, _confetti_particles]
	for p: CPUParticles3D in list:
		if p == null:
			continue
		p.global_position = _grip_marker_pos
		p.scale = Vector3(0.001, 0.001, 0.001)
		p.restart()
		p.emitting = true
	var tw := create_tween()
	tw.tween_interval(0.08)
	tw.tween_callback(func() -> void:
		for p: CPUParticles3D in list:
			if is_instance_valid(p) and p.scale.x < 0.01:
				p.emitting = false
				p.scale = Vector3.ONE)


func _make_burst_particles(node_name: String, amount: int, lifetime: float, min_vel: float, max_vel: float, radius: float, color: Color, gravity: Vector3) -> CPUParticles3D:
	var particles := CPUParticles3D.new()
	particles.name = node_name
	particles.one_shot = true
	particles.explosiveness = 0.92
	particles.emitting = false
	particles.amount = amount
	particles.lifetime = lifetime
	particles.spread = 180.0
	particles.direction = Vector3(0.0, 1.0, 0.0)
	particles.gravity = gravity
	particles.initial_velocity_min = min_vel
	particles.initial_velocity_max = max_vel
	particles.scale_amount_min = 0.55
	particles.scale_amount_max = 1.25
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 6
	mesh.rings = 3
	mesh.material = _unshaded_fx_material(color, color.a)
	particles.mesh = mesh
	_fx_root.add_child(particles)
	return particles


func _make_confetti_particles(amount: int = 30) -> CPUParticles3D:
	var particles := CPUParticles3D.new()
	particles.name = "VictoryConfetti"
	particles.one_shot = true
	particles.explosiveness = 0.88
	particles.emitting = false
	particles.amount = amount
	particles.lifetime = 1.35
	particles.direction = Vector3(0.0, 1.0, 0.0)
	particles.spread = 65.0
	particles.gravity = Vector3(0.0, -4.4, 0.0)
	particles.initial_velocity_min = 1.8
	particles.initial_velocity_max = 3.6
	particles.angular_velocity_min = -320.0
	particles.angular_velocity_max = 320.0
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var quad := BoxMesh.new()
	quad.size = Vector3(0.06, 0.06, 0.008)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	quad.material = mat
	particles.mesh = quad
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.2, 0.4, 0.6, 0.8, 1.0])
	ramp.colors = PackedColorArray(CONFETTI_COLORS)
	particles.color_initial_ramp = ramp
	_fx_root.add_child(particles)
	return particles


func _update_cinematic_fx(dt: float) -> void:
	var reduced := _reduced()
	var clash_pos := _clash_position()

	# Dramatic overhead spotlight intensifies with tension & shifts color on burst/finish!
	if _spot_light != null:
		var target_color := UiTokens.SUN_500
		var target_energy := 0.25
		if _finished:
			target_color = UiTokens.SUN_500 if _player_won else UiTokens.RED_500
			target_energy = 1.35 if _finish_elapsed < 0.35 else 0.85
		elif _bursting:
			target_color = UiTokens.RED_500
			target_energy = 1.15 + 0.35 * sin(_clock * 28.0)
		elif _burst_warning:
			target_color = UiTokens.TERRACOTTA_500
			target_energy = 0.75 + 0.25 * sin(_clock * 20.0)
		elif _sudden_grip:
			target_color = UiTokens.CREAM_50
			target_energy = 1.1 + 0.3 * sin(_clock * 22.0)
		elif _match_live:
			target_color = UiTokens.SUN_500.lerp(UiTokens.TERRACOTTA_500, clampf(-_shown_lean, 0.0, 1.0))
			target_energy = 0.3 + _tension * 0.75
		_spot_light.light_color = _spot_light.light_color.lerp(target_color, minf(dt * 10.0, 1.0))
		_spot_light.light_energy = lerpf(_spot_light.light_energy, target_energy, minf(dt * 10.0, 1.0))

	# Pulsing clash aura right at the locked hands.
	var show_clash := not reduced and _match_live and not _finished and (_tension > 0.14 or _pressing or _bursting or _burst_warning)
	if _clash_core != null and _clash_ring != null:
		_clash_core.visible = show_clash
		_clash_ring.visible = show_clash
		if show_clash:
			var aura_color := UiTokens.SUN_500
			if _bursting:
				aura_color = UiTokens.RED_500
			elif _burst_warning:
				aura_color = UiTokens.TERRACOTTA_500
			elif _sudden_grip:
				aura_color = UiTokens.CREAM_50
			var pulse := 0.5 + 0.5 * sin(_clock * (34.0 if _bursting else 20.0))
			var scale_factor := lerpf(0.65, 1.65, _tension) * (1.0 + 0.22 * pulse)
			_clash_core.global_position = clash_pos
			_clash_core.scale = Vector3.ONE * scale_factor
			var core_mat := _clash_core.material_override as StandardMaterial3D
			core_mat.albedo_color = Color(aura_color.r, aura_color.g, aura_color.b, clampf(0.24 + _tension * 0.36, 0.0, 0.65))

			_clash_ring.global_position = clash_pos
			_clash_ring.rotation = Vector3(_clock * 3.8, _clock * 5.2, _clock * 2.7)
			_clash_ring.scale = Vector3.ONE * (scale_factor * 1.15)
			var ring_mat := _clash_ring.material_override as StandardMaterial3D
			ring_mat.albedo_color = Color(aura_color.r, aura_color.g, aura_color.b, clampf(0.32 + _tension * 0.45, 0.0, 0.8))

	# Fighter power aura rings rising around Darto (golden surge) & Fish (crimson burst).
	if _darto_aura != null:
		var darto_power := 0.0 if reduced else (1.0 if (_finished and _player_won) else clampf(_push_heat * 0.85 + maxf(_shown_lean, 0.0) * 0.5, 0.0, 1.0))
		_darto_aura.visible = darto_power > 0.22 and (_match_live or (_finished and _player_won))
		if _darto_aura.visible:
			var rise := fmod(_clock * 1.9, 1.0)
			_darto_aura.global_position = _darto.global_position + Vector3(0.0, 0.12 + rise * 0.58, 0.0)
			_darto_aura.rotation = Vector3(PI * 0.5, _clock * 2.4, 0.0)
			_darto_aura.scale = Vector3.ONE * lerpf(0.85, 1.38, rise)
			var d_mat := _darto_aura.material_override as StandardMaterial3D
			d_mat.albedo_color = Color(UiTokens.SUN_500.r, UiTokens.SUN_500.g, UiTokens.SUN_500.b, (1.0 - rise) * 0.65 * darto_power)

	if _fish_aura != null:
		var fish_power := 0.0 if reduced else (1.0 if (_finished and not _player_won) else (1.0 if _bursting else (0.55 if _burst_warning else clampf(maxf(-_shown_lean, 0.0) * 0.7, 0.0, 1.0))))
		_fish_aura.visible = fish_power > 0.22 and (_match_live or (_finished and not _player_won))
		if _fish_aura.visible:
			var rise_f := fmod(_clock * (2.6 if _bursting else 1.7), 1.0)
			_fish_aura.global_position = _fish_anchor.global_position + Vector3(0.0, 0.1 + rise_f * 0.55, 0.0)
			_fish_aura.rotation = Vector3(PI * 0.5, -_clock * 3.1, 0.0)
			_fish_aura.scale = Vector3.ONE * lerpf(0.85, 1.48 if _bursting else 1.3, rise_f)
			var f_col := UiTokens.RED_500 if (_bursting or _finished) else UiTokens.TERRACOTTA_500
			var f_mat := _fish_aura.material_override as StandardMaterial3D
			f_mat.albedo_color = Color(f_col.r, f_col.g, f_col.b, (1.0 - rise_f) * 0.72 * fish_power)

	# Update expanding shockwave rings.
	for index: int in _wave_rings.size():
		if _wave_ages[index] >= WAVE_DURATION_SEC:
			continue
		_wave_ages[index] += dt
		var progress := clampf(_wave_ages[index] / WAVE_DURATION_SEC, 0.0, 1.0)
		var ring := _wave_rings[index]
		ring.scale = Vector3.ONE * lerpf(0.28, _wave_max_scales[index], ease(progress, 0.35))
		var mat := ring.material_override as StandardMaterial3D
		mat.albedo_color.a = (1.0 - progress) * 0.82
		ring.visible = progress < 1.0

	if reduced or not _match_live or _finished:
		return

	# Periodic sparks while fish is bursting or Sudden Grip is roaring!
	if _bursting or _sudden_grip:
		_burst_spark_cd -= dt
		if _burst_spark_cd <= 0.0:
			_burst_spark_cd = 0.14 if _bursting else 0.22
			_emit_sparks(clash_pos, UiTokens.RED_500 if _bursting else UiTokens.SUN_500, 7)

	# Flying anime sweat drops from Darto when low stamina, bursting, or losing!
	if _stamina_ratio < 0.45 or _bursting or _shown_lean < -0.25:
		_sweat_darto_cd -= dt
		if _sweat_darto_cd <= 0.0:
			_sweat_darto_cd = lerpf(0.55, 0.22, _tension)
			_emit_sweat(_sweat_darto, _darto.global_position + Vector3(0.0, 0.68, 0.0), 4)

	# Flying anime sweat drops from the fish when Darto is overpowering it!
	if _shown_lean > 0.22 or _push_heat > 0.55:
		_sweat_fish_cd -= dt
		if _sweat_fish_cd <= 0.0:
			_sweat_fish_cd = lerpf(0.55, 0.22, clampf(_shown_lean, 0.0, 1.0))
			_emit_sweat(_sweat_fish, _fish_anchor.global_position + Vector3(0.0, 0.52, 0.0), 4)


func _spawn_wave(where: Vector3, color: Color, max_scale: float) -> void:
	var ring := _wave_rings[_next_wave]
	ring.global_position = where
	ring.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	ring.scale = Vector3.ONE * 0.28
	var mat := ring.material_override as StandardMaterial3D
	mat.albedo_color = Color(color.r, color.g, color.b, 0.85)
	ring.visible = true
	_wave_ages[_next_wave] = 0.0
	_wave_max_scales[_next_wave] = max_scale
	_next_wave = (_next_wave + 1) % _wave_rings.size()


func _emit_sparks(where: Vector3, color: Color, _count: int) -> void:
	if _spark_particles == null:
		return
	# Keep buffer `.amount` constant to avoid MultiMesh GPU reallocation on mash.
	_spark_particles.scale = Vector3.ONE
	_spark_particles.global_position = where
	var mesh := _spark_particles.mesh as PrimitiveMesh
	if mesh != null and mesh.material is StandardMaterial3D:
		(mesh.material as StandardMaterial3D).albedo_color = color
	_spark_particles.restart()
	_spark_particles.emitting = true


func _emit_sweat(emitter: CPUParticles3D, where: Vector3, _count: int) -> void:
	if emitter == null:
		return
	emitter.scale = Vector3.ONE
	emitter.global_position = where
	emitter.restart()
	emitter.emitting = true


func _emit_dust(where: Vector3) -> void:
	if _dust_particles == null:
		return
	_dust_particles.scale = Vector3.ONE
	_dust_particles.global_position = where
	_dust_particles.restart()
	_dust_particles.emitting = true


func _emit_confetti(where: Vector3) -> void:
	if _confetti_particles == null:
		return
	_confetti_particles.scale = Vector3.ONE
	_confetti_particles.global_position = where
	_confetti_particles.restart()
	_confetti_particles.emitting = true


func _clash_position() -> Vector3:
	if _fist != null and _fist.is_inside_tree() and _fist.visible:
		return _fist.global_position
	return _grip_marker_pos


func _stretch_fin_arm() -> void:
	if _finished and _finish_elapsed >= DETACH_AFTER_PIN_SEC:
		_fin_arm.visible = false
		if _fist != null:
			_fist.visible = false
		if _fin_cuff != null:
			_fin_cuff.visible = false
		return
	if _fish_skeleton == null or _fish_fin < 0:
		_fin_arm.visible = false
		return
	var from := (_fish_skeleton.global_transform * _fish_skeleton.get_bone_global_pose(_fish_fin)).origin
	var to := _fist.global_position
	var span := to - from
	if span.length() < 0.01:
		return
	_fin_arm.visible = true
	var up := span.normalized()
	var side := up.cross(Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	# Stretch along the fin's own axis only (Basis.scaled() would scale the
	# world axes instead).
	var basis := Basis(side, up * span.length(), side.cross(up))
	_fin_arm.global_transform = Transform3D(basis, from + span * 0.5)


func _unshaded_fx_material(color: Color, alpha: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(color.r, color.g, color.b, alpha)
	return mat


func _reduced() -> bool:
	return bool(GameState.get_setting(&"reduced_motion"))


func _shake_scale() -> float:
	if _reduced():
		return 0.0
	match str(GameState.get_setting(&"hud_shake")):
		"off":
			return 0.0
		"reduced":
			return ReelHud.REDUCED_SHAKE_FACTOR
	return 1.0


## The fin colour of each species, matching fish_builder.gd's profiles.
func _fin_color(fish_id: StringName) -> Color:
	var colors := {
		&"catfish_bruiser": Color("545b4a"), &"tilapia_gym_rat": Color("6f838b"),
		&"gourami_shady": Color("8b6f69"), &"carp_golden": Color("e07f3c"),
		&"snakehead_sergeant": Color("4f5741"), &"arowana_don": Color("7d332e"),
		&"baung_satpam": Color("c2654a"), &"tawes_gosip": Color("d9a45c"),
		&"belut_licin": Color("4d4b34"), &"hampala_pembalap": Color("d8553f"),
		&"belida_pendekar": Color("77736a"), &"red_devil_palak": Color("c4473d"),
		&"patin_stempel": Color("7d888d"), &"jelawat_influencer": Color("e2794e"),
		&"betutu_mager": Color("6a5a40"), &"toman_jenderal": Color("3e4630"),
		&"bandeng_tanpa_duri": Color("8aa0aa"), &"buntal_pemarah": Color("b89f55"),
		&"glodok_pelari": Color("6e6048"), &"kakap_sosialita": Color("c24c3e"),
		&"sembilang_tua": Color("4d4639"), &"tongkol_ojol": Color("4e6a83"),
		&"layur_penyair": Color("b8c4ca"), &"barakuda_rentenir": Color("59666c"),
		&"kerapu_juragan": Color("8a4a36"), &"layaran_kapten": Color("3d6aa0"),
	}
	return colors.get(fish_id, Color("5a5046"))
