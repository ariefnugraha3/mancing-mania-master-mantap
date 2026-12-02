class_name SpotDuelWorld
extends Node3D
## Shared staging of the four spot duels (revision 6.7): the arena set, Darto
## and the fish on their marks, and the fixed diorama camera. Each duel's
## world adds its own moving pieces (the rope, the tops, the climbers).
##
## The world only shows what the duel's controller decided; it has no rules.

const BLEND_SEC := 0.08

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


static func spawn_shockwave_on(parent: Node3D, pos: Vector3, color: Color, start_r: float = 0.08, end_r: float = 0.65, duration: float = 0.34, rot_euler: Vector3 = Vector3.ZERO) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.76
	torus.outer_radius = 1.0
	torus.rings = 20
	torus.ring_segments = 8
	ring.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(color.r, color.g, color.b, 0.9)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	ring.material_override = mat
	parent.add_child(ring)
	ring.global_position = pos
	ring.rotation = rot_euler
	ring.scale = Vector3.ONE * start_r
	var tween := ring.create_tween()
	tween.set_parallel(true)
	tween.tween_property(ring, "scale", Vector3.ONE * end_r, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(mat, "albedo_color:a", 0.0, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(ring.queue_free)


static func spawn_burst_on(parent: Node3D, pos: Vector3, color: Color, count: int = 12, speed: float = 2.6, gravity: float = 6.5, size: float = 0.055, duration: float = 0.45) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var particles := CPUParticles3D.new()
	particles.one_shot = true
	particles.explosiveness = 0.92
	particles.amount = maxi(count, 4)
	particles.lifetime = duration
	particles.direction = Vector3.UP
	particles.spread = 85.0
	particles.initial_velocity_min = speed * 0.55
	particles.initial_velocity_max = speed
	particles.gravity = Vector3(0.0, -gravity, 0.0)
	var mesh := SphereMesh.new()
	mesh.radius = size * 0.5
	mesh.height = size
	mesh.radial_segments = 6
	mesh.rings = 4
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	mesh.material = mat
	particles.mesh = mesh
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 1.0))
	curve.add_point(Vector2(0.7, 0.85))
	curve.add_point(Vector2(1.0, 0.0))
	particles.scale_amount_curve = curve
	parent.add_child(particles)
	particles.global_position = pos
	particles.emitting = true
	var tween := particles.create_tween()
	tween.tween_interval(duration + 0.18)
	tween.tween_callback(particles.queue_free)


## Cartoon orbiting 3-star halo spinning above a stunned, slipped, or KO'd fighter.
static func spawn_dizzy_stars_on(target: Node3D, height: float = 0.92, duration: float = 1.3) -> void:
	if target == null or not target.is_inside_tree():
		return
	var existing := target.get_node_or_null("DizzyStars")
	if existing != null:
		existing.queue_free()
	var halo := Node3D.new()
	halo.name = "DizzyStars"
	halo.position = Vector3(0.0, height, 0.0)
	target.add_child(halo)
	var star_mesh := SphereMesh.new()
	star_mesh.radius = 0.055
	star_mesh.height = 0.11
	star_mesh.radial_segments = 4
	star_mesh.rings = 2
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = DioramaStyle.BUTTER
	for i: int in 3:
		var star := MeshInstance3D.new()
		star.mesh = star_mesh
		star.material_override = mat
		var ang := TAU * float(i) / 3.0
		star.position = Vector3(cos(ang) * 0.24, sin(ang * 2.0) * 0.03, sin(ang) * 0.24)
		star.scale = Vector3(1.15, 0.48, 1.15)
		halo.add_child(star)
	var tween := halo.create_tween()
	tween.set_parallel(true)
	tween.tween_property(halo, "rotation:y", TAU * 2.4, duration)
	tween.tween_property(halo, "position:y", height + 0.08, duration * 0.5).set_trans(Tween.TRANS_SINE)
	tween.chain().tween_property(halo, "scale", Vector3.ZERO, 0.16)
	tween.tween_callback(halo.queue_free)


## Giant anime blue sweat drops popping off a flustered fighter.
static func spawn_sweat_on(parent: Node3D, origin: Vector3, count: int = 3) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var drop_mesh := SphereMesh.new()
	drop_mesh.radius = 0.042
	drop_mesh.height = 0.11
	drop_mesh.radial_segments = 8
	drop_mesh.rings = 4
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.68, 0.92, 1.0, 0.95)
	for i: int in maxi(count, 1):
		var drop := MeshInstance3D.new()
		drop.mesh = drop_mesh
		drop.material_override = mat.duplicate()
		parent.add_child(drop)
		var angle := -0.7 + float(i) * (1.4 / maxf(float(count - 1), 1.0))
		var side := Vector3(cos(angle), 0.35 + float(i % 2) * 0.18, sin(angle)).normalized()
		drop.global_position = origin + side * 0.12
		var apex := drop.global_position + side * 0.36 + Vector3.UP * 0.26
		var land := drop.global_position + side * 0.62 - Vector3.UP * 0.24
		var tween := drop.create_tween()
		tween.tween_property(drop, "global_position", apex, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tween.tween_property(drop, "global_position", land, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tween.parallel().tween_property(drop.material_override, "albedo_color:a", 0.0, 0.22)
		tween.tween_callback(drop.queue_free)


static func spawn_confetti_on(parent: Node3D, origin: Vector3, count: int = 34) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var particles := CPUParticles3D.new()
	particles.one_shot = true
	particles.explosiveness = 0.85
	particles.amount = maxi(count, 12)
	particles.lifetime = 1.45
	particles.direction = Vector3.UP
	particles.spread = 65.0
	particles.initial_velocity_min = 2.4
	particles.initial_velocity_max = 4.6
	particles.gravity = Vector3(0.0, -3.6, 0.0)
	particles.angular_velocity_min = -320.0
	particles.angular_velocity_max = 320.0
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.06, 0.06, 0.012)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mesh.material = mat
	particles.mesh = mesh
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([UiTokens.SUN_500, UiTokens.TERRACOTTA_500, UiTokens.GRASS_500, UiTokens.LAKE_500, UiTokens.CREAM_50])
	particles.color_initial_ramp = ramp
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 1.0))
	curve.add_point(Vector2(0.8, 0.9))
	curve.add_point(Vector2(1.0, 0.0))
	particles.scale_amount_curve = curve
	parent.add_child(particles)
	particles.global_position = origin
	particles.emitting = true
	var tween := particles.create_tween()
	tween.tween_interval(1.7)
	tween.tween_callback(particles.queue_free)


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
	return instance
