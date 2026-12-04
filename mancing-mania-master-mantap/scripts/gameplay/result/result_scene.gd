extends Node
## Root of result.tscn (GDD 88, 166, 168.11): Darto and the fish on the bank,
## the result in large type, the fish's line and Darto's answer, then
## CONTINUE back to the lake.

const FIRST_BOSS_WIN_KEY := &"arowana_first_win_seen"

@onready var _controller: ResultController = $ResultController
@onready var _darto: Node3D = $World/DartoResultPose
@onready var _bucket: Node3D = $World/Bucket
@onready var _fish_anchor: Node3D = $World/FishResultPose
@onready var _camera: DioramaCamera = $World/ResultCamera
@onready var _safe_root: Control = $ResultCanvas/SafeRoot
@onready var _title: Label = $ResultCanvas/SafeRoot/ResultTitle
@onready var _detail: Label = $ResultCanvas/SafeRoot/DetailLabel
@onready var _continue: GameButton = $ResultCanvas/SafeRoot/ContinueButton

var _dialogue: DialogueBox
var _rematch_button: GameButton
var _result_data: Dictionary = {}
var _dialogue_done: bool = false
var _ad_busy: bool = false
var _water_spot: Vector3 = Vector3.ZERO
var _escape_dir: Vector3 = Vector3.ZERO
var _toward_dir: Vector3 = Vector3.ZERO


func _ready() -> void:
	var result: Dictionary = SceneRouter.get_context().get("result", {})
	if result.is_empty():
		result = {"duel_id": &"boxing", "fish_id": &"catfish_bruiser", "player_won": true, "duration_sec": 0.0, "seed": 0, "metrics": {}}
	_result_data = result
	_controller.setup_result(result)
	_dialogue = DialogueBox.new()
	_dialogue.name = "DialogueBox"
	add_child(_dialogue)

	var fish := GameData.get_fish(result["fish_id"])
	var won: bool = result["player_won"]
	var is_gauntlet := _is_gauntlet_result()
	var gauntlet_stage := int(result.get("gauntlet_stage", 0))
	var gauntlet_total := int(result.get("gauntlet_total", PostgameSystem.LEGEND_GAUNTLET_STAGES.size()))
	var gauntlet_champion := is_gauntlet and won and (gauntlet_stage + 1 >= gauntlet_total)
	# Wrap is switched on before any text goes in: a label without wrap takes
	# its whole one-line width as its minimum size, and a long fish name would
	# then push the line off a narrow phone no matter what size layout gives it.
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if gauntlet_champion:
		_title.text = TextDb.t(&"postgame.gauntlet.champion.title")
	else:
		_title.text = TextDb.t(&"duel.result.win.title" if won else &"duel.result.loss.title")
	UiSkin.sign_text(_title, UiTokens.FONT_HERO + 10, UiTokens.SUN_500 if won else UiTokens.CREAM_50, 14)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail.text = _build_detail_text(fish, won, is_gauntlet, gauntlet_stage, gauntlet_total, gauntlet_champion)
	UiTokens.outline_text(_detail, UiTokens.FONT_HEADER)
	_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if is_gauntlet and won:
		if gauntlet_champion:
			_continue.text = TextDb.t(&"postgame.gauntlet.claim_prize")
		else:
			_continue.text = TextDb.tf(&"postgame.gauntlet.next", {"next": gauntlet_stage + 2, "total": gauntlet_total})
	else:
		_continue.text = TextDb.t(&"duel.result.continue")
	_continue.theme_type_variation = UiTokens.TYPE_CTA_BUTTON
	_continue.icon_id = IconPainter.TROPHY if gauntlet_champion else IconPainter.PLAY
	_continue.pressed.connect(_on_continue_pressed)
	_continue.disabled = true

	_rematch_button = GameButton.new()
	_rematch_button.name = "RematchAdButton"
	_rematch_button.text = TextDb.t(&"result.ad.rematch")
	_rematch_button.theme_type_variation = UiTokens.TYPE_ACCENT_BUTTON
	_rematch_button.icon_id = IconPainter.RETRY
	_rematch_button.visible = false
	_rematch_button.disabled = true
	_rematch_button.pressed.connect(_on_rematch_pressed)
	_safe_root.add_child(_rematch_button)
	AdManager.rewarded_availability_changed.connect(_on_rewarded_availability_changed)

	_safe_root.resized.connect(_layout)
	_layout.call_deferred()

	_stage_cast(won)
	var model: Node3D = fish.model_scene.instantiate()
	_fish_anchor.add_child(model)
	var gloves := model.get_node_or_null("AccessoryMeshes/Gloves") as Node3D
	if gloves != null:
		gloves.visible = false
	# Win: fish leaps into the bucket and Darto jumps for joy.
	# Loss: fish leaps back into the lake and Darto slumps in sad disappointment.
	var fish_player := model.get_node("AnimationPlayer") as AnimationPlayer
	if won:
		_play_darto_win()
		_play_bucket_jump(model, fish_player)
	else:
		_play_darto_lose()
		_play_escape_jump(model, fish_player)
	var spot := GameData.get_location(GameState.get_current_location())
	AudioManager.set_ambience_state(spot.ambience if spot != null else &"lake")
	AudioManager.set_music_state(&"result")
	AudioManager.play_ui(&"ui_sell" if won else &"ui_back")

	var first_boss_win := won and fish.id == ContentIds.BOSS_FISH_ID and not bool(GameState.get_story_value(FIRST_BOSS_WIN_KEY))
	_dialogue.play(FishDialogue.after_duel(fish.id, won, int(result.get("seed", 0)), first_boss_win))
	await _dialogue.finished
	if not is_inside_tree():
		return
	if first_boss_win:
		# The exchange is the story event (GDD 173.8), so it never plays twice.
		StoryDirector.complete_event(&"story_arowana_first_win", false)
		SaveManager.save_game(&"story")
	_dialogue_done = true
	_continue.disabled = false
	_refresh_rematch_button()
	_layout()
	InputManager.give_focus(_continue)


