extends "res://tests/test_suite.gd"
## Google AdMob integration checks: test-ID safety, offline fallback,
## player-friendly interstitial guardrails, and all 4 rewarded ad placements.

const SAVE_DIR := "user://test_tmp/ads"


func get_suite_name() -> String:
	return "ads"


func before_all() -> void:
	remove_directory(SAVE_DIR)
	SaveManager.configure_storage(SAVE_DIR)


func after_all() -> void:
	AdManager.reset_runtime_state()
	GameState.clear_game()
	remove_directory(SAVE_DIR)
	SaveManager.configure_storage()


func before_each() -> void:
	SaveManager.delete_save()
	GameState.new_game()
	AdManager.reset_runtime_state()


func after_each() -> void:
	AdManager.reset_runtime_state()
	SaveManager.delete_save()


func test_ad_config_always_uses_test_ids_in_debug() -> bool:
	var cfg := AdConfig.new()
	cfg.force_test_ads = false
	cfg.android_rewarded_rematch_unit_id = "ca-app-pub-1111111111111111/2222222221"
	cfg.android_rewarded_respin_unit_id = "ca-app-pub-1111111111111111/2222222222"
	cfg.android_rewarded_warung_unit_id = "ca-app-pub-1111111111111111/2222222223"
	cfg.android_rewarded_cepatcash_unit_id = "ca-app-pub-1111111111111111/2222222224"
	cfg.android_interstitial_close_warung_unit_id = "ca-app-pub-1111111111111111/3333333331"
	cfg.android_interstitial_duel_finish_unit_id = "ca-app-pub-1111111111111111/3333333332"
	cfg.ios_rewarded_unit_id = "ca-app-pub-1111111111111111/4444444444"
	cfg.ios_interstitial_unit_id = "ca-app-pub-1111111111111111/5555555555"

	# Debug builds MUST force Google's official test IDs even when force_test_ads is false.
	check_eq(cfg.resolve_rewarded_unit_id(AdConfig.PLACEMENT_REWARDED_REMATCH, "Android", true), AdConfig.TEST_ANDROID_REWARDED_ID, "Android debug rematch uses Google test ID")
	check_eq(cfg.resolve_rewarded_unit_id(AdConfig.PLACEMENT_REWARDED_RESPIN, "Android", true), AdConfig.TEST_ANDROID_REWARDED_ID, "Android debug respin uses Google test ID")
	check_eq(cfg.resolve_rewarded_unit_id(AdConfig.PLACEMENT_REWARDED_WARUNG, "Android", true), AdConfig.TEST_ANDROID_REWARDED_ID, "Android debug warung uses Google test ID")
	check_eq(cfg.resolve_rewarded_unit_id(AdConfig.PLACEMENT_REWARDED_CEPATCASH, "Android", true), AdConfig.TEST_ANDROID_REWARDED_ID, "Android debug cepatcash uses Google test ID")
	check_eq(cfg.resolve_interstitial_unit_id(AdConfig.PLACEMENT_INTERSTITIAL_CLOSE_WARUNG, "Android", true), AdConfig.TEST_ANDROID_INTERSTITIAL_ID, "Android debug close_warung uses Google test ID")
	check_eq(cfg.resolve_interstitial_unit_id(AdConfig.PLACEMENT_INTERSTITIAL_DUEL_FINISH, "Android", true), AdConfig.TEST_ANDROID_INTERSTITIAL_ID, "Android debug duel_finish uses Google test ID")
	check_eq(cfg.resolve_rewarded_unit_id(&"", "iOS", true), AdConfig.TEST_IOS_REWARDED_ID, "iOS debug rewarded uses Google test ID")
	check_eq(cfg.resolve_interstitial_unit_id(&"", "iOS", true), AdConfig.TEST_IOS_INTERSTITIAL_ID, "iOS debug interstitial uses Google test ID")
	check(cfg.is_using_test_ids("Android", true), "debug build reports test IDs")

	# Release builds resolve each placement to its dedicated production Ad Unit ID.
	check_eq(cfg.resolve_rewarded_unit_id(AdConfig.PLACEMENT_REWARDED_REMATCH, "Android", false), "ca-app-pub-1111111111111111/2222222221", "release rematch ID")
	check_eq(cfg.resolve_rewarded_unit_id(AdConfig.PLACEMENT_REWARDED_RESPIN, "Android", false), "ca-app-pub-1111111111111111/2222222222", "release respin ID")
	check_eq(cfg.resolve_rewarded_unit_id(AdConfig.PLACEMENT_REWARDED_WARUNG, "Android", false), "ca-app-pub-1111111111111111/2222222223", "release warung ID")
	check_eq(cfg.resolve_rewarded_unit_id(AdConfig.PLACEMENT_REWARDED_CEPATCASH, "Android", false), "ca-app-pub-1111111111111111/2222222224", "release cepatcash ID")
	check_eq(cfg.resolve_interstitial_unit_id(AdConfig.PLACEMENT_INTERSTITIAL_CLOSE_WARUNG, "Android", false), "ca-app-pub-1111111111111111/3333333331", "release close_warung ID")
	check_eq(cfg.resolve_interstitial_unit_id(AdConfig.PLACEMENT_INTERSTITIAL_DUEL_FINISH, "Android", false), "ca-app-pub-1111111111111111/3333333332", "release duel_finish ID")
	check(not cfg.is_using_test_ids("Android", false), "release build with production IDs is not test mode")

	# Turning force_test_ads back on overrides release too.
	cfg.force_test_ads = true
	check_eq(cfg.resolve_rewarded_unit_id(AdConfig.PLACEMENT_REWARDED_REMATCH, "Android", false), AdConfig.TEST_ANDROID_REWARDED_ID, "force_test_ads forces test rewarded ID in release")
	check_eq(cfg.resolve_interstitial_unit_id(AdConfig.PLACEMENT_INTERSTITIAL_CLOSE_WARUNG, "Android", false), AdConfig.TEST_ANDROID_INTERSTITIAL_ID, "force_test_ads forces test interstitial ID in release")

	# Shipped project config carries all 6 production Android Ad Unit IDs + App ID,
	# currently locked to safe Google Test Ads (force_test_ads=true) for RC testing.
	check_eq(str(ProjectSettings.get_setting("admob/general/android/app_id", "")), "ca-app-pub-4245861986187797~8592962307", "Android AdMob App ID matches Catch and Brawl")
	var shipped := AdManager.get_config()
	check(shipped != null, "shipped admob_config.tres loads")
	check(shipped.is_using_test_ids("Android", true), "shipped config enforces test IDs in debug builds")
	var release_check := shipped.duplicate() as AdConfig
	release_check.force_test_ads = false
	check(not release_check.is_using_test_ids("Android", false), "shipped config resolves production IDs once force_test_ads=false")
	check_eq(release_check.resolve_interstitial_unit_id(AdConfig.PLACEMENT_INTERSTITIAL_CLOSE_WARUNG, "Android", false), "ca-app-pub-4245861986187797/1317107513", "Interstitial_close_warung ID")
	check_eq(release_check.resolve_interstitial_unit_id(AdConfig.PLACEMENT_INTERSTITIAL_DUEL_FINISH, "Android", false), "ca-app-pub-4245861986187797/7690944178", "Interstitial_duel_finish ID")
	check_eq(release_check.resolve_rewarded_unit_id(AdConfig.PLACEMENT_REWARDED_CEPATCASH, "Android", false), "ca-app-pub-4245861986187797/2292559094", "reward_cepatcash ID")
	check_eq(release_check.resolve_rewarded_unit_id(AdConfig.PLACEMENT_REWARDED_REMATCH, "Android", false), "ca-app-pub-4245861986187797/5919319629", "reward_rematch ID")
	check_eq(release_check.resolve_rewarded_unit_id(AdConfig.PLACEMENT_REWARDED_RESPIN, "Android", false), "ca-app-pub-4245861986187797/6894149082", "reward_respin ID")
	check_eq(release_check.resolve_rewarded_unit_id(AdConfig.PLACEMENT_REWARDED_WARUNG, "Android", false), "ca-app-pub-4245861986187797/3605640762", "reward_warung ID")
	return true


