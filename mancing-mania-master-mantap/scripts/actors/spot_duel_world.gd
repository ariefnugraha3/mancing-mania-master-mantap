class_name SpotDuelWorld
extends Node3D
## Shared staging of the four spot duels (revision 6.7): the arena set, Darto
## and the fish on their marks, and the fixed diorama camera. Each duel's
## world adds its own moving pieces (the rope, the tops, the climbers).
##
## The world only shows what the duel's controller decided; it has no rules.

const BLEND_SEC := 0.08
const _RING_POOL_SIZE := 4
const _BURST_POOL_SIZE := 3
const _SWEAT_POOL_SIZE := 8

## Shared immutable FX resources reused across every duel & story scene so
## mid-gameplay hits never allocate PrimitiveMeshes, Materials, Curves, or
## Gradients or stall GLES3 compiling shaders.
static var _fx_ring_mesh: TorusMesh
static var _fx_burst_mesh: SphereMesh
static var _fx_burst_mat: StandardMaterial3D
static var _fx_burst_curve: Curve
static var _fx_confetti_mesh: BoxMesh
static var _fx_confetti_mat: StandardMaterial3D
static var _fx_confetti_ramp: Gradient
static var _fx_confetti_curve: Curve
static var _fx_sweat_mesh: SphereMesh
static var _fx_star_mesh: SphereMesh
static var _fx_star_mat: StandardMaterial3D

@onready var _set: Node3D = $ArenaSet
@onready var _darto: Node3D = $DartoPose
@onready var _fish_anchor: Node3D = $FishPose
@onready var _camera: DioramaCamera = $DuelCamera

var _markers: Node3D
var _darto_rig: Node3D
var _darto_player: AnimationPlayer
var _fish: Node3D
var _fish_player: AnimationPlayer
var _darto_base: Transform3D
var _fish_base: Transform3D
var _fx_root: Node3D

## Shared hit-stop and VFX clock across all four spot duels (camera stays fixed).
var _hit_stop_left: float = 0.0
var _cinematic_clock: float = 0.0


func _ready() -> void:
	_markers = _set.get_node("Markers")
	_darto.transform = marker("DartoSpot").transform
	_fish_anchor.transform = marker("FishSpot").transform
	_darto_base = _darto.transform
	_fish_base = _fish_anchor.transform
	_darto_rig = _darto.get_node("Rig")
	_darto_player = _darto_rig.get_node("AnimationPlayer")
	_darto_player.play(_darto_idle())
	_camera.set_hud_insets(_hud_insets())
	_camera.frame_marker(marker("CameraFocus"))
	_fx_root = Node3D.new()
	_fx_root.name = "DuelFX"
	add_child(_fx_root)
	_build()
	warmup_fx_on(_fx_root, (_darto_base.origin + _fish_base.origin) * 0.5 + Vector3.UP * 0.4)


func _process(delta: float) -> void:
	_step_cinematics(delta)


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
	_fish_player.play(_fish_idle())
	_after_setup()


func marker(marker_name: String) -> Node3D:
	return _markers.get_node(marker_name) as Node3D


func has_marker(marker_name: String) -> bool:
	return _markers.has_node(marker_name)


func play_darto(clip: StringName, blend: float = BLEND_SEC) -> void:
	if _darto_player.has_animation(clip):
		_darto_player.play(clip, blend)


func play_fish(clip: StringName, blend: float = BLEND_SEC) -> void:
	if _fish_player != null and _fish_player.has_animation(clip):
		_fish_player.play(clip, blend)


## After a clip ends, go back to the idle loop.
func queue_idle() -> void:
	if _darto_player.has_animation(_darto_idle()):
		_darto_player.queue(_darto_idle())
	if _fish_player != null and _fish_player.has_animation(_fish_idle()):
		_fish_player.queue(_fish_idle())


func show_end(player_won: bool) -> void:
	if player_won:
		play_darto(&"dance_win")
		play_fish(_fish_lose())
		DioramaMotion.stretch(_darto_rig, 0.1)
	else:
		play_darto(&"dance_lose")
		play_fish(_fish_win())
		if _fish != null:
			DioramaMotion.stretch(_fish, 0.1)