func _exit_tree() -> void:
	if AdManager.rewarded_availability_changed.is_connected(_on_rewarded_availability_changed):
		AdManager.rewarded_availability_changed.disconnect(_on_rewarded_availability_changed)


func _result_catch_seed() -> int:
	var catch_info: Dictionary = _result_data.get("catch", {})
	if catch_info.has("seed"):
		return int(catch_info["seed"])
	return int(_result_data.get("seed", 0))


func _can_offer_rematch() -> bool:
	if bool(_result_data.get("player_won", false)):
		return false
	if bool(_result_data.get("rematch_used", false)):
		return false
	var duel_id: StringName = _result_data.get("duel_id", &"")
	var fish_id: StringName = _result_data.get("fish_id", &"")
	if not ContentIds.DUEL_IDS.has(duel_id) or GameData.get_fish(fish_id) == null:
		return false
	return AdManager.can_offer_rematch(_result_catch_seed())


func _refresh_rematch_button() -> void:
	if not is_instance_valid(_rematch_button):
		return
	var show_rematch := _dialogue_done and not _ad_busy and _can_offer_rematch()
	_rematch_button.visible = show_rematch
	_rematch_button.disabled = not show_rematch


func _on_rewarded_availability_changed(_ready: bool) -> void:
	_refresh_rematch_button()
	_layout()


func _on_rematch_pressed() -> void:
	if _ad_busy or not _can_offer_rematch():
		return
	_ad_busy = true
	_continue.disabled = true
	_rematch_button.disabled = true
	var earned := await AdManager.show_rewarded(&"duel_rematch")
	if not is_inside_tree():
		return
	_ad_busy = false
	if not earned:
		_continue.disabled = false
		_refresh_rematch_button()
		return
	var catch_seed := _result_catch_seed()
	var fish_id: StringName = _result_data.get("fish_id", &"")
	var duel_id: StringName = _result_data.get("duel_id", &"")
	AdManager.mark_rematch_used(catch_seed)
	var restored_catch: Dictionary = _result_data.get("catch", {}).duplicate(true)
	restored_catch["fish_id"] = fish_id
	restored_catch["rematch_used"] = true
	if not restored_catch.has("seed"):
		restored_catch["seed"] = catch_seed
	GameState.current_catch = restored_catch
	GameState.current_fish = fish_id
	GameState.current_duel = duel_id
	SceneRouter.goto_duel(duel_id, fish_id)