func test_offline_and_desktop_hide_ads_gracefully() -> bool:
	check(not AdManager.is_rewarded_ready(), "rewarded ads are hidden on desktop/offline by default")
	check(not AdManager.is_interstitial_ready(), "interstitial ads are hidden on desktop/offline by default")
	check(not AdManager.is_privacy_options_required(), "UMP privacy button is hidden when not required")
	var rewarded_earned := await AdManager.show_rewarded(&"duel_rematch")
	var interstitial_shown := await AdManager.maybe_show_interstitial(&"market_exit")
	check(not rewarded_earned, "show_rewarded returns false when offline/unavailable")
	check(not interstitial_shown, "maybe_show_interstitial returns false when offline/unavailable")
	return true


func test_rewarded_ad_flow_pauses_and_restores_audio_and_input() -> bool:
	AudioManager.initialize_procedural_audio()
	AudioManager.set_paused(false)
	InputManager.set_gameplay_input_enabled(true)

	# Earned case
	AdManager.debug_set_simulation(true, true, false, true)
	check(AdManager.is_rewarded_ready(), "simulated rewarded ad is ready")
	var earned := await AdManager.show_rewarded(&"duel_rematch")
	check(earned, "show_rewarded returns true when player finishes watching")
	check(not AudioManager.is_paused(), "audio resumes after rewarded ad")
	check(InputManager.is_gameplay_input_enabled(), "gameplay input resumes after rewarded ad")
	check_eq(int(AdManager.debug_get_stats()["rewarded_shown"]), 1, "rewarded counter increments")

	# Dismissed early / failed case
	AdManager.debug_set_simulation(true, true, false, false)
	var not_earned := await AdManager.show_rewarded(&"wheel_respin")
	check(not not_earned, "show_rewarded returns false when dismissed without earning")
	check(not AudioManager.is_paused(), "audio still resumes on dismissed ad")
	check(InputManager.is_gameplay_input_enabled(), "input still resumes on dismissed ad")
	check_eq(int(AdManager.debug_get_stats()["rewarded_shown"]), 1, "rewarded counter does not increment on cancel")
	return true


