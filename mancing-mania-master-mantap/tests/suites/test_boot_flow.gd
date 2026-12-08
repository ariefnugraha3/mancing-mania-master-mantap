extends "res://tests/test_suite.gd"
## BOOT-001 and the Milestone 1 exit gate, run against the real scenes:
## the project boots to the Main Menu, New Game creates a valid save and
## Continue reloads it.

const STORAGE_DIR := "user://test_tmp/boot_flow"
const BOOT_SCENE := "res://scenes/boot/boot.tscn"
const BUTTONS := "MenuCanvas/SafeRoot/MenuButtons/"
const BOOT_TIMEOUT_SEC := 20.0

var _finished_transitions: Array[StringName] = []


func get_suite_name() -> String:
	return "boot"


func before_all() -> void:
	SceneRouter.transition_finished.connect(_on_transition_finished)


func after_all() -> void:
	await wait_until(func() -> bool: return not SceneRouter.is_transitioning(), BOOT_TIMEOUT_SEC)
	tree.paused = false
	DebugService.clear_forces()
	SceneRouter.transition_finished.disconnect(_on_transition_finished)
	if tree.current_scene != null:
		tree.current_scene.queue_free()
		await wait_frames(2)
	GameState.clear_game()
	DebugService.clear_dev_dirty()
	remove_directory(STORAGE_DIR)
	SaveManager.configure_storage()


func before_each() -> void:
	remove_directory(STORAGE_DIR)
	SaveManager.configure_storage(STORAGE_DIR)
	GameState.clear_game()
	DebugService.clear_dev_dirty()
	DebugService.clear_forces()


# --- Helpers ----------------------------------------------------------------

func _on_transition_finished(scene_id: StringName) -> void:
	_finished_transitions.append(scene_id)


## Runs the real Boot scene and waits until the router reports the Main Menu.
func _boot_to_menu() -> bool:
	# A previous test may still be on its way into another scene.
	await wait_until(func() -> bool: return not SceneRouter.is_transitioning(), BOOT_TIMEOUT_SEC)
	tree.paused = false
	_finished_transitions.clear()
	tree.change_scene_to_packed(load(BOOT_SCENE))
	var reached := await wait_until(func() -> bool: return _finished_transitions.has(&"main_menu"), BOOT_TIMEOUT_SEC)
	await wait_frames(3)
	return reached and tree.current_scene != null and tree.current_scene.name == &"MainMenu"


func _button(button_name: String) -> BaseButton:
	return tree.current_scene.get_node(BUTTONS + button_name) as BaseButton


func _dialog() -> ModalDialog:
	return tree.current_scene.get_node("ConfirmOverlay") as ModalDialog


func _save_file_is_valid() -> bool:
	var parsed: Variant = read_json(SaveManager.get_save_path())
	return typeof(parsed) == TYPE_DICTIONARY and not SaveManager.validate_save(parsed).is_empty()


# --- Tests ------------------------------------------------------------------

# BOOT-001
func test_boot_reaches_main_menu_without_a_save() -> bool:
	if not check(await _boot_to_menu(), "boot reaches the Main Menu"):
		return true
	check_eq(SceneRouter.get_current_scene_id(), SceneRouter.SCENE_MAIN_MENU, "router reports the main menu")
	check(not SceneRouter.is_transitioning(), "transition finished")
	check(AudioManager.is_audio_ready(), "procedural audio was initialized by Boot")
	check(InputManager.is_gameplay_input_enabled(), "input is enabled again after the transition")
	check(_button("ContinueButton").disabled, "Continue is disabled without a save")
	check(not _button("NewGameButton").disabled, "New Game is available")
	check(not _button("HowToButton").disabled, "How To Play is available")
	check(not _button("SettingsButton").disabled, "Settings is available")
	check(not _dialog().is_open(), "no dialog on a clean boot")
	check(not GameState.has_active_game(), "no game is active yet")
	return true


func test_main_menu_follows_the_scene_blueprint() -> bool:
	if not check(await _boot_to_menu(), "boot reaches the Main Menu"):
		return true
	var menu := tree.current_scene
	for path: String in [
		"World", "World/MenuCamera", "World/MenuLighting",
		"MenuCanvas/SafeRoot/TitleBlock", "MenuCanvas/SafeRoot/MenuButtons",
		BUTTONS + "ContinueButton", BUTTONS + "NewGameButton", BUTTONS + "HowToButton",
		BUTTONS + "SettingsButton", BUTTONS + "CreditsButton",
		"MenuCanvas/SafeRoot/VersionLabel", "ConfirmOverlay", "TransitionLayer",
	]:
		check(menu.has_node(path), "node %s exists (GDD 168.2)" % path)
	var names := PackedStringArray()
	for child: Node in menu.get_node("MenuCanvas/SafeRoot/MenuButtons").get_children():
		names.append(child.name)
	check_eq(names, PackedStringArray(["ContinueButton", "NewGameButton", "HowToButton", "SettingsButton", "CreditsButton"]), "menu order (GDD 84)")
	return true


func test_new_game_creates_a_valid_save() -> bool:
	if not check(await _boot_to_menu(), "boot reaches the Main Menu"):
		return true
	_button("NewGameButton").pressed.emit()
	check(await wait_until(_save_file_is_valid, 5.0), "New Game wrote a valid schema-v5 save")
	check(GameState.has_active_game(), "a game is active")
	check_eq(GameState.get_cash(), 10000, "starting cash")
	check_eq(GameState.get_debt_remaining(), 2000000, "starting debt")
	await wait_frames(3)
	check(await _skip_prologue(), "New Game opens with the prologue")
	check(await wait_until(func() -> bool: return _finished_transitions.has(&"fishing"), BOOT_TIMEOUT_SEC), "which continues to the lake")
	return true


func test_continue_reloads_the_saved_state() -> bool:
	GameState.new_game()
	GameState.add_cash(40000)
	GameState.pay_debt(30000)
	GameState.add_bucket_item(&"snakehead_sergeant", 2)
	check(SaveManager.save_game(&"test"), "prepared a save")
	GameState.clear_game()

	if not check(await _boot_to_menu(), "boot reaches the Main Menu"):
		return true
	check(not _button("ContinueButton").disabled, "Continue is enabled when a save exists")
	check(GameState.has_active_game(), "Boot loaded the save")

	# Prove Continue reads the disk again instead of trusting memory.
	GameState.clear_game()
	_button("ContinueButton").pressed.emit()
	check(await wait_until(GameState.has_active_game, 5.0), "Continue loaded the save")
	check_eq(GameState.get_cash(), 20000, "cash restored")
	check_eq(GameState.get_debt_paid(), 30000, "debt paid restored")
	check_eq(GameState.get_bucket_quantity(&"snakehead_sergeant"), 2, "bucket restored")
	# This save never saw the prologue, so Continue plays it first.
	check(await _skip_prologue(), "a save that missed the prologue plays it first")
	check(await wait_until(func() -> bool: return _finished_transitions.has(&"fishing"), BOOT_TIMEOUT_SEC), "Continue goes on to the lake")
	return true


func test_new_game_over_a_save_needs_two_confirmations() -> bool:
	GameState.new_game()
	GameState.add_cash(500000)
	check(SaveManager.save_game(&"test"), "prepared a save")
	if not check(await _boot_to_menu(), "boot reaches the Main Menu"):
		return true

	_button("NewGameButton").pressed.emit()
	check(await wait_until(_dialog().is_open, 3.0), "first confirmation opens")
	check_eq(GameState.get_cash(), 510000, "nothing is replaced by the first click")
	_dialog().footer.get_child(1).pressed.emit()
	await wait_frames(4)
	check(_dialog().is_open(), "second confirmation opens")
	check_eq(GameState.get_cash(), 510000, "nothing is replaced after one confirmation")

	# Backing out at the second step keeps the save.
	_dialog().footer.get_child(0).pressed.emit()
	await wait_frames(4)
	check(not _dialog().is_open(), "cancel closes the dialog")
	check_eq(read_json(SaveManager.get_save_path())["cash"], 510000, "save on disk is untouched")
	return true


func test_corrupt_save_offers_recovery() -> bool:
	var garbage := "this is not a save file"
	write_text(SaveManager.get_save_path(), garbage)
	if not check(await _boot_to_menu(), "boot reaches the Main Menu even with a corrupt save"):
		return true
	check(await wait_until(_dialog().is_open, 3.0), "recovery dialog opens")
	check_eq(FileAccess.get_file_as_string(SaveManager.get_save_path()), garbage, "corrupt save is not overwritten by booting")
	check_eq(FileAccess.get_file_as_string(SaveManager.get_corrupt_backup_path()), garbage, "corrupt save was preserved as a backup")
	check_eq(_dialog().footer.get_child_count(), 2, "TRY AGAIN and START NEW GAME")

	# TRY AGAIN with the file still broken asks again instead of dead-ending.
	_dialog().footer.get_child(0).pressed.emit()
	await wait_frames(6)
	check(_dialog().is_open(), "recovery dialog returns while the save is still unreadable")

	# START NEW GAME replaces the unreadable save with a valid one.
	_dialog().footer.get_child(1).pressed.emit()
	check(await wait_until(_save_file_is_valid, 5.0), "START NEW GAME wrote a valid save")
	check_eq(FileAccess.get_file_as_string(SaveManager.get_corrupt_backup_path()), garbage, "the backup is still there")
	return true


# GDD 135, AND-004 (revision 6.11): Android Back goes back one step at a time
# and never closes the game without asking.
func test_android_back_on_the_menu_goes_one_step_back_and_asks_before_quitting() -> bool:
	check(not bool(ProjectSettings.get_setting("application/config/quit_on_go_back")), "project.godot: Back does not quit")
	check(not tree.quit_on_go_back, "and the running game agrees")
	if not check(await _boot_to_menu(), "boot reaches the Main Menu"):
		return true
	var menu := tree.current_scene

	# A child screen closes first.
	_button("SettingsButton").pressed.emit()
	var settings := menu.get_node("SettingsOverlay") as OverlayPanel
	check(await wait_until(settings.is_open, 2.0), "Settings opens")
	InputManager.handle_back_request()
	await wait_frames(3)
	check(not settings.is_open(), "Back closes Settings")
	check(not _dialog().is_open(), "and asks nothing yet")

	# With nothing open, Back asks before the game closes.
	InputManager.handle_back_request()
	check(await wait_until(_dialog().is_open, 2.0), "Back on the bare menu asks first")
	check_eq((_dialog().footer.get_child(0) as Button).text, TextDb.t(&"menu.quit_confirm.stay"), "KEEP PLAYING comes first")
	check_eq((_dialog().footer.get_child(1) as Button).text, TextDb.t(&"menu.quit_confirm.quit"), "QUIT is the other choice")
	InputManager.handle_back_request()
	await wait_frames(3)
	check(not _dialog().is_open(), "Back again keeps playing")
	check(tree.current_scene == menu, "still on the menu")
	InputManager.handle_back_request()
	check(await wait_until(_dialog().is_open, 2.0), "and the question comes back on the next Back")
	_dialog().footer.get_child(0).pressed.emit()
	await wait_frames(3)
	check(not _dialog().is_open(), "KEEP PLAYING closes it")
	return true


