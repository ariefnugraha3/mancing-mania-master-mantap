class_name FishingEventStage
extends Node3D
## Plays the small happenings at the fishing spot in the world (revision 6.12):
## what FishingEvents picked and FishingEventDirector asked for. Each one is an
## actor with a lifetime and a motion that follows its clock; when the clock
## runs out its nodes are freed. Nothing here touches the fishing itself.
##
## Places are measured from Darto along the screen: `in` away from the camera
## (over the water) and `across` to the right of the screen. The water in
## front of Darto runs from about 1.4 m to 5 m in, at every spot.

signal actor_finished(event_id: StringName)

const PROPS := "res://generated/scenes/props/%s.tscn"
const LINE_MAT := preload("res://generated/materials/mat_fishing_line.tres")
const RIPPLE_MAT := preload("res://generated/materials/mat_water_ripple.tres")
## The water band events may use, and how far they keep from the float.
const WATER_IN := Vector2(1.4, 5.0)
const WATER_ACROSS := Vector2(-2.6, 2.8)
const FLOAT_CLEARANCE := 1.0
## The meadow behind Darto, where the neighbour rides and the children play.
const MEADOW_IN := -3.3
const RAIN_DROPS := 220
## The fishing camera is far off (Darto is about 25 points tall on a phone),
## so the small things are drawn larger than life, as the chibi world does.
const SCALE_FISH := 1.1
const SCALE_KINGFISHER := 2.4
const SCALE_GULL := 1.9
const SCALE_FROG := 1.9
const SCALE_DRAGONFLY := 2.4
const SCALE_SANDAL := 3.6
const SCALE_BOTTLE := 1.8
const SCALE_KITE := 1.6
const SCALE_CHILD := 1.25
const SCALE_DUCK := 2.2
const SCALE_CAT := 2.0
const SCALE_BOAT := 1.08
const SCALE_DOLPHIN := 1.75
const SCALE_CRAB := 1.60
const SCALE_FIN := 1.65
const SCALE_JELLYFISH := 1.85
const SCALE_BUOY := 1.95
const SCALE_SPEEDBOAT := 1.08
const RAIN_RIPPLES := 10

var _world: FishingWorld
var _darto: Vector3
var _float_spot: Vector3
var _random := RandomNumberGenerator.new()
var _actors: Array[Dictionary] = []
var _rain: CPUParticles3D
var _ripples: Array[MeshInstance3D] = []
var _ripple_ages: Array[float] = []
var _next_ripple: int = 0


func setup(world: FishingWorld, darto_spot: Vector3, float_spot: Vector3) -> void:
	_world = world
	_darto = darto_spot
	_float_spot = float_spot
	_random.seed = RNGService.cosmetic.randi()
	_build_rain()


func _process(delta: float) -> void:
	if not _actors.is_empty():
		for actor: Dictionary in _actors.duplicate():
			actor["t"] = float(actor["t"]) + delta
			(actor["update"] as Callable).call(actor, delta)
			if float(actor["t"]) >= float(actor["duration"]):
				_end(actor)
	_update_ripples(delta)


## True while any happening still has something on screen.
func is_busy() -> bool:
	return not _actors.is_empty()


## A bite or a strike takes the stage: whatever sits on the float or waits to
## be tapped leaves now. The rest carries on in the background.
func interrupt() -> void:
	for actor: Dictionary in _actors:
		actor["leaving"] = true


## Ends every happening at once (the scene is leaving).
func clear() -> void:
	for actor: Dictionary in _actors.duplicate():
		_end(actor)
	_reset_rain()


# --- Places ------------------------------------------------------------------

func place(across: float, depth: float, height: float = 0.0) -> Vector3:
	return _darto + DioramaStyle.screen_right() * across + DioramaStyle.screen_in() * depth + Vector3(0.0, height, 0.0) \
		+ Vector3(0.0, _float_spot.y - _darto.y, 0.0)


## A spot on the ground at Darto's height: the bank and the meadow.
func ground_point(across: float, depth: float) -> Vector3:
	return _darto + DioramaStyle.screen_right() * across + DioramaStyle.screen_in() * depth


## A spot on the open water in front of Darto, clear of the float.
func water_point() -> Vector3:
	for attempt: int in 12:
		var point := place(_random.randf_range(WATER_ACROSS.x, WATER_ACROSS.y), _random.randf_range(WATER_IN.x, WATER_IN.y))
		if Vector2(point.x, point.z).distance_to(Vector2(_float_spot.x, _float_spot.z)) >= FLOAT_CLEARANCE:
			return point
	return place(-2.0, 4.0)


static func face_along(node: Node3D, direction: Vector3) -> void:
	# The props look along +X.
	node.rotation.y = atan2(-direction.z, direction.x)


# --- Happenings --------------------------------------------------------------

## A fish of this spot leaps out of the water and dives back in.
func fish_jump(fish: FishData) -> float:
	if fish == null or fish.model_scene == null:
		return 0.0
	var model := fish.model_scene.instantiate() as Node3D
	add_child(model)
	var gloves := model.get_node_or_null("AccessoryMeshes/Gloves") as Node3D
	if gloves != null:
		gloves.visible = false
	var player := model.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if player != null and player.has_animation(&"fish_hooked_pull"):
		player.play(&"fish_hooked_pull")
	model.scale = Vector3.ONE * SCALE_FISH
	var start := water_point()
	var across := DioramaStyle.screen_right() * (1.0 if _random.randf() < 0.5 else -1.0)
	var finish := start + across * 1.5
	model.visible = false
	_world.splash_at(start, true)
	_world.ripple_at(start)
	AudioManager.play_sfx(&"sfx_large_splash", -9.0)
	var turn := Basis.looking_at(across, Vector3.UP)
	return _add(FishingEvents.FISH_JUMP, [model], 1.25, func(actor: Dictionary, _delta: float) -> void:
		var t := float(actor["t"]) / 1.05
		if t >= 1.0:
			if model.visible:
				model.visible = false
				_world.splash_at(finish)
				_world.ripple_at(finish)
				AudioManager.play_sfx(&"sfx_float_plip")
			return
		model.visible = true
		model.position = start.lerp(finish, t) + Vector3(0.0, sin(t * PI) * 1.1 - 0.15, 0.0)
		# Nose up on the way out, nose down on the way in.
		model.basis = (turn * Basis(Vector3.RIGHT, lerpf(0.9, -0.9, t)) * Basis(Vector3.UP, PI * 0.5)).scaled(Vector3.ONE * SCALE_FISH))


## A kingfisher (a gull by the sea) swoops in from the far bank, snatches a
## fish from the water and flies off with it.
func bird_dive(sea: bool) -> float:
	var bird := _prop("prop_event_gull" if sea else "prop_event_kingfisher")
	bird.scale = Vector3.ONE * (SCALE_GULL if sea else SCALE_KINGFISHER)
	var catch := bird.get_node("Catch") as Node3D
	var wing_l := bird.get_node("WingL") as Node3D
	var wing_r := bird.get_node("WingR") as Node3D
	catch.visible = false
	var target := water_point()
	var side := 1.0 if _random.randf() < 0.5 else -1.0
	# In from one side of the screen, low over the water, out the other side.
	var from := target + DioramaStyle.screen_right() * 5.5 * side + DioramaStyle.screen_in() * 1.0 + Vector3(0.0, 1.6, 0.0)
	var to := target - DioramaStyle.screen_right() * 6.0 * side + DioramaStyle.screen_in() * 0.5 + Vector3(0.0, 2.2, 0.0)
	var dive := 1.3
	AudioManager.play_sfx(&"event_gull_call" if sea else &"event_bird_call")
	return _add(FishingEvents.BIRD, [bird], 3.0, func(actor: Dictionary, _delta: float) -> void:
		var t := float(actor["t"])
		var wing := 0.0
		if t < dive:
			var along := ease(t / dive, 1.6)
			bird.position = from.lerp(target, along) + Vector3(0.0, 0.05, 0.0)
			face_along(bird, target - from)
			wing = 0.25 + 0.15 * sin(t * 9.0)
		else:
			if not catch.visible:
				catch.visible = true
				_world.splash_at(target)
				_world.ripple_at(target)
				AudioManager.play_sfx(&"sfx_float_plip")
			var along := ease((t - dive) / (3.0 - dive), 0.6)
			bird.position = target.lerp(to, along) + Vector3(0.0, 0.05, 0.0)
			face_along(bird, to - target)
			wing = 0.7 * sin(t * 20.0)
		wing_l.rotation.x = -wing
		wing_r.rotation.x = wing)


## A frog on a lily pad near the bank croaks twice and hops into the water.
func frog() -> float:
	var side := 1.0 if _random.randf() < 0.5 else -1.0
	var spot := place(side * _random.randf_range(1.2, 2.3), _random.randf_range(1.45, 1.7))
	var pad := _prop("prop_event_lily_pad")
	var animal := _prop("prop_event_frog")
	var throat := animal.get_node("Throat") as Node3D
	pad.position = spot
	pad.rotation.y = _random.randf() * TAU
	animal.scale = Vector3.ONE * SCALE_FROG
	var toward := (_darto - spot) * Vector3(1.0, 0.0, 1.0)
	face_along(animal, toward)
	var hop := spot - toward.normalized() * 1.2
	return _add(FishingEvents.FROG, [pad, animal], 5.2, func(actor: Dictionary, _delta: float) -> void:
		var t := float(actor["t"])
		pad.scale = Vector3.ONE * SCALE_FROG * clampf(minf(t / 0.25, (5.2 - t) / 0.4), 0.0, 1.0)
		if t < 2.9:
			animal.position = spot + Vector3(0.0, 0.02, 0.0)
			animal.scale = Vector3.ONE * SCALE_FROG * clampf(t / 0.25, 0.01, 1.0)
			var croak := 0.0
			for start: float in [0.6, 1.6]:
				if t > start and t < start + 0.5:
					croak = sin((t - start) * PI / 0.5)
			throat.scale = Vector3.ONE * (1.0 + croak * 0.9)
			if not actor.has("croak1") and t > 0.6:
				actor["croak1"] = true
				AudioManager.play_sfx(&"event_frog_croak")
			if not actor.has("croak2") and t > 1.6:
				actor["croak2"] = true
				AudioManager.play_sfx(&"event_frog_croak")
		elif t < 3.35:
			var along := (t - 2.9) / 0.45
			animal.position = spot.lerp(hop, along) + Vector3(0.0, sin(along * PI) * 0.6, 0.0)
		elif animal.visible:
			animal.visible = false
			_world.splash_at(hop)
			_world.ripple_at(hop)
			AudioManager.play_sfx(&"sfx_float_plip"))


## A dragonfly flies in and rests on the float, then buzzes off. It leaves at
## once if a bite comes.
func dragonfly() -> float:
	var fly := _prop("prop_event_dragonfly")
	fly.scale = Vector3.ONE * SCALE_DRAGONFLY
	var wings := fly.get_node("Wings") as Node3D
	var side := 1.0 if _random.randf() < 0.5 else -1.0
	var base := _world.get_float_position() if _world.is_float_in_water() else _float_spot
	var start := base + DioramaStyle.screen_right() * 2.8 * side + Vector3(0.0, 1.4, 0.0)
	var away := base - DioramaStyle.screen_right() * 3.0 * side + Vector3(0.0, 2.0, 0.0)
	fly.position = start
	return _add(FishingEvents.DRAGONFLY, [fly], 5.0, func(actor: Dictionary, delta: float) -> void:
		var t := float(actor["t"])
		var perch := (_world.get_float_position() if _world.is_float_in_water() else _float_spot) + Vector3(0.0, 0.13, 0.0)
		if actor.get("leaving", false) and not actor.has("left_at"):
			actor["left_at"] = t
			actor["left_from"] = fly.position
		var buzzing := true
		if actor.has("left_at"):
			var along := clampf((t - float(actor["left_at"])) / 0.9, 0.0, 1.0)
			fly.position = (actor["left_from"] as Vector3).lerp(away, along)
			face_along(fly, away - fly.position)
			if along >= 1.0:
				actor["duration"] = t
		elif t < 1.2:
			var along := ease(t / 1.2, 0.5)
			fly.position = start.lerp(perch, along) + Vector3(0.0, sin(t * 7.0) * 0.06 * (1.0 - along), 0.0)
			face_along(fly, perch - start)
		elif t < 4.0:
			fly.position = perch
			buzzing = fmod(t, 1.1) < 0.12
		else:
			var along := (t - 4.0) / 1.0
			fly.position = perch.lerp(away, along)
			face_along(fly, away - perch)
		wings.rotation.x = sin(t * 60.0) * 0.35 if buzzing else 0.0
		wings.scale = Vector3.ONE)


## Something floats across the water in front of Darto: a lost sandal far
## out, or a bottle close enough to reach. Returns the drifting node.
func drift(event_id: StringName) -> Node3D:
	var bottle := event_id == FishingEvents.BOTTLE
	var item := _prop("prop_event_bottle" if bottle else "prop_trash_lost_sandal")
	var size := SCALE_BOTTLE if bottle else SCALE_SANDAL
	item.scale = Vector3.ONE * size
	var depth := _random.randf_range(1.6, 1.85) if bottle else _random.randf_range(3.0, 3.8)
	var side := 1.0 if _random.randf() < 0.5 else -1.0
	var from := place(4.2 * side, depth)
	var to := place(-4.4 * side, depth + 0.3)
	var duration := 12.0 if bottle else 11.0
	var spin := _random.randf_range(-0.4, 0.4)
	_add(event_id, [item], duration, func(actor: Dictionary, _delta: float) -> void:
		var t := float(actor["t"])
		if actor.has("collected_at"):
			var along := clampf((t - float(actor["collected_at"])) / 0.6, 0.0, 1.0)
			item.position = (actor["collected_from"] as Vector3).lerp(_world.get_bank_spot(), along) + Vector3(0.0, sin(along * PI) * 0.6, 0.0)
			item.scale = Vector3.ONE * size * (1.0 - along * 0.6)
			if along >= 1.0:
				actor["duration"] = t
			return
		item.position = from.lerp(to, t / duration) + Vector3(0.0, sin(t * 2.2) * 0.02 - 0.01, 0.0)
		item.rotation = Vector3(sin(t * 1.7) * 0.12, spin * t, sin(t * 1.3) * 0.08))
	return item


## Darto fishes the bottle out: it flies to the bank and is gone.
func collect(item: Node3D) -> void:
	for actor: Dictionary in _actors:
		if (actor["nodes"] as Array).has(item) and not actor.has("collected_at"):
			actor["collected_at"] = actor["t"]
			actor["collected_from"] = item.position
			_world.splash_at(item.position)
			AudioManager.play_sfx(&"sfx_float_plip")


## A light drizzle: rain over the water and rings on it, for `seconds`.
func drizzle(seconds: float) -> float:
	_reset_rain()
	_rain.global_position = place(0.0, 2.6, 4.5)
	_rain.emitting = true
	AudioManager.play_sfx(&"event_rain")
	return _add(FishingEvents.DRIZZLE, [], seconds, func(actor: Dictionary, delta: float) -> void:
		var t := float(actor["t"])
		if t > seconds - 1.0:
			_rain.emitting = false
		elif not actor.has("second_rain") and t > 6.0:
			actor["second_rain"] = true
			AudioManager.play_sfx(&"event_rain")
		actor["ring_left"] = float(actor.get("ring_left", 0.0)) - delta
		if float(actor["ring_left"]) <= 0.0 and t < seconds - 1.0:
			actor["ring_left"] = 0.12
			_spawn_ripple(place(_random.randf_range(-3.5, 3.5), _random.randf_range(0.9, 5.5))))


## A neighbour rides along the path behind Darto. Returns its length.
func motor_pass() -> float:
	var bike := _prop("prop_motorcycle_darto")
	var rider := _prop("prop_event_rider")
	remove_child(rider)
	bike.add_child(rider)
	rider.position = Vector3(-0.15, 0.42, 0.0)
	var side := 1.0 if _random.randf() < 0.5 else -1.0
	var from := ground_point(6.5 * side, MEADOW_IN)
	var to := ground_point(-6.5 * side, MEADOW_IN - 0.4)
	face_along(bike, to - from)
	var duration := 6.5
	return _add(FishingEvents.MOTOR, [bike], duration, func(actor: Dictionary, _delta: float) -> void:
		var t := float(actor["t"])
		bike.position = from.lerp(to, t / duration) + Vector3(0.0, absf(sin(t * 11.0)) * 0.015, 0.0)
		if not actor.has("honk") and t > duration * 0.4:
			actor["honk"] = true
			AudioManager.play_sfx(&"event_horn")
		if not actor.has("honk2") and t > duration * 0.4 + 0.35:
			actor["honk2"] = true
			AudioManager.play_sfx(&"event_horn"))


## Two children walk across the meadow flying kites over the water.
func kites() -> float:
	var duration := 15.0
	var side := 1.0 if _random.randf() < 0.5 else -1.0
	var nodes: Array[Node3D] = []
	var children: Array[Node3D] = []
	var kites_flown: Array[Node3D] = []
	var lines: Array[ImmediateMesh] = []
	var kid_parts: Array[Dictionary] = []
	var kite_tails: Array[Node3D] = []
	for index: int in 2:
		var child := _prop("prop_event_kid_a" if index == 0 else "prop_event_kid_b")
		var kite := _prop("prop_event_kite_red" if index == 0 else "prop_event_kite_blue")
		child.scale = Vector3.ONE * SCALE_CHILD
		kite.scale = Vector3.ONE * SCALE_KITE
		var mesh := ImmediateMesh.new()
		var line := MeshInstance3D.new()
		line.mesh = mesh
		line.material_override = LINE_MAT
		line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(line)
		children.append(child)
		kites_flown.append(kite)
		lines.append(mesh)
		kid_parts.append({
			"leg_l": child.get_node_or_null("LegL") as Node3D,
			"leg_r": child.get_node_or_null("LegR") as Node3D,
			"arm_l": child.get_node_or_null("ArmL") as Node3D,
			"arm": child.get_node("Arm") as Node3D,
		})
		kite_tails.append(kite.get_node("Tail") as Node3D)
		nodes.append_array([child, kite, line])
	var walk_from := 5.5 * side
	var walk_to := -5.5 * side
	return _add(FishingEvents.KITES, nodes, duration, func(actor: Dictionary, _delta: float) -> void:
		var t := float(actor["t"])
		for index: int in 2:
			var child := children[index]
			var kite := kites_flown[index]
			var parts := kid_parts[index]
			var lag := float(index) * 0.9
			var along := clampf((t - lag) / (duration - 1.0), 0.0, 1.0)
			var moving := 1.0 if (along > 0.0 and along < 1.0) else 0.0
			var stride := maxf(t - lag, 0.0) * 9.8 + float(index) * 1.4
			var swing := sin(stride) * moving
			var across := lerpf(walk_from, walk_to, along) + float(index) * 0.7 * side
			var depth := MEADOW_IN - 0.8 - float(index) * 0.5
			child.position = ground_point(across, depth) + Vector3(0.0, absf(cos(stride)) * 0.028 * moving, 0.0)
			var walk_dir := DioramaStyle.screen_right() * -side
			var yaw := atan2(-walk_dir.z, walk_dir.x)
			# Set exact upright rotation every frame (YXZ: slight forward lean Z, gentle waddle X, travel yaw Y).
			child.rotation = Vector3(swing * 0.05, yaw, -0.06 * moving)
			var leg_l: Node3D = parts["leg_l"]
			var leg_r: Node3D = parts["leg_r"]
			var arm_l: Node3D = parts["arm_l"]
			var arm: Node3D = parts["arm"]
			if leg_l != null:
				leg_l.rotation.z = swing * 0.65
			if leg_r != null:
				leg_r.rotation.z = -swing * 0.65
			if arm_l != null:
				arm_l.rotation.z = -swing * 0.52
			arm.rotation.z = sin(t * 2.0 + lag) * 0.15 + swing * 0.08
			var drift_x := sin(t * 0.8 + lag) * 0.5
			kite.position = place(across + drift_x, depth + 3.2, 2.6 + float(index) * 0.5 + sin(t * 1.3 + lag) * 0.2)
			face_along(kite, -DioramaStyle.screen_in())
			kite.rotation.x = sin(t * 1.6 + lag) * 0.2
			kite.scale = Vector3.ONE * SCALE_KITE
			kite_tails[index].rotation.x = sin(t * 3.0 + lag) * 0.35
			var hand := arm.global_transform * Vector3(0.065, 0.18, -0.04)
			var tip := kite.global_transform * Vector3(0.0, -0.24, 0.0)
			var mesh := lines[index]
			mesh.clear_surfaces()
			mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
			for step: int in 9:
				var point := hand.lerp(tip, float(step) / 8.0)
				point.y -= sin(float(step) / 8.0 * PI) * 0.25
				mesh.surface_add_vertex(point)
			mesh.surface_end())


# --- The comic ones ------------------------------------------------------------

## Lengths the director times its lines to.
const HECKLE_SEC := 7.0
const COLLECTOR_SEC := 12.0
const DUCKS_SEC := 13.0
const CAT_SEC := 11.0


## A fish of this spot pops up near Darto to say something rude, gloats
## (`gloat_at`), and dives back in.
func heckle(fish: FishData, gloat_at: float) -> float:
	if fish == null or fish.model_scene == null:
		return 0.0
	var model := fish.model_scene.instantiate() as Node3D
	add_child(model)
	var gloves := model.get_node_or_null("AccessoryMeshes/Gloves") as Node3D
	if gloves != null:
		gloves.visible = false
	var player := model.get_node_or_null("AnimationPlayer") as AnimationPlayer
	var spot := water_point()
	for attempt: int in 8:
		spot = place(_random.randf_range(-2.0, 2.2), _random.randf_range(1.6, 2.1))
		if Vector2(spot.x, spot.z).distance_to(Vector2(_float_spot.x, _float_spot.z)) >= 0.9:
			break
	model.scale = Vector3.ONE * SCALE_FISH * 1.7
	# Half toward Darto, half toward the camera, so the face reads.
	var look := ((_darto - spot) * Vector3(1.0, 0.0, 1.0)).normalized() - DioramaStyle.screen_in()
	face_along(model, look)
	_play(player, &"fish_idle_water")
	_world.splash_at(spot)
	_world.ripple_at(spot)
	AudioManager.play_sfx(&"sfx_float_plip")
	return _add(FishingEvents.HECKLE, [model], HECKLE_SEC, func(actor: Dictionary, _delta: float) -> void:
		var t := float(actor["t"])
		var dive_at := HECKLE_SEC - 0.8
		var rise := clampf(t / 0.4, 0.0, 1.0)
		var sink := clampf((t - dive_at) / 0.5, 0.0, 1.0)
		model.position = spot + Vector3(0.0, lerpf(-0.5, -0.06, rise) - sink * 0.6 + sin(t * 3.0) * 0.015, 0.0)
		if not actor.has("gloated") and t >= gloat_at:
			actor["gloated"] = true
			_play(player, &"suwit_win")
		if not actor.has("dived") and t >= dive_at:
			actor["dived"] = true
			_play(player, &"fish_escape_jump")
			_world.splash_at(spot, true)
			_world.ripple_at(spot)
			AudioManager.play_sfx(&"sfx_large_splash", -10.0)
		model.visible = sink < 1.0)


## CepatCash's debt collector rides up behind Darto on a white maxi-scooter
## (NMAX style) in a green jacket with a megaphone, stops for a word (`hold`
## seconds), and rides off.
func collector(hold: float) -> float:
	var bike := _prop("prop_event_nmax")
	var rider := _prop("prop_event_collector")
	remove_child(rider)
	bike.add_child(rider)
	rider.position = Vector3(-0.14, 0.43, 0.0)
	var side := 1.0 if _random.randf() < 0.5 else -1.0
	# It stops on the path to Darto's left, clear of his own parked motorbike.
	var from := ground_point(6.5 * side, MEADOW_IN + 0.9)
	var stop := ground_point(-1.4, MEADOW_IN + 1.4)
	var to := ground_point(-6.5 * side, MEADOW_IN + 0.6)
	var arrive := 2.2
	var length := arrive + hold + 2.0
	face_along(bike, stop - from)
	return _add(FishingEvents.COLLECTOR, [bike], length, func(actor: Dictionary, _delta: float) -> void:
		var t := float(actor["t"])
		if t < arrive:
			bike.position = from.lerp(stop, ease(t / arrive, 0.4))
			bike.position.y += absf(sin(t * 11.0)) * 0.015
		elif t < arrive + hold:
			bike.position = stop
			if not actor.has("honk"):
				actor["honk"] = true
				AudioManager.play_sfx(&"event_horn")
		else:
			var along := ease((t - arrive - hold) / 2.0, 1.8)
			bike.position = stop.lerp(to, along) + Vector3(0.0, absf(sin(t * 11.0)) * 0.015, 0.0)
			face_along(bike, to - stop))


## A mother duck and four ducklings swim across in a line. The last one falls
## behind, panics, and paddles hard to catch up.
func ducks() -> float:
	var side := 1.0 if _random.randf() < 0.5 else -1.0
	var depth := _random.randf_range(3.3, 3.9)
	var from := 4.6 * side
	var to := -4.8 * side
	var birds: Array[Node3D] = []
	for index: int in 5:
		var bird := _prop("prop_event_duck" if index == 0 else "prop_event_duckling")
		bird.scale = Vector3.ONE * SCALE_DUCK
		birds.append(bird)
	return _add(FishingEvents.DUCKS, birds, DUCKS_SEC, func(actor: Dictionary, _delta: float) -> void:
		var t := float(actor["t"])
		var lead := lerpf(from, to, t / DUCKS_SEC)
		for index: int in birds.size():
			var gap := 0.0 if index == 0 else 0.55 + 0.42 * float(index - 1)
			if index == birds.size() - 1:
				# Dawdles until halfway, then hurries back into line.
				gap += 1.6 * clampf(t / 5.0, 0.0, 1.0) * (1.0 - clampf((t - 7.8) / 2.4, 0.0, 1.0))
			var across := lead + gap * side
			var hurry := 1.0 if index == birds.size() - 1 and t > 7.8 and t < 10.2 else 0.0
			var bird := birds[index]
			bird.position = place(across, depth + 0.08 * sin(float(index) * 1.7)) + Vector3(0.0, sin(t * (4.0 + hurry * 10.0) + float(index)) * (0.015 + hurry * 0.03), 0.0)
			face_along(bird, DioramaStyle.screen_right() * -side)
		if not actor.has("quack") and t > 1.9:
			actor["quack"] = true
			AudioManager.play_sfx(&"event_duck_quack")
		if not actor.has("panic") and t > 7.8:
			actor["panic"] = true
			AudioManager.play_sfx(&"event_duck_quack", 3.0))


## An orange cat walks up to the bucket, sniffs it, turns to give Darto a
## long look, sits, swishes its tail, and leaves. On the pier it comes along
## the planks.
func cat(on_pier: bool) -> float:
	var animal := _prop("prop_event_cat")
	animal.scale = Vector3.ONE * SCALE_CAT
	var tail := animal.get_node("Tail") as Node3D
	var bucket := _world.get_bucket_position()
	var side := 1.0 if _random.randf() < 0.5 else -1.0
	var start := ground_point(0.0 if on_pier else 2.5 * side, -4.8)
	start.y = bucket.y
	var sniff := bucket + (start - bucket).normalized() * 0.45
	var to_darto := (_darto - sniff) * Vector3(1.0, 0.0, 1.0)
	return _add(FishingEvents.CAT, [animal], CAT_SEC, func(actor: Dictionary, _delta: float) -> void:
		var t := float(actor["t"])
		tail.rotation.x = sin(t * 2.4) * 0.5
		if t < 3.0:
			animal.position = start.lerp(sniff, t / 3.0) + Vector3(0.0, absf(sin(t * 9.0)) * 0.02, 0.0)
			face_along(animal, sniff - start)
		elif t < 4.2:
			animal.position = sniff
			face_along(animal, bucket - sniff)
			animal.rotation.z = sin((t - 3.0) * 14.0) * 0.08
		elif t < 8.0:
			# The look. Turned toward Darto and the camera, sitting back.
			animal.rotation.z = 0.0
			face_along(animal, to_darto.normalized() - DioramaStyle.screen_in() * 0.7)
			animal.rotation.x = 0.0
			animal.position = sniff + Vector3(0.0, -0.01, 0.0)
			if not actor.has("meow") and t > 6.9:
				actor["meow"] = true
				AudioManager.play_sfx(&"event_cat_meow")
		else:
			var along := (t - 8.0) / (CAT_SEC - 8.0)
			animal.position = sniff.lerp(start, along) + Vector3(0.0, absf(sin(t * 9.0)) * 0.02, 0.0)
			face_along(animal, start - sniff))


# --- Dermaga Mawar ocean & pier happenings -----------------------------------

const PIER_BOAT_SEC := 10.5
const PIER_DOLPHIN_SEC := 5.8
const PIER_CRAB_SEC := 7.4
const PIER_GULL_SEC := 7.2
const PIER_SHARK_FIN_SEC := 9.2
const PIER_JELLYFISH_SEC := 9.0


## A colourful wooden Indonesian fishing boat (perahu) cruises across the open
## sea in front of the pier while the fisherman waves and calls out.
func pier_boat() -> float:
	var boat := _prop("prop_event_boat")
	boat.scale = Vector3.ONE * SCALE_BOAT
	var wave_arm := boat.get_node_or_null("WaveArm") as Node3D
	var side := 1.0 if _random.randf() < 0.5 else -1.0
	var depth := _random.randf_range(1.90, 2.08)
	var from := place(5.2 * side, depth, -0.02)
	var to := place(-5.2 * side, depth + 0.15, -0.02)
	var travel := (to - from).normalized()
	var yaw := atan2(-travel.z, travel.x)
	return _add(FishingEvents.PIER_BOAT, [boat], PIER_BOAT_SEC, func(actor: Dictionary, delta: float) -> void:
		var t := float(actor["t"])
		var frac := clampf(t / PIER_BOAT_SEC, 0.0, 1.0)
		boat.position = from.lerp(to, frac) + Vector3(0.0, sin(t * 3.2) * 0.028, 0.0)
		boat.rotation = Vector3(sin(t * 2.5) * 0.055, yaw, sin(t * 3.2 + 0.7) * 0.045)
		if wave_arm != null:
			wave_arm.rotation.z = sin(t * 9.5) * 0.42 if (t > 1.8 and t < 8.4) else 0.0
		actor["wake_left"] = float(actor.get("wake_left", 0.0)) - delta
		if float(actor["wake_left"]) <= 0.0:
			actor["wake_left"] = 0.48
			_spawn_ripple(boat.position - travel * 0.75)
		if not actor.has("horn") and t > 2.0:
			actor["horn"] = true
			AudioManager.play_sfx(&"event_horn", -2.0))


## Two playful ocean dolphins leap in tandem arcs across the deep sea with
## double splashes and ripples.
func pier_dolphin() -> float:
	var side := 1.0 if _random.randf() < 0.5 else -1.0
	var dir := DioramaStyle.screen_right() * -side
	var yaw := atan2(-dir.z, dir.x)
	var dolphins: Array[Node3D] = []
	var tails: Array[Node3D] = []
	var scales: Array[float] = [SCALE_DOLPHIN, SCALE_DOLPHIN * 0.84]
	var depths: Array[float] = [_random.randf_range(3.5, 3.9), _random.randf_range(4.1, 4.5)]
	var lags: Array[float] = [0.0, 0.65]
	for index: int in 2:
		var dolphin := _prop("prop_event_dolphin")
		dolphin.visible = false
		dolphins.append(dolphin)
		tails.append(dolphin.get_node_or_null("Tail") as Node3D)
	return _add(FishingEvents.PIER_DOLPHIN, dolphins, PIER_DOLPHIN_SEC, func(actor: Dictionary, _delta: float) -> void:
		var t := float(actor["t"])
		for index: int in 2:
			var dolphin := dolphins[index]
			var local_t := t - lags[index]
			var s := scales[index]
			var depth := depths[index]
			# Two graceful leaps per dolphin (0.0..1.35 and 2.15..3.50).
			var leap_idx := -1
			var frac := 0.0
			if local_t >= 0.0 and local_t <= 1.35:
				leap_idx = 0
				frac = local_t / 1.35
			elif local_t >= 2.15 and local_t <= 3.50:
				leap_idx = 1
				frac = (local_t - 2.15) / 1.35
			if leap_idx < 0:
				if dolphin.visible:
					dolphin.visible = false
					var splash_key := "in_%d_%d" % [index, 0 if local_t < 2.15 else 1]
					if not actor.has(splash_key):
						actor[splash_key] = true
						var end_x := (0.4 if local_t < 2.15 else -2.5) * side
						var at := place(end_x, depth)
						_world.splash_at(at, index == 0)
						_world.ripple_at(at)
						AudioManager.play_sfx(&"sfx_float_plip", -3.0)
				continue
			var from_x := (2.6 if leap_idx == 0 else -0.2) * side
			var to_x := (0.4 if leap_idx == 0 else -2.5) * side
			var out_key := "out_%d_%d" % [index, leap_idx]
			if not actor.has(out_key):
				actor[out_key] = true
				var at := place(from_x, depth)
				_world.splash_at(at, true)
				_world.ripple_at(at)
				AudioManager.play_sfx(&"sfx_large_splash", -9.0 if index == 0 else -12.0)
			dolphin.visible = true
			var arc_height := 1.15 if index == 0 else 0.95
			dolphin.position = place(lerpf(from_x, to_x, frac), depth, sin(frac * PI) * arc_height - 0.16)
			var pitch := lerpf(0.82, -0.88, frac)
			dolphin.basis = (Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, pitch)).scaled(Vector3.ONE * s)
			if tails[index] != null:
				tails[index].rotation.z = sin(t * 17.0 + float(index)) * 0.35)


## A cheeky crimson sea crab climbs onto the wooden pier planks beside Darto's
## bucket, snaps both claws fiercely, and scuttles sideways back into the sea.
func pier_crab(on_pier: bool) -> float:
	var crab := _prop("prop_event_crab")
	crab.scale = Vector3.ONE * SCALE_CRAB
	var claw_l := crab.get_node_or_null("ClawL") as Node3D
	var claw_r := crab.get_node_or_null("ClawR") as Node3D
	var legs_l := crab.get_node_or_null("LegsL") as Node3D
	var legs_r := crab.get_node_or_null("LegsR") as Node3D
	var bucket := _world.get_bucket_position()
	var edge := ground_point(1.06 if on_pier else 2.2, -0.18)
	edge.y = bucket.y
	var water_spot := place(1.48 if on_pier else 2.6, 0.25, -0.22)
	var inspect := bucket + DioramaStyle.screen_right() * 0.20 + DioramaStyle.screen_in() * 0.28
	inspect.y = bucket.y
	var look_darto := ((_darto - inspect) * Vector3(1.0, 0.0, 1.0)).normalized() - DioramaStyle.screen_in() * 0.75
	var look_yaw := atan2(-look_darto.z, look_darto.x)
	return _add(FishingEvents.PIER_CRAB, [crab], PIER_CRAB_SEC, func(actor: Dictionary, _delta: float) -> void:
		var t := float(actor["t"])
		var scuttling := false
		var snapping := false
		if t < 0.85:
			var frac := t / 0.85
			crab.position = water_spot.lerp(edge, frac) + Vector3(0.0, sin(frac * PI) * 0.35, 0.0)
			crab.rotation = Vector3(0.0, look_yaw, 0.0)
			scuttling = true
			if not actor.has("climb_splash") and t > 0.05:
				actor["climb_splash"] = true
				_world.splash_at(water_spot)
				AudioManager.play_sfx(&"sfx_float_plip", -4.0)
		elif t < 2.2:
			var frac := (t - 0.85) / 1.35
			crab.position = edge.lerp(inspect, frac) + Vector3(0.0, absf(sin(t * 22.0)) * 0.025, 0.0)
			crab.rotation = Vector3(sin(t * 22.0) * 0.08, look_yaw, 0.0)
			scuttling = true
		elif t < 5.5:
			var hop := maxf(sin((t - 2.2) * 8.0), 0.0) * 0.045 if (t > 2.3 and t < 3.6) else 0.0
			crab.position = inspect + Vector3(0.0, hop, 0.0)
			crab.rotation = Vector3(0.0, look_yaw + sin(t * 3.0) * 0.14, 0.0)
			snapping = true
			if not actor.has("snap1") and t > 2.35:
				actor["snap1"] = true
				AudioManager.play_sfx(&"sfx_reel_tick", 2.0)
			if not actor.has("snap2") and t > 2.75:
				actor["snap2"] = true
				AudioManager.play_sfx(&"sfx_reel_tick", 2.0)
		elif t < 6.6:
			var frac := (t - 5.5) / 1.1
			crab.position = inspect.lerp(edge, frac) + Vector3(0.0, absf(sin(t * 24.0)) * 0.025, 0.0)
			crab.rotation = Vector3(sin(t * 24.0) * 0.09, look_yaw, 0.0)
			scuttling = true
		elif t < 7.2:
			var frac := (t - 6.6) / 0.6
			crab.position = edge.lerp(water_spot, frac) + Vector3(0.0, sin(frac * PI) * 0.42, 0.0)
			crab.rotation = Vector3(0.0, look_yaw, -frac * 0.6)
		else:
			if crab.visible:
				crab.visible = false
				_world.splash_at(water_spot)
				_world.ripple_at(water_spot)
				AudioManager.play_sfx(&"sfx_float_plip")
		if legs_l != null and legs_r != null:
			var w := sin(t * 30.0) * 0.35 if scuttling else 0.0
			legs_l.rotation.x = w
			legs_r.rotation.x = -w
		if claw_l != null and claw_r != null:
			if snapping:
				var snap := absf(sin(t * 14.0)) * 0.55
				claw_l.rotation.z = 0.25 + snap
				claw_r.rotation.z = 0.25 + absf(cos(t * 14.0)) * 0.55
			else:
				claw_l.rotation.z = 0.05
				claw_r.rotation.z = 0.05)


## A cheeky coastal seagull swoops down onto the pier's left bollard, squawks
## while eyeing Darto's bucket, then dives over the waves to snatch a fish.
func pier_gull(on_pier: bool) -> float:
	var bird := _prop("prop_event_gull")
	bird.scale = Vector3.ONE * (SCALE_GULL * 0.82)
	var catch := bird.get_node("Catch") as Node3D
	catch.visible = false
	var perch := ground_point(-0.74, 0.48) + Vector3(0.0, 0.19, 0.0) if on_pier else ground_point(-0.85, 0.35)
	var from := place(-5.2, 2.2, 2.5)
	var dive_target := place(1.35, 1.95, 0.06)
	var away := place(5.8, 3.0, 2.4)
	var toward_bucket := ((_world.get_bucket_position() - perch) * Vector3(1.0, 0.0, 1.0)).normalized()
	AudioManager.play_sfx(&"event_gull_call")
	return _add(FishingEvents.PIER_GULL, [bird], PIER_GULL_SEC, func(actor: Dictionary, _delta: float) -> void:
		var t := float(actor["t"])
		var wing := 0.0
		if t < 1.35:
			var along := ease(t / 1.35, 0.6)
			bird.position = from.lerp(perch, along) + Vector3(0.0, sin(along * PI) * 0.35, 0.0)
			face_along(bird, perch - from)
			wing = 0.65 * sin(t * 18.0) * (1.0 - along * 0.6)
		elif t < 4.6:
			var ruff := maxf(sin((t - 1.55) * 14.0), 0.0) * 0.06 if (t > 1.55 and t < 2.65) else 0.0
			var shoo_hop := maxf(sin((t - 3.2) * 12.0), 0.0) * 0.08 if (t > 3.2 and t < 4.2) else 0.0
			bird.position = perch + Vector3(0.0, ruff + shoo_hop, 0.0)
			face_along(bird, toward_bucket)
			wing = 0.38 * sin(t * 22.0) if (ruff > 0.005 or shoo_hop > 0.005) else -0.25
			if not actor.has("squawk2") and t > 1.6:
				actor["squawk2"] = true
				AudioManager.play_sfx(&"event_gull_call", -2.0)
		elif t < 5.75:
			var along := ease((t - 4.6) / 1.15, 1.3)
			bird.position = perch.lerp(dive_target, along) + Vector3(0.0, sin(along * PI) * 0.4, 0.0)
			face_along(bird, dive_target - perch)
			wing = 0.55 * sin(t * 20.0)
		else:
			if not catch.visible:
				catch.visible = true
				_world.splash_at(dive_target)
				_world.ripple_at(dive_target)
				AudioManager.play_sfx(&"sfx_float_plip")
			var along := ease((t - 5.75) / (PIER_GULL_SEC - 5.75), 0.7)
			bird.position = dive_target.lerp(away, along)
			face_along(bird, away - dive_target)
			wing = 0.72 * sin(t * 20.0)
		(bird.get_node("WingL") as Node3D).rotation.x = -wing
		(bird.get_node("WingR") as Node3D).rotation.x = wing)


## A menacing dark shark fin slices past the pier... then ducks under and one
## of Dermaga Mawar's own sea fish pops up smugly to laugh at Darto.
func pier_shark_fin(fish: FishData, reveal_at: float) -> float:
	var fin := _prop("prop_event_fin")
	fin.scale = Vector3.ONE * SCALE_FIN
	var model: Node3D = null
	var player: AnimationPlayer = null
	var nodes: Array = [fin]
	if fish != null and fish.model_scene != null:
		model = fish.model_scene.instantiate() as Node3D
		add_child(model)
		var gloves := model.get_node_or_null("AccessoryMeshes/Gloves") as Node3D
		if gloves != null:
			gloves.visible = false
		player = model.get_node_or_null("AnimationPlayer") as AnimationPlayer
		model.scale = Vector3.ONE * SCALE_FISH * 1.75
		model.visible = false
		nodes.append(model)
	var side := 1.0 if _random.randf() < 0.5 else -1.0
	var start_x := -2.5 * side
	var stop_x := 0.85 * side
	var base_depth := _random.randf_range(1.75, 2.05)
	var stop_spot := place(stop_x, base_depth)
	var look := ((_darto - stop_spot) * Vector3(1.0, 0.0, 1.0)).normalized() - DioramaStyle.screen_in()
	if model != null:
		face_along(model, look)
	return _add(FishingEvents.PIER_SHARK_FIN, nodes, PIER_SHARK_FIN_SEC, func(actor: Dictionary, delta: float) -> void:
		var t := float(actor["t"])
		if t < reveal_at:
			var frac := t / reveal_at
			var cur_x := lerpf(start_x, stop_x, ease(frac, 0.8))
			var cur_depth := base_depth + sin(frac * PI * 1.5) * 0.35
			var rise := clampf(t / 0.45, 0.0, 1.0)
			var duck := clampf((t - (reveal_at - 0.35)) / 0.35, 0.0, 1.0)
			var pos := place(cur_x, cur_depth, lerpf(-0.35, 0.02, rise) - duck * 0.42)
			fin.position = pos
			var dir := DioramaStyle.screen_right() * side + DioramaStyle.screen_in() * (cos(frac * PI * 1.5) * 0.35)
			face_along(fin, dir)
			fin.rotation.x = sin(t * 5.0) * 0.08
			actor["wake_left"] = float(actor.get("wake_left", 0.0)) - delta
			if float(actor["wake_left"]) <= 0.0 and duck < 0.5:
				actor["wake_left"] = 0.36
				_spawn_ripple(pos)
		else:
			if fin.visible:
				fin.visible = false
				_world.splash_at(stop_spot)
				_world.ripple_at(stop_spot)
				AudioManager.play_sfx(&"sfx_float_plip")
			if model != null:
				var ft := t - reveal_at
				var dive_at := PIER_SHARK_FIN_SEC - reveal_at - 0.75
				var rise := clampf(ft / 0.38, 0.0, 1.0)
				var sink := clampf((ft - dive_at) / 0.5, 0.0, 1.0)
				model.visible = sink < 1.0
				model.position = stop_spot + Vector3(0.0, lerpf(-0.52, -0.05, rise) - sink * 0.6 + sin(t * 3.5) * 0.018, 0.0)
				if not actor.has("popped"):
					actor["popped"] = true
					_play(player, &"suwit_win")
					_world.splash_at(stop_spot, true)
					_world.ripple_at(stop_spot)
					AudioManager.play_sfx(&"sfx_large_splash", -10.0)
				if not actor.has("dived") and ft >= dive_at:
					actor["dived"] = true
					_play(player, &"fish_escape_jump")
					_world.splash_at(stop_spot, true)
					_world.ripple_at(stop_spot)
					AudioManager.play_sfx(&"sfx_large_splash", -9.0))


## A glowing trio of pastel ocean jellyfish pulses lazily past the pier planks.
func pier_jellyfish() -> float:
	var side := 1.0 if _random.randf() < 0.5 else -1.0
	var jellies: Array[Node3D] = []
	var bells: Array[Node3D] = []
	var tentacles: Array[Node3D] = []
	var specs: Array = [
		[1.0, 0.0, 1.85, 0.0],
		[0.84, 0.72, 2.25, 1.8],
		[0.74, -0.64, 1.55, 3.6],
	]
	for spec: Array in specs:
		var jelly := _prop("prop_event_jellyfish")
		jelly.scale = Vector3.ONE * SCALE_JELLYFISH * float(spec[0])
		jellies.append(jelly)
		bells.append(jelly.get_node_or_null("Bell") as Node3D)
		tentacles.append(jelly.get_node_or_null("Tentacles") as Node3D)
	return _add(FishingEvents.PIER_JELLYFISH, jellies, PIER_JELLYFISH_SEC, func(actor: Dictionary, delta: float) -> void:
		var t := float(actor["t"])
		var frac := t / PIER_JELLYFISH_SEC
		for index: int in jellies.size():
			var spec: Array = specs[index]
			var offset_x: float = float(spec[1])
			var depth: float = float(spec[2])
			var phase: float = float(spec[3])
			var across := lerpf(3.4 * side, -3.5 * side, frac) + offset_x * side + sin(t * 1.1 + phase) * 0.14
			var pulse := sin(t * 3.8 + phase)
			var jelly := jellies[index]
			jelly.position = place(across, depth + sin(t * 0.9 + phase) * 0.08, 0.05 + pulse * 0.03)
			jelly.rotation.y = atan2(DioramaStyle.screen_in().x, -DioramaStyle.screen_in().z) + sin(t + phase) * 0.15
			if bells[index] != null:
				bells[index].scale = Vector3(1.0 + pulse * 0.15, 1.0 - pulse * 0.14, 1.0 + pulse * 0.15)
			if tentacles[index] != null:
				tentacles[index].rotation.z = sin(t * 3.8 + phase - 0.8) * 0.25
		actor["ring_left"] = float(actor.get("ring_left", 0.0)) - delta
		if float(actor["ring_left"]) <= 0.0:
			actor["ring_left"] = 1.1
			_spawn_ripple(jellies[0].position))


## A red-and-white coastal buoy with a message capsule drifts past the pier
## within reach. Returns the drifting node so GRAB IT can track it.
func pier_buoy() -> Node3D:
	var item := _prop("prop_event_buoy")
	item.scale = Vector3.ONE * SCALE_BUOY
	var depth := _random.randf_range(1.48, 1.78)
	var side := 1.0 if _random.randf() < 0.5 else -1.0
	var from := place(3.9 * side, depth)
	var to := place(-4.1 * side, depth + 0.22)
	var duration := 12.0
	_add(FishingEvents.PIER_BUOY, [item], duration, func(actor: Dictionary, _delta: float) -> void:
		var t := float(actor["t"])
		if actor.has("collected_at"):
			var along := clampf((t - float(actor["collected_at"])) / 0.6, 0.0, 1.0)
			item.position = (actor["collected_from"] as Vector3).lerp(_world.get_bank_spot(), along) + Vector3(0.0, sin(along * PI) * 0.65, 0.0)
			item.scale = Vector3.ONE * SCALE_BUOY * (1.0 - along * 0.6)
			if along >= 1.0:
				actor["duration"] = t
			return
		item.position = from.lerp(to, t / duration) + Vector3(0.0, sin(t * 2.6) * 0.035 - 0.01, 0.0)
		item.rotation = Vector3(sin(t * 2.1) * 0.18, sin(t * 0.7) * 0.45, cos(t * 1.9) * 0.16))
	return item


## A brisk ocean squall: stronger wind-slanted rain over the pier and choppy
## sea ripples, cleanly restoring the rain emitter afterward.
func pier_squall(seconds: float) -> float:
	_rain.global_position = place(0.0, 2.4, 4.6)
	_rain.direction = Vector3(0.45, -1.0, 0.08).normalized()
	_rain.initial_velocity_min = 10.5
	_rain.initial_velocity_max = 12.5
	_rain.emitting = true
	AudioManager.play_sfx(&"event_rain", 1.5)
	return _add(FishingEvents.PIER_SQUALL, [], seconds, func(actor: Dictionary, delta: float) -> void:
		var t := float(actor["t"])
		if t > seconds - 1.0:
			_rain.emitting = false
		elif not actor.has("second_rain") and t > 5.5:
			actor["second_rain"] = true
			AudioManager.play_sfx(&"event_rain", 1.5)
		actor["ring_left"] = float(actor.get("ring_left", 0.0)) - delta
		if float(actor["ring_left"]) <= 0.0 and t < seconds - 1.0:
			actor["ring_left"] = 0.08
			_spawn_ripple(place(_random.randf_range(-3.8, 3.8), _random.randf_range(0.85, 5.5)))
		if t >= seconds - 0.05:
			_reset_rain())


## CepatCash's debt collector zooms right up to the front of the pier on a
## pearl-white speedboat in his green jacket with a megaphone, holds for
## `hold` seconds, and revs back out to sea.
func pier_collector(hold: float) -> float:
	var boat := _prop("prop_event_speedboat")
	boat.scale = Vector3.ONE * SCALE_SPEEDBOAT
	var rider := _prop("prop_event_collector")
	remove_child(rider)
	boat.add_child(rider)
	rider.position = Vector3(-0.08, 0.25, 0.0)
	var from := place(-5.6, 1.92, -0.02)
	var stop := place(-1.75, 1.92, -0.02)
	var to := place(5.6, 1.92, -0.02)
	var arrive := 2.1
	var depart := 2.0
	var length := arrive + hold + depart
	var toward_darto := (_darto - stop) * Vector3(1.0, 0.0, 1.0)
	var arrive_yaw := atan2(-(stop - from).z, (stop - from).x)
	var hold_yaw := atan2(-toward_darto.z, toward_darto.x)
	var depart_yaw := atan2(-(to - stop).z, (to - stop).x)
	return _add(FishingEvents.PIER_COLLECTOR, [boat], length, func(actor: Dictionary, delta: float) -> void:
		var t := float(actor["t"])
		if t < arrive:
			var frac := ease(t / arrive, 0.45)
			boat.position = from.lerp(stop, frac) + Vector3(0.0, sin(t * 6.0) * 0.02, 0.0)
			boat.rotation = Vector3(sin(t * 5.0) * 0.04, lerp_angle(arrive_yaw, hold_yaw, clampf((frac - 0.65) / 0.35, 0.0, 1.0)), lerpf(0.08, 0.0, frac))
			actor["wake_left"] = float(actor.get("wake_left", 0.0)) - delta
			if float(actor["wake_left"]) <= 0.0:
				actor["wake_left"] = 0.24
				_spawn_ripple(boat.position - (stop - from).normalized() * 0.75)
		elif t < arrive + hold:
			boat.position = stop + Vector3(0.0, sin(t * 3.0) * 0.03, 0.0)
			boat.rotation = Vector3(sin(t * 2.4) * 0.055, hold_yaw, sin(t * 3.0 + 0.6) * 0.045)
			if not actor.has("honk"):
				actor["honk"] = true
				_world.splash_at(stop)
				_world.ripple_at(stop)
				AudioManager.play_sfx(&"event_horn")
		else:
			var along := ease((t - arrive - hold) / depart, 1.7)
			if not actor.has("rev"):
				actor["rev"] = true
				_world.splash_at(stop, true)
				AudioManager.play_sfx(&"sfx_large_splash", -10.0)
			boat.position = stop.lerp(to, along) + Vector3(0.0, sin(t * 6.0) * 0.02, 0.0)
			boat.rotation = Vector3(sin(t * 5.0) * 0.04, lerp_angle(hold_yaw, depart_yaw, clampf(along * 2.5, 0.0, 1.0)), 0.09 * along)
			actor["wake_left"] = float(actor.get("wake_left", 0.0)) - delta
			if float(actor["wake_left"]) <= 0.0:
				actor["wake_left"] = 0.22
				_spawn_ripple(boat.position - (to - stop).normalized() * 0.75))


func _reset_rain() -> void:
	if _rain == null:
		return
	_rain.emitting = false
	_rain.direction = Vector3(0.05, -1.0, 0.0)
	_rain.initial_velocity_min = 8.0
	_rain.initial_velocity_max = 9.0


func _play(player: AnimationPlayer, animation: StringName) -> void:
	if player != null and player.has_animation(animation):
		player.play(animation, 0.15)


# --- Actors ------------------------------------------------------------------

func _prop(prop_id: String) -> Node3D:
	var node := (load(PROPS % prop_id) as PackedScene).instantiate() as Node3D
	add_child(node)
	return node


func _add(event_id: StringName, nodes: Array, duration: float, update: Callable) -> float:
	var actor := {"id": event_id, "nodes": nodes, "t": 0.0, "duration": duration, "update": update}
	_actors.append(actor)
	update.call(actor, 0.0)
	return duration


func _end(actor: Dictionary) -> void:
	_actors.erase(actor)
	if actor["id"] == FishingEvents.PIER_SQUALL or actor["id"] == FishingEvents.DRIZZLE:
		_reset_rain()
	for node: Variant in actor["nodes"]:
		if is_instance_valid(node):
			(node as Node).queue_free()
	actor_finished.emit(actor["id"])


# --- Rain --------------------------------------------------------------------

func _build_rain() -> void:
	var drop := BoxMesh.new()
	drop.size = Vector3(0.03, 0.42, 0.03)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(0.9, 0.95, 1.0, 0.6)
	drop.material = material
	_rain = CPUParticles3D.new()
	_rain.name = "Rain"
	_rain.mesh = drop
	_rain.amount = maxi(65, roundi(float(RAIN_DROPS) * DisplaySettings.particle_scale()))
	_rain.lifetime = 0.55
	_rain.emitting = false
	_rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_rain.emission_box_extents = Vector3(9.0, 0.1, 9.0)
	_rain.direction = Vector3(0.05, -1.0, 0.0)
	_rain.spread = 2.0
	_rain.gravity = Vector3.ZERO
	_rain.initial_velocity_min = 8.0
	_rain.initial_velocity_max = 9.0
	_rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_rain)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.43
	ring.outer_radius = 0.5
	ring.rings = 16
	ring.ring_segments = 3
	var base: StandardMaterial3D = RIPPLE_MAT
	for index: int in RAIN_RIPPLES:
		var ripple := MeshInstance3D.new()
		ripple.mesh = ring
		ripple.material_override = base.duplicate()
		ripple.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ripple.visible = false
		add_child(ripple)
		_ripples.append(ripple)
		_ripple_ages.append(1.0)


func _spawn_ripple(at: Vector3) -> void:
	var ripple := _ripples[_next_ripple]
	_ripple_ages[_next_ripple] = 0.0
	_next_ripple = (_next_ripple + 1) % _ripples.size()
	ripple.global_position = Vector3(at.x, _float_spot.y + 0.012, at.z)
	ripple.visible = true


func _update_ripples(delta: float) -> void:
	for index: int in _ripples.size():
		if not _ripples[index].visible:
			continue
		_ripple_ages[index] += delta
		var progress := _ripple_ages[index] / 0.8
		if progress >= 1.0:
			_ripples[index].visible = false
			continue
		var spread := lerpf(0.05, 0.4, ease(progress, 0.5))
		_ripples[index].scale = Vector3(spread, 0.04, spread)
		(_ripples[index].material_override as StandardMaterial3D).albedo_color.a = 0.5 * (1.0 - progress)
