extends Node
## Centralized Google AdMob facade (Per-Placement Rewarded + Limited Interstitial + UMP).
##
## Runs natively on Android/iOS through the Poing Studios Godot AdMob plugin
## when the native singleton is present. Preloads each Ad Unit contextually right
## before the player reaches its placement to maximize AdMob show rate and avoid
## wasting bandwidth on unused units. On Desktop, Web, headless tests, or offline
## devices, every ad surface degrades silently so the game stays 100% playable.

signal rewarded_availability_changed(ready: bool)
signal interstitial_availability_changed(ready: bool)
signal privacy_options_changed(required: bool)
signal ad_overlay_changed(showing: bool)
signal _native_rewarded_closed()
signal _native_interstitial_closed()

const CONFIG_PATH := "res://data/monetization/admob_config.tres"
const RETRY_DELAYS_SEC: Array[float] = [15.0, 30.0, 60.0, 120.0]
const MAX_TRACKED_CATCH_SEEDS := 32
## Google Mobile Ads cached fullscreen ads expire after 60 minutes; discard at 50 min.
const CACHE_TTL_MSEC := 50 * 60 * 1000
## Only preload an interstitial when remaining cooldown/grace is within this window.
const PRELOAD_LOOKAHEAD_SEC := 45.0

var _config: AdConfig = AdConfig.new()
var _initialized: bool = false
var _sdk_ready: bool = false
var _ad_showing: bool = false
var _privacy_options_required: bool = false

# Per-placement native Poing AdMob ad caches & load states.
var _rewarded_ads: Dictionary[StringName, RewardedAd] = {}
var _rewarded_loaded_at: Dictionary[StringName, int] = {}
var _rewarded_loading: Dictionary[StringName, bool] = {}
var _rewarded_retry_index: Dictionary[StringName, int] = {}
var _rewarded_next_retry_msec: Dictionary[StringName, int] = {}

var _interstitial_ads: Dictionary[StringName, InterstitialAd] = {}
var _interstitial_loaded_at: Dictionary[StringName, int] = {}
var _interstitial_loading: Dictionary[StringName, bool] = {}
var _interstitial_retry_index: Dictionary[StringName, int] = {}
var _interstitial_next_retry_msec: Dictionary[StringName, int] = {}

var _rewarded_earned_pending: bool = false
var _init_listener: OnInitializationCompleteListener
var _reward_listener: OnUserEarnedRewardListener
var _rewarded_content_cb: FullScreenContentCallback
var _interstitial_content_cb: FullScreenContentCallback

# Audio/input restoration across fullscreen ads.
var _prev_audio_paused: bool = false
var _prev_gameplay_input: bool = true

# Frequency capping & per-catch / per-visit session limits (never saved).
var _last_interstitial_msec: int = -1
var _last_rewarded_msec: int = -1
var _eligible_transitions: int = 0
var _rematch_used_seeds: Array[int] = []
var _respin_used_seeds: Array[int] = []
var _market_visit_serial: int = 0
var _sale_bonus_active: bool = false
var _sale_bonus_visit_serial: int = -1
var _fee_waiver_active: bool = false
var _fee_waiver_visit_serial: int = -1

# Debug/test simulation state (never enabled in release builds).
var _simulate_mode: bool = false
var _simulate_rewarded_loaded: bool = false
var _simulate_interstitial_loaded: bool = false
var _simulate_rewarded_succeeds: bool = true
var _simulate_auto_reload: bool = true
var _clock_offset_msec: int = 0
var _last_shown_placement: StringName = &""
var _last_shown_unit_id: String = ""
var _rewarded_shown_count: int = 0
var _interstitial_shown_count: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_config()
	GameState.state_replaced.connect(_reset_session_limits)
	call_deferred("_connect_scene_router")


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED and _sdk_ready and not _ad_showing:
		# Reset retry backoffs so returning online refreshes the current scene's placement.
		_rewarded_retry_index.clear()
		_rewarded_next_retry_msec.clear()
		_interstitial_retry_index.clear()
		_interstitial_next_retry_msec.clear()
		var router := get_node_or_null("/root/SceneRouter")
		if router != null and router.has_method(&"get_current_scene_id"):
			_preload_for_scene(router.call(&"get_current_scene_id"))