# Revision 6.12: a MIUI / HyperOS phone reports one press of Back twice, about
# 0.2 s apart. The second report must not close the question the first opened.
func test_one_back_press_reported_twice_counts_once() -> bool:
	if not check(await _boot_to_menu(), "boot reaches the Main Menu"):
		return true
	await wait_seconds(InputManager.BACK_REPEAT_MSEC / 1000.0)
	var window := tree.root
	window.go_back_requested.emit()
	await wait_seconds(0.2)
	window.go_back_requested.emit()
	check(await wait_until(_dialog().is_open, 2.0), "Back on the bare menu asks first")
	await wait_frames(3)
	check(_dialog().is_open(), "the same press reported again leaves the question open")
	await wait_seconds(InputManager.BACK_REPEAT_MSEC / 1000.0)
	window.go_back_requested.emit()
	await wait_frames(3)
	check(not _dialog().is_open(), "a real second Back still keeps playing")
	check(not tree.quit_on_go_back, "and nothing closed the game")
	return true


# --- Fishing scene (Milestone 2 exit gate) ----------------------------------

## New Game from the menu, then wait until the lake is on screen.
func _enter_lake() -> bool:
	if not await _boot_to_menu():
		return false
	_button("NewGameButton").pressed.emit()
	await _skip_prologue()
	var reached := await wait_until(func() -> bool: return _finished_transitions.has(&"fishing"), BOOT_TIMEOUT_SEC)
	await wait_frames(3)
	return reached and tree.current_scene != null and tree.current_scene.name == &"Fishing"


## A new game opens with the prologue (GDD 183.2); these tests are about
## what follows it, so they hold skip.
func _skip_prologue() -> bool:
	if not await wait_until(func() -> bool: return _finished_transitions.has(&"story"), BOOT_TIMEOUT_SEC):
		return false
	await wait_frames(2)
	(tree.current_scene.get_node("StoryController") as StoryController).skip()
	return true


func test_fishing_scene_follows_the_scene_blueprint() -> bool:
	if not check(await _enter_lake(), "New Game reaches the lake"):
		return true
	var scene := tree.current_scene
	for path: String in [
		"FishingController", "World/LakeSet", "World/Darto/Rig", "World/Darto/RodSocket",
		"World/Darto/Rod/RodTip", "World/Darto/AnimationPlayer", "World/FloatRoot/FloatMesh",
		"World/FloatRoot/RippleEmitter", "World/FloatRoot/BiteMarker", "World/FishShadowRoot",
		"World/FishingCamera", "World/FishingEffects",
		"FishingCanvas/SafeRoot/TopBar/CashWidget", "FishingCanvas/SafeRoot/TopBar/BucketWidget",
		"FishingCanvas/SafeRoot/ContextPrompt", "FishingCanvas/SafeRoot/ReelHUD/TensionBar",
		"FishingCanvas/SafeRoot/ReelHUD/GreenZone", "FishingCanvas/SafeRoot/ReelHUD/PlayerMarker",
		"FishingCanvas/SafeRoot/ReelHUD/LandingProgress", "FishingCanvas/SafeRoot/ReelHUD/StressWarning",
		"FishingCanvas/SafeRoot/ContextActionButton", "FishingCanvas/SafeRoot/MarketButton",
		"FishingCanvas/SafeRoot/PauseButton", "BucketPeekOverlay", "PauseOverlay",
	]:
		check(scene.has_node(path), "node %s exists (GDD 168.4)" % path)

	var controller := scene.get_node("FishingController") as FishingController
	check_eq(controller.get_state(), FishingController.STATE_IDLE, "the lake starts idle")
	check(not (scene.get_node("World/FloatRoot") as Node3D).visible, "no float in the water before a cast")
	check(InputManager.is_gameplay_input_enabled(), "gameplay input is live")
	# The float must not be parented to the rod (GDD 168.4 key path contract).
	check(not scene.get_node("World/Darto/Rod").is_ancestor_of(scene.get_node("World/FloatRoot")), "FloatRoot is not a child of the rod")
	return true


func test_full_catch_in_the_real_scene() -> bool:
	if not check(await _enter_lake(), "New Game reaches the lake"):
		return true
	var scene := tree.current_scene
	var controller := scene.get_node("FishingController") as FishingController
	DebugService.set_fast_wait(true)
	DebugService.set_auto_reel(true)
	DebugService.set_auto_dialogue(true)

	# Cast with the real input action, exactly as the keyboard or CAST button does.
	InputManager.press_action(&"fish_cast")
	check(await wait_until(func() -> bool: return controller.get_state() == FishingController.STATE_CASTING, 2.0), "the input action starts a cast")
	InputManager.release_action(&"fish_cast")
	check(await wait_until(func() -> bool: return (scene.get_node("World/FloatRoot") as Node3D).visible, 3.0), "the float leaves the rod")

	check(await wait_until(func() -> bool: return controller.get_state() == FishingController.STATE_STRIKE_WINDOW, 8.0), "a bite arrives")
	check_eq(controller.get_encounter().get("item_id"), &"catfish_bruiser", "the first fish is Bruiser Catfish")
	check((scene.get_node("World/FloatRoot/BiteMarker") as Node3D).visible, "the ! marker shows during the bite")
	InputManager.press_action(&"fish_cast")
	check(await wait_until(func() -> bool: return controller.get_state() == FishingController.STATE_REELING, 2.0), "the same action strikes")
	InputManager.release_action(&"fish_cast")
	check((scene.get_node("FishingCanvas/SafeRoot/ReelHUD") as Control).visible, "the reel read-out appears")

	check(await wait_until(func() -> bool: return controller.get_state() == FishingController.STATE_LANDED, 30.0), "the reel lands the fish")
	check(not (scene.get_node("FishingCanvas/SafeRoot/ReelHUD") as Control).visible, "the reel read-out is gone after landing")
	check_eq(GameState.get_stat(&"fish_landed"), 1, "fish landed stat")

	if SceneRouter.has_scene(SceneRouter.SCENE_WHEEL) or SceneRouter.has_scene(&"boxing"):
		check(await wait_until(SceneRouter.is_transitioning, 10.0), "the catch is routed to its duel")
	else:
		check(await wait_until(func() -> bool: return controller.get_state() == FishingController.STATE_IDLE, 10.0), "back to idle after the reveal")
		check_eq(GameState.get_bucket_quantity(&"catfish_bruiser"), 1, "the catfish is in the bucket")
		check_eq(read_json(SaveManager.get_save_path())["bucket"]["catfish_bruiser"], 1, "and the catch was saved")
	DebugService.clear_forces()
	return true


func test_pause_freezes_the_lake_and_quit_returns_to_menu() -> bool:
	if not check(await _enter_lake(), "New Game reaches the lake"):
		return true
	var scene := tree.current_scene
	var controller := scene.get_node("FishingController") as FishingController
	var pause := scene.get_node("PauseOverlay") as PauseOverlay
	DebugService.set_fast_wait(true)
	InputManager.press_action(&"fish_cast")
	InputManager.release_action(&"fish_cast")
	check(await wait_until(func() -> bool: return controller.get_state() == FishingController.STATE_CASTING, 2.0), "cast started")

	InputManager.press_action(InputActions.PAUSE)
	check(await wait_until(pause.is_open, 2.0), "the pause action opens the pause menu")
	check(tree.paused, "the scene tree is paused")
	var frozen_state := controller.get_state()
	var frozen_time := controller.get_state_time()
	await wait_seconds(0.5)
	check_eq(controller.get_state(), frozen_state, "no state change while paused")
	check_eq(controller.get_state_time(), frozen_time, "no timer runs while paused")

	pause.resume()
	check(not tree.paused, "resume unpauses the tree")
	check(await wait_until(func() -> bool: return controller.get_state_time() > frozen_time or controller.get_state() != frozen_state, 2.0), "time moves again")

	pause.open()
	pause.footer.get_child(0).pressed.emit()
	var confirm_dialog := pause.get_dialog()
	check(await wait_until(confirm_dialog.is_open, 2.0), "QUIT TO MENU opens a confirmation popup first")
	check_eq(_finished_transitions.count(&"main_menu"), 1, "does not leave before confirmation")
	# Cancelling closes only the popup and stays in the pause menu.
	confirm_dialog.footer.get_child(0).pressed.emit()
	await wait_frames(3)
	check(not confirm_dialog.is_open(), "cancelling dismisses the confirmation popup")
	check(pause.is_open() and tree.paused, "cancelling keeps the game paused at the lake")
	# Confirming returns to the Main Menu cleanly.
	pause.footer.get_child(0).pressed.emit()
	check(await wait_until(confirm_dialog.is_open, 2.0), "pressing QUIT TO MENU opens confirmation again")
	confirm_dialog.footer.get_child(1).pressed.emit()
	check(await wait_until(func() -> bool: return _finished_transitions.count(&"main_menu") >= 2, BOOT_TIMEOUT_SEC), "confirming QUIT TO MENU returns to the Main Menu")
	check(not tree.paused, "the tree is not left paused")
	DebugService.clear_forces()
	return true


# GDD 135, AND-003 (revision 6.11): Android Back during play opens Pause, and
# Back again resumes. A Back pressed while a scene loads is ignored.
func test_android_back_pauses_play_and_back_again_resumes() -> bool:
	if not check(await _enter_lake(), "New Game reaches the lake"):
		return true
	var scene := tree.current_scene
	var pause := scene.get_node("PauseOverlay") as PauseOverlay
	InputManager.handle_back_request()
	check(await wait_until(pause.is_open, 2.0), "Back opens the pause menu")
	check(tree.paused, "the game is paused")
	InputManager.handle_back_request()
	await wait_frames(3)
	check(not pause.is_open(), "Back again closes the pause menu")
	check(not tree.paused, "and play goes on")
	check(tree.current_scene == scene, "still at the lake")

	SceneRouter.goto_main_menu()
	check(await wait_until(SceneRouter.is_transitioning, 2.0), "a scene change starts")
	InputManager.handle_back_request()
	check(await wait_until(func() -> bool: return _finished_transitions.count(&"main_menu") >= 2, BOOT_TIMEOUT_SEC), "the menu arrives")
	await wait_frames(4)
	check(not _dialog().is_open(), "a Back pressed during loading did nothing")
	return true


# FISH-014, FISH-015
func test_stress_shakes_the_hud_by_setting_and_never_the_camera() -> bool:
	if not check(await _enter_lake(), "New Game reaches the lake"):
		return true
	var scene := tree.current_scene
	var reel_hud := scene.get_node("FishingCanvas/SafeRoot/ReelHUD") as ReelHud
	var camera := scene.get_node("World/FishingCamera") as Camera3D
	var camera_before := camera.global_transform
	var reel := ReelSimulation.new()
	reel.setup(GameData.get_fish(&"catfish_bruiser"), 0, 5)
	var home := reel_hud.position

	var peaks: Dictionary = {}
	for mode: String in ["on", "reduced", "off"]:
		GameState.set_setting(&"hud_shake", mode)
		var by_band: Array[float] = []
		for stress: float in [10.0, 55.0, 80.0, 96.0]:
			reel.stress = stress
			var peak := 0.0
			for _frame: int in 40:
				reel_hud.update_reel(reel, true, 0.016)
				peak = maxf(peak, (reel_hud.position - home).length())
			by_band.append(peak)
		peaks[mode] = by_band
	GameState.set_setting(&"hud_shake", "on")
	reel_hud.hide_reel()

	var on: Array = peaks["on"]
	check(on[0] > 0.0 and on[0] < on[1] and on[1] < on[2] and on[2] < on[3], "shake starts subtly while reeling and escalates dramatically as stress nears break")
	var reduced: Array = peaks["reduced"]
	check(reduced[3] > 0.0 and reduced[3] <= on[3] * 0.45, "REDUCED is about 40% of the full shake")
	var off: Array = peaks["off"]
	check_eq(off[3], 0.0, "OFF removes the shake completely")
	check(camera.global_transform.is_equal_approx(camera_before), "idle camera stays put when only ReelHud updates")
	return true