func _is_gauntlet_result() -> bool:
	return _result_data.has("gauntlet_stage") and GameState.is_legend_gauntlet_active()


func _build_detail_text(
	fish: FishData,
	won: bool,
	is_gauntlet: bool,
	gauntlet_stage: int,
	gauntlet_total: int,
	gauntlet_champion: bool
) -> String:
	var fish_upper := fish.get_display_name().to_upper()
	if is_gauntlet:
		if gauntlet_champion:
			return TextDb.tf(&"postgame.gauntlet.champion.detail", {
				"reward": Money.format_rp(PostgameSystem.GAUNTLET_REWARD),
			})
		if won:
			return TextDb.tf(&"postgame.gauntlet.stage_win", {
				"stage": gauntlet_stage + 1,
				"total": gauntlet_total,
				"fish": fish_upper,
			})
		return TextDb.tf(&"postgame.gauntlet.stage_loss", {
			"stage": gauntlet_stage + 1,
			"total": gauntlet_total,
		})
	if not won:
		return ""
	var line := TextDb.tf(&"result.detail.win", {"fish": fish_upper})
	var streak := int(_result_data.get("streak", 0))
	if streak >= 3:
		line += "  •  " + TextDb.tf(&"result.detail.streak", {"count": streak})
	if int(_result_data.get("orders_completed_now", 0)) > 0:
		line += "\n" + TextDb.t(&"result.detail.order_done")
	return line


func _on_continue_pressed() -> void:
	if _ad_busy:
		return
	if _is_gauntlet_result():
		if bool(_result_data.get("player_won", false)):
			var adv := PostgameSystem.advance_gauntlet_on_win()
			if bool(adv.get("finished", false)):
				_controller.continue_to_market()
				return
			var next_stage := int(adv.get("next_stage", 0))
			var stage_data := PostgameSystem.prepare_gauntlet_stage(next_stage)
			SceneRouter.goto_duel(stage_data["duel_id"], stage_data["fish_id"])
			return
		GameState.clear_legend_gauntlet(true)
	if AdManager.is_ads_enabled():
		_ad_busy = true
		_continue.disabled = true
		if is_instance_valid(_rematch_button):
			_rematch_button.disabled = true
		await AdManager.maybe_show_interstitial(&"result_exit")
		if not is_inside_tree():
			return
		_ad_busy = false
	_controller.continue_from_result()


## Darto stands at his fishing spot facing the camera, the bucket on his
## left on screen and the fish on his right, the lake behind (GDD 88).
func _stage_cast(won: bool) -> void:
	# The result plays out at the spot where the fish was caught.
	var stage := SpotSet.swap_in(get_node("World/ResultStageAnchor") as Node3D, GameState.get_current_location())
	var markers := stage.get_node("Markers")
	var spot := (markers.get_node("DartoSpot") as Node3D).position
	var float_marker := markers.get_node_or_null("FloatSpot") as Node3D
	_water_spot = float_marker.position if float_marker != null else spot + DioramaStyle.screen_in() * 2.55
	var right := DioramaStyle.screen_right()
	_toward_dir = -DioramaStyle.screen_in()
	_darto.transform = Transform3D(Basis(Vector3.UP, atan2(-_toward_dir.x, -_toward_dir.z)), spot)
	_bucket.position = spot - right * 0.42 + _toward_dir * 0.05
	_bucket.rotation = Vector3.ZERO
	_fish_anchor.position = spot + right * 0.5 + _toward_dir * 0.05
	var to_water := _water_spot - _fish_anchor.position
	to_water.y = 0.0
	_escape_dir = to_water.normalized() if to_water.length_squared() > 0.001 else DioramaStyle.screen_in()
	if won:
		# Face toward the bucket so the leap arcs cleanly nose-first into it.
		var to_bucket := _bucket.position - _fish_anchor.position
		to_bucket.y = 0.0
		var bucket_dir := to_bucket.normalized() if to_bucket.length_squared() > 0.001 else -right
		_fish_anchor.rotation.y = atan2(-bucket_dir.z, bucket_dir.x)
	else:
		# An escaping fish faces out into the lake/pond so its leap lands in the water.
		_fish_anchor.rotation.y = atan2(-_escape_dir.z, _escape_dir.x)
	_camera.set_hud_insets(Vector2(110.0, 190.0))
	_camera.frame(spot + Vector3(0.0, 0.35, 0.0) + right * 0.05, 5.6)


## Leaps the defeated fish in a high comedic arc across the bank and nose-first
## into Darto's bucket, leaving its tail wiggling above the rim.
func _play_bucket_jump(model: Node3D, player: AnimationPlayer) -> void:
	var belly_clearance := 0.11
	var nose_extent := 0.36
	var body := model.get_node_or_null("BodyMeshes/Body") as MeshInstance3D
	if body != null:
		var aabb := body.get_aabb()
		belly_clearance = clampf(-aabb.position.y, 0.08, 0.22)
		nose_extent = clampf(aabb.position.x + aabb.size.x, 0.24, 0.55)
	var start_pos := _fish_anchor.position + Vector3(0.0, belly_clearance, 0.0)
	_fish_anchor.position = start_pos
	var shadow := model.get_node_or_null("ShadowBlob") as Node3D
	if shadow != null:
		shadow.position.y = DioramaStyle.CHARACTER_SHADOW_Y - belly_clearance
	if player.has_animation(&"fish_idle_water"):
		player.speed_scale = 1.0
		player.play(&"fish_idle_water")

	var reduced := DioramaMotion.is_reduced()
	var rim_pos := _bucket.position + Vector3(0.0, 0.20, 0.0)
	var plunge_y := _bucket.position.y + 0.165
	var settle_y := _bucket.position.y + 0.195
	var bucket_scale := clampf(0.15 / nose_extent, 0.28, 0.44)
	var arc_height := 0.38 if reduced else 0.76
	var forward_bow := _toward_dir * (0.14 if reduced else 0.26)
	var jump_sec := 0.52 if reduced else 0.68

	var tween := create_tween()
	# Brief beat while the scene fades in so the fish is clearly seen before jumping.
	tween.tween_interval(0.22)
	# Cartoon squash-crouch anticipation before launching.
	tween.tween_property(model, "scale", Vector3(1.14, 0.78, 1.12), 0.12).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(_fish_anchor, "position:y", start_pos.y - 0.03, 0.12).set_ease(Tween.EASE_OUT)
	tween.tween_callback(func() -> void:
		if not is_inside_tree() or not is_instance_valid(model):
			return
		if is_instance_valid(shadow):
			shadow.visible = false
		if is_instance_valid(player) and player.has_animation(&"fish_hooked_pull"):
			player.speed_scale = 1.35
			player.play(&"fish_hooked_pull", 0.06)
		AudioManager.play_sfx(&"sfx_cast_whoosh", -8.0))
	tween.tween_method(func(t: float) -> void:
		if not is_instance_valid(model):
			return
		var pos := start_pos.lerp(rim_pos, t)
		pos += forward_bow * sin(t * PI)
		pos.y += sin(t * PI) * arc_height
		_fish_anchor.position = pos
		model.rotation.z = deg_to_rad(lerpf(56.0, -86.0, ease(t, 1.15)))
		var shrink_t := clampf((t - 0.55) / 0.45, 0.0, 1.0)
		var s := lerpf(1.0, bucket_scale, shrink_t * shrink_t)
		var stretch := maxf(1.0 - t * 3.0, 0.0) * 0.16
		model.scale = Vector3(s * (1.0 + stretch), s * (1.0 - stretch * 0.45), s * (1.0 - stretch * 0.45)),
		0.0, 1.0, jump_sec)
	# Plop inside the bucket: splash droplets, bucket squash/wobble, Darto cheer, and tail wiggle.
	tween.tween_callback(func() -> void:
		if not is_inside_tree() or not is_instance_valid(model):
			return
		model.rotation.z = deg_to_rad(-86.0)
		model.scale = Vector3.ONE * bucket_scale
		_spawn_bucket_splash(_bucket.global_position + Vector3(0.0, 0.20, 0.0))
		DioramaMotion.squash(_bucket, 0.20, 0.34)
		if not reduced:
			var wobble := create_tween()
			wobble.tween_property(_bucket, "rotation:z", deg_to_rad(8.0), 0.08).set_ease(Tween.EASE_OUT)
			wobble.tween_property(_bucket, "rotation:z", deg_to_rad(-5.0), 0.11).set_trans(Tween.TRANS_SINE)
			wobble.tween_property(_bucket, "rotation:z", deg_to_rad(2.0), 0.10).set_trans(Tween.TRANS_SINE)
			wobble.tween_property(_bucket, "rotation:z", 0.0, 0.10).set_ease(Tween.EASE_OUT)
		var darto_rig := _darto.get_node_or_null("Rig") as Node3D
		if darto_rig != null:
			DioramaMotion.stretch(darto_rig, 0.11, 0.28)
		if not reduced:
			_spawn_win_sparkles(_darto.global_position + Vector3(0.0, 0.94, 0.0))
		if is_instance_valid(player) and player.has_animation(&"fish_hooked_pull"):
			player.speed_scale = 0.55
			player.play(&"fish_hooked_pull", 0.12))
	tween.tween_property(_fish_anchor, "position:y", plunge_y, 0.08).set_ease(Tween.EASE_IN)
	tween.tween_property(_fish_anchor, "position:y", settle_y, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Darto hops cheerfully in celebration after winning a duel.
func _play_darto_win() -> void:
	var darto_rig := _darto.get_node_or_null("Rig") as Node3D
	if darto_rig == null:
		return
	var darto_player := darto_rig.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if darto_player == null:
		return
	if DioramaMotion.is_reduced():
		if darto_player.has_animation(&"suwit_win"):
			darto_player.play(&"suwit_win")
			darto_player.queue(&"market_idle")
		else:
			darto_player.play(&"market_idle")
		return
	if darto_player.has_animation(&"result_win_jump"):
		darto_player.speed_scale = 0.92
		darto_player.play(&"result_win_jump", 0.10)
		var pulse := create_tween()
		pulse.tween_interval(0.32)
		pulse.tween_callback(func() -> void:
			if is_inside_tree() and is_instance_valid(darto_rig):
				DioramaMotion.stretch(darto_rig, 0.09, 0.26))
		pulse.tween_interval(0.36)
		pulse.tween_callback(func() -> void:
			if is_inside_tree() and is_instance_valid(darto_rig):
				DioramaMotion.squash(darto_rig, 0.07, 0.24))
	elif darto_player.has_animation(&"dance_win"):
		darto_player.play(&"dance_win")
	else:
		darto_player.play(&"market_idle")


## Darto slumps sadly and shakes his head in disappointment after losing a duel.
func _play_darto_lose() -> void:
	var darto_rig := _darto.get_node_or_null("Rig") as Node3D
	if darto_rig == null:
		return
	var darto_player := darto_rig.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if darto_player == null:
		return
	var reduced := DioramaMotion.is_reduced()
	if darto_player.has_animation(&"result_lose_sad"):
		darto_player.speed_scale = 1.0
		darto_player.play(&"result_lose_sad", 0.08)
		if darto_player.has_animation(&"result_lose_loop"):
			darto_player.queue(&"result_lose_loop")
	elif darto_player.has_animation(&"dance_lose"):
		darto_player.play(&"dance_lose")
	else:
		darto_player.play(&"market_idle")
	if not reduced:
		var slump := create_tween()
		slump.tween_interval(0.76)
		slump.tween_callback(func() -> void:
			if not is_inside_tree() or not is_instance_valid(darto_rig):
				return
			DioramaMotion.squash(darto_rig, 0.14, 0.44)
			_spawn_sad_sigh(_darto.global_position + Vector3(0.0, 0.80, 0.0)))


const RIPPLE_MAT := preload("res://generated/materials/mat_water_ripple.tres")

static var _win_spark_mesh: BoxMesh
static var _win_spark_mat: StandardMaterial3D
static var _sigh_mesh: SphereMesh
static var _sigh_mat: StandardMaterial3D
static var _drop_small_mesh: SphereMesh
static var _drop_large_mesh: SphereMesh
static var _ripple_ring_mesh: TorusMesh


func _spawn_win_sparkles(at: Vector3) -> void:
	var world := get_node_or_null("World") as Node3D
	if world == null:
		return
	if _win_spark_mesh == null:
		_win_spark_mesh = BoxMesh.new()
		_win_spark_mesh.size = Vector3(0.032, 0.032, 0.032)
	if _win_spark_mat == null:
		_win_spark_mat = StandardMaterial3D.new()
		_win_spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_win_spark_mat.albedo_color = DioramaStyle.BUTTER
	var sparks := CPUParticles3D.new()
	sparks.mesh = _win_spark_mesh
	sparks.material_override = _win_spark_mat
	sparks.amount = maxi(6, roundi(14.0 * DisplaySettings.particle_scale()))
	sparks.one_shot = true
	sparks.explosiveness = 0.90
	sparks.lifetime = 0.72
	sparks.direction = Vector3.UP
	sparks.spread = 65.0
	sparks.initial_velocity_min = 0.9
	sparks.initial_velocity_max = 1.9
	sparks.gravity = Vector3(0.0, -4.5, 0.0)
	sparks.angular_velocity_min = -240.0
	sparks.angular_velocity_max = 240.0
	sparks.scale_amount_min = 0.6
	sparks.scale_amount_max = 1.25
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(sparks)
	sparks.global_position = at
	sparks.emitting = true
	var cleanup := create_tween()
	cleanup.tween_interval(0.85)
	cleanup.tween_callback(func() -> void:
		if is_instance_valid(sparks):
			sparks.queue_free())


func _spawn_sad_sigh(at: Vector3) -> void:
	var world := get_node_or_null("World") as Node3D
	if world == null:
		return
	if _sigh_mesh == null:
		_sigh_mesh = SphereMesh.new()
		_sigh_mesh.radius = 0.022
		_sigh_mesh.height = 0.044
		_sigh_mesh.radial_segments = 6
		_sigh_mesh.rings = 3
	if _sigh_mat == null:
		_sigh_mat = StandardMaterial3D.new()
		_sigh_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_sigh_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_sigh_mat.albedo_color = Color(0.58, 0.68, 0.80, 0.75)
	var puff := CPUParticles3D.new()
	puff.mesh = _sigh_mesh
	puff.material_override = _sigh_mat
	puff.amount = maxi(4, roundi(6.0 * DisplaySettings.particle_scale()))
	puff.one_shot = true
	puff.explosiveness = 0.65
	puff.lifetime = 0.95
	puff.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	puff.emission_sphere_radius = 0.14
	puff.direction = Vector3(0.0, -1.0, 0.0)
	puff.spread = 28.0
	puff.initial_velocity_min = 0.12
	puff.initial_velocity_max = 0.28
	puff.gravity = Vector3(0.0, -0.45, 0.0)
	puff.scale_amount_min = 0.6
	puff.scale_amount_max = 1.2
	puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(puff)
	puff.global_position = at
	puff.emitting = true
	var cleanup := create_tween()
	cleanup.tween_interval(1.1)
	cleanup.tween_callback(func() -> void:
		if is_instance_valid(puff):
			puff.queue_free())


func _spawn_bucket_splash(at: Vector3) -> void:
	var world := get_node_or_null("World") as Node3D
	if world == null:
		return
	AudioManager.play_sfx(&"sfx_float_plip", -2.0)
	if RIPPLE_MAT == null:
		return
	if _drop_small_mesh == null:
		_drop_small_mesh = SphereMesh.new()
		_drop_small_mesh.radius = 0.013
		_drop_small_mesh.height = 0.026
		_drop_small_mesh.radial_segments = 6
		_drop_small_mesh.rings = 3
	var splash := CPUParticles3D.new()
	splash.mesh = _drop_small_mesh
	splash.material_override = RIPPLE_MAT
	splash.amount = maxi(5, roundi(10.0 * DisplaySettings.particle_scale()))
	splash.one_shot = true
	splash.explosiveness = 0.92
	splash.lifetime = 0.52
	splash.direction = Vector3.UP
	splash.spread = 38.0
	splash.initial_velocity_min = 0.85
	splash.initial_velocity_max = 1.65
	splash.gravity = Vector3(0.0, -7.8, 0.0)
	splash.scale_amount_min = 0.65
	splash.scale_amount_max = 1.25
	splash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(splash)
	splash.global_position = at
	splash.emitting = true
	var cleanup := create_tween()
	cleanup.tween_interval(0.65)
	cleanup.tween_callback(func() -> void:
		if is_instance_valid(splash):
			splash.queue_free())


## Leaps the escaped fish from the bank into the water with a splash and ripple.
func _play_escape_jump(model: Node3D, player: AnimationPlayer) -> void:
	var clip_len := 1.0
	if player.has_animation(&"fish_escape_jump"):
		clip_len = player.get_animation(&"fish_escape_jump").length
		player.play(&"fish_escape_jump")
		player.seek(0.0, true)
		player.pause()
	var start_pos := _fish_anchor.position
	var carry := _escape_dir * 0.45
	var dive_y := _water_spot.y - 0.15
	var tween := create_tween()
	# Brief beat while the scene fades in so the full leap into the water reads clearly.
	tween.tween_interval(0.18)
	tween.tween_callback(func() -> void:
		if not is_inside_tree() or not is_instance_valid(model):
			return
		var shadow := model.get_node_or_null("ShadowBlob") as Node3D
		if shadow != null:
			shadow.visible = false
		if is_instance_valid(player):
			player.play(&"fish_escape_jump"))
	tween.tween_property(_fish_anchor, "position:x", start_pos.x + carry.x, clip_len)
	tween.parallel().tween_property(_fish_anchor, "position:z", start_pos.z + carry.z, clip_len)
	tween.parallel().tween_property(_fish_anchor, "position:y", dive_y, clip_len * 0.35).set_delay(clip_len * 0.65).set_ease(Tween.EASE_IN)
	tween.parallel().tween_callback(func() -> void:
		if not is_inside_tree() or not is_instance_valid(model):
			return
		_spawn_water_splash(_escape_splash_point(model))).set_delay(clip_len * 0.82)
	tween.tween_callback(func() -> void:
		if is_instance_valid(model):
			model.visible = false)


func _escape_splash_point(model: Node3D) -> Vector3:
	var skeleton := model.get_node_or_null("Skeleton3D") as Skeleton3D
	if skeleton != null:
		var root_bone := skeleton.find_bone("root")
		if root_bone >= 0:
			var world_pos := skeleton.to_global(skeleton.get_bone_global_pose(root_bone).origin)
			return Vector3(world_pos.x, _water_spot.y, world_pos.z)
	var fallback := _fish_anchor.global_position + _escape_dir * 1.4
	return Vector3(fallback.x, _water_spot.y, fallback.z)


func _spawn_water_splash(at: Vector3) -> void:
	var world := get_node_or_null("World") as Node3D
	if world == null or RIPPLE_MAT == null:
		return
	AudioManager.play_sfx(&"sfx_large_splash", -6.0)
	if _drop_large_mesh == null:
		_drop_large_mesh = SphereMesh.new()
		_drop_large_mesh.radius = 0.018
		_drop_large_mesh.height = 0.036
		_drop_large_mesh.radial_segments = 6
		_drop_large_mesh.rings = 3
	if _ripple_ring_mesh == null:
		_ripple_ring_mesh = TorusMesh.new()
		_ripple_ring_mesh.inner_radius = 0.43
		_ripple_ring_mesh.outer_radius = 0.5
		_ripple_ring_mesh.rings = 16
		_ripple_ring_mesh.ring_segments = 3
	var splash := CPUParticles3D.new()
	splash.mesh = _drop_large_mesh
	splash.material_override = RIPPLE_MAT
	splash.amount = maxi(6, roundi(14.0 * DisplaySettings.particle_scale()))
	splash.one_shot = true
	splash.explosiveness = 0.92
	splash.lifetime = 0.7
	splash.direction = Vector3.UP
	splash.spread = 40.0
	splash.initial_velocity_min = 1.4
	splash.initial_velocity_max = 2.6
	splash.gravity = Vector3(0.0, -9.8, 0.0)
	splash.scale_amount_min = 0.7
	splash.scale_amount_max = 1.5
	splash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(splash)
	splash.global_position = Vector3(at.x, _water_spot.y + 0.02, at.z)
	splash.emitting = true

	var ripple := MeshInstance3D.new()
	ripple.mesh = _ripple_ring_mesh
	var ring_mat := RIPPLE_MAT.duplicate() as StandardMaterial3D
	ripple.material_override = ring_mat
	ripple.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(ripple)
	ripple.global_position = Vector3(at.x, _water_spot.y + 0.012, at.z)
	ripple.scale = Vector3(0.16, 0.04, 0.16)
	var ripple_tween := create_tween().set_parallel()
	ripple_tween.tween_property(ripple, "scale", Vector3(1.15, 0.04, 1.15), 0.9).set_ease(Tween.EASE_OUT)
	ripple_tween.tween_property(ring_mat, "albedo_color:a", 0.0, 0.9)
	ripple_tween.chain().tween_callback(func() -> void:
		if is_instance_valid(ripple):
			ripple.queue_free()
		if is_instance_valid(splash):
			splash.queue_free())


func _layout() -> void:
	var area := _safe_root.size
	# Both lines wrap on a narrow phone instead of running off the screen
	# (wrap is on from _ready). A side margin keeps the outline off the edge,
	# and the detail sits under however many lines the title needed.
	var margin := float(UiTokens.SPACE_16)
	var width := maxf(area.x - margin * 2.0, 1.0)
	UiSkin.fit_wrapped(_title, width, UiTokens.FONT_HERO + 8, 20, 2)
	UiSkin.fit_wrapped(_detail, width, UiTokens.FONT_HEADER, 14, 3)
	# A wrapped label grows to fit its lines; the detail goes under the
	# title's real height.
	_place_wrapped(_title, Vector2(margin, area.y * 0.06), width, 64.0)
	_title.pivot_offset = _title.size * 0.5
	_title.rotation = deg_to_rad(-2.5)
	_place_wrapped(_detail, Vector2(margin, _title.position.y + _title.size.y + 4.0), width, 64.0)
	_detail.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	var button_width := minf(400.0, area.x - margin * 2.0)
	var button_x := (area.x - button_width) * 0.5
	# CONTINUE takes the dialogue box's place once the talking is done.
	var button_y := area.y - UiTokens.TOUCH_TARGET_PREFERRED - 32.0
	_place(_continue, Rect2(button_x, button_y, button_width, UiTokens.TOUCH_TARGET_PREFERRED))
	if is_instance_valid(_rematch_button):
		var rematch_y := button_y - UiTokens.TOUCH_TARGET_PREFERRED - float(UiTokens.SPACE_12)
		_place(_rematch_button, Rect2(button_x, rematch_y, button_width, UiTokens.TOUCH_TARGET_PREFERRED))


## Places a wrapped label: width first, then height. A wrapped label's
## minimum height depends on its width, and a control never gets smaller than
## its minimum, so setting both at once measured the lines at the old width.
func _place_wrapped(label: Label, at: Vector2, width: float, min_height: float) -> void:
	label.set_anchors_preset(Control.PRESET_TOP_LEFT)
	label.position = at
	label.size = Vector2(width, label.size.y)
	# The cached minimum was measured at the old width: measure again.
	label.update_minimum_size()
	label.size = Vector2(width, min_height)


func _place(control: Control, rect: Rect2) -> void:
	control.set_anchors_preset(Control.PRESET_TOP_LEFT)
	control.position = rect.position
	control.size = rect.size