func get_darto_clip() -> StringName:
	return StringName(_darto_player.current_animation)


func get_fish_clip() -> StringName:
	return StringName(_fish_player.current_animation) if _fish_player != null else &""


# --- Shared hit-stop & VFX helpers (camera never shakes or changes angle) ---

func trigger_hit_stop(seconds: float) -> void:
	if DioramaMotion.is_reduced():
		return
	_hit_stop_left = maxf(_hit_stop_left, seconds)
	if _darto_player != null:
		_darto_player.speed_scale = 0.08
	if _fish_player != null:
		_fish_player.speed_scale = 0.08


func _step_cinematics(delta: float) -> void:
	var dt := minf(delta, 0.1)
	_cinematic_clock += dt
	if _hit_stop_left > 0.0:
		_hit_stop_left -= dt
		if _hit_stop_left <= 0.0:
			if _darto_player != null:
				_darto_player.speed_scale = 1.0
			if _fish_player != null:
				_fish_player.speed_scale = 1.0


func spawn_shockwave(pos: Vector3, color: Color, start_r: float = 0.08, end_r: float = 0.65, duration: float = 0.34, rot_euler: Vector3 = Vector3.ZERO) -> void:
	spawn_shockwave_on(_fx_root, pos, color, start_r, end_r, duration, rot_euler)


func spawn_burst(pos: Vector3, color: Color, count: int = 12, speed: float = 2.6, gravity: float = 6.5, size: float = 0.055, duration: float = 0.45) -> void:
	spawn_burst_on(_fx_root, pos, color, count, speed, gravity, size, duration)


func spawn_dizzy_stars(target: Node3D, height: float = 0.92, duration: float = 1.3) -> void:
	spawn_dizzy_stars_on(target, height, duration)


func spawn_sweat(target: Node3D, height: float = 0.72, count: int = 3) -> void:
	spawn_sweat_on(_fx_root, target.global_position + Vector3.UP * height, count)


func spawn_confetti(origin: Vector3, count: int = 34) -> void:
	spawn_confetti_on(_fx_root, origin, count)


static func _ensure_fx_resources() -> void:
	if _fx_ring_mesh == null:
		_fx_ring_mesh = TorusMesh.new()
		_fx_ring_mesh.inner_radius = 0.76
		_fx_ring_mesh.outer_radius = 1.0
		_fx_ring_mesh.rings = 16
		_fx_ring_mesh.ring_segments = 6
	if _fx_burst_mesh == null:
		_fx_burst_mesh = SphereMesh.new()
		_fx_burst_mesh.radius = 0.5
		_fx_burst_mesh.height = 1.0
		_fx_burst_mesh.radial_segments = 6
		_fx_burst_mesh.rings = 3
	if _fx_burst_mat == null:
		_fx_burst_mat = DioramaStyle.unshaded_transparent(Color.WHITE, true)
	if _fx_burst_curve == null:
		_fx_burst_curve = Curve.new()
		_fx_burst_curve.add_point(Vector2(0.0, 1.0))
		_fx_burst_curve.add_point(Vector2(0.7, 0.85))
		_fx_burst_curve.add_point(Vector2(1.0, 0.0))
	if _fx_confetti_mesh == null:
		_fx_confetti_mesh = BoxMesh.new()
		_fx_confetti_mesh.size = Vector3(0.06, 0.06, 0.012)
	if _fx_confetti_mat == null:
		_fx_confetti_mat = StandardMaterial3D.new()
		_fx_confetti_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_fx_confetti_mat.vertex_color_use_as_albedo = true
	if _fx_confetti_ramp == null:
		_fx_confetti_ramp = Gradient.new()
		_fx_confetti_ramp.colors = PackedColorArray([UiTokens.SUN_500, UiTokens.TERRACOTTA_500, UiTokens.GRASS_500, UiTokens.LAKE_500, UiTokens.CREAM_50])
	if _fx_confetti_curve == null:
		_fx_confetti_curve = Curve.new()
		_fx_confetti_curve.add_point(Vector2(0.0, 1.0))
		_fx_confetti_curve.add_point(Vector2(0.8, 0.9))
		_fx_confetti_curve.add_point(Vector2(1.0, 0.0))
	if _fx_sweat_mesh == null:
		_fx_sweat_mesh = SphereMesh.new()
		_fx_sweat_mesh.radius = 0.042
		_fx_sweat_mesh.height = 0.11
		_fx_sweat_mesh.radial_segments = 6
		_fx_sweat_mesh.rings = 3
	if _fx_star_mesh == null:
		_fx_star_mesh = SphereMesh.new()
		_fx_star_mesh.radius = 0.055
		_fx_star_mesh.height = 0.11
		_fx_star_mesh.radial_segments = 4
		_fx_star_mesh.rings = 2
	if _fx_star_mat == null:
		_fx_star_mat = StandardMaterial3D.new()
		_fx_star_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_fx_star_mat.albedo_color = DioramaStyle.BUTTER