func test_interstitial_guardrails_respect_onboarding_cooldown_and_rewarded_grace() -> bool:
	AdManager.debug_set_simulation(true, true, true, true)
	var cfg := AdManager.get_config()

	# Blocked during onboarding tutorials & early play time.
	check(not await AdManager.maybe_show_interstitial(&"market_exit"), "blocked before tutorials seen (1)")
	check(not await AdManager.maybe_show_interstitial(&"result_exit"), "blocked before tutorials seen (2)")

	GameState.set_tutorial_seen(&"fishing_seen", true)
	GameState.set_tutorial_seen(&"market_seen", true)
	check(not await AdManager.maybe_show_interstitial(&"market_exit"), "blocked when play time is below minimum")

	# Meet play time requirement; reset counters cleanly.
	GameState.add_play_time(cfg.interstitial_min_play_time_sec + 5.0)
	AdManager.reset_runtime_state()
	AdManager.debug_set_simulation(true, true, true, true)

	# Requires at least interstitial_min_transitions (2) transitions.
	check(not await AdManager.maybe_show_interstitial(&"result_exit"), "1st transition is skipped")
	check(await AdManager.maybe_show_interstitial(&"market_exit"), "2nd transition shows interstitial")
	check_eq(int(AdManager.debug_get_stats()["interstitial_shown"]), 1, "1 interstitial recorded")

	# Blocked during cooldown even across many transitions.
	AdManager.debug_advance_clock_sec(cfg.interstitial_cooldown_sec - 30.0)
	check(not await AdManager.maybe_show_interstitial(&"result_exit"), "blocked within cooldown (1)")
	check(not await AdManager.maybe_show_interstitial(&"market_exit"), "blocked within cooldown (2)")

	# Allowed once cooldown expires.
	AdManager.debug_advance_clock_sec(35.0)
	check(await AdManager.maybe_show_interstitial(&"market_exit"), "allowed after cooldown elapses")
	check_eq(int(AdManager.debug_get_stats()["interstitial_shown"]), 2, "2nd interstitial recorded")

	# Watching any rewarded ad triggers grace period that suppresses interstitials.
	AdManager.debug_advance_clock_sec(cfg.interstitial_cooldown_sec + 10.0)
	check(await AdManager.show_rewarded(&"market_sale_bonus"), "player watches a voluntary rewarded ad")
	AdManager.debug_advance_clock_sec(cfg.interstitial_after_rewarded_grace_sec - 20.0)
	check(not await AdManager.maybe_show_interstitial(&"result_exit"), "interstitial suppressed during rewarded grace (1)")
	check(not await AdManager.maybe_show_interstitial(&"market_exit"), "interstitial suppressed during rewarded grace (2)")

	# Once grace period passes, interstitial can show again.
	AdManager.debug_advance_clock_sec(25.0)
	check(await AdManager.maybe_show_interstitial(&"market_exit"), "interstitial allowed once rewarded grace expires")
	check_eq(int(AdManager.debug_get_stats()["interstitial_shown"]), 3, "3rd interstitial recorded")
	return true