# --- Market (GDD 168.5, 176.16, 177) ----------------------------------------

const LEDGER := "MarketCanvas/SafeRoot/"


## From the lake, press the Market button and wait until the warung is up.
func _enter_market(bucket: Dictionary = {}) -> bool:
	if not await _enter_lake():
		return false
	for item_id: StringName in bucket:
		GameState.add_bucket_item(item_id, bucket[item_id])
	(tree.current_scene.get_node("FishingCanvas/SafeRoot/MarketButton") as BaseButton).pressed.emit()
	var reached := await wait_until(func() -> bool: return _finished_transitions.has(&"market"), BOOT_TIMEOUT_SEC)
	await wait_frames(3)
	return reached and tree.current_scene != null and tree.current_scene.name == &"Market"


## Revision 6.12: the Market's sheet is the same height on every tab, on a
## phone and on the test window; a page that needs more scrolls inside it.
func test_market_sheet_keeps_one_height_on_every_tab() -> bool:
	if not check(await _enter_market({&"catfish_bruiser": 3}), "reach the Market"):
		return true
	var scene := tree.current_scene
	var hud := scene.get_node("MarketCanvas") as MarketHud
	var sheet := scene.get_node(LEDGER + "TabContent") as Control
	var window := tree.root
	var original := window.size
	for size: Vector2i in [original, Vector2i(720, 1280)]:
		window.size = size
		await wait_frames(4)
		var first := Rect2()
		for tab_id: StringName in MarketHud.TAB_ORDER:
			hud.select_tab(tab_id, false)
			await wait_frames(4)
			var rect := sheet.get_global_rect()
			if first == Rect2():
				first = rect
			check(rect.position.distance_to(first.position) < 0.5 and rect.size.distance_to(first.size) < 0.5,
				"%s: the %s sheet is %s, like SELL's %s" % [size, tab_id, rect, first])
	window.size = original
	await wait_frames(3)
	return true


## Revision 6.12: a change of screen shows a spinner and LOADING... over the
## dark screen, never a blank one.
func test_a_scene_change_shows_a_spinner() -> bool:
	if not check(await _boot_to_menu(), "boot reaches the Main Menu"):
		return true
	var loading := SceneRouter.get_node("RouterTransitionLayer/Loading") as Control
	check(not loading.visible, "no spinner while a scene is up")
	SceneRouter.goto_credits(true)
	check(await wait_until(func() -> bool: return loading.visible and loading.modulate.a > 0.9, 3.0), "the spinner shows while the screen is dark")
	check(loading.find_child("Spinner", true, false) is LoadingSpinner, "a turning spinner")
	check_eq((loading.find_child("LoadingLabel", true, false) as Label).text, TextDb.t(&"common.loading"), "and LOADING... under it")
	check(await wait_until(func() -> bool: return _finished_transitions.has(&"credits"), BOOT_TIMEOUT_SEC), "the next screen arrives")
	await wait_frames(3)
	check(not loading.visible, "and the spinner goes with the dark")
	SceneRouter.goto_main_menu()
	await wait_until(func() -> bool: return _finished_transitions.count(&"main_menu") >= 2, BOOT_TIMEOUT_SEC)
	return true


func test_market_scene_follows_the_scene_blueprint() -> bool:
	if not check(await _enter_market(), "the Market button at the lake reaches the Market"):
		return true
	var scene := tree.current_scene
	for path: String in [
		"MarketController", "World/MarketSet", "World/BuYati", "World/DartoMarketPose", "World/MarketCamera",
		LEDGER + "HeaderBar", LEDGER + "TabBar/SellTabButton", LEDGER + "TabBar/UpgradeTabButton",
		LEDGER + "TabBar/DebtTabButton", LEDGER + "TabBar/FishBookTabButton", LEDGER + "TabBar/RecordsTabButton",
		LEDGER + "TabContent/SellPanel", LEDGER + "TabContent/UpgradePanel", LEDGER + "TabContent/DebtPanel",
		LEDGER + "TabContent/FishBookPanel", LEDGER + "TabContent/RecordsPanel", LEDGER + "LeaveMarketButton",
		"ReceiptOverlay", "PauseOverlay",
	]:
		check(scene.has_node(path), "node %s exists (GDD 168.5)" % path)

	var hud := scene.get_node("MarketCanvas") as MarketHud
	check_eq(hud.get_current_tab(), MarketHud.TAB_SELL, "the Market opens on SELL")
	check((scene.get_node(LEDGER + "TabContent/SellPanel") as Control).visible, "the SELL page is showing")
	check(not (scene.get_node(LEDGER + "TabContent/DebtPanel") as Control).visible, "the other pages are closed")
	var expected_order: Array[StringName] = [&"sell", &"upgrades", &"debt", &"fish_book", &"records"]
	check_eq(MarketHud.TAB_ORDER, expected_order, "tab order (GDD 167.9)")
	for index: int in MarketHud.TAB_ORDER.size():
		check_eq(hud.get_tab_button(MarketHud.TAB_ORDER[index]).get_index(), index, "tab %s is in position %d" % [MarketHud.TAB_ORDER[index], index])
	check_eq(scene.get_node(LEDGER + "TabBar").get_child_count(), 5, "five tabs")

	check_eq(AudioManager.get_ambience_state(), &"market", "the warung ambience is on")
	check_eq(int(GameState.get_story_value(StoryDirector.KEY_VISIT_SERIAL)), 1, "entering counts as one Market visit")
	check(StoryDirector.is_event_seen(&"story_first_market"), "the first-visit event is settled")
	var world := scene.get_node("World") as MarketWorld
	check_eq(world.get_bu_yati_clip(), &"market_idle", "Bu Yati idles behind the counter")
	var markers := scene.get_node("World/MarketSet/Markers")
	check((scene.get_node("World/BuYati") as Node3D).position.is_equal_approx((markers.get_node("BuYatiSpot") as Node3D).position), "Bu Yati stands on her marker")
	check((scene.get_node("World/MarketCamera") as Camera3D).current, "the Market camera is live")
	return true


# MKT-001..009 through the real buttons, plus the first-visit tutorial.
func test_market_visit_in_the_real_scene() -> bool:
	if not check(await _enter_market({&"catfish_bruiser": 3, &"trash_sandal": 2}), "reach the Market with a catch"):
		return true
	var scene := tree.current_scene
	var hud := scene.get_node("MarketCanvas") as MarketHud
	var receipt := scene.get_node("ReceiptOverlay") as ReceiptOverlay
	var start_cash := ContentIds.STARTING_CASH
	check_eq(GameState.get_cash(), start_cash, "the catch is not cash yet")
	check_eq(hud.get_hint_text(), TextDb.t(&"market.hint.sell"), "first visit: the hint says to sell")

	hud.sell_panel.get_sell_all_button().pressed.emit()
	check_eq(GameState.get_cash(), start_cash + 55000, "3 catfish and 2 sandals sell for Rp 55,000")
	check_eq(GameState.get_bucket_total_count(), 0, "the Bucket is empty after SELL ALL")
	check(await wait_until(receipt.is_open, 2.0), "the receipt opens")
	check_eq(read_json(SaveManager.get_save_path())["cash"], start_cash + 55000, "the sale was saved at once")
	check(hud.sell_panel.get_sell_all_button().disabled, "nothing left to sell")
	receipt.hide_overlay()
	check_eq(hud.get_hint_text(), TextDb.t(&"market.hint.debt_tab"), "next hint: open the Debt tab")

	await wait_seconds(0.3)
	hud.get_tab_button(MarketHud.TAB_DEBT).pressed.emit()
	check_eq(hud.get_current_tab(), MarketHud.TAB_DEBT, "the Debt tab opens")
	check_eq(hud.get_hint_text(), TextDb.t(&"market.hint.pay"), "next hint: pay Rp 10,000")
	var tutorial_pay := hud.debt_panel.get_pay_button(MarketDebtPanel.TUTORIAL_AMOUNT)
	check(tutorial_pay.visible and not tutorial_pay.disabled, "the tutorial payment is offered")
	check(hud.debt_panel.get_pay_button(100000).disabled, "PAY 100,000 is disabled without the cash")
	check(not hud.debt_panel.get_pay_button(25000).disabled, "PAY 25,000 is affordable")
	tutorial_pay.pressed.emit()
	check_eq(GameState.get_debt_remaining(), 1990000, "debt remaining Rp 1,990,000 (GDD 183.5)")
	check_eq(GameState.get_cash(), start_cash + 45000, "the payment came out of cash")
	check(GameState.is_tutorial_seen(&"market_seen"), "the Market tutorial is done after the first payment")
	check_eq(hud.get_hint_text(), TextDb.t(&"market.hint.upgrades"), "last hint: upgrades are optional")
	check(not tutorial_pay.visible, "the tutorial payment button is gone")

	await wait_seconds(0.3)
	hud.get_tab_button(MarketHud.TAB_UPGRADES).pressed.emit()
	var buy_bait := hud.upgrade_panel.get_buy_button(&"bait")
	var bait_price := GameData.get_upgrade(&"bait").get_price_for_level(0)
	check(not buy_bait.disabled, "bait level 1 is affordable")
	check(buy_bait.text.contains(Money.format_rp(bait_price)), "the button shows the exact price")
	var cash_before := GameState.get_cash()
	buy_bait.pressed.emit()
	check_eq(GameState.get_upgrade_level(&"bait"), 1, "bait is level 1")
	check_eq(GameState.get_cash(), cash_before - bait_price, "the exact price was charged")
	buy_bait.pressed.emit()
	check_eq(GameState.get_upgrade_level(&"bait"), 1, "a double tap does not buy twice")

	(scene.get_node(LEDGER + "LeaveMarketButton") as BaseButton).pressed.emit()
	check(await wait_until(func() -> bool: return _finished_transitions.count(&"fishing") >= 2, BOOT_TIMEOUT_SEC), "LEAVE MARKET returns to the lake")
	var saved: Dictionary = read_json(SaveManager.get_save_path())
	check_eq(saved["cash"], GameState.get_cash(), "cash survived the visit")
	check_eq(saved["debt"]["paid"], 10000, "the payment is in the save")
	check_eq(saved["upgrades"]["bait"], 1, "the upgrade is in the save")
	check_eq(saved["tutorials"]["market_seen"], true, "the tutorial flag is in the save")
	check_eq(AudioManager.get_ambience_state(), &"lake", "back to the lake ambience")
	return true


# STORY-004 / BOOK-001 in the real scene: the event resolves on the way out.
func test_leaving_the_market_plays_the_fish_book_call() -> bool:
	if not check(await _enter_market(), "reach the Market"):
		return true
	var scene := tree.current_scene
	var hud := scene.get_node("MarketCanvas") as MarketHud
	var controller := scene.get_node("MarketController") as MarketController
	var notice := scene.get_node("NoticeDialog") as ModalDialog
	hud.get_tab_button(MarketHud.TAB_FISH_BOOK).pressed.emit()
	await wait_frames(2)
	check_eq(hud.fish_book_panel.body.get_child_count(), 1, "the Fish Book is closed before the story opens it")

	GameState.debug_set_cash(700000)
	check_eq(controller.pay_debt(700000), 700000, "pay Rp 700,000")
	check(not notice.is_open(), "no story interrupts the visit itself")
	(scene.get_node(LEDGER + "LeaveMarketButton") as BaseButton).pressed.emit()
	check(await wait_until(func() -> bool: return _finished_transitions.count(&"story") >= 2, BOOT_TIMEOUT_SEC), "leaving plays the story")
	await wait_frames(3)
	var story := tree.current_scene.get_node("StoryController") as StoryController
	check_eq(story.event_id, &"story_debt_600k", "the 600k call is this visit's event")
	check(StoryDirector.get_pending_events().has(&"story_debt_300k"), "the smaller milestones wait for another visit")
	check(_finished_transitions.count(&"fishing") < 2, "the lake waits for the call")
	story.skip()
	check(bool(GameState.get_story_value(&"fish_book_unlocked")), "the Fish Book is unlocked")
	check(await wait_until(func() -> bool: return _finished_transitions.count(&"fishing") >= 2, BOOT_TIMEOUT_SEC), "then the visit ends at the lake")
	return true


# Revision 6.12: on a phone a finger drags a Market page from anywhere on it,
# its cards and buttons included. A drag that starts on a BUY button scrolls
# and buys nothing; a tap still presses the button.
func test_market_pages_scroll_under_a_finger() -> bool:
	if not check(await _enter_market(), "reach the Market"):
		return true
	var scene := tree.current_scene
	var talk := scene.get_node("DialogueBox") as DialogueBox
	while talk.is_playing():
		talk.skip()
		await wait_frames(2)
	var hud := scene.get_node("MarketCanvas") as MarketHud
	# Enough cash that BAIT can be bought, so a press would really buy it.
	GameState.debug_set_cash(1000000)
	hud.select_tab(MarketHud.TAB_UPGRADES, false)
	await wait_frames(4)
	var page := hud.upgrade_panel
	check(not page.get_buy_button(&"bait").disabled, "BAIT is affordable")
	var scroll := page.get_node("Scroll") as ScrollContainer
	check(scroll.get_v_scroll_bar().max_value > scroll.size.y + 40.0, "the Upgrades page is longer than its panel")
	var was_emulating := Input.emulate_touch_from_mouse
	# What a phone reports: a touchscreen, so ScrollContainer follows drags.
	Input.emulate_touch_from_mouse = true
	check(DisplayServer.is_touchscreen_available(), "the run behaves like a touchscreen")

	var card := page.body.get_child(0) as Control
	await _finger_drag(card, Vector2(40.0, 14.0), Vector2(0.0, -160.0))
	check(scroll.scroll_vertical > 40, "a drag on an upgrade card scrolls the page (%d)" % scroll.scroll_vertical)

	scroll.scroll_vertical = 0
	await wait_frames(3)
	var button := page.get_buy_button(&"bait")
	var presses := [0]
	button.pressed.connect(func() -> void: presses[0] += 1)
	await _finger_drag(button, button.size * 0.5, Vector2(0.0, -160.0))
	check(scroll.scroll_vertical > 40, "a drag that starts on a BUY button scrolls too (%d)" % scroll.scroll_vertical)
	check_eq(presses[0], 0, "and buys nothing")
	check(button.scale.is_equal_approx(Vector2.ONE) or await wait_until(func() -> bool: return button.scale.is_equal_approx(Vector2.ONE), 1.0), "the button springs back after the cancelled press")

	scroll.scroll_vertical = 0
	await wait_frames(3)
	await _finger_drag(button, button.size * 0.5, Vector2(0.0, 3.0))
	check_eq(presses[0], 1, "a tap that wobbles a little still presses it")
	Input.emulate_touch_from_mouse = was_emulating

	# Every page of the ledger: nothing in it holds a drag back.
	for tab_id: StringName in MarketHud.TAB_ORDER:
		hud.select_tab(tab_id, false)
		await wait_frames(2)
		var holding := PackedStringArray()
		for panel: Node in scene.find_children("*", "MarketPanel", true, false):
			var panel_scroll := panel.get_node("Scroll") as ScrollContainer
			for node: Node in panel_scroll.find_children("*", "Control", true, false):
				if TouchScroll.should_pass(node as Control):
					holding.append(str(panel_scroll.get_path_to(node)))
		check_empty(holding, "%s: nothing holds a drag back" % tab_id)
	return true


## A finger on `control` at `local`, moved by `travel` in a few steps, then lifted.
func _finger_drag(control: Control, local: Vector2, travel: Vector2) -> void:
	var to_window := tree.root.get_final_transform() * control.get_global_transform_with_canvas()
	var at := to_window * local
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.button_mask = MOUSE_BUTTON_MASK_LEFT
	press.position = at
	press.global_position = at
	tree.root.push_input(press)
	await wait_frames(1)
	var steps := 6
	var step := (to_window.basis_xform(travel)) / float(steps)
	for index: int in steps:
		at += step
		var motion := InputEventMouseMotion.new()
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		motion.position = at
		motion.global_position = at
		motion.relative = step
		tree.root.push_input(motion)
		await wait_frames(1)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	release.position = at
	release.global_position = at
	tree.root.push_input(release)
	await wait_frames(2)


func test_market_pause_and_both_screen_shapes() -> bool:
	if not check(await _enter_market({&"catfish_bruiser": 1}), "reach the Market"):
		return true
	var scene := tree.current_scene
	var pause := scene.get_node("PauseOverlay") as PauseOverlay
	var safe_root := scene.get_node("MarketCanvas/SafeRoot") as Control
	var tabs := scene.get_node(LEDGER + "TabBar") as Control
	var page := scene.get_node(LEDGER + "TabContent") as Control
	var leave := scene.get_node(LEDGER + "LeaveMarketButton") as Control
	var camera := scene.get_node("World/MarketCamera") as DioramaCamera
	var focus := scene.get_node("World/MarketSet/Markers/CameraFocus") as Node3D

	InputManager.press_action(InputActions.PAUSE)
	check(await wait_until(pause.is_open, 2.0), "the pause action opens the pause menu")
	check(tree.paused, "the Market is paused")
	InputManager.release_action(InputActions.PAUSE)
	pause.resume()
	check(not tree.paused, "resume unpauses the Market")

	var window := tree.root
	var original_size := window.size
	# A tall phone and a tablet; a tablet shows a wider slice of the world.
	for shape: Array in [[Vector2i(1080, 2400), 1.0], [Vector2i(1536, 2048), DioramaCamera.TABLET_WIDTH_SCALE]]:
		var size: Vector2i = shape[0]
		window.size = size
		await wait_frames(4)
		var bounds := safe_root.get_global_rect().grow(1.0)
		var label := "%dx%d" % [size.x, size.y]
		check(bounds.encloses(tabs.get_global_rect()), "%s: tabs are inside the safe area" % label)
		check(bounds.encloses(page.get_global_rect()), "%s: the ledger page is inside the safe area" % label)
		check(bounds.encloses(leave.get_global_rect()), "%s: LEAVE MARKET is inside the safe area" % label)
		check(not page.get_global_rect().intersects(leave.get_global_rect()), "%s: LEAVE MARKET is not under the ledger" % label)
		check(tabs.get_global_rect().end.y <= page.get_global_rect().position.y + float(MarketHud.LEDGER_RIM), "%s: tabs sit on top of the page" % label)
		check(page.size.y >= 240.0, "%s: the page has room to work in (%d pt)" % [label, int(page.size.y)])
		check(camera != null and camera.projection == Camera3D.PROJECTION_ORTHOGONAL, "%s: the diorama camera is orthographic" % label)
		var expected := DioramaStyle.clamp_width(float(focus.get_meta(&"width_portrait")) * float(shape[1]))
		check_near(camera.get_frame_width(), expected, 0.001, "%s: camera frames the room (%.1f m)" % [label, expected])
	window.size = original_size
	await wait_frames(3)
	return true


# --- Boxing (GDD 168.7, 94, 176.10, 176.14) ---------------------------------

const RING := "BoxingCanvas/SafeRoot/"


## Waits for the Result scene; returns it (or null).
func _await_result() -> Node:
	var before := _finished_transitions.count(&"result")
	# A Suwit match with several drawn rounds can run past 20 seconds.
	if not await wait_until(func() -> bool: return _finished_transitions.count(&"result") > before, 60.0):
		return null
	await wait_frames(3)
	return tree.current_scene


## Lets the Result dialogue run, then presses CONTINUE.
func _continue_from_result(scene: Node) -> void:
	var button := scene.get_node("ResultCanvas/SafeRoot/ContinueButton") as BaseButton
	await wait_until(func() -> bool: return not button.disabled, 10.0)
	button.pressed.emit()


## From the lake, hand a hooked fish to the boxing ring.
func _enter_boxing(fish_id: StringName) -> bool:
	if not await _enter_lake():
		return false
	var fish := GameData.get_fish(fish_id)
	GameState.record_encounter(fish_id)
	GameState.current_fish = fish_id
	GameState.current_duel = &"boxing"
	GameState.current_catch = {"fish_id": fish_id, "weight_kg": fish.weight_min_kg, "is_big_one": false, "seed": 9}
	SceneRouter.goto_duel(&"boxing", fish_id)
	var reached := await wait_until(func() -> bool: return _finished_transitions.has(&"boxing"), BOOT_TIMEOUT_SEC)
	await wait_frames(3)
	return reached and tree.current_scene != null and tree.current_scene.name == &"Boxing"


func test_boxing_scene_follows_the_scene_blueprint() -> bool:
	if not check(await _enter_boxing(&"tilapia_gym_rat"), "a hooked fish reaches the ring"):
		return true
	var scene := tree.current_scene
	for path: String in [
		"BoxingController", "World/BoxingSet", "World/DartoFighter", "World/FishFighter", "World/BoxingCamera",
		RING + "PlayerHP", RING + "FishHP", RING + "RoundTimer", RING + "TelegraphWidget",
		RING + "MobileControls/DodgeLeftButton", RING + "MobileControls/DodgeRightButton",
		RING + "MobileControls/JabButton", RING + "MobileControls/CrossButton", "PauseOverlay",
	]:
		check(scene.has_node(path), "node %s exists (GDD 168.7)" % path)

	var controller := scene.get_node("BoxingController") as BoxingController
	var world := scene.get_node("World") as BoxingWorld
	var hud := scene.get_node("BoxingCanvas") as BoxingHud
	var snapshot := controller.get_snapshot()
	check_eq(snapshot["fish_id"], &"tilapia_gym_rat", "the ring holds the fish that was hooked")
	check_eq(snapshot["fish_max_hp"], 90.0, "Gym-Rat Tilapia has 90 HP")
	check_eq(snapshot["player_max_hp"], 100.0, "Darto has 100 HP without Tonic")
	check((scene.get_node(RING + "FishHP/Name") as Label).text == "GYM-RAT TILAPIA", "the fish is named on its HP bar")
	check(world.get_fish_rig() != null and world.get_fish_rig().get_parent() == scene.get_node("World/FishFighter"), "the fish stands in the ring")
	check((world.get_fish_rig().get_node("AccessoryMeshes/Gloves") as Node3D).visible, "the fish wears its gloves")
	check((scene.get_node("World/DartoFighter/Rig/AccessoryMeshes/BoxingGloves") as Node3D).visible, "Darto wears his gloves")
	check_eq(world.get_fish_clip(), &"box_idle", "the fish starts in its guard")
	check((scene.get_node("World/BoxingCamera") as Camera3D).current, "the boxing camera is live")
	check_eq(hud.get_shown_hp(), Vector2(100.0, 90.0), "both HP bars start full")
	check(InputManager.is_gameplay_input_enabled(), "gameplay input is live")
	check(not GameState.is_tutorial_seen(&"boxing_seen") and hud.get_hint_text() != "", "the first duel shows guidance")
	return true