static func _get_fx_pool(parent: Node3D) -> Dictionary:
	if parent.has_meta(&"_fx_pool"):
		var existing: Dictionary = parent.get_meta(&"_fx_pool")
		if is_instance_valid(existing.get("holder")):
			return existing
	_ensure_fx_resources()
	var holder := Node3D.new()
	holder.name = "FxPool"
	parent.add_child(holder)

	var p_scale := DisplaySettings.particle_scale()
	var rings: Array[MeshInstance3D] = []
	var ring_tweens: Array = []
	for i: int in _RING_POOL_SIZE:
		var ring := MeshInstance3D.new()
		ring.name = "Ring%d" % i
		ring.mesh = _fx_ring_mesh
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.albedo_color = Color(1.0, 1.0, 1.0, 0.0)
		ring.material_override = mat
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.visible = false
		holder.add_child(ring)
		rings.append(ring)
		ring_tweens.append(null)

	var burst_amount := maxi(5, roundi(12.0 * p_scale))
	var bursts: Array[CPUParticles3D] = []
	for i: int in _BURST_POOL_SIZE:
		var particles := CPUParticles3D.new()
		particles.name = "Burst%d" % i
		particles.mesh = _fx_burst_mesh
		particles.material_override = _fx_burst_mat
		particles.scale_amount_curve = _fx_burst_curve
		particles.one_shot = true
		particles.emitting = false
		particles.explosiveness = 0.92
		particles.amount = burst_amount
		particles.lifetime = 0.42
		particles.direction = Vector3.UP
		particles.spread = 85.0
		particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		particles.position = Vector3(0.0, -100.0, 0.0)
		holder.add_child(particles)
		bursts.append(particles)

	var confetti := CPUParticles3D.new()
	confetti.name = "Confetti"
	confetti.mesh = _fx_confetti_mesh
	confetti.material_override = _fx_confetti_mat
	confetti.color_initial_ramp = _fx_confetti_ramp
	confetti.scale_amount_curve = _fx_confetti_curve
	confetti.one_shot = true
	confetti.emitting = false
	confetti.explosiveness = 0.85
	confetti.amount = maxi(12, roundi(32.0 * p_scale))
	confetti.lifetime = 1.45
	confetti.direction = Vector3.UP
	confetti.spread = 65.0
	confetti.initial_velocity_min = 2.4
	confetti.initial_velocity_max = 4.6
	confetti.gravity = Vector3(0.0, -3.6, 0.0)
	confetti.angular_velocity_min = -320.0
	confetti.angular_velocity_max = 320.0
	confetti.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	confetti.position = Vector3(0.0, -100.0, 0.0)
	holder.add_child(confetti)

	var sweats: Array[MeshInstance3D] = []
	var sweat_tweens: Array = []
	for i: int in _SWEAT_POOL_SIZE:
		var drop := MeshInstance3D.new()
		drop.name = "Sweat%d" % i
		drop.mesh = _fx_sweat_mesh
		var smat := StandardMaterial3D.new()
		smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		smat.albedo_color = Color(0.68, 0.92, 1.0, 0.0)
		drop.material_override = smat
		drop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		drop.visible = false
		holder.add_child(drop)
		sweats.append(drop)
		sweat_tweens.append(null)

	var pool := {
		"holder": holder,
		"rings": rings, "ring_tweens": ring_tweens, "ring_next": 0,
		"bursts": bursts, "burst_next": 0,
		"confetti": confetti,
		"sweats": sweats, "sweat_tweens": sweat_tweens, "sweat_next": 0,
	}
	parent.set_meta(&"_fx_pool", pool)
	return pool