# --- Lifecycle & UMP Consent ------------------------------------------------

## Non-blocking startup called during Boot. Requests UMP consent (if required
## by the player's region) and initializes Google Mobile Ads on Android/iOS.
func initialize_ads() -> void:
	if _initialized:
		return
	_initialized = true
	if not _config.enabled:
		GameLog.info(&"ADS", "disabled by AdConfig")
		return
	if not is_native_ads_supported():
		GameLog.info(&"ADS", "native AdMob unavailable on this platform", {"platform": OS.get_name()})
		return

	_setup_native_callbacks()
	var request := ConsentRequestParameters.new()
	request.tag_for_under_age_of_consent = false
	UserMessagingPlatform.consent_information.update(
		request,
		_on_consent_info_updated,
		_on_consent_info_failed
	)


func get_config() -> AdConfig:
	return _config


func is_native_ads_supported() -> bool:
	var os_name := OS.get_name()
	if os_name != "Android" and os_name != "iOS":
		return false
	return Engine.has_singleton("PoingGodotAdMob")


func is_ads_enabled() -> bool:
	return _config.enabled and (is_native_ads_supported() or _simulate_mode)


func is_showing_ad() -> bool:
	return _ad_showing


func is_rewarded_ready(placement: StringName = &"") -> bool:
	if not _config.enabled or _ad_showing:
		return false
	if _simulate_mode:
		return _simulate_rewarded_loaded
	if placement != &"":
		return _get_fresh_rewarded(placement) != null
	for key: StringName in _rewarded_ads.keys():
		if _get_fresh_rewarded(key) != null:
			return true
	return false


func is_interstitial_ready(placement: StringName = &"") -> bool:
	if not _config.enabled or _ad_showing:
		return false
	if _simulate_mode:
		return _simulate_interstitial_loaded
	if placement != &"":
		return _get_fresh_interstitial(placement) != null
	for key: StringName in _interstitial_ads.keys():
		if _get_fresh_interstitial(key) != null:
			return true
	return false


func is_privacy_options_required() -> bool:
	if _simulate_mode:
		return _privacy_options_required
	if not is_native_ads_supported():
		return false
	return _privacy_options_required


func show_privacy_options_form() -> void:
	if _simulate_mode:
		GameLog.info(&"ADS", "simulated privacy options form opened")
		return
	if not is_native_ads_supported():
		return
	UserMessagingPlatform.show_privacy_options_form(_on_privacy_options_dismissed)


## Contextually preloads a specific Rewarded Ad Unit right before the player
## can tap it (no-op if already cached, loading, or in retry backoff).
func prepare_rewarded(placement: StringName) -> void:
	if not _sdk_ready or _ad_showing or placement == &"":
		return
	if _get_fresh_rewarded(placement) != null or bool(_rewarded_loading.get(placement, false)):
		return
	if _now_msec() < int(_rewarded_next_retry_msec.get(placement, 0)):
		return
	_load_rewarded(placement)


## Contextually preloads a specific Interstitial Ad Unit ONLY when the player
## is eligible (or within PRELOAD_LOOKAHEAD_SEC of eligibility) so we never
## request interstitials that will go unshown.
func prepare_interstitial(placement: StringName) -> void:
	if not _sdk_ready or _ad_showing or placement == &"":
		return
	if not _should_preload_interstitial():
		return
	if _get_fresh_interstitial(placement) != null or bool(_interstitial_loading.get(placement, false)):
		return
	if _now_msec() < int(_interstitial_next_retry_msec.get(placement, 0)):
		return
	_load_interstitial(placement)


# --- Rewarded Ads -----------------------------------------------------------

## Plays a voluntary rewarded video ad for `placement` and returns true ONLY
## when the player finished watching and earned the reward.
func show_rewarded(placement: StringName) -> bool:
	if not is_rewarded_ready(placement):
		return false

	_last_shown_placement = placement
	_last_shown_unit_id = _config.resolve_rewarded_unit_id(placement)
	_begin_fullscreen_ad()
	var earned := false

	if _simulate_mode:
		await get_tree().process_frame
		earned = _simulate_rewarded_succeeds
		if not _simulate_auto_reload:
			_simulate_rewarded_loaded = false
			rewarded_availability_changed.emit(false)
	else:
		var ad := _take_rewarded(placement)
		rewarded_availability_changed.emit(is_rewarded_ready())
		if ad != null:
			_rewarded_earned_pending = false
			ad.show(_reward_listener)
			await _native_rewarded_closed
			earned = _rewarded_earned_pending
			ad.destroy()

	_end_fullscreen_ad()

	if earned:
		_last_rewarded_msec = _now_msec()
		_rewarded_shown_count += 1
		GameLog.info(&"ADS", "rewarded earned", {"placement": placement, "unit": _last_shown_unit_id})
	else:
		GameLog.info(&"ADS", "rewarded dismissed without reward", {"placement": placement})
	return earned


# --- Limited Interstitial Ads -----------------------------------------------

## Pure guardrail check (does not mutate transition counters).
func can_show_interstitial(placement: StringName = &"") -> bool:
	if not is_interstitial_ready(placement):
		return false
	if not GameState.is_tutorial_seen(&"fishing_seen") or not GameState.is_tutorial_seen(&"market_seen"):
		return false
	var play_time := float(GameState.get_stat(&"play_time_sec"))
	if play_time < _config.interstitial_min_play_time_sec:
		return false
	if _eligible_transitions < _config.interstitial_min_transitions:
		return false
	var now := _now_msec()
	if _last_interstitial_msec >= 0:
		var cooldown_msec := int(_config.interstitial_cooldown_sec * 1000.0)
		if now - _last_interstitial_msec < cooldown_msec:
			return false
	if _last_rewarded_msec >= 0:
		var grace_msec := int(_config.interstitial_after_rewarded_grace_sec * 1000.0)
		if now - _last_rewarded_msec < grace_msec:
			return false
	return true


## Called ONLY at natural transitions (leaving Market with no Story Event
## queued, or continuing from Result back to Fishing). Returns true if an
## interstitial was actually displayed.
func maybe_show_interstitial(placement: StringName) -> bool:
	if not is_ads_enabled() or _ad_showing:
		return false
	_eligible_transitions += 1
	if not can_show_interstitial(placement):
		return false

	_last_shown_placement = placement
	_last_shown_unit_id = _config.resolve_interstitial_unit_id(placement)
	_begin_fullscreen_ad()

	if _simulate_mode:
		await get_tree().process_frame
		if not _simulate_auto_reload:
			_simulate_interstitial_loaded = false
			interstitial_availability_changed.emit(false)
	else:
		var ad := _take_interstitial(placement)
		interstitial_availability_changed.emit(is_interstitial_ready())
		if ad != null:
			ad.show()
			await _native_interstitial_closed
			ad.destroy()

	_end_fullscreen_ad()
	_last_interstitial_msec = _now_msec()
	_eligible_transitions = 0
	_interstitial_shown_count += 1
	GameLog.info(&"ADS", "interstitial shown", {"placement": placement, "unit": _last_shown_unit_id})
	return true


# --- Per-Catch & Per-Visit Rewarded Placement Limits ------------------------

func can_offer_rematch(catch_seed: int) -> bool:
	return is_rewarded_ready(AdConfig.PLACEMENT_REWARDED_REMATCH) and not _rematch_used_seeds.has(catch_seed)


func mark_rematch_used(catch_seed: int) -> void:
	_record_seed(_rematch_used_seeds, catch_seed)


func has_used_rematch(catch_seed: int) -> bool:
	return _rematch_used_seeds.has(catch_seed)


func can_offer_wheel_respin(catch_seed: int) -> bool:
	return is_rewarded_ready(AdConfig.PLACEMENT_REWARDED_RESPIN) and not _respin_used_seeds.has(catch_seed)


func mark_wheel_respin_used(catch_seed: int) -> void:
	_record_seed(_respin_used_seeds, catch_seed)


func has_used_wheel_respin(catch_seed: int) -> bool:
	return _respin_used_seeds.has(catch_seed)


func begin_market_visit() -> int:
	_market_visit_serial += 1
	return _market_visit_serial


func get_sale_bonus_rate() -> float:
	return _config.market_sale_bonus_rate


func is_sale_bonus_active() -> bool:
	return _sale_bonus_active


func can_offer_sale_bonus() -> bool:
	return is_rewarded_ready(AdConfig.PLACEMENT_REWARDED_WARUNG) and not _sale_bonus_active and _sale_bonus_visit_serial != _market_visit_serial


func activate_sale_bonus() -> void:
	_sale_bonus_active = true
	_sale_bonus_visit_serial = _market_visit_serial


func consume_sale_bonus() -> void:
	_sale_bonus_active = false


func is_fee_waiver_active() -> bool:
	return _fee_waiver_active


func can_offer_fee_waiver() -> bool:
	return is_rewarded_ready(AdConfig.PLACEMENT_REWARDED_CEPATCASH) and not _fee_waiver_active and _fee_waiver_visit_serial != _market_visit_serial


func activate_fee_waiver() -> void:
	_fee_waiver_active = true
	_fee_waiver_visit_serial = _market_visit_serial


func consume_fee_waiver() -> void:
	_fee_waiver_active = false


# --- Debug & Test Controls (debug builds only) ------------------------------

func debug_set_simulation(
	enabled: bool,
	rewarded_loaded: bool = true,
	interstitial_loaded: bool = true,
	rewarded_succeeds: bool = true,
	privacy_options: bool = false,
	auto_reload: bool = true
) -> void:
	if not OS.is_debug_build():
		return
	_simulate_mode = enabled
	_simulate_rewarded_loaded = enabled and rewarded_loaded
	_simulate_interstitial_loaded = enabled and interstitial_loaded
	_simulate_rewarded_succeeds = rewarded_succeeds
	_simulate_auto_reload = auto_reload
	_privacy_options_required = enabled and privacy_options
	rewarded_availability_changed.emit(is_rewarded_ready())
	interstitial_availability_changed.emit(is_interstitial_ready())
	privacy_options_changed.emit(is_privacy_options_required())


func debug_advance_clock_sec(seconds: float) -> void:
	if not OS.is_debug_build():
		return
	_clock_offset_msec += roundi(seconds * 1000.0)


func debug_get_stats() -> Dictionary:
	return {
		"rewarded_shown": _rewarded_shown_count,
		"interstitial_shown": _interstitial_shown_count,
		"last_placement": _last_shown_placement,
		"last_unit_id": _last_shown_unit_id,
		"eligible_transitions": _eligible_transitions,
	}


func reset_runtime_state() -> void:
	_ad_showing = false
	_simulate_mode = false
	_simulate_rewarded_loaded = false
	_simulate_interstitial_loaded = false
	_simulate_rewarded_succeeds = true
	_simulate_auto_reload = true
	_privacy_options_required = false
	_clock_offset_msec = 0
	_last_interstitial_msec = -1
	_last_rewarded_msec = -1
	_eligible_transitions = 0
	_last_shown_placement = &""
	_last_shown_unit_id = ""
	_rewarded_shown_count = 0
	_interstitial_shown_count = 0
	_reset_session_limits()
	rewarded_availability_changed.emit(is_rewarded_ready())
	interstitial_availability_changed.emit(is_interstitial_ready())
	privacy_options_changed.emit(is_privacy_options_required())


# --- Internals --------------------------------------------------------------

func _load_config() -> void:
	if ResourceLoader.exists(CONFIG_PATH):
		var loaded := load(CONFIG_PATH) as AdConfig
		if loaded != null:
			_config = loaded


func _connect_scene_router() -> void:
	var router := get_node_or_null("/root/SceneRouter")
	if router != null and router.has_signal(&"transition_started"):
		if not router.is_connected(&"transition_started", _on_scene_transition_started):
			router.connect(&"transition_started", _on_scene_transition_started)


func _on_scene_transition_started(_from_scene: StringName, to_scene: StringName) -> void:
	_preload_for_scene(to_scene)