# Exit gate: a catch at the lake is boxed, won and ends up in the Bucket.
func test_first_catch_is_boxed_and_a_win_fills_the_bucket() -> bool:
	if not check(await _enter_lake(), "New Game reaches the lake"):
		return true
	DebugService.set_fast_wait(true)
	DebugService.set_auto_reel(true)
	DebugService.set_auto_duel(true)
	DebugService.set_auto_dialogue(true)
	var fishing := tree.current_scene.get_node("FishingController") as FishingController
	InputManager.press_action(&"fish_cast")
	InputManager.release_action(&"fish_cast")
	check(await wait_until(func() -> bool: return fishing.get_state() == FishingController.STATE_STRIKE_WINDOW, 8.0), "a bite arrives")
	InputManager.press_action(&"fish_cast")
	InputManager.release_action(&"fish_cast")
	check(await wait_until(func() -> bool: return _finished_transitions.has(&"wheel"), 60.0), "the landed fish talks, then the Wheel spins")
	check(await wait_until(func() -> bool: return _finished_transitions.has(&"boxing"), 30.0), "the first Wheel lands on Boxing")
	await wait_frames(3)
	var scene := tree.current_scene
	if not check(scene != null and scene.name == &"Boxing", "the Boxing scene is up"):
		return true
	var controller := scene.get_node("BoxingController") as BoxingController
	check_eq(controller.get_snapshot()["fish_id"], &"catfish_bruiser", "the first fish is Bruiser Catfish, and the first duel is Boxing")
	check(GameState.is_tutorial_seen(&"wheel_seen"), "the first Wheel has been seen")
	check_eq(GameState.get_bucket_quantity(&"catfish_bruiser"), 0, "a hooked fish is not in the Bucket yet")

	check(await wait_until(func() -> bool: return controller.get_state() == BoxingController.STATE_FINISHED, 70.0), "the fight ends")
	check(controller.get_result()["player_won"], "the bot beats the catfish")
	var result_scene := await _await_result()
	if not check(result_scene != null and result_scene.name == &"Result", "the Result scene follows the duel"):
		return true
	check_eq((result_scene.get_node("ResultCanvas/SafeRoot/ResultTitle") as Label).text, TextDb.t(&"duel.result.win.title"), "YOU WIN")
	check_eq(GameState.get_bucket_quantity(&"catfish_bruiser"), 1, "the catfish is in the Bucket")
	var win_bucket := result_scene.get_node("World/Bucket") as Node3D
	var win_fish := result_scene.get_node("World/FishResultPose") as Node3D
	var win_darto_player := result_scene.get_node("World/DartoResultPose/Rig/AnimationPlayer") as AnimationPlayer
	check_eq(win_darto_player.current_animation, &"result_win_jump", "Darto jumps with joy after winning a duel")
	check(await wait_until(func() -> bool:
		var dxz := Vector2(win_fish.global_position.x - win_bucket.global_position.x, win_fish.global_position.z - win_bucket.global_position.z)
		return dxz.length() < 0.08, 3.0), "a beaten fish leaps across into the bucket")
	check(win_fish.global_position.y >= win_bucket.global_position.y + 0.12, "the fish lands inside the bucket above the ground, never sinking into the dirt")
	check(GameState.is_tutorial_seen(&"boxing_seen"), "the boxing lesson is done")
	check_eq(GameState.get_stat(&"boxing_wins"), 1, "one boxing win")
	check(GameState.is_fish_discovered(&"catfish_bruiser"), "the Fish Book entry opened")
	var saved: Dictionary = read_json(SaveManager.get_save_path())
	check_eq(saved["bucket"]["catfish_bruiser"], 1, "the result was saved")

	await _continue_from_result(result_scene)
	check(await wait_until(func() -> bool: return _finished_transitions.count(&"fishing") >= 2, BOOT_TIMEOUT_SEC), "CONTINUE returns to the lake")
	check_eq(GameState.current_catch, {}, "no catch is pending any more")
	DebugService.clear_forces()
	return true


# GDD 176.10 and 176.11 (revision 6.10): losing a duel, the very first one
# included, lets the fish go back to the water. Nothing else is lost.
func test_losing_a_duel_lets_the_fish_go_and_costs_nothing_else() -> bool:
	DebugService.set_forced_result(&"loss")
	if not check(await _enter_boxing(&"catfish_bruiser"), "reach the ring"):
		return true
	check(not GameState.is_tutorial_seen(&"boxing_seen"), "this is the first duel, the one with the hints")
	GameState.add_bucket_item(&"trash_can", 2)
	var cash := GameState.get_cash()
	DebugService.set_auto_dialogue(true)
	var loss_scene := await _await_result()
	if not check(loss_scene != null and loss_scene.name == &"Result", "the loss goes to the Result scene, not to a retry"):
		return true
	check_eq((loss_scene.get_node("ResultCanvas/SafeRoot/ResultTitle") as Label).text, TextDb.t(&"duel.result.loss.title"), "THE FISH GOT AWAY")
	check_eq(GameState.get_bucket_quantity(&"catfish_bruiser"), 0, "the catfish went back to the water")
	check_eq(GameState.get_stat(&"duel_losses"), 1, "the loss is recorded")
	check_eq(GameState.get_stat(&"duel_wins"), 0, "and is no win")
	check_eq(GameState.get_fish_book_entry(&"catfish_bruiser")["losses"], 1, "the Fish Book counts it")
	check(not GameState.is_fish_discovered(&"catfish_bruiser"), "an escaped fish is not caught")
	check_eq(GameState.current_fish, &"", "no catch is pending")
	check_eq(GameState.get_cash(), cash, "no cash lost")
	check_eq(GameState.get_bucket_quantity(&"trash_can"), 2, "the Bucket keeps the rest")
	check(not GameState.is_tutorial_seen(&"boxing_seen"), "the hints stay for the next boxing duel")
	var saved: Dictionary = read_json(SaveManager.get_save_path())
	check_eq(int(saved["bucket"]["catfish_bruiser"]), 0, "the save has no catfish either")
	await _continue_from_result(loss_scene)
	check(await wait_until(func() -> bool: return _finished_transitions.count(&"fishing") >= 2, BOOT_TIMEOUT_SEC), "back to the lake")
	DebugService.clear_forces()
	return true


# BOX-004, BOX-013 and input parity through the real scene.
func test_boxing_inputs_pause_and_both_screen_shapes() -> bool:
	DebugService.set_forced_attack_direction(&"right")
	if not check(await _enter_boxing(&"catfish_bruiser"), "reach the ring"):
		return true
	var scene := tree.current_scene
	var controller := scene.get_node("BoxingController") as BoxingController
	var world := scene.get_node("World") as BoxingWorld
	var hud := scene.get_node("BoxingCanvas") as BoxingHud
	var pause := scene.get_node("PauseOverlay") as PauseOverlay
	var widget := hud.get_widget()

	check(await wait_until(func() -> bool: return controller.get_snapshot()["attack_direction"] != &"", 6.0), "the fish winds up")
	await wait_frames(2)
	check_eq(world.get_fish_clip(), BoxingWorld.get_attack_clip(&"right", int(controller.get_snapshot()["attack_variant"])), "a dodge-right attack plays the mirrored clip")
	check(String(world.get_fish_clip()).ends_with(BoxingWorld.MIRROR_SUFFIX), "which is the mirror of the dodge-left one")
	check_eq(widget.get_shown_direction(), &"right", "the read-out shows the dodge direction")
	check_eq(widget.get_prompt_text(), TextDb.t(&"boxing.prompt.dodge_right"), "and says it in words")

	# A blocked punch during the wind-up must not hide the attack.
	var attack_clip := world.get_fish_clip()
	InputManager.press_action(&"box_jab")
	InputManager.release_action(&"box_jab")
	await wait_seconds(0.2)
	if controller.get_snapshot()["attack_direction"] != &"":
		check_eq(world.get_fish_clip(), attack_clip, "the wind-up keeps playing through a blocked jab")
	check(await wait_until(func() -> bool: return float(controller.get_snapshot()["player_hp"]) < 100.0, 3.0), "punching through the telegraph gets Darto hit")

	# Pause stops the clock; the dodge action answers the next attack.
	InputManager.press_action(InputActions.PAUSE)
	check(await wait_until(pause.is_open, 2.0), "the pause action opens the pause menu")
	InputManager.release_action(InputActions.PAUSE)
	var frozen: float = controller.get_snapshot()["time_left"]
	await wait_seconds(0.4)
	check_eq(controller.get_snapshot()["time_left"], frozen, "the round clock is frozen while paused")
	pause.resume()

	check(await wait_until(func() -> bool: return controller.get_snapshot()["attack_direction"] != &"", 6.0), "the fish winds up again")
	InputManager.press_action(&"box_dodge_right")
	InputManager.release_action(&"box_dodge_right")
	check(await wait_until(func() -> bool: return controller.get_snapshot()["counter_open"], 3.0), "the dodge action opens the counter window")
	await wait_frames(2)
	check(widget.get_prompt_text() == TextDb.t(&"boxing.prompt.counter") or widget.get_prompt_text() == TextDb.t(&"boxing.prompt.perfect"), "the read-out says COUNTER")
	var fish_hp: float = controller.get_snapshot()["fish_hp"]
	InputManager.press_action(&"box_cross")
	InputManager.release_action(&"box_cross")
	check(await wait_until(func() -> bool: return float(controller.get_snapshot()["fish_hp"]) <= fish_hp - 36.0 + 0.001, 2.0), "the cross action lands a counter")

	# BOX-013: four controls, none overlapping, all inside the safe area.
	var safe_root := scene.get_node("BoxingCanvas/SafeRoot") as Control
	var controls: Array[Control] = []
	for button: String in ["DodgeLeftButton", "DodgeRightButton", "JabButton", "CrossButton"]:
		controls.append(scene.get_node(RING + "MobileControls/" + button) as Control)
	var window := tree.root
	var original_size := window.size
	window.size = Vector2i(720, 1280)
	await wait_frames(4)
	check(hud.uses_touch_layout() and (scene.get_node(RING + "MobileControls") as Control).visible, "portrait shows the four touch controls")
	var bounds := safe_root.get_global_rect().grow(1.0)
	var fight_bottom := safe_root.get_global_rect().position.y + safe_root.size.y * BoxingHud.FIGHT_SHARE_PORTRAIT
	for index: int in controls.size():
		var rect := controls[index].get_global_rect()
		check(bounds.encloses(rect), "%s is inside the safe area" % controls[index].name)
		check(rect.position.y >= fight_bottom, "%s stays under the fight (GDD 94)" % controls[index].name)
		check(rect.size.x >= 48.0 and rect.size.y >= 48.0, "%s is a real touch target" % controls[index].name)
		for other: int in range(index + 1, controls.size()):
			check(not rect.intersects(controls[other].get_global_rect()), "%s and %s do not overlap" % [controls[index].name, controls[other].name])
	check(controls[0].get_global_rect().end.x <= controls[1].get_global_rect().position.x, "DODGE LEFT sits left of DODGE RIGHT")
	check(controls[2].get_global_rect().end.x <= controls[3].get_global_rect().position.x, "JAB sits left of CROSS")
	check(controls[0].get_global_rect().end.y <= controls[2].get_global_rect().position.y, "dodges sit on the top row, punches below")
	var widget_rect := widget.get_global_rect()
	check(widget_rect.end.y <= fight_bottom, "the telegraph read-out is in the fight area")
	var camera := scene.get_node("World/BoxingCamera") as DioramaCamera
	var focus := scene.get_node("World/BoxingSet/Markers/CameraFocus") as Node3D
	check_near(camera.get_frame_width(), float(focus.get_meta(&"width_portrait")), 0.001, "portrait uses its own framing")
	window.size = original_size
	await wait_frames(3)
	DebugService.clear_forces()
	return true


# --- Arm wrestling (GDD 168.8, 95, 176.13) ----------------------------------

const TABLE := "ArmCanvas/SafeRoot/"


## From the lake, hand a hooked fish to any duel scene.
func _enter_duel(duel_id: StringName, fish_id: StringName, prepare: Callable = Callable()) -> bool:
	if not await _enter_lake():
		return false
	GameState.set_tutorial_seen(&"boxing_seen")
	if prepare.is_valid():
		prepare.call()
	var fish := GameData.get_fish(fish_id)
	GameState.record_encounter(fish_id)
	GameState.current_fish = fish_id
	GameState.current_duel = duel_id
	GameState.current_catch = {"fish_id": fish_id, "weight_kg": fish.weight_min_kg, "is_big_one": false, "seed": 9}
	SceneRouter.goto_duel(duel_id, fish_id)
	var reached := await wait_until(func() -> bool: return _finished_transitions.has(duel_id), BOOT_TIMEOUT_SEC)
	await wait_frames(3)
	return reached and tree.current_scene != null


func test_arm_wrestle_scene_follows_the_blueprint_and_plays() -> bool:
	if not check(await _enter_duel(&"arm_wrestle", &"gourami_shady"), "a hooked fish reaches the table"):
		return true
	var scene := tree.current_scene
	check_eq(scene.name, &"ArmWrestle", "the Arm Wrestling scene is up")
	for path: String in [
		"ArmWrestleController", "World/ArmWrestleSet", "World/DartoArmRig", "World/FishArmRig", "World/ArmCamera",
		TABLE + "PositionBar", TABLE + "StaminaBar", TABLE + "RoundTimer", TABLE + "BurstWarning", TABLE + "MashButton",
		"PauseOverlay",
	]:
		check(scene.has_node(path), "node %s exists (GDD 168.8)" % path)
	var controller := scene.get_node("ArmWrestleController") as ArmWrestleController
	var world := scene.get_node("World") as ArmWrestleWorld
	var hud := scene.get_node("ArmCanvas") as ArmWrestleHud
	check_eq(controller.get_snapshot()["fish_id"], &"gourami_shady", "the table holds the fish that was hooked")
	check(await wait_until(func() -> bool: return controller.get_state() == ArmWrestleController.STATE_PULLING, 3.0), "the pull starts")

	# The MASH action and the touch button are the same input.
	var start: float = controller.get_snapshot()["position"]
	for _press: int in 3:
		InputManager.press_action(&"arm_mash")
		await wait_frames(1)
		InputManager.release_action(&"arm_mash")
		await wait_seconds(0.12)
	check(controller.get_snapshot()["stamina"] < 100.0, "the MASH action is accepted")
	var mash := scene.get_node(TABLE + "MashButton") as BaseButton
	var stamina: float = controller.get_snapshot()["stamina"]
	mash.button_down.emit()
	await wait_frames(2)
	mash.button_up.emit()
	check(float(controller.get_snapshot()["stamina"]) < stamina, "the MASH button presses the same action")
	check(world.get_darto_clip() == &"arm_push_hard" or world.get_darto_clip() == &"arm_push_light", "Darto pushes while pressing")
	check(not (world.get_fish_rig_node().get_node("AccessoryMeshes/Gloves") as Node3D).visible, "no gloves at the table")

	# The hands lean the way the bar moves.
	await wait_seconds(1.5)
	var position: float = controller.get_snapshot()["position"]
	check(signf(world.get_shown_lean()) == signf(position) or absf(position) < 1.0, "the arm leans to the side the bar shows")
	var bar := hud.get_position_bar()
	check((bar.get_marker_ratio() < 0.5) == (position > 0.0) or absf(position) < 0.5, "Darto winning moves the marker toward his end")

	# Pause stops the clock.
	InputManager.press_action(InputActions.PAUSE)
	var pause := scene.get_node("PauseOverlay") as PauseOverlay
	check(await wait_until(pause.is_open, 2.0), "the pause action opens the pause menu")
	InputManager.release_action(InputActions.PAUSE)
	var frozen: float = controller.get_snapshot()["time_left"]
	await wait_seconds(0.4)
	check_eq(controller.get_snapshot()["time_left"], frozen, "the round clock is frozen while paused")
	pause.resume()

	# A bot finishes it; the shared result flow takes over.
	DebugService.set_auto_duel(true)
	DebugService.set_auto_dialogue(true)
	check(await wait_until(func() -> bool: return controller.get_state() == ArmWrestleController.STATE_FINISHED, 40.0), "the match ends")
	var arm_result := controller.get_result()
	var result_scene := await _await_result()
	check(result_scene != null, "and the Result scene is shown")
	check(arm_result["player_won"], "a steady seven taps a second beats the gourami")
	check_eq(GameState.get_bucket_quantity(&"gourami_shady"), 1, "the gourami is in the Bucket")
	check_eq(GameState.get_stat(&"arm_wrestle_wins"), 1, "one arm wrestling win")
	check(GameState.is_tutorial_seen(&"arm_wrestle_seen"), "the arm wrestling hint is done")
	await _continue_from_result(result_scene)
	check(await wait_until(func() -> bool: return _finished_transitions.count(&"fishing") >= 2, BOOT_TIMEOUT_SEC), "CONTINUE returns to the lake")
	DebugService.clear_forces()
	return true


# ARM-012 (automatic part) and GDD Section 95.
func test_arm_wrestle_portrait_layout() -> bool:
	if not check(await _enter_duel(&"arm_wrestle", &"catfish_bruiser"), "reach the table"):
		return true
	var scene := tree.current_scene
	var hud := scene.get_node("ArmCanvas") as ArmWrestleHud
	var safe_root := scene.get_node("ArmCanvas/SafeRoot") as Control
	var window := tree.root
	var original_size := window.size
	window.size = Vector2i(720, 1280)
	await wait_frames(4)
	var area := safe_root.get_global_rect()
	var mash := (scene.get_node(TABLE + "MashButton") as Control).get_global_rect()
	var bar := (scene.get_node(TABLE + "PositionBar") as Control).get_global_rect()
	check(hud.uses_touch_layout() and (scene.get_node(TABLE + "MashButton") as Control).visible, "portrait shows the MASH button")
	check(mash.position.y >= area.position.y + area.size.y * 0.6, "MASH fills the bottom of the screen")
	check(mash.size.x >= area.size.x - 2.0 and mash.size.y >= ArmWrestleHud.MASH_HEIGHT_RANGE.x, "MASH is one large target (%dx%d)" % [int(mash.size.x), int(mash.size.y)])
	check(area.grow(1.0).encloses(mash), "MASH is inside the safe area")
	check(bar.position.y >= area.position.y + area.size.y * 0.45 and bar.end.y <= mash.position.y, "the bars sit in the lower half, above MASH")
	check(not bar.intersects(mash), "the bars and MASH do not overlap")
	var camera := scene.get_node("World/ArmCamera") as DioramaCamera
	var focus := scene.get_node("World/ArmWrestleSet/Markers/CameraFocus") as Node3D
	check_near(camera.get_frame_width(), float(focus.get_meta(&"width_portrait")), 0.001, "portrait uses its own framing")
	window.size = original_size
	await wait_frames(3)
	return true


# --- Dance (GDD 168.9, 175.16, 176.12) --------------------------------------

const STAGE := "DanceCanvas/SafeRoot/"


func test_dance_scene_plays_on_the_audio_clock() -> bool:
	if not check(await _enter_duel(&"dance", &"tilapia_gym_rat"), "a hooked fish reaches the stage"):
		return true
	var scene := tree.current_scene
	check_eq(scene.name, &"Dance", "the Dance scene is up")
	for path: String in [
		"DanceController", "RhythmClock", "ChartGenerator", "World/DanceSet", "World/DartoDancer", "World/FishDancer",
		"World/DanceCamera", STAGE + "LaneContainer/Lane1", STAGE + "LaneContainer/Lane2", STAGE + "LaneContainer/Lane3",
		STAGE + "LaneContainer/Lane4", STAGE + "HitLine", STAGE + "ScoreWidget", STAGE + "ComboWidget",
		STAGE + "JudgmentLabel", STAGE + "BeatPulse", "PauseOverlay",
	]:
		check(scene.has_node(path), "node %s exists (GDD 168.9)" % path)
	var controller := scene.get_node("DanceController") as DanceController
	var clock := scene.get_node("RhythmClock") as RhythmClock
	var music := AudioManager.get_music_engine()
	check_eq(clock.source, RhythmClock.SOURCE_AUDIO, "the duel is judged on the audio clock")
	check(await wait_until(music.is_song_playing, 30.0), "the koplo track is rendered and starts")
	var first := clock.get_time()
	await wait_seconds(0.5)
	var second := clock.get_time()
	check(second > first + 0.3, "the song clock follows the playing audio (%.2f -> %.2f s)" % [first, second])
	check_eq(music.get_song_schedule()["seed"], controller.get_chart()["seed"], "the track playing is the chart's own")

	# Lane input: the key action and the touch target both reach the rules.
	var notes := controller.get_notes()
	check(await wait_until(func() -> bool: return clock.get_time() >= float(notes[0]["time"]) - 0.01, 10.0), "the first note arrives")
	(scene.get_node("DanceCanvas") as DanceHud).get_lane_button(int(notes[0]["lane"])).button_down.emit()
	await wait_frames(1)
	check(controller.get_player_judgment(0) != &"" and controller.get_player_judgment(0) != DanceController.MISS, "a touch on the right lane hits the first note")

	# Pausing restarts the dance from the count-in with the same chart.
	var chart_seed: int = controller.get_chart()["seed"]
	var pause := scene.get_node("PauseOverlay") as PauseOverlay
	pause.open()
	check(tree.paused, "the dance pauses")
	pause.resume()
	await wait_frames(2)
	check_eq(controller.get_snapshot()["player_score"], 0, "after a pause the dance starts over")
	check_eq(controller.get_chart()["seed"], chart_seed, "with the same chart")
	check(await wait_until(music.is_song_playing, 10.0), "and the track starts again")

	DebugService.set_forced_result(&"win")
	DebugService.set_auto_dialogue(true)
	var result_scene := await _await_result()
	check(result_scene != null, "the Result scene is shown")
	check_eq(GameState.get_stat(&"dance_wins"), 1, "one dance win")
	check(not music.is_song_playing(), "the track stops after the dance")
	await _continue_from_result(result_scene)
	check(await wait_until(func() -> bool: return _finished_transitions.count(&"fishing") >= 2, BOOT_TIMEOUT_SEC), "CONTINUE returns to the lake")
	DebugService.clear_forces()
	return true


