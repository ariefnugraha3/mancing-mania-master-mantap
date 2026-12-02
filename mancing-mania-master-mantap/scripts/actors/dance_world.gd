class_name DanceWorld
extends Node3D
## The stage (GDD 57, 168.9, 172.4, 172.6, 185.18): Darto and the fish dance
## side by side. Animation follows the judgments; it is never the timing
## source (GDD 172.4).

## HUD bars of the portrait screen: top in canvas points, bottom as a share
## of the screen height (the bottom sheet scales with it).
const HUD_INSETS := Vector2(64.0, 0.56)
const BLEND_SEC := 0.05
const IDLE_BPM := 120.0
const HIGH_COMBO := 10
const CONFETTI_COLORS: Array[Color] = [
	UiTokens.SUN_500, UiTokens.TERRACOTTA_500, UiTokens.LAKE_500,
	UiTokens.GRASS_500, DioramaStyle.STRAWBERRY, UiTokens.CREAM_50,
]

@onready var _set: Node3D = $DanceSet
@onready var _darto: Node3D = $DartoDancer
@onready var _fish_anchor: Node3D = $FishDancer
@onready var _camera: DioramaCamera = $DanceCamera

var _darto_player: AnimationPlayer
var _darto_rig: Node3D
var _fish_player: AnimationPlayer
var _fish: Node3D
var _darto_base: Transform3D
var _fish_base: Transform3D
var _right: Vector3 = Vector3.RIGHT
var _platform: Node3D
var _platform_base_scale: Vector3 = Vector3.ONE
var _string_lights: Array[Node3D] = []
var _light_base_rots: Array[Vector3] = []
var _stage_lamps: Array[OmniLight3D] = []
var _fx_root: Node3D
var _spark_pool: Array[CPUParticles3D] = []
var _confetti_pool: Array[CPUParticles3D] = []
var _next_spark: int = 0
var _next_confetti: int = 0
var _particle_scale: float = 1.0
var _tempo: float = 1.0
var _finished: bool = false
var _high_combo: bool = false
var _combo: int = 0
var _beat_phase: float = 0.0
var _song_time: float = 0.0
var _last_beat: int = -1
var _darto_hop: float = 0.0
var _darto_step: float = 0.0
var _darto_spin: float = 0.0
var _darto_wobble: float = 0.0
var _fish_hop: float = 0.0
var _fish_wobble: float = 0.0
var _darto_hop_tween: Tween
var _darto_spin_tween: Tween
var _fish_hop_tween: Tween
var _finish_timer: float = 0.0
var _winner_is_player: bool = false


func _ready() -> void:
	var markers := _set.get_node("Markers")
	_darto_base = (markers.get_node("DartoSpot") as Node3D).transform
	_fish_base = (markers.get_node("FishSpot") as Node3D).transform
	_darto.transform = _darto_base
	_fish_anchor.transform = _fish_base
	_right = DioramaStyle.screen_right()
	_darto_rig = _darto.get_node("Rig") as Node3D
	_darto_player = _darto.get_node("Rig/AnimationPlayer")
	_darto_player.animation_finished.connect(_on_darto_finished)
	_darto_player.play(&"dance_idle_bounce")

	_platform = _set.get_node_or_null("Props/Platform") as Node3D
	if _platform != null:
		_platform_base_scale = _platform.scale
	for light_name: String in ["Props/StringLight", "Props/StringLightSide"]:
		var node := _set.get_node_or_null(light_name) as Node3D
		if node != null:
			_string_lights.append(node)
			_light_base_rots.append(node.rotation)

	_fx_root = Node3D.new()
	_fx_root.name = "DanceFx"
	add_child(_fx_root)
	_build_stage_lamps()
	_build_particle_pools()

	_camera.set_hud_insets(HUD_INSETS)
	_camera.frame_marker(markers.get_node("CameraFocus") as Node3D)


func _process(delta: float) -> void:
	var dt := minf(delta, 0.1)
	if _reduced():
		return
	var right := _right
	var fever := 1.45 if _high_combo else 1.0
	var pulse := pow(maxf(0.0, 1.0 - _beat_phase), 2.2)

	# Stage thumps gently with every kick drum beat.
	if _platform != null:
		var thump := 0.035 * fever * pulse
		_platform.scale = Vector3(
			_platform_base_scale.x * (1.0 + thump * 0.4),
			_platform_base_scale.y * (1.0 - thump),
			_platform_base_scale.z * (1.0 + thump * 0.4))

	# String lights sway and bounce to the koplo beat.
	for index: int in _string_lights.size():
		var sway := sin(_song_time * PI * _tempo * 2.0 + float(index) * 1.4) * (0.045 if _high_combo else 0.025)
		_string_lights[index].rotation = _light_base_rots[index] + Vector3(0.0, 0.0, sway)

	# Warm cozy party lamps pulse on the beat and brighten during combo fever.
	for index: int in _stage_lamps.size():
		var wave := 0.5 + 0.5 * sin(_song_time * TAU * _tempo + float(index) * PI)
		var base_energy := 0.75 if _high_combo else 0.35
		_stage_lamps[index].light_energy = base_energy + (0.55 if _high_combo else 0.25) * (pulse * 0.65 + wave * 0.35)

	# Both dancers groove side-to-side across the stage on top of their skeletal moves.
	_darto_step = lerpf(_darto_step, 0.0, minf(1.0, dt * 8.0))
	_darto_wobble = lerpf(_darto_wobble, 0.0, minf(1.0, dt * 10.0))
	_fish_wobble = lerpf(_fish_wobble, 0.0, minf(1.0, dt * 10.0))
	var groove := sin(_song_time * PI * _tempo * 2.0) * (0.095 if _high_combo else 0.045)
	var darto_bob := absf(sin(_song_time * PI * _tempo * 2.0)) * (0.035 if _high_combo else 0.015)
	var darto_pos := _darto_base.origin + right * (groove + _darto_step + _darto_wobble) + Vector3(0.0, _darto_hop + darto_bob, 0.0)
	_darto.transform = Transform3D(_darto_base.basis.rotated(Vector3.UP, _darto_spin), darto_pos)

	var fish_groove := sin(_song_time * PI * _tempo * 2.0 + PI) * 0.055
	var fish_bob := absf(sin(_song_time * PI * _tempo * 2.0 + PI * 0.5)) * 0.025
	var fish_pos := _fish_base.origin + right * (fish_groove + _fish_wobble) + Vector3(0.0, _fish_hop + fish_bob, 0.0)
	_fish_anchor.transform = Transform3D(_fish_base.basis, fish_pos)

	if _finished:
		_finish_timer -= dt
		if _finish_timer <= 0.0:
			_finish_timer = 0.32
			var winner_pos := _darto.global_position if _winner_is_player else _fish_anchor.global_position
			_burst_confetti(winner_pos + Vector3(0.0, 0.85, 0.0), 12)


func setup(fish_id: StringName, bpm: float) -> void:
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
	_fish_player.animation_finished.connect(_on_fish_finished)
	# The idle loops are two beats at 120 BPM; play them in time with the song.
	_tempo = bpm / IDLE_BPM
	reset()


func reset() -> void:
	_finished = false
	_high_combo = false
	_combo = 0
	_beat_phase = 0.0
	_song_time = 0.0
	_last_beat = -1
	_darto_hop = 0.0
	_darto_step = 0.0
	_darto_spin = 0.0
	_darto_wobble = 0.0
	_fish_hop = 0.0
	_fish_wobble = 0.0
	_darto.transform = _darto_base
	_fish_anchor.transform = _fish_base
	if _platform != null:
		_platform.scale = _platform_base_scale
	_darto_player.play(&"dance_idle_bounce", BLEND_SEC, _tempo)
	if _fish_player != null:
		_fish_player.play(&"dance_idle", BLEND_SEC, _tempo)


## Advances beat-synced stage bounce, lamps and groove from the song clock.
func set_song_time(song_time: float, beat_sec: float) -> void:
	_song_time = maxf(0.0, song_time)
	if beat_sec <= 0.001:
		return
	var beats := _song_time / beat_sec
	_beat_phase = fposmod(beats, 1.0)
	var beat_index := int(floor(beats))
	if beat_index > _last_beat:
		_last_beat = beat_index
		if _high_combo and not _finished and not _reduced() and beat_index % 2 == 0:
			_burst_confetti(_darto.global_position + Vector3(0.0, 0.9, 0.0), 6)


func show_player_note(judgment: StringName, lane: int, combo: int) -> void:
	if _finished:
		return
	var was_high := _high_combo
	_combo = combo
	_high_combo = combo >= HIGH_COMBO
	var rig := _darto_rig
	if judgment == DanceController.MISS:
		_darto_player.play(&"dance_miss", BLEND_SEC)
		if not _reduced():
			DioramaMotion.squash(rig, 0.16)
			_darto_wobble = 0.075 if lane >= 2 else -0.075
		return

	_darto_player.play(StringName("dance_hit_lane_%d" % (lane + 1)), BLEND_SEC, maxf(1.0, _tempo))
	if _reduced():
		return
	var lane_shift: Array[float] = [-0.11, -0.05, 0.05, 0.11]
	_darto_step = lane_shift[clampi(lane, 0, 3)]
	var accent := NoteField.LANE_COLORS[clampi(lane, 0, NoteField.LANE_COLORS.size() - 1)]
	match judgment:
		DanceController.PERFECT:
			DioramaMotion.stretch(rig, 0.22)
			_hop_darto(0.15, 0.24)
			_burst_sparks(_darto.global_position + Vector3(0.0, 0.72, 0.0), accent, 10)
			if combo > 0 and combo % 5 == 0:
				_spin_darto(1.0 if lane >= 2 else -1.0)
				_burst_confetti(_darto.global_position + Vector3(0.0, 0.9, 0.0), 14)
		DanceController.GREAT:
			DioramaMotion.stretch(rig, 0.16)
			_hop_darto(0.10, 0.22)
			_burst_sparks(_darto.global_position + Vector3(0.0, 0.65, 0.0), accent, 6)
		_:
			DioramaMotion.stretch(rig, 0.11)
			_hop_darto(0.06, 0.18)
	if _high_combo and not was_high:
		# Entering fever mode pops a celebratory burst over Darto!
		_spin_darto(1.0)
		_burst_confetti(_darto.global_position + Vector3(0.0, 0.95, 0.0), 18)


func show_fish_note(judgment: StringName) -> void:
	if _finished or _fish_player == null:
		return
	_fish_player.play(StringName("dance_%s" % judgment), BLEND_SEC, maxf(1.0, _tempo))
	if _reduced() or _fish == null:
		return
	match judgment:
		DanceController.PERFECT:
			DioramaMotion.stretch(_fish, 0.20)
			_hop_fish(0.14, 0.26)
			_burst_sparks(_fish_anchor.global_position + Vector3(0.0, 0.75, 0.0), UiTokens.TERRACOTTA_500, 9)
		DanceController.GREAT:
			DioramaMotion.stretch(_fish, 0.14)
			_hop_fish(0.08, 0.22)
			_burst_sparks(_fish_anchor.global_position + Vector3(0.0, 0.65, 0.0), UiTokens.SUN_500, 5)
		DanceController.GOOD:
			DioramaMotion.stretch(_fish, 0.09)
			_hop_fish(0.04, 0.18)
		DanceController.MISS:
			DioramaMotion.squash(_fish, 0.16)
			_fish_wobble = 0.07


func show_encore() -> void:
	if _reduced():
		return
	_hop_darto(0.18, 0.3)
	_hop_fish(0.18, 0.3)
	_spin_darto(1.0)
	_burst_confetti(_darto.global_position + Vector3(0.0, 0.95, 0.0), 16)
	_burst_confetti(_fish_anchor.global_position + Vector3(0.0, 0.95, 0.0), 16)


func show_finish(player_won: bool) -> void:
	_finished = true
	_winner_is_player = player_won
	_finish_timer = 0.0
	_darto_player.play(&"dance_win" if player_won else &"dance_lose", BLEND_SEC * 2.0)
	_fish_player.play(&"dance_lose" if player_won else &"dance_win", BLEND_SEC * 2.0)
	var winner := (_darto.get_node("Rig") as Node3D) if player_won else _fish
	DioramaMotion.stretch(winner, 0.22)
	if not _reduced():
		if player_won:
			_hop_darto(0.20, 0.34)
			_spin_darto(1.0)
			_burst_confetti(_darto.global_position + Vector3(0.0, 0.95, 0.0), 22)
		else:
			_hop_fish(0.20, 0.34)
			_burst_confetti(_fish_anchor.global_position + Vector3(0.0, 0.95, 0.0), 22)


func get_darto_clip() -> StringName:
	return StringName(_darto_player.current_animation)


func get_fish_clip() -> StringName:
	return StringName(_fish_player.current_animation) if _fish_player != null else &""


func _on_darto_finished(_clip: StringName) -> void:
	if not _finished:
		_darto_player.play(&"dance_combo_high" if _high_combo else &"dance_idle_bounce", BLEND_SEC, _tempo)


func _on_fish_finished(_clip: StringName) -> void:
	if not _finished:
		_fish_player.play(&"dance_idle", BLEND_SEC, _tempo)


# --- Stage energy & matte party effects -------------------------------------

func _build_stage_lamps() -> void:
	# Extra dynamic OmniLights trigger multi-light shaders and heavy fill-rate on
	# low-spec mobile GPUs; keep the single directional sun pass on phones/LOW.
	if DisplaySettings.runs_on_phone() or str(GameState.get_setting(&"quality_preset")) == "low":
		return
	var colors: Array[Color] = [DioramaStyle.LAMP_WARM, DioramaStyle.STRAWBERRY]
	var spots: Array[Vector3] = [_darto_base.origin + Vector3(0.0, 1.35, 0.2), _fish_base.origin + Vector3(0.0, 1.35, 0.2)]
	for index: int in 2:
		var lamp := OmniLight3D.new()
		lamp.name = "PartyLamp%d" % index
		lamp.light_color = colors[index]
		lamp.light_energy = 0.35
		lamp.omni_range = 3.6
		lamp.shadow_enabled = false
		lamp.position = spots[index]
		_fx_root.add_child(lamp)
		_stage_lamps.append(lamp)


## Pre-allocates reusable spark and confetti emitters so hitting notes never
## allocates meshes/materials or compiles shaders mid-song on low-spec phones.
func _build_particle_pools() -> void:
	var preset := str(GameState.get_setting(&"quality_preset"))
	_particle_scale = 0.5 if preset == "low" else (0.75 if DisplaySettings.runs_on_phone() else 1.0)
	var spark_mesh := SphereMesh.new()
	spark_mesh.radius = 0.022
	spark_mesh.height = 0.044
	spark_mesh.radial_segments = 6
	spark_mesh.rings = 3
	var spark_mat := DioramaStyle.unshaded_transparent(Color.WHITE, true)
	var spark_amount := maxi(5, roundi(8.0 * _particle_scale))
	for index: int in 2:
		var p := CPUParticles3D.new()
		p.name = "SparkPool%d" % index
		p.mesh = spark_mesh
		p.material_override = spark_mat
		p.amount = spark_amount
		p.one_shot = true
		p.emitting = false
		p.explosiveness = 0.94
		p.lifetime = 0.48
		p.direction = Vector3.UP
		p.spread = 65.0
		p.initial_velocity_min = 1.2
		p.initial_velocity_max = 2.4
		p.gravity = Vector3(0.0, -5.8, 0.0)
		p.scale_amount_min = 0.6
		p.scale_amount_max = 1.35
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.position = Vector3(0.0, -100.0, 0.0)
		_fx_root.add_child(p)
		_spark_pool.append(p)

	var confetti_mesh := BoxMesh.new()
	confetti_mesh.size = Vector3(0.042, 0.026, 0.008)
	var confetti_mat := DioramaStyle.unshaded_transparent(Color.WHITE, true)
	var ramp := Gradient.new()
	var stops := PackedFloat32Array()
	var colors := PackedColorArray()
	for index: int in CONFETTI_COLORS.size():
		stops.append(float(index) / float(maxi(1, CONFETTI_COLORS.size() - 1)))
		colors.append(CONFETTI_COLORS[index])
	ramp.offsets = stops
	ramp.colors = colors
	var confetti_amount := maxi(6, roundi(14.0 * _particle_scale))
	for index: int in 2:
		var c := CPUParticles3D.new()
		c.name = "ConfettiPool%d" % index
		c.mesh = confetti_mesh
		c.material_override = confetti_mat
		c.color_initial_ramp = ramp
		c.amount = confetti_amount
		c.one_shot = true
		c.emitting = false
		c.explosiveness = 0.9
		c.lifetime = 0.95
		c.direction = Vector3.UP
		c.spread = 75.0
		c.initial_velocity_min = 1.5
		c.initial_velocity_max = 3.1
		c.gravity = Vector3(0.0, -4.4, 0.0)
		c.angular_velocity_min = -260.0
		c.angular_velocity_max = 260.0
		c.scale_amount_min = 0.75
		c.scale_amount_max = 1.35
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		c.position = Vector3(0.0, -100.0, 0.0)
		_fx_root.add_child(c)
		_confetti_pool.append(c)


## Emits microscopic in-frustum bursts during PHASE_PREPARING so OpenGL ES 3 on
## mobile GPUs compiles and links both particle shaders before note 1 arrives.
## (Particles parked at y = -100 were frustum-culled and never compiled early!)
func begin_warmup() -> void:
	if DisplayServer.get_name() == "headless" or _reduced():
		return
	var in_view := _darto_base.origin + Vector3(0.0, 0.45, 0.0)
	for pool: Array[CPUParticles3D] in [_spark_pool, _confetti_pool]:
		if pool.is_empty():
			continue
		var p: CPUParticles3D = pool[0]
		p.position = in_view
		p.scale = Vector3(0.001, 0.001, 0.001)
		p.restart()
		p.emitting = true


## Clears warmup particles and restores full scale before the song starts.
func end_warmup() -> void:
	for pool: Array[CPUParticles3D] in [_spark_pool, _confetti_pool]:
		for p: CPUParticles3D in pool:
			p.emitting = false
			p.scale = Vector3.ONE
			p.position = Vector3(0.0, -100.0, 0.0)


func _hop_darto(height: float, duration: float) -> void:
	if _darto_hop_tween != null and _darto_hop_tween.is_valid():
		_darto_hop_tween.kill()
	_darto_hop_tween = create_tween()
	_darto_hop_tween.tween_property(self, "_darto_hop", height, duration * 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_darto_hop_tween.tween_property(self, "_darto_hop", 0.0, duration * 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


func _hop_fish(height: float, duration: float) -> void:
	if _fish_hop_tween != null and _fish_hop_tween.is_valid():
		_fish_hop_tween.kill()
	_fish_hop_tween = create_tween()
	_fish_hop_tween.tween_property(self, "_fish_hop", height, duration * 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_fish_hop_tween.tween_property(self, "_fish_hop", 0.0, duration * 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


func _spin_darto(direction: float) -> void:
	if _darto_spin_tween != null and _darto_spin_tween.is_valid():
		_darto_spin_tween.kill()
	_darto_spin = 0.0
	_darto_spin_tween = create_tween()
	_darto_spin_tween.tween_property(self, "_darto_spin", TAU * direction, 0.34).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_darto_spin_tween.tween_callback(func() -> void: _darto_spin = 0.0)


func _burst_sparks(at: Vector3, color: Color, _amount: int) -> void:
	if _spark_pool.is_empty():
		return
	var particles := _spark_pool[_next_spark]
	_next_spark = (_next_spark + 1) % _spark_pool.size()
	# Never mutate `particles.amount` mid-song: changing it destroys and
	# reallocates the MultiMesh GPU buffer on the hit frame.
	particles.scale = Vector3.ONE
	particles.color = Color(color, 0.92)
	particles.global_position = at
	particles.restart()
	particles.emitting = true


func _burst_confetti(at: Vector3, _amount: int) -> void:
	if _confetti_pool.is_empty():
		return
	var particles := _confetti_pool[_next_confetti]
	_next_confetti = (_next_confetti + 1) % _confetti_pool.size()
	particles.scale = Vector3.ONE
	particles.global_position = at
	particles.restart()
	particles.emitting = true


static func _reduced() -> bool:
	return bool(GameState.get_setting(&"reduced_motion"))