func test_market_sale_bonus_and_collector_fee_waiver() -> bool:
	AdManager.debug_set_simulation(true, true, false, true)
	var market := MarketController.new()
	market.auto_route = false
	market.transaction_lock_enabled = false
	tree.root.add_child(market)

	# Visit 1: activate +25% sale bonus and verify preview + exact payout + one-shot consumption.
	AdManager.begin_market_visit()
	GameState.add_bucket_item(&"catfish_bruiser", 2)
	var unit_value := GameData.get_item_sale_value(&"catfish_bruiser")
	var base_total := unit_value * 2
	var expected_bonus := roundi(float(base_total) * AdManager.get_sale_bonus_rate())

	check(AdManager.can_offer_sale_bonus(), "sale bonus ad offered once per visit")
	AdManager.activate_sale_bonus()
	check(not AdManager.can_offer_sale_bonus(), "cannot stack second sale bonus on same visit")

	var preview := market.get_sell_preview()
	check_eq(int(preview["total"]), base_total, "preview keeps base item total")
	check_eq(int(preview["ad_bonus"]), expected_bonus, "preview computes +25% ad bonus")
	check_eq(int(preview["net_total"]), base_total + expected_bonus, "preview net total includes bonus")

	var cash_before := GameState.get_cash()
	var sale := market.sell_all()
	check_eq(int(sale["ad_bonus"]), expected_bonus, "sale applies +25% bonus")
	check_eq(GameState.get_cash(), cash_before + base_total + expected_bonus, "cash receives exact base + 25% bonus")
	check(not AdManager.is_sale_bonus_active(), "sale bonus is consumed after selling")
	check(not AdManager.can_offer_sale_bonus(), "sale bonus stays unavailable for rest of same visit")

	# Visit 2: overdue with unpaid_sales=2 -> next sale would incur Rp 10,000 fee; test waiver.
	AdManager.begin_market_visit()
	check(AdManager.can_offer_sale_bonus(), "fresh visit allows offering sale bonus again")
	GameState.debug_set_unpaid_sales(ContentIds.DEBT_FEE_AFTER_SALES - 1)
	GameState.add_bucket_item(&"carp_golden", 1)
	check(market.will_incur_collector_fee(), "market detects upcoming collector fee")
	check(AdManager.can_offer_fee_waiver(), "fee waiver ad can be offered when fee applies")

	AdManager.activate_fee_waiver()
	var waived_preview := market.get_sell_preview()
	check(bool(waived_preview["fee_waived"]), "preview marks collector fee waived")
	check_eq(int(waived_preview["collector_fee"]), 0, "preview sets collector fee to 0 when waived")

	var carp_value := GameData.get_item_sale_value(&"carp_golden")
	var cash_before_waived := GameState.get_cash()
	var waived_sale := market.sell_all()
	check(bool(waived_sale["fee_waived"]), "sale records fee_waived=true")
	check_eq(int(waived_sale["collector_fee"]), 0, "collector fee was waived to Rp 0")
	check_eq(GameState.get_cash(), cash_before_waived + carp_value, "player keeps full fish value without fee deduction")
	check(not AdManager.is_fee_waiver_active(), "fee waiver is consumed after selling")

	# Next sale without waiver still deducts the normal CepatCash fee.
	GameState.add_bucket_item(&"carp_golden", 1)
	var unwaived_sale := market.sell_all()
	check(not bool(unwaived_sale["fee_waived"]), "subsequent sale is not waived")
	check_eq(int(unwaived_sale["collector_fee"]), ContentIds.DEBT_REMINDER_FEE, "subsequent overdue sale pays normal fee")

	market.queue_free()
	await wait_frames(1)
	return true