## Context-aware preloading: requests only the exact Ad Unit IDs the player is
## about to encounter, preserving a healthy AdMob show rate.
func _preload_for_scene(scene_id: StringName) -> void:
	if not _sdk_ready or _ad_showing:
		return
	if scene_id == &"wheel":
		if GameState.is_tutorial_seen(&"wheel_seen"):
			prepare_rewarded(AdConfig.PLACEMENT_REWARDED_RESPIN)
	elif ContentIds.DUEL_IDS.has(scene_id):
		prepare_rewarded(AdConfig.PLACEMENT_REWARDED_REMATCH)
		prepare_interstitial(AdConfig.PLACEMENT_INTERSTITIAL_DUEL_FINISH)
	elif scene_id == &"result":
		prepare_rewarded(AdConfig.PLACEMENT_REWARDED_REMATCH)
		prepare_interstitial(AdConfig.PLACEMENT_INTERSTITIAL_DUEL_FINISH)
	elif scene_id == &"market":
		if GameState.get_bucket_total_count() > 0:
			prepare_rewarded(AdConfig.PLACEMENT_REWARDED_WARUNG)
			if not GameState.is_postgame() and GameState.get_debt_remaining() > 0 and (GameState.get_unpaid_sales() + 1) >= ContentIds.DEBT_FEE_AFTER_SALES:
				prepare_rewarded(AdConfig.PLACEMENT_REWARDED_CEPATCASH)
		if StoryDirector.get_pending_events().is_empty():
			prepare_interstitial(AdConfig.PLACEMENT_INTERSTITIAL_CLOSE_WARUNG)


func _should_preload_interstitial() -> bool:
	if not GameState.is_tutorial_seen(&"fishing_seen") or not GameState.is_tutorial_seen(&"market_seen"):
		return false
	var play_time := float(GameState.get_stat(&"play_time_sec"))
	if play_time + PRELOAD_LOOKAHEAD_SEC < _config.interstitial_min_play_time_sec:
		return false
	if _eligible_transitions + 1 < _config.interstitial_min_transitions:
		return false
	var now := _now_msec()
	var lookahead_msec := int(PRELOAD_LOOKAHEAD_SEC * 1000.0)
	if _last_interstitial_msec >= 0:
		var cooldown_msec := int(_config.interstitial_cooldown_sec * 1000.0)
		if now - _last_interstitial_msec + lookahead_msec < cooldown_msec:
			return false
	if _last_rewarded_msec >= 0:
		var grace_msec := int(_config.interstitial_after_rewarded_grace_sec * 1000.0)
		if now - _last_rewarded_msec + lookahead_msec < grace_msec:
			return false
	return true


func _setup_native_callbacks() -> void:
	_init_listener = OnInitializationCompleteListener.new()
	_init_listener.on_initialization_complete = _on_mobile_ads_initialized

	_reward_listener = OnUserEarnedRewardListener.new()
	_reward_listener.on_user_earned_reward = func(_item: RewardedItem) -> void:
		_rewarded_earned_pending = true

	_rewarded_content_cb = FullScreenContentCallback.new()
	_rewarded_content_cb.on_ad_dismissed_full_screen_content = func() -> void:
		_native_rewarded_closed.emit()
	_rewarded_content_cb.on_ad_failed_to_show_full_screen_content = func(err: AdError) -> void:
		GameLog.warn(&"ADS", "rewarded failed to show", {"message": err.message if err != null else ""})
		_native_rewarded_closed.emit()

	_interstitial_content_cb = FullScreenContentCallback.new()
	_interstitial_content_cb.on_ad_dismissed_full_screen_content = func() -> void:
		_native_interstitial_closed.emit()
	_interstitial_content_cb.on_ad_failed_to_show_full_screen_content = func(err: AdError) -> void:
		GameLog.warn(&"ADS", "interstitial failed to show", {"message": err.message if err != null else ""})
		_native_interstitial_closed.emit()


func _on_consent_info_updated() -> void:
	_refresh_privacy_options_status()
	var info := UserMessagingPlatform.consent_information
	if info.get_is_consent_form_available() and info.get_consent_status() == ConsentInformation.ConsentStatus.REQUIRED:
		UserMessagingPlatform.load_consent_form(_on_consent_form_loaded, _on_consent_form_failed)
	else:
		_initialize_mobile_ads()


func _on_consent_info_failed(error: FormError) -> void:
	GameLog.warn(&"ADS", "UMP consent info update failed", {
		"code": error.error_code if error != null else -1,
		"message": error.message if error != null else "",
	})
	_refresh_privacy_options_status()
	_initialize_mobile_ads()


func _on_consent_form_loaded(form: ConsentForm) -> void:
	if form != null:
		form.show(_on_consent_form_dismissed)
	else:
		_initialize_mobile_ads()


func _on_consent_form_failed(error: FormError) -> void:
	GameLog.warn(&"ADS", "UMP consent form load failed", {
		"code": error.error_code if error != null else -1,
		"message": error.message if error != null else "",
	})
	_initialize_mobile_ads()


func _on_consent_form_dismissed(_error: FormError) -> void:
	_refresh_privacy_options_status()
	_initialize_mobile_ads()


func _on_privacy_options_dismissed(_error: FormError) -> void:
	_refresh_privacy_options_status()


func _refresh_privacy_options_status() -> void:
	if not is_native_ads_supported():
		return
	var status := UserMessagingPlatform.consent_information.get_privacy_options_requirement_status()
	var required := status == ConsentInformation.PrivacyOptionsRequirementStatus.REQUIRED
	if required != _privacy_options_required:
		_privacy_options_required = required
		privacy_options_changed.emit(_privacy_options_required)


func _initialize_mobile_ads() -> void:
	if _sdk_ready or not is_native_ads_supported():
		return
	var req_cfg := RequestConfiguration.new()
	req_cfg.max_ad_content_rating = _config.max_ad_content_rating
	for device_id: String in _config.test_device_ids:
		var trimmed := device_id.strip_edges()
		if not trimmed.is_empty():
			req_cfg.test_device_ids.append(trimmed)
	MobileAds.set_request_configuration(req_cfg)
	MobileAds.initialize(_init_listener)
	GameLog.info(&"ADS", "initializing Google Mobile Ads", {
		"test_mode": _config.is_using_test_ids(),
		"max_rating": _config.max_ad_content_rating,
	})


func _on_mobile_ads_initialized(_status: InitializationStatus) -> void:
	_sdk_ready = true
	var router := get_node_or_null("/root/SceneRouter")
	if router != null and router.has_method(&"get_current_scene_id"):
		_preload_for_scene(router.call(&"get_current_scene_id"))


func _load_rewarded(placement: StringName) -> void:
	_rewarded_loading[placement] = true
	var unit_id := _config.resolve_rewarded_unit_id(placement)
	var cb := RewardedAdLoadCallback.new()
	cb.on_ad_loaded = func(ad: RewardedAd) -> void:
		_on_rewarded_loaded(placement, ad)
	cb.on_ad_failed_to_load = func(error: LoadAdError) -> void:
		_on_rewarded_failed_to_load(placement, error)
	RewardedAdLoader.new().load(unit_id, AdRequest.new(), cb)


func _on_rewarded_loaded(placement: StringName, ad: RewardedAd) -> void:
	_rewarded_loading[placement] = false
	_rewarded_retry_index[placement] = 0
	_rewarded_next_retry_msec[placement] = 0
	var old_ad: RewardedAd = _rewarded_ads.get(placement, null)
	if old_ad != null:
		old_ad.destroy()
	ad.full_screen_content_callback = _rewarded_content_cb
	_rewarded_ads[placement] = ad
	_rewarded_loaded_at[placement] = _now_msec()
	rewarded_availability_changed.emit(true)


func _on_rewarded_failed_to_load(placement: StringName, error: LoadAdError) -> void:
	_rewarded_loading[placement] = false
	var idx := int(_rewarded_retry_index.get(placement, 0))
	var delay := RETRY_DELAYS_SEC[mini(idx, RETRY_DELAYS_SEC.size() - 1)]
	_rewarded_retry_index[placement] = mini(idx + 1, RETRY_DELAYS_SEC.size() - 1)
	_rewarded_next_retry_msec[placement] = _now_msec() + int(delay * 1000.0)
	GameLog.info(&"ADS", "rewarded not loaded (offline or no fill)", {
		"placement": placement,
		"code": error.code if error != null else -1,
		"message": error.message if error != null else "",
	})


func _load_interstitial(placement: StringName) -> void:
	_interstitial_loading[placement] = true
	var unit_id := _config.resolve_interstitial_unit_id(placement)
	var cb := InterstitialAdLoadCallback.new()
	cb.on_ad_loaded = func(ad: InterstitialAd) -> void:
		_on_interstitial_loaded(placement, ad)
	cb.on_ad_failed_to_load = func(error: LoadAdError) -> void:
		_on_interstitial_failed_to_load(placement, error)
	InterstitialAdLoader.new().load(unit_id, AdRequest.new(), cb)


func _on_interstitial_loaded(placement: StringName, ad: InterstitialAd) -> void:
	_interstitial_loading[placement] = false
	_interstitial_retry_index[placement] = 0
	_interstitial_next_retry_msec[placement] = 0
	var old_ad: InterstitialAd = _interstitial_ads.get(placement, null)
	if old_ad != null:
		old_ad.destroy()
	ad.full_screen_content_callback = _interstitial_content_cb
	_interstitial_ads[placement] = ad
	_interstitial_loaded_at[placement] = _now_msec()
	interstitial_availability_changed.emit(true)


func _on_interstitial_failed_to_load(placement: StringName, error: LoadAdError) -> void:
	_interstitial_loading[placement] = false
	var idx := int(_interstitial_retry_index.get(placement, 0))
	var delay := RETRY_DELAYS_SEC[mini(idx, RETRY_DELAYS_SEC.size() - 1)]
	_interstitial_retry_index[placement] = mini(idx + 1, RETRY_DELAYS_SEC.size() - 1)
	_interstitial_next_retry_msec[placement] = _now_msec() + int(delay * 1000.0)
	GameLog.info(&"ADS", "interstitial not loaded (offline or no fill)", {
		"placement": placement,
		"code": error.code if error != null else -1,
		"message": error.message if error != null else "",
	})


func _get_fresh_rewarded(placement: StringName) -> RewardedAd:
	var ad: RewardedAd = _rewarded_ads.get(placement, null)
	if ad == null:
		return null
	var loaded_at := int(_rewarded_loaded_at.get(placement, 0))
	if _now_msec() - loaded_at > CACHE_TTL_MSEC:
		ad.destroy()
		_rewarded_ads.erase(placement)
		_rewarded_loaded_at.erase(placement)
		return null
	return ad


func _take_rewarded(placement: StringName) -> RewardedAd:
	var ad := _get_fresh_rewarded(placement)
	_rewarded_ads.erase(placement)
	_rewarded_loaded_at.erase(placement)
	return ad


func _get_fresh_interstitial(placement: StringName) -> InterstitialAd:
	var ad: InterstitialAd = _interstitial_ads.get(placement, null)
	if ad == null:
		return null
	var loaded_at := int(_interstitial_loaded_at.get(placement, 0))
	if _now_msec() - loaded_at > CACHE_TTL_MSEC:
		ad.destroy()
		_interstitial_ads.erase(placement)
		_interstitial_loaded_at.erase(placement)
		return null
	return ad


func _take_interstitial(placement: StringName) -> InterstitialAd:
	var ad := _get_fresh_interstitial(placement)
	_interstitial_ads.erase(placement)
	_interstitial_loaded_at.erase(placement)
	return ad


func _begin_fullscreen_ad() -> void:
	_ad_showing = true
	_prev_audio_paused = AudioManager.is_paused()
	_prev_gameplay_input = InputManager.is_gameplay_input_enabled()
	AudioManager.set_paused(true)
	InputManager.set_gameplay_input_enabled(false)
	ad_overlay_changed.emit(true)


func _end_fullscreen_ad() -> void:
	_ad_showing = false
	AudioManager.set_paused(_prev_audio_paused)
	InputManager.set_gameplay_input_enabled(_prev_gameplay_input)
	ad_overlay_changed.emit(false)


func _reset_session_limits() -> void:
	_rematch_used_seeds.clear()
	_respin_used_seeds.clear()
	_market_visit_serial = 0
	_sale_bonus_active = false
	_sale_bonus_visit_serial = -1
	_fee_waiver_active = false
	_fee_waiver_visit_serial = -1


func _record_seed(list: Array[int], catch_seed: int) -> void:
	if list.has(catch_seed):
		return
	list.append(catch_seed)
	if list.size() > MAX_TRACKED_CATCH_SEEDS:
		list.pop_front()


func _now_msec() -> int:
	return Time.get_ticks_msec() + _clock_offset_msec