## Emits microscopic in-frustum bursts on scene entry so GLES3 compiles the
## shared particle shaders before the first hit/clash arrives.
static func warmup_fx_on(parent: Node3D, in_view_pos: Vector3) -> void:
	if parent == null or not parent.is_inside_tree() or DisplayServer.get_name() == "headless" or DioramaMotion.is_reduced():
		return
	var pool := _get_fx_pool(parent)
	var b: CPUParticles3D = pool["bursts"][0]
	var c: CPUParticles3D = pool["confetti"]
	for p: CPUParticles3D in [b, c]:
		p.global_position = in_view_pos
		p.scale = Vector3(0.001, 0.001, 0.001)
		p.restart()
		p.emitting = true
	var tw := parent.create_tween()
	tw.tween_interval(0.08)
	tw.tween_callback(func() -> void:
		for p: CPUParticles3D in [b, c]:
			if is_instance_valid(p) and p.scale.x < 0.01:
				p.emitting = false
				p.scale = Vector3.ONE
				p.position = Vector3(0.0, -100.0, 0.0))


static func spawn_shockwave_on(parent: Node3D, pos: Vector3, color: Color, start_r: float = 0.08, end_r: float = 0.65, duration: float = 0.34, rot_euler: Vector3 = Vector3.ZERO) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var pool := _get_fx_pool(parent)
	var rings: Array = pool["rings"]
	var tweens: Array = pool["ring_tweens"]
	var idx: int = int(pool["ring_next"]) % rings.size()
	pool["ring_next"] = (idx + 1) % rings.size()
	var old_tw: Tween = tweens[idx]
	if old_tw != null and old_tw.is_valid():
		old_tw.kill()
	var ring: MeshInstance3D = rings[idx]
	var mat := ring.material_override as StandardMaterial3D
	mat.albedo_color = Color(color.r, color.g, color.b, 0.9)
	ring.global_position = pos
	ring.rotation = rot_euler
	ring.scale = Vector3.ONE * start_r
	ring.visible = true
	var tween := ring.create_tween()
	tweens[idx] = tween
	tween.set_parallel(true)
	tween.tween_property(ring, "scale", Vector3.ONE * end_r, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(mat, "albedo_color:a", 0.0, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(func() -> void:
		if is_instance_valid(ring):
			ring.visible = false)


static func spawn_burst_on(parent: Node3D, pos: Vector3, color: Color, _count: int = 12, speed: float = 2.6, gravity: float = 6.5, size: float = 0.055, duration: float = 0.45) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var pool := _get_fx_pool(parent)
	var bursts: Array = pool["bursts"]
	var idx: int = int(pool["burst_next"]) % bursts.size()
	pool["burst_next"] = (idx + 1) % bursts.size()
	var particles: CPUParticles3D = bursts[idx]
	# Never mutate `particles.amount` mid-duel (avoids MultiMesh GPU reallocation).
	particles.scale = Vector3.ONE
	particles.lifetime = maxf(duration, 0.15)
	particles.initial_velocity_min = speed * 0.55
	particles.initial_velocity_max = speed
	particles.gravity = Vector3(0.0, -gravity, 0.0)
	particles.scale_amount_min = size * 0.85
	particles.scale_amount_max = size * 1.15
	particles.color = color
	particles.global_position = pos
	particles.restart()
	particles.emitting = true


## Cartoon orbiting 3-star halo spinning above a stunned, slipped, or KO'd fighter.
static func spawn_dizzy_stars_on(target: Node3D, height: float = 0.92, duration: float = 1.3) -> void:
	if target == null or not target.is_inside_tree():
		return
	_ensure_fx_resources()
	var halo := target.get_node_or_null("DizzyStars") as Node3D
	if halo == null:
		halo = Node3D.new()
		halo.name = "DizzyStars"
		target.add_child(halo)
		for i: int in 3:
			var star := MeshInstance3D.new()
			star.mesh = _fx_star_mesh
			star.material_override = _fx_star_mat
			star.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var ang := TAU * float(i) / 3.0
			star.position = Vector3(cos(ang) * 0.24, sin(ang * 2.0) * 0.03, sin(ang) * 0.24)
			star.scale = Vector3(1.15, 0.48, 1.15)
			halo.add_child(star)
	elif halo.has_meta(&"_tween"):
		var prev_tw: Tween = halo.get_meta(&"_tween")
		if prev_tw != null and prev_tw.is_valid():
			prev_tw.kill()
	halo.position = Vector3(0.0, height, 0.0)
	halo.rotation = Vector3.ZERO
	halo.scale = Vector3.ONE
	halo.visible = true
	var tween := halo.create_tween()
	halo.set_meta(&"_tween", tween)
	tween.set_parallel(true)
	tween.tween_property(halo, "rotation:y", TAU * 2.4, duration)
	tween.tween_property(halo, "position:y", height + 0.08, duration * 0.5).set_trans(Tween.TRANS_SINE)
	tween.chain().tween_property(halo, "scale", Vector3.ZERO, 0.16)
	tween.tween_callback(func() -> void:
		if is_instance_valid(halo):
			halo.visible = false)


## Giant anime blue sweat drops popping off a flustered fighter.
static func spawn_sweat_on(parent: Node3D, origin: Vector3, count: int = 3) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var pool := _get_fx_pool(parent)
	var sweats: Array = pool["sweats"]
	var tweens: Array = pool["sweat_tweens"]
	var clamped := mini(maxi(count, 1), 4)
	if DisplaySettings.particle_scale() <= 0.65:
		clamped = mini(clamped, 2)
	for i: int in clamped:
		var idx: int = int(pool["sweat_next"]) % sweats.size()
		pool["sweat_next"] = (idx + 1) % sweats.size()
		var old_tw: Tween = tweens[idx]
		if old_tw != null and old_tw.is_valid():
			old_tw.kill()
		var drop: MeshInstance3D = sweats[idx]
		var smat := drop.material_override as StandardMaterial3D
		smat.albedo_color = Color(0.68, 0.92, 1.0, 0.95)
		var angle := -0.7 + float(i) * (1.4 / maxf(float(clamped - 1), 1.0))
		var side := Vector3(cos(angle), 0.35 + float(i % 2) * 0.18, sin(angle)).normalized()
		drop.global_position = origin + side * 0.12
		drop.visible = true
		var apex := drop.global_position + side * 0.36 + Vector3.UP * 0.26
		var land := drop.global_position + side * 0.62 - Vector3.UP * 0.24
		var tween := drop.create_tween()
		tweens[idx] = tween
		tween.tween_property(drop, "global_position", apex, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tween.tween_property(drop, "global_position", land, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tween.parallel().tween_property(smat, "albedo_color:a", 0.0, 0.22)
		tween.tween_callback(func() -> void:
			if is_instance_valid(drop):
				drop.visible = false)


static func spawn_confetti_on(parent: Node3D, origin: Vector3, _count: int = 34) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var pool := _get_fx_pool(parent)
	var particles: CPUParticles3D = pool["confetti"]
	particles.scale = Vector3.ONE
	particles.global_position = origin
	particles.restart()
	particles.emitting = true


# --- For subclasses -----------------------------------------------------------

func _hud_insets() -> Vector2:
	return Vector2(110.0, 0.42)


func _darto_idle() -> StringName:
	return &"box_idle"


func _fish_idle() -> StringName:
	return &"box_idle"


func _fish_win() -> StringName:
	return &"dance_win"


func _fish_lose() -> StringName:
	return &"dance_lose"


func _build() -> void:
	pass


func _after_setup() -> void:
	pass


## A flat-coloured part for the moving props, in the diorama's material.
static func part(mesh: Mesh, tint: Color, node_name: String = "Part") -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = DioramaStyle.material(tint)
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance
