class_name StoryController
extends Node
## Plays one story event (GDD 168.3, 173, 183): builds its stage, runs its
## steps one by one, and finishes it through StoryDirector.
##
## Lines wait for the player; pauses are silence that the comedy needs
## (GDD 159, 183.1). Holding the skip action finishes the event at once with
## every state change, unlock and route it would have made (GDD 173.11).

signal finished(event_id: StringName, skipped: bool)

const SETS: Dictionary = {
	"home": "res://generated/scenes/environment/env_home_set.tscn",
	"lake": "res://generated/scenes/environment/env_lake_set.tscn",
	"market": "res://generated/scenes/environment/env_market_set.tscn",
}
const PEOPLE: Dictionary = {
	"darto": "res://generated/scenes/characters/chr_darto.tscn",
	"rini": "res://generated/scenes/characters/chr_rini.tscn",
	"nisa": "res://generated/scenes/characters/chr_nisa.tscn",
	"bu_yati": "res://generated/scenes/characters/chr_bu_yati.tscn",
}
const PROP_PATH := "res://generated/scenes/props/%s.tscn"
const TITLE_HOLD_SEC := 3.2
const PHONE_IN_HAND_OFFSET := Vector3(0.0, -0.036, -0.012)
const PHONE_IN_HAND_ROTATION := Vector3(0.0, 0.0, 0.0)
## QA only: how long a line stays up when dialogue advances by itself.
const AUTO_STEP_SEC := 0.5

var event_id: StringName = &""

var _stage_root: Node3D
var _set_anchor: Node3D
var _actors_root: Node3D
var _props_root: Node3D
var _camera: DioramaCamera
var _ui: StoryUi
var _set: Node3D
var _actors: Dictionary = {}
var _actor_idle: Dictionary = {}
var _actor_base_yaw: Dictionary = {}
var _actor_target_yaw: Dictionary = {}
var _speaking_actor: String = ""
var _auto_talk_actor: String = ""
var _story_clock: float = 0.0
var _cameras: Dictionary = {}
var _timeline: Dictionary = {}
var _done: bool = false
var _waiting: bool = false
var _skip_hold: float = 0.0
var _touch_held: bool = false


func setup(stage_root: Node3D, ui: StoryUi) -> void:
	_stage_root = stage_root
	_set_anchor = stage_root.get_node("ActiveSetAnchor")
	_actors_root = stage_root.get_node("Actors")
	_props_root = stage_root.get_node("Props")
	_camera = stage_root.get_node("StoryCamera")
	_ui = ui
	_ui.advanced.connect(_on_advanced)


## Runs the event to its end. Await it.
func play(id: StringName) -> void:
	event_id = id
	_timeline = StoryTimelines.get_timeline(id)
	if _timeline.is_empty():
		GameLog.error(&"STORY", "no timeline", {"event": id})
		_finish(true)
		return
	AudioManager.set_music_state(StringName(_timeline.get("music", "silence")))
	AudioManager.set_ambience_state(StringName(_timeline.get("ambience", "silence")))
	_build_stage(str(_timeline.get("set", "none")))
	for step: Dictionary in _timeline.get("steps", []):
		if _done or not is_inside_tree():
			return
		await _run(step)
	# Leaving the scene some other way (quitting to the menu) does not count
	# as watching the event.
	if is_inside_tree():
		_finish(false)


func is_done() -> bool:
	return _done


func get_actor(who: String) -> Node3D:
	return _actors.get(who)


func _process(delta: float) -> void:
	if _done:
		return
	var dt := minf(delta, 0.1)
	_story_clock += dt
	_update_actor_acting(dt)
	var holding := _touch_held or Input.is_action_pressed(InputActions.UI_CONFIRM) or InputManager.get_action_strength_safe(&"fish_cast") > 0.0
	var needed := float(GameState.get_setting(&"skip_hold_sec"))
	_skip_hold = _skip_hold + delta if holding else 0.0
	_ui.set_skip_progress(_skip_hold / maxf(needed, 0.1) if _skip_hold > 0.15 else 0.0)
	if _skip_hold >= needed:
		skip()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch or event is InputEventMouseButton:
		_touch_held = event.is_pressed()


## Finishes now: the event still applies everything it would have applied.
func skip() -> void:
	if _done:
		return
	_finish(true)


# --- Steps ------------------------------------------------------------------

func _run(step: Dictionary) -> void:
	if step.has("cam"):
		# A cut leaves the phone behind; a message that follows reopens it.
		_ui.close_phone()
		_cut_to(str(step["cam"]))
	elif step.has("say"):
		var who := str(step["say"])
		_begin_speaking(who)
		_ui.show_line(StoryTimelines.speaker_name(StringName(who)), StoryTimelines.line_text(StringName(step["text"])))
		await _wait_for_advance()
		_end_speaking()
	elif step.has("phone"):
		_ui.show_phone_line(TextDb.t(StringName(step["phone"])))
		await _wait_for_advance()
	elif step.has("chat"):
		var who := str(step["chat"])
		_ui.show_chat(TextDb.t(StringName("speaker.%s" % who)) if who != "darto" else TextDb.t(&"speaker.darto"), StoryTimelines.line_text(StringName(step["text"])), who == "darto", StringName(who))
		await _wait_for_advance()
	elif step.has("note"):
		var keys: Array = step["note"]
		_ui.show_notification(TextDb.t(StringName(keys[0])), TextDb.t(StringName(keys[1])) if keys.size() > 1 else "")
		AudioManager.play_ui(&"ui_click")
		await _wait_for_advance()
	elif step.has("call"):
		_ui.show_call(TextDb.t(StringName("story.phone.%s" % step["call"])), StringName(step["call"]))
	elif step.has("close_phone"):
		_ui.close_phone()
	elif step.has("pause"):
		await _wait(float(step["pause"]))
	elif step.has("clip"):
		_play_clip(str(step["clip"]), StringName(step["name"]))
	elif step.has("show"):
		_set_actor_visible(str(step["show"]), true)
	elif step.has("hide"):
		_set_actor_visible(str(step["hide"]), false)
	elif step.has("sfx"):
		AudioManager.play_sfx(StringName(step["sfx"]))
	elif step.has("title"):
		_ui.show_title(TextDb.t(StringName(step["title"])), TextDb.t(StringName(step["sub"])) if step.has("sub") else "")
		await _wait(TITLE_HOLD_SEC)
		_ui.hide_title()
	elif step.has("unlock"):
		_ui.show_unlock(TextDb.t(StringName(step["unlock"])), TextDb.t(StringName(step["body"])) if step.has("body") else "",
			TextDb.t(StringName(step["button"])) if step.has("button") else TextDb.t(&"story.unlock.continue"))
		AudioManager.play_ui(&"ui_debt_ding")
		await _wait_for_advance()
		_ui.hide_unlock()
	elif step.has("fade"):
		await _ui.fade(str(step["fade"]) == "out")
	elif step.has("cut_black"):
		_ui.set_black(true)
		await _wait(0.6)
	elif step.has("stage"):
		_build_lake_road()
		await _ui.fade(false)
	_ui.clear_line_if(step)


func _wait_for_advance() -> void:
	_waiting = true
	var auto := 0.0
	while _waiting and not _done and is_inside_tree():
		await get_tree().process_frame
		if DebugService.is_auto_dialogue_enabled():
			auto += get_process_delta_time()
			if auto >= AUTO_STEP_SEC:
				_waiting = false
	if is_instance_valid(_ui):
		_ui.hide_line()


func _wait(seconds: float) -> void:
	var left := seconds
	while left > 0.0 and not _done and is_inside_tree():
		await get_tree().process_frame
		left -= get_process_delta_time()


func _on_advanced() -> void:
	_waiting = false


func _finish(skipped: bool) -> void:
	if _done:
		return
	_done = true
	_waiting = false
	StoryDirector.complete_event(event_id, skipped)
	finished.emit(event_id, skipped)


# --- Stage ------------------------------------------------------------------

## Builds `set_name` with the timeline's cast and props. `with_cast` false
## leaves the stage empty (a second set of the same event places its own).
func _build_stage(set_name: String, with_cast: bool = true) -> void:
	for child: Node in _set_anchor.get_children() + _actors_root.get_children() + _props_root.get_children():
		child.queue_free()
	_actors.clear()
	_actor_idle.clear()
	_actor_base_yaw.clear()
	_actor_target_yaw.clear()
	_speaking_actor = ""
	_auto_talk_actor = ""
	_set = null
	if SETS.has(set_name):
		_ui.set_backdrop(false)
		_set = (load(SETS[set_name]) as PackedScene).instantiate()
		_set_anchor.add_child(_set)
	elif with_cast:
		_ui.set_backdrop(true)
		_ui.set_black(false)
	else:
		_ui.set_backdrop(false)
	_cameras = _timeline.get("cameras", {})
	if not with_cast:
		return
	for actor: Dictionary in _timeline.get("actors", []):
		_spawn_actor(actor)
	for prop: Dictionary in _timeline.get("props", []):
		var node: Node3D = (load(PROP_PATH % prop["prop"]) as PackedScene).instantiate()
		_props_root.add_child(node)
		node.transform = _placement(prop)
	if _set != null:
		DioramaStyle.apply_daylight(_set, float(_timeline.get("hour", DioramaStyle.HOUR_DEFAULT)))
		if _set.has_node("Markers/CameraFocus"):
			_camera.frame_marker(_set.get_node("Markers/CameraFocus") as Node3D)


## The prologue's second shot: the road past the lake, wide, for the title.
## Only Darto has come; the home's cast stays home. (Re-spawning the
## timeline's cast here put Rini, who has no mark at the lake, on Darto's
## spot with him.)
func _build_lake_road() -> void:
	_build_stage("none", false)
	_ui.set_black(false)
	_set = (load(SETS["lake"]) as PackedScene).instantiate()
	_set_anchor.add_child(_set)
	_spawn_actor({"who": "darto", "marker": "DartoSpot", "clip": "idle_home"})
	_camera.frame_marker(_set.get_node("Markers/StoryWide") as Node3D)
	AudioManager.set_ambience_state(&"lake")


func _spawn_actor(actor: Dictionary) -> void:
	var who := str(actor["who"])
	var node: Node3D
	if PEOPLE.has(who):
		node = (load(PEOPLE[who]) as PackedScene).instantiate()
	else:
		var fish := GameData.get_fish(StringName(who))
		if fish == null:
			return
		node = fish.model_scene.instantiate()
		var gloves := node.get_node_or_null("AccessoryMeshes/Gloves") as Node3D
		if gloves != null:
			gloves.visible = false
	_actors_root.add_child(node)
	# A character built smaller (Nisa) keeps its own scale on its mark.
	var built_scale := node.scale
	node.transform = _placement(actor)
	node.scale = built_scale * float(actor.get("scale", 1.0))
	node.visible = not bool(actor.get("hidden", false))
	_actors[who] = node
	_actor_base_yaw[who] = node.rotation.y
	_actor_target_yaw[who] = node.rotation.y
	if actor.has("clip"):
		_play_clip(who, StringName(actor["clip"]))


## Where something stands: on a set marker, or relative to one ("spot").
## Offsets are in screen terms [across, up, out]: across runs to the right
## of the screen, out into the picture (VISUAL_STYLE_GUIDE 2.2). A "face"
## of camera, in, left or right turns a person to look that way; a fish
## ("fish": true) turns its belly that way. "yaw" adds degrees.
func _placement(entry: Dictionary) -> Transform3D:
	if entry.has("marker") and _set != null:
		return (_set.get_node("Markers/%s" % entry["marker"]) as Node3D).transform
	var origin := Vector3.ZERO
	if entry.has("spot") and _set != null:
		origin = (_set.get_node("Markers/%s" % entry["spot"]) as Node3D).position
	var offset: Array = entry.get("offset", [0, 0, 0])
	var place := origin + DioramaStyle.screen_right() * float(offset[0]) + Vector3(0.0, float(offset[1]), 0.0) + DioramaStyle.screen_in() * float(offset[2])
	var yaw := deg_to_rad(float(entry.get("yaw", 0.0)))
	if entry.has("face"):
		yaw += facing_yaw(str(entry["face"]), bool(entry.get("fish", false)))
	return Transform3D(Basis(Vector3.UP, yaw), place)


## The yaw that turns a person (facing -Z) or a standing fish (belly +X)
## toward a screen direction.
static func facing_yaw(face: String, fish: bool) -> float:
	var direction := -DioramaStyle.screen_in()
	match face:
		"in":
			direction = DioramaStyle.screen_in()
		"left":
			direction = -DioramaStyle.screen_right()
		"right":
			direction = DioramaStyle.screen_right()
		"camera_left":
			direction = (-DioramaStyle.screen_in() - DioramaStyle.screen_right()).normalized()
		"camera_right":
			direction = (-DioramaStyle.screen_in() + DioramaStyle.screen_right()).normalized()
	return atan2(-direction.z, direction.x) if fish else atan2(-direction.x, -direction.z)


## A shot is a framing of the same fixed diorama camera (GDD 173.1): a focus
## marker of the set, or a point relative to a spot with a frame width.
## "glide" eases there instead of cutting (a cut under Reduced Motion).
func _cut_to(name: String) -> void:
	var spec: Dictionary = _cameras.get(name, {})
	if spec.is_empty() or _set == null:
		return
	if spec.has("focus"):
		var marker := _set.get_node_or_null("Markers/%s" % spec["focus"]) as Node3D
		if marker == null:
			return
		if bool(spec.get("glide", false)):
			_camera.glide_to(DioramaCamera.marker_focus(marker), DioramaCamera.marker_width(marker))
		else:
			_camera.frame_marker(marker)
		return
	var base := Vector3.ZERO
	if spec.has("spot"):
		base = (_set.get_node("Markers/%s" % spec["spot"]) as Node3D).position
	var offset: Array = spec.get("offset", [0, 0, 0])
	var focus := base + DioramaStyle.screen_right() * float(offset[0]) + Vector3(0.0, float(offset[1]), 0.0) + DioramaStyle.screen_in() * float(offset[2])
	var width := float(spec.get("width", DioramaStyle.WIDTH_DEFAULT))
	if bool(spec.get("glide", false)):
		_camera.glide_to(focus, width)
	else:
		_camera.frame(focus, float(spec.get("width_portrait", width)))


func _play_clip(who: String, clip: StringName) -> void:
	var actor: Node3D = _actors.get(who)
	if actor == null:
		return
	var player := actor.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if player != null and player.has_animation(clip):
		player.play(clip, 0.18)
		var anim := player.get_animation(clip)
		if clip == &"stand_shock" and player.has_animation(&"market_idle"):
			_actor_idle[who] = &"market_idle"
			player.queue(&"market_idle")
		elif anim != null and anim.loop_mode != Animation.LOOP_NONE:
			_actor_idle[who] = clip
		elif _actor_idle.has(who):
			var idle_clip: StringName = _actor_idle[who]
			if idle_clip != &"" and player.has_animation(idle_clip):
				player.queue(idle_clip)
	_hold_phone(actor, String(clip).contains("phone"))


## Phone clips put a phone in the right hand; other clips put it away.
func _hold_phone(actor: Node3D, holding: bool) -> void:
	var skeleton := actor.find_child("Skeleton3D", true, false) as Skeleton3D
	if skeleton == null or skeleton.find_bone("hand_r") < 0:
		return
	var grip := skeleton.get_node_or_null("PhoneGrip") as BoneAttachment3D
	if grip == null:
		if not holding:
			return
		grip = BoneAttachment3D.new()
		grip.name = "PhoneGrip"
		grip.bone_name = "hand_r"
		skeleton.add_child(grip)
		var phone: Node3D = (load(PROP_PATH % "prop_phone") as PackedScene).instantiate()
		phone.name = "Phone"
		grip.add_child(phone)
		phone.position = PHONE_IN_HAND_OFFSET
		phone.rotation_degrees = PHONE_IN_HAND_ROTATION
	grip.visible = holding


func _set_actor_visible(who: String, shown: bool) -> void:
	var actor: Node3D = _actors.get(who)
	if actor == null:
		return
	var was_hidden := not actor.visible
	actor.visible = shown
	if shown and was_hidden and not PEOPLE.has(who) and not DioramaMotion.is_reduced():
		# Dramatic water-burst splash leap when a fish pops up in the lake!
		var base_pos := actor.position
		actor.position = base_pos + Vector3(0.0, -0.42, 0.0)
		var tw := actor.create_tween()
		tw.tween_property(actor, "position", base_pos + Vector3(0.0, 0.34, 0.0), 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(actor, "position", base_pos + Vector3(0.0, 0.06, 0.0), 0.22).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		var splash_pos := actor.global_position + Vector3(0.0, 0.42, 0.0)
		SpotDuelWorld.spawn_shockwave_on(_props_root, splash_pos, UiTokens.CREAM_50, 0.12, 1.1, 0.55)
		SpotDuelWorld.spawn_burst_on(_props_root, splash_pos, Color("d8f3f8"), 18, 3.8, 7.5, 0.055, 0.52)


## Brings dialogue beats alive: pops the active speaker with gentle bounce and
## turns listeners subtly toward whoever is talking (never drifting positions).
func _begin_speaking(who: String) -> void:
	_speaking_actor = who
	_auto_talk_actor = ""
	if DioramaMotion.is_reduced():
		return
	var speaker: Node3D = _actors.get(who)
	if speaker != null and speaker.visible:
		DioramaMotion.stretch(speaker, 0.085)
		var player := speaker.get_node_or_null("AnimationPlayer") as AnimationPlayer
		if player != null and player.current_animation == &"sit_lake" and player.has_animation(&"sit_talk"):
			player.play(&"sit_talk", 0.16)
			_auto_talk_actor = who
	if _actors.size() < 2 or speaker == null or not speaker.visible:
		return
	var fish_speaking := not PEOPLE.has(who)
	for other: String in _actors:
		if not PEOPLE.has(other):
			continue
		var node: Node3D = _actors[other]
		var base_yaw: float = float(_actor_base_yaw.get(other, node.rotation.y))
		if other == who:
			_actor_target_yaw[other] = base_yaw
			continue
		var to_speaker := (speaker.global_position - node.global_position) * Vector3(1.0, 0.0, 1.0)
		if to_speaker.length_squared() < 0.001:
			_actor_target_yaw[other] = base_yaw
			continue
		var look_yaw := atan2(-to_speaker.x, -to_speaker.z)
		var seated := String(_actor_idle.get(other, &"")).begins_with("sit_")
		if fish_speaking and not seated:
			# Standing actors (Darto after jumping up) whip around to face Don Arowana!
			_actor_target_yaw[other] = look_yaw
		else:
			# Seated actors turn smoothly within chair-safe angles (no backrest clipping).
			var max_turn := 0.62 if fish_speaking else 0.45
			var diff := clampf(wrapf(look_yaw - base_yaw, -PI, PI), -max_turn, max_turn)
			_actor_target_yaw[other] = base_yaw + diff


func _end_speaking() -> void:
	if _auto_talk_actor != "":
		var actor: Node3D = _actors.get(_auto_talk_actor)
		var idle_clip: StringName = _actor_idle.get(_auto_talk_actor, &"")
		if actor != null and idle_clip != &"":
			var player := actor.get_node_or_null("AnimationPlayer") as AnimationPlayer
			if player != null and player.current_animation == &"sit_talk" and player.has_animation(idle_clip):
				player.play(idle_clip, 0.22)
		_auto_talk_actor = ""
	_speaking_actor = ""


func _update_actor_acting(dt: float) -> void:
	var reduced := DioramaMotion.is_reduced()
	for who: String in _actors:
		var node: Node3D = _actors[who]
		if not is_instance_valid(node) or not PEOPLE.has(who):
			continue
		var base_yaw: float = float(_actor_base_yaw.get(who, node.rotation.y))
		var target_yaw: float = base_yaw if reduced else float(_actor_target_yaw.get(who, base_yaw))
		node.rotation.y = lerp_angle(node.rotation.y, target_yaw, minf(dt * 6.5, 1.0))
		if not reduced and _speaking_actor == who and node.visible:
			node.rotation.z = lerpf(node.rotation.z, sin(_story_clock * 7.5) * 0.065, minf(dt * 10.0, 1.0))
		else:
			node.rotation.z = lerpf(node.rotation.z, 0.0, minf(dt * 8.0, 1.0))