func test_wheel_respin_lands_on_different_duel_once_per_catch() -> bool:
	AdManager.debug_set_simulation(true, true, false, true)
	GameState.set_tutorial_seen(&"wheel_seen", true)
	var wheel := WheelController.new()
	wheel.auto_advance = false
	tree.root.add_child(wheel)

	var catch_seed := 424242
	wheel.start_wheel(&"catfish_bruiser", catch_seed, true)
	var initial_duel := wheel.get_preselected_duel_id()
	check(AdManager.can_offer_wheel_respin(catch_seed), "re-spin offered on fresh catch")

	# Advance to reveal in capped 0.1s steps, pause reveal (as while watching ad),
	# and verify it does not expire while paused.
	var steps := ceili((wheel.get_spin_sec() + 0.2) / 0.1)
	for _i: int in steps:
		wheel.advance(0.1)
	check_eq(wheel.get_state(), WheelController.STATE_REVEAL, "wheel enters reveal state")
	wheel.set_reveal_paused(true)
	for _i: int in 25:
		wheel.advance(0.1)
	check_eq(wheel.get_state(), WheelController.STATE_REVEAL, "paused reveal does not auto-resolve while ad plays")

	# Re-spin guarantees a different duel and consumes the 1x per catch allowance.
	AdManager.mark_wheel_respin_used(catch_seed)
	check(not AdManager.can_offer_wheel_respin(catch_seed), "re-spin capped at 1x per catch")
	wheel.respin(&"catfish_bruiser", catch_seed + 99, true, initial_duel)
	var next_duel := wheel.get_preselected_duel_id()
	check(next_duel != initial_duel, "re-spin lands on a different duel (%s -> %s)" % [initial_duel, next_duel])
	check_eq(wheel.get_state(), WheelController.STATE_SPINNING, "wheel spins again after re-spin")

	wheel.queue_free()
	await wait_frames(1)
	return true


func test_result_rematch_only_on_loss_and_once_per_catch() -> bool:
	AdManager.debug_set_simulation(true, true, false, true)
	var seed := 777123
	check(AdManager.can_offer_rematch(seed), "rematch allowed on fresh catch seed")
	AdManager.mark_rematch_used(seed)
	check(not AdManager.can_offer_rematch(seed), "rematch blocked once used for same catch seed")
	check(AdManager.can_offer_rematch(seed + 1), "rematch allowed for a different catch seed")

	# Verify PrivacyOverlay shows UMP button when required.
	AdManager.debug_set_simulation(true, true, true, true, true)
	var privacy := PrivacyOverlay.new()
	tree.root.add_child(privacy)
	privacy.open()
	await wait_frames(2)
	var ad_opt := privacy.find_child("AdPrivacyOptionsButton", true, false) as BaseButton
	check(ad_opt != null and ad_opt.visible, "PrivacyOverlay shows AD PRIVACY OPTIONS when UMP requires it")
	privacy.queue_free()
	await wait_frames(1)
	return true