func test_dance_portrait_lanes_are_full_touch_targets() -> bool:
	if not check(await _enter_duel(&"dance", &"catfish_bruiser"), "reach the stage"):
		return true
	var scene := tree.current_scene
	var hud := scene.get_node("DanceCanvas") as DanceHud
	var window := tree.root
	var original := window.size
	window.size = Vector2i(720, 1280)
	await wait_frames(4)
	var area := (scene.get_node("DanceCanvas/SafeRoot") as Control).get_global_rect()
	var widths: Array[float] = []
	for lane: int in 4:
		var rect := hud.get_lane_button(lane).get_global_rect()
		widths.append(rect.size.x)
		check(rect.size.y >= area.size.y * 0.3, "lane %d touch target spans the lower lane (%d px)" % [lane + 1, int(rect.size.y)])
		check(area.grow(1.0).encloses(rect), "lane %d is inside the safe area" % (lane + 1))
		if lane > 0:
			check(not rect.intersects(hud.get_lane_button(lane - 1).get_global_rect()), "lanes %d and %d do not overlap" % [lane, lane + 1])
	check(widths.max() - widths.min() < 1.0 and widths[0] >= 80.0, "four equal, wide lanes (%d pt)" % int(widths[0]))
	window.size = original
	await wait_frames(3)
	return true


# --- The bucket limit (revision 6.12) ------------------------------------------

## A new game's bucket holds 5 catches; Big Bucket makes it 10, 15 and 20. A
## full bucket refuses the next cast and says why, until a sale makes room.
func test_a_full_bucket_waits_for_the_market() -> bool:
	if not check(await _enter_lake(), "New Game reaches the lake"):
		return true
	var scene := tree.current_scene
	var controller := scene.get_node("FishingController") as FishingController
	var hud := scene.get_node("FishingCanvas") as FishingHud
	var capacities: Array[int] = []
	for level: int in 4:
		capacities.append(UpgradeEffects.bucket_capacity(level))
	check_eq(capacities, [5, 10, 15, 20] as Array[int], "the bucket holds 5, 10, 15, 20")
	var upgrade := GameData.get_upgrade(&"bucket")
	check_eq(upgrade.prices, [10000, 30000, 70000] as Array[int], "Big Bucket costs Rp 10.000, 30.000, 70.000")
	check(UpgradeEffects.describe(&"bucket", 0).contains("5"), "the shop names the size even before the first level")
	check_eq(GameState.get_bucket_capacity(), 5, "a new game starts at 5")

	GameState.add_bucket_item(&"catfish_bruiser", 5)
	check(GameState.is_bucket_full(), "five catches fill it")
	await wait_frames(2)
	var chip := hud.get_node("SafeRoot/TopBar/BucketWidget") as Control
	var count_label := chip.find_children("*", "Label", true, false)[0] as Label
	check_eq(count_label.text, "5/5", "the chip reads count over capacity")
	# Inside the chip's padding, clear of its rim on the right.
	check(count_label.get_global_rect().end.x <= chip.get_global_rect().end.x - float(UiTokens.SPACE_8) + 0.5, "inside the chip (%s in %s)" % [count_label.get_global_rect(), chip.get_global_rect()])
	InputManager.press_action(&"fish_cast")
	await wait_frames(4)
	check_eq(controller.get_state(), FishingController.STATE_IDLE, "CAST does nothing with a full bucket")
	check(hud.is_message_showing(), "and the HUD says the bucket is full")

	GameState.remove_bucket_item(&"catfish_bruiser", 1)
	check(not GameState.is_bucket_full(), "a sale makes room")
	await wait_seconds(2.8)
	InputManager.press_action(&"fish_cast")
	check(await wait_until(func() -> bool: return controller.get_state() != FishingController.STATE_IDLE, 2.0), "and CAST works again")
	controller.cancel_to_idle()

	GameState.debug_set_upgrade_level(&"bucket", 1)
	check_eq(GameState.get_bucket_capacity(), 10, "Big Bucket Lv1 holds 10")
	return true


# --- Small happenings at the fishing spot (revision 6.12) --------------------

## The happenings come by themselves once the first lessons are done, each one
## plays out in the real scene and leaves nothing behind, a bottle tapped in
## time pays out, and a bite clears their words at once.
func test_fishing_happenings_play_and_step_aside_for_a_bite() -> bool:
	if not check(await _enter_lake(), "New Game reaches the lake"):
		return true
	var scene := tree.current_scene
	var director := scene.get_node("EventDirector") as FishingEventDirector
	var hud := scene.get_node("FishingCanvas") as FishingHud
	var controller := scene.get_node("FishingController") as FishingController
	var stage := (scene.get_node("World") as FishingWorld).get_event_stage()
	var dialogue := scene.get_node("DialogueBox") as DialogueBox
	FishingEventDirector.enabled = true
	Engine.time_scale = 6.0

	check_eq(director.get_events().get_history().size(), 0, "nothing happens before the first lessons are done")
	GameState.set_tutorial_seen(&"fishing_seen")
	StoryDirector.complete_event(&"story_first_fish", false)
	check(await wait_until(func() -> bool: return not director.get_events().get_history().is_empty(), 10.0), "then one comes by itself")
	await _until_happening_ends(director, dialogue, 30.0)

	for event_id: StringName in FishingEvents.EVENTS:
		if event_id == FishingEvents.DRAGONFLY or FishingEvents.is_pier_event(event_id):
			continue
		director.start(event_id)
		check(await _until_happening_ends(director, dialogue, 30.0), "%s plays out" % event_id)
		await wait_until(func() -> bool: return not stage.is_busy(), 5.0)
		check(not stage.is_busy(), "%s leaves nothing behind" % event_id)

	var cash := GameState.get_cash()
	director.start(FishingEvents.BOTTLE)
	check(await wait_until(hud.is_event_tap_visible, 3.0), "GRAB IT follows the bottle")
	check(tree.root.get_visible_rect().encloses(hud.get_event_tap().get_global_rect()), "on screen")
	hud.get_event_tap().pressed.emit()
	await wait_frames(3)
	check(not hud.is_event_tap_visible(), "a tap takes the bottle")
	var gained := GameState.get_cash() - cash
	check(gained == 0 or FishingEventDirector.BOTTLE_CASH.has(gained), "it held a note or a little money (Rp %d)" % gained)
	check(await wait_until(dialogue.is_playing, 2.0), "what it held reads in the dialogue box")
	check_eq(str(dialogue.get_current_line().get("speaker", "")), TextDb.t(&"fishing.event.bottle.title"), "under the bottle's title")
	await _until_happening_ends(director, dialogue, 10.0)

	# The family's texts read in the dialogue box too, and a bite closes it.
	DebugService.set_fast_wait(true)
	director.start(FishingEvents.FAMILY)
	check(await wait_until(dialogue.is_playing, 2.0), "a family text opens the dialogue box")
	check(str(dialogue.get_current_line().get("speaker", "")).ends_with("RINI") or str(dialogue.get_current_line().get("speaker", "")).ends_with("NISA"), "from Rini or Nisa")
	controller.start_cast()
	check(await wait_until(func() -> bool: return controller.get_state() == FishingController.STATE_BITE_WARNING or controller.get_state() == FishingController.STATE_STRIKE_WINDOW, 10.0), "a bite comes while it is open")
	check(not dialogue.is_playing(), "and the bite closes it, so the strike is never missed")
	check(InputManager.is_gameplay_input_enabled(), "with the controls back")
	controller.cancel_to_idle()
	await _until_happening_ends(director, dialogue, 10.0)

	# A bite while the children call out: their words go at once.
	director.start(FishingEvents.KITES)
	check(await wait_until(func() -> bool: return hud.get_event_caption() != "", 10.0), "the children call out")
	controller.start_cast()
	check(await wait_until(func() -> bool: return controller.get_state() == FishingController.STATE_BITE_WARNING or controller.get_state() == FishingController.STATE_STRIKE_WINDOW, 10.0), "a bite comes")
	check_eq(hud.get_event_caption(), "", "the bite clears the happening's words")
	Engine.time_scale = 1.0
	FishingEventDirector.enabled = false
	DebugService.set_fast_wait(false)
	DebugService.clear_forces()
	return true


## Waits for the running happening to end, tapping through its dialogue box.
func _until_happening_ends(director: FishingEventDirector, dialogue: DialogueBox, timeout_sec: float) -> bool:
	var deadline := Time.get_ticks_msec() + int(timeout_sec * 1000.0)
	while director.get_events().get_running() != &"":
		if Time.get_ticks_msec() > deadline:
			return false
		if dialogue.is_playing():
			dialogue.advance()
		await tree.process_frame
	return true


# --- Suwit, Wheel and Result (GDD 168.6, 168.10, 168.11) --------------------

## Revision 6.12: on a phone the fish's tell card is one size and inside the
## screen for every word it can show, in either language, the longest (the
## Charm's REAL MOVE) included. It used to stretch past the right edge.
func test_suwit_tell_card_keeps_one_size_on_screen() -> bool:
	if not check(await _enter_duel(&"suwit", &"gourami_shady"), "a hooked fish reaches the table"):
		return true
	var scene := tree.current_scene
	var hud := scene.get_node("SuwitCanvas") as SuwitHud
	var tell := scene.get_node("SuwitCanvas/SafeRoot/TellWidget") as Control
	var label := hud.get(&"_tell_label") as Label
	var window := tree.root
	var original := window.size
	window.size = Vector2i(720, 1280)
	await wait_frames(4)
	# Held still, so the countdown does not write over the words under test.
	tree.paused = true
	tell.visible = true
	var canvas := window.get_visible_rect().size
	var language := TextDb.get_language()
	var first := Vector2.ZERO
	for each: String in TextDb.LANGUAGES:
		TextDb.set_language(each)
		var texts: Array[String] = [TextDb.t(&"suwit.tell")]
		for move: StringName in SuwitController.MOVES:
			var word := TextDb.t(StringName("suwit.move.%s" % move))
			texts.append(word)
			texts.append(TextDb.tf(&"suwit.real_move", {"move": word}))
		for text: String in texts:
			label.text = text
			hud.call(&"_fit_tell_text")
			await wait_frames(2)
			var rect := tell.get_global_rect()
			if first == Vector2.ZERO:
				first = rect.size
			check(rect.position.x >= -0.5 and rect.end.x <= canvas.x + 0.5, "\"%s\": the card stays on screen (%.0f..%.0f of %.0f)" % [text, rect.position.x, rect.end.x, canvas.x])
			check(rect.size.distance_to(first) < 0.5, "\"%s\": the card keeps one size (%s vs %s, font %d)" % [text, rect.size, first, label.get_theme_font_size(&"font_size")])
			check(label.get_line_count() <= 2, "\"%s\": two lines at most" % text)
			var font := label.get_theme_font(&"font")
			check(OverlayPanel.longest_word_width(font, label.get_theme_font_size(&"font_size"), text) <= label.size.x + 0.5, "\"%s\": every word fits" % text)
	TextDb.set_language(language)
	tree.paused = false
	window.size = original
	await wait_frames(3)
	return true


func test_suwit_scene_follows_the_blueprint_and_plays() -> bool:
	if not check(await _enter_duel(&"suwit", &"gourami_shady", func() -> void: GameState.debug_set_upgrade_level(&"charm", 1)), "a hooked fish reaches the table"):
		return true
	var scene := tree.current_scene
	check_eq(scene.name, &"Suwit", "the Suwit scene is up")
	for path: String in [
		"SuwitController", "World/SuwitSet", "World/DartoSuwitPose", "World/FishSuwitPose", "World/SuwitCamera",
		"SuwitCanvas/SafeRoot/ScoreDots", "SuwitCanvas/SafeRoot/Countdown", "SuwitCanvas/SafeRoot/TellWidget",
		"SuwitCanvas/SafeRoot/ChoiceRow/RockButton", "SuwitCanvas/SafeRoot/ChoiceRow/ScissorsButton",
		"SuwitCanvas/SafeRoot/ChoiceRow/PaperButton", "SuwitCanvas/SafeRoot/CharmButton", "PauseOverlay",
	]:
		check(scene.has_node(path), "node %s exists (GDD 168.10)" % path)
	var controller := scene.get_node("SuwitController") as SuwitController
	var hud := scene.get_node("SuwitCanvas") as SuwitHud
	check(await wait_until(func() -> bool: return controller.get_state() == SuwitController.STATE_COUNTDOWN, 4.0), "the first countdown starts")
	check_eq(controller.get_snapshot()["charm_charges"], 1, "Charm Lv1: one charge this duel")
	InputManager.press_action(&"suwit_charm")
	InputManager.release_action(&"suwit_charm")
	check(await wait_until(func() -> bool: return controller.get_snapshot()["charm_move"] != &"", 1.0), "C uses the charm")
	await wait_frames(2)
	check(hud.get_tell_label_text().begins_with("REAL MOVE"), "the HUD shows the real move")
	InputManager.press_action(&"suwit_paper")
	InputManager.release_action(&"suwit_paper")
	check(await wait_until(func() -> bool: return controller.get_snapshot()["player_move"] == &"paper", 1.0), "3 picks PAPER")

	# Button layout: three large moves, never touching (SUWIT-009, automatic part).
	var buttons: Array[Rect2] = []
	for move: StringName in SuwitController.MOVES:
		buttons.append(hud.get_move_button(move).get_global_rect())
	for index: int in buttons.size():
		check(buttons[index].size.x >= 150.0 and buttons[index].size.y >= 120.0, "move button %d is large" % index)
		if index > 0:
			check(buttons[index].position.x - buttons[index - 1].end.x >= 20.0, "move buttons %d and %d have a clear gap" % [index - 1, index])

	DebugService.set_auto_duel(true)
	DebugService.set_auto_dialogue(true)
	var result_scene := await _await_result()
	check(result_scene != null, "the match ends at the Result scene")
	check_eq(GameState.get_stat(&"suwit_wins") + GameState.get_stat(&"duel_losses"), 1, "the match was recorded once")
	await _continue_from_result(result_scene)
	check(await wait_until(func() -> bool: return _finished_transitions.count(&"fishing") >= 2, BOOT_TIMEOUT_SEC), "back to the lake")
	DebugService.clear_forces()
	return true


func test_wheel_and_result_follow_their_blueprints() -> bool:
	if not check(await _enter_lake(), "reach the lake"):
		return true
	GameState.set_tutorial_seen(&"boxing_seen")
	GameState.set_tutorial_seen(&"wheel_seen")
	GameState.current_fish = &"tilapia_gym_rat"
	GameState.current_catch = {"fish_id": &"tilapia_gym_rat", "weight_kg": 1.0, "is_big_one": false, "seed": 777}
	SceneRouter.goto_wheel(&"tilapia_gym_rat")
	check(await wait_until(func() -> bool: return _finished_transitions.has(&"wheel"), BOOT_TIMEOUT_SEC), "the Wheel opens")
	await wait_frames(3)
	var scene := tree.current_scene
	for path: String in ["WheelController", "World/FishDisplayAnchor", "World/WheelCamera", "WheelCanvas/SafeRoot/FishTitle",
		"WheelCanvas/SafeRoot/WheelGraphic", "WheelCanvas/SafeRoot/Pointer", "WheelCanvas/SafeRoot/ResultLabel", "WheelCanvas/SafeRoot/SkipHoldIndicator"]:
		check(scene.has_node(path), "node %s exists (GDD 168.6)" % path)
	var wheel := scene.get_node("WheelController") as WheelController
	var chosen := wheel.get_preselected_duel_id()
	check(ContentIds.DUEL_IDS.has(chosen), "the duel is chosen before the spin (%s)" % chosen)
	check_eq(chosen, WheelController.pick_duel(&"tilapia_gym_rat", 777), "and it comes from the catch's seed")
	# Holding the action for 0.6 s skips to the reveal on later Wheels.
	InputManager.press_action(&"fish_cast")
	check(await wait_until(func() -> bool: return wheel.was_skipped(), 2.0), "a held action skips the spin")
	InputManager.release_action(&"fish_cast")
	check(await wait_until(func() -> bool: return _finished_transitions.has(chosen), BOOT_TIMEOUT_SEC), "the chosen duel starts")

	# Straight to a Result: its blueprint and the dialogue gate on CONTINUE.
	await wait_until(func() -> bool: return not SceneRouter.is_transitioning(), BOOT_TIMEOUT_SEC)
	SceneRouter.goto_result({"duel_id": &"suwit", "fish_id": &"carp_golden", "player_won": false, "duration_sec": 9.0, "seed": 4, "metrics": {}})
	var result_scene := await _await_result()
	if not check(result_scene != null, "the Result scene opens"):
		return true
	for path: String in ["ResultController", "World/ResultStageAnchor", "World/DartoResultPose", "World/FishResultPose", "World/ResultCamera",
		"ResultCanvas/SafeRoot/ResultTitle", "ResultCanvas/SafeRoot/DetailLabel", "ResultCanvas/SafeRoot/ContinueButton"]:
		check(result_scene.has_node(path), "node %s exists (GDD 168.11)" % path)
	check(not result_scene.has_node("ResultCanvas/SafeRoot/AutoContinueProgress"), "auto-continue progress bar is removed")
	var fish_pose := result_scene.get_node("World/FishResultPose") as Node3D
	var float_spot := result_scene.get_node("World/ResultStageAnchor/Markers/FloatSpot") as Node3D
	var to_water := float_spot.global_position - fish_pose.global_position
	to_water.y = 0.0
	var jump_dir := fish_pose.global_transform.basis.x
	jump_dir.y = 0.0
	check(jump_dir.normalized().dot(to_water.normalized()) > 0.9, "an escaped fish faces and leaps toward the water, not onto land")
	var loss_darto_player := result_scene.get_node("World/DartoResultPose/Rig/AnimationPlayer") as AnimationPlayer
	check(loss_darto_player.current_animation == &"result_lose_sad" or loss_darto_player.current_animation == &"result_lose_loop", "Darto plays his sad disappointed reaction on a duel loss (%s)" % loss_darto_player.current_animation)
	var box := result_scene.get_node("DialogueBox") as DialogueBox
	check(box.is_playing(), "the fish has its say first")
	check_eq(box.get_current_line()["speaker"], "GOLDEN CARP", "the carp speaks")
	var continue_btn := result_scene.get_node("ResultCanvas/SafeRoot/ContinueButton") as BaseButton
	check(continue_btn.disabled, "CONTINUE waits for the dialogue")
	box.advance()
	box.advance()
	box.advance()
	box.advance()
	check(not box.is_playing(), "tapping through ends the dialogue")
	await wait_frames(2)
	check(not continue_btn.disabled, "CONTINUE enables once the dialogue ends")
	continue_btn.pressed.emit()
	check(await wait_until(func() -> bool: return _finished_transitions.count(&"fishing") >= 2, BOOT_TIMEOUT_SEC), "pressing CONTINUE returns to the lake")
	return true


# Exit gate: every fish works in every duel it can meet (in the real scenes).
# Cempaka Lake's six fish play the four original duels. Since revision 6.7
# each spot's five fish also play the spot's own duel, and the spot's legend
# plays the two shared duels of that spot's Wheel.
func test_every_fish_in_every_duel_scene() -> bool:
	if not check(await _enter_lake(), "reach the lake"):
		return true
	GameState.set_tutorial_seen(&"boxing_seen")
	DebugService.set_auto_dialogue(true)
	DebugService.set_forced_result(&"win")
	var pairs: Array = []
	for duel_id: StringName in [&"boxing", &"arm_wrestle", &"dance", &"suwit"]:
		for fish_id: StringName in ContentIds.fish_of_location(ContentIds.START_LOCATION):
			pairs.append([duel_id, fish_id])
	for location: LocationData in GameData.get_all_locations():
		if location.id == ContentIds.START_LOCATION:
			continue
		var signature: StringName = location.wheel_segments[0]
		var fish_ids := ContentIds.fish_of_location(location.id)
		for fish_id: StringName in fish_ids:
			pairs.append([signature, fish_id])
		for duel_id: StringName in location.get_duel_ids():
			if duel_id != signature:
				pairs.append([duel_id, fish_ids[fish_ids.size() - 1]])
	var played := 0
	for pair: Array in pairs:
		var duel_id: StringName = pair[0]
		var fish := GameData.get_fish(pair[1])
		await wait_until(func() -> bool: return not SceneRouter.is_transitioning(), BOOT_TIMEOUT_SEC)
		GameState.current_fish = fish.id
		GameState.current_catch = {"fish_id": fish.id, "weight_kg": fish.weight_min_kg, "is_big_one": false, "seed": played + 1}
		var before := _finished_transitions.count(&"result")
		SceneRouter.goto_duel(duel_id, fish.id)
		var reached := await wait_until(func() -> bool: return _finished_transitions.count(&"result") > before, 30.0)
		check(reached, "%s vs %s reaches the Result" % [duel_id, fish.id])
		played += 1 if reached else 0
	check_eq(pairs.size(), 52, "24 lake pairs, 20 spot-duel pairs and 8 legend pairs")
	check_eq(played, pairs.size(), "every fish-duel pair runs")
	check_eq(GameState.get_stat(&"duel_wins"), pairs.size(), "and each one is recorded once")
	DebugService.clear_forces()
	return true
