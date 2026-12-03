extends "res://tests/test_suite.gd"
## Endgame retention systems in Free Fishing Mode:
##   1. Family Dreams savings ladder & one-shot celebrations
##   2. White-Van restaurant orders (roll, progress, claim, ad reroll)
##   3. Fish Book Gold Crowns & Spot Mastery (+15% fish sale bonus)
##   4. Duel Win Streak (+5/10/15% fish sale bonus) & 5-Legend Boss Rush Gauntlet
##   5. 15 derived Achievements / Badges & Records counters

const STORAGE_DIR := "user://test_tmp/postgame"

var _market: MarketController
var _last_tx_kind: StringName = &""
var _last_tx_result: Dictionary = {}


func get_suite_name() -> String:
	return "postgame"


func before_all() -> void:
	remove_directory(STORAGE_DIR)
	SaveManager.configure_storage(STORAGE_DIR)


func after_all() -> void:
	AdManager.reset_runtime_state()
	DebugService.clear_dev_dirty()
	GameState.clear_game()
	PostgameSystem.pending_order_notices.clear()
	remove_directory(STORAGE_DIR)
	SaveManager.configure_storage()


func before_each() -> void:
	SaveManager.delete_save()
	AdManager.reset_runtime_state()
	DebugService.clear_dev_dirty()
	PostgameSystem.pending_order_notices.clear()
	GameState.clear_game()
	GameState.new_game()
	_last_tx_kind = &""
	_last_tx_result = {}
	_market = MarketController.new()
	_market.auto_route = false
	_market.transaction_lock_enabled = false
	_market.transaction_completed.connect(func(kind: StringName, result: Dictionary) -> void:
		_last_tx_kind = kind
		_last_tx_result = result)


func after_each() -> void:
	_market.free()


# --- 1. Family Dreams -------------------------------------------------------

func test_family_dreams_unlock_once_and_dialogue_exists() -> bool:
	GameState.enter_postgame()
	GameState.debug_set_cash(4_000_000)

	check_eq(PostgameSystem.get_completed_dreams_count(), 0, "starts with 0 dreams reached")
	check_eq(PostgameSystem.next_family_dream(0)["id"], &"dream_roof", "first dream is kitchen roof")

	check_eq(_market.deposit_savings(250_000), 250_000, "deposit 250k for dream 1")
	check_eq(_last_tx_kind, MarketController.KIND_SAVINGS, "emitted savings transaction")
	check_eq(_last_tx_result["unlocked_dreams"], [&"dream_roof"], "roof dream unlocked exactly once")
	check_eq(PostgameSystem.next_family_dream(250_000)["id"], &"dream_nisa", "next dream is Nisa's kite")

	# Saving again without crossing next target emits no duplicate dream.
	check_eq(_market.deposit_savings(100_000), 100_000, "deposit 100k more")
	check_empty(_last_tx_result["unlocked_dreams"], "roof dream does not re-trigger")

	# Saving enough to clear all remaining dreams unlocks all four remaining dreams.
	check_eq(_market.deposit_savings(3_150_000), 3_150_000, "deposit to reach 3.5M total")
	check_eq(_last_tx_result["unlocked_dreams"].size(), 4, "remaining 4 dreams unlocked")
	check_eq(PostgameSystem.get_completed_dreams_count(), PostgameSystem.FAMILY_DREAMS.size(), "all 5 dreams done")
	check(PostgameSystem.next_family_dream(3_500_000).is_empty(), "no next dream after 3.5M")

	for dream: Dictionary in PostgameSystem.FAMILY_DREAMS:
		var lines := PostgameSystem.get_dream_dialogue(dream["id"])
		check(lines.size() >= 2, "%s has warm dialogue lines" % dream["id"])
		for line: Dictionary in lines:
			check(str(line["speaker"]) != "" and str(line["text"]) != "", "%s line has speaker & text" % dream["id"])
	return true


# --- 2. White-Van Orders ----------------------------------------------------

func test_white_van_orders_roll_progress_claim_and_reroll() -> bool:
	check_empty(PostgameSystem.ensure_orders(), "no White-Van orders before post-game")

	GameState.enter_postgame()
	GameState.debug_unlock_all_locations()
	var orders := PostgameSystem.ensure_orders()
	check_eq(orders.size(), PostgameSystem.MAX_ACTIVE_ORDERS, "post-game opens 3 active orders")

	# Plant deterministic non-overlapping orders across all 3 slots so only slot 0
	# matches our boxing wins against catfish_bruiser.
	orders[0] = {
		"id": 99,
		"kind": String(PostgameSystem.ORDER_CATCH_FISH),
		"fish_id": "catfish_bruiser",
		"duel_id": "",
		"location_id": "cempaka",
		"target": 2,
		"progress": 0,
		"reward": 55_000,
	}
	orders[1] = {
		"id": 100,
		"kind": String(PostgameSystem.ORDER_DUEL_WINS),
		"fish_id": "",
		"duel_id": "silat",
		"location_id": "",
		"target": 2,
		"progress": 0,
		"reward": 65_000,
	}
	orders[2] = {
		"id": 101,
		"kind": String(PostgameSystem.ORDER_SPOT_CATCHES),
		"fish_id": "",
		"duel_id": "",
		"location_id": "mawar",
		"target": 3,
		"progress": 0,
		"reward": 100_000,
	}
	GameState.set_postgame_orders(orders)

	# Win 1 -> progress 1/2 (not claimable yet).
	GameState.current_catch = {"fish_id": &"catfish_bruiser", "weight_kg": 1.2, "is_big_one": false}
	var res1 := {"fish_id": &"catfish_bruiser", "duel_id": &"boxing", "player_won": true}
	check(DuelOutcome.commit(res1), "duel win 1 committed")
	check_eq(int(res1["orders_completed_now"]), 0, "order not yet complete after 1 win")
	check_eq(int(GameState.get_postgame_orders()[0]["progress"]), 1, "order progress is 1/2")
	check(_market.claim_order(0).is_empty(), "incomplete order cannot be claimed")

	# Win 2 -> progress 2/2 (claimable + notice queued).
	GameState.current_catch = {"fish_id": &"catfish_bruiser", "weight_kg": 1.4, "is_big_one": false}
	var res2 := {"fish_id": &"catfish_bruiser", "duel_id": &"boxing", "player_won": true}
	check(DuelOutcome.commit(res2), "duel win 2 committed")
	check_eq(int(res2["orders_completed_now"]), 1, "order completed on 2nd win")
	check_eq(PostgameSystem.count_claimable_orders(), 1, "1 order ready to claim")
	check(PostgameSystem.pop_order_notice() != "", "completion toast queued for Fishing HUD")

	# Claim via MarketController -> pays reward, increments orders_completed, rolls replacement.
	var cash_before := GameState.get_cash()
	var claimed := _market.claim_order(0)
	check_eq(int(claimed["reward"]), 55_000, "claim returns exact reward")
	check_eq(GameState.get_cash(), cash_before + 55_000, "reward added to cash inside MarketController")
	check_eq(GameState.get_orders_completed(), 1, "orders_completed incremented")
	check_eq(_last_tx_kind, MarketController.KIND_ORDER, "order transaction reported")
	var after_orders := GameState.get_postgame_orders()
	check_eq(after_orders.size(), 3, "still 3 active orders after claim")
	check(int(after_orders[0]["id"]) != 99, "claimed slot replaced with fresh order")

	# Reroll an incomplete slot -> replaces with a new serial.
	var old_id := int(after_orders[1]["id"])
	var rerolled := _market.reroll_order(1)
	check(not rerolled.is_empty() and int(rerolled["id"]) != old_id, "reroll produces a fresh order")
	return true


# --- 3. Fish Book Crowns & Spot Mastery (+15%) ------------------------------

func test_gold_crowns_and_spot_mastery_sale_bonus() -> bool:
	var catfish := GameData.get_fish(&"catfish_bruiser")
	var threshold := PostgameSystem.crown_threshold_kg(catfish)
	GameState.record_fish_win(&"catfish_bruiser", catfish.weight_min_kg, &"boxing")
	check(not PostgameSystem.has_gold_crown(&"catfish_bruiser"), "small catch has no Gold Crown")
	GameState.record_fish_win(&"catfish_bruiser", threshold + 0.05, &"boxing")
	check(PostgameSystem.has_gold_crown(&"catfish_bruiser"), "weight >= 85% range earns Gold Crown")

	check(not PostgameSystem.is_spot_mastered(&"cempaka"), "Cempaka not mastered until all 6 fish discovered")
	for fid: StringName in ContentIds.fish_of_location(&"cempaka"):
		GameState.record_fish_win(fid, 1.0, &"boxing")
	check(PostgameSystem.is_spot_mastered(&"cempaka"), "Cempaka mastered once all 6 species caught")
	check(not PostgameSystem.is_spot_mastered(&"kenanga"), "Kenanga still unmastered")

	# Selling a Cempaka fish earns +15% Spot Mastery bonus; Kenanga fish gets 0% mastery bonus.
	GameState.add_bucket_item(&"catfish_bruiser", 1) # Rp 18,000 -> +15% = Rp 2,700
	GameState.add_bucket_item(&"baung_satpam", 1)    # Rp 36,000 -> 0% mastery
	var preview := _market.get_sell_preview()
	check_eq(int(preview["mastery_bonus"]), 2700, "preview includes +15% mastery bonus on Cempaka fish only")
	check_eq(int(preview["streak_bonus"]), 0, "streak bonus is 0 without streak")

	var cash_before := GameState.get_cash()
	var sale := _market.sell_all()
	check_eq(int(sale["mastery_bonus"]), 2700, "actual sale applies exact +15% mastery bonus")
	check_eq(int(sale["net_total"]), int(sale["total"]) + 2700, "net payout equals base + mastery bonus")
	check_eq(GameState.get_cash(), cash_before + int(sale["net_total"]), "cash matches payout")

	var summary := PostgameSystem.get_fish_book_summary()
	check_eq(int(summary["discovered"]), 6, "summary reports 6 discovered")
	check_eq(int(summary["legends"]), 1, "summary reports 1 legend (Don Arowana)")
	check_eq(int(summary["mastered_spots"]), 1, "summary reports 1 mastered spot")
	check(int(summary["crowns"]) >= 1, "summary counts Gold Crowns")
	return true


# --- 4. Duel Win Streak & 5-Legend Gauntlet ---------------------------------

func test_duel_win_streak_tiers_and_reset() -> bool:
	check_near(PostgameSystem.get_streak_bonus_rate(0), 0.0, 0.0001, "0 streak = 0%")
	check_near(PostgameSystem.get_streak_bonus_rate(2), 0.0, 0.0001, "2 streak = 0%")
	check_near(PostgameSystem.get_streak_bonus_rate(3), 0.05, 0.0001, "3 streak = +5%")
	check_near(PostgameSystem.get_streak_bonus_rate(5), 0.10, 0.0001, "5 streak = +10%")
	check_near(PostgameSystem.get_streak_bonus_rate(10), 0.15, 0.0001, "10 streak = +15%")

	for i: int in 5:
		DuelOutcome.commit({"fish_id": &"catfish_bruiser", "duel_id": &"boxing", "player_won": true})
	check_eq(GameState.get_duel_streak(), 5, "5 consecutive wins recorded")
	check_eq(GameState.get_best_duel_streak(), 5, "best streak updated to 5")

	# Bucket has 5 catfish (5 * 18,000 = 90,000). Streak +10% -> +9,000!
	var preview := _market.get_sell_preview()
	check_eq(int(preview["total"]), 90_000, "5 catfish base total")
	check_eq(int(preview["streak_bonus"]), 9_000, "5-win streak adds +10% fish bonus")

	# Losing resets current streak but keeps best_duel_streak intact.
	DuelOutcome.commit({"fish_id": &"catfish_bruiser", "duel_id": &"boxing", "player_won": false})
	check_eq(GameState.get_duel_streak(), 0, "loss resets active streak")
	check_eq(GameState.get_best_duel_streak(), 5, "best streak preserved after loss")
	return true


func test_five_legend_gauntlet_flow_and_payout() -> bool:
	GameState.enter_postgame()
	GameState.debug_unlock_all_locations()
	GameState.set_current_location(&"kenanga")

	var first := PostgameSystem.start_legend_gauntlet()
	check(GameState.is_legend_gauntlet_active(), "gauntlet active after start")
	check_eq(first["fish_id"], &"arowana_don", "stage 0 is Don Arowana")
	check_eq(first["duel_id"], &"boxing", "stage 0 duel is Boxing")
	check_eq(GameState.get_current_location(), &"cempaka", "location moves to stage spot")

	for idx: int in PostgameSystem.LEGEND_GAUNTLET_STAGES.size():
		if idx > 0:
			PostgameSystem.prepare_gauntlet_stage(idx)
		var stage := PostgameSystem.LEGEND_GAUNTLET_STAGES[idx]
		var res := {"fish_id": stage["fish_id"], "duel_id": stage["duel_id"], "player_won": true}
		check(DuelOutcome.commit(res), "stage %d duel committed" % idx)
		var adv := PostgameSystem.advance_gauntlet_on_win()
		if idx < 4:
			check(not bool(adv["finished"]), "stage %d continues to stage %d" % [idx, idx + 1])
			check_eq(int(adv["next_stage"]), idx + 1, "next_stage increments")
		else:
			check(bool(adv["finished"]), "stage 4 completes the 5-Legend Gauntlet")
			check_eq(int(adv["reward"]), PostgameSystem.GAUNTLET_REWARD, "champion prize matches Rp 350,000")

	check(not GameState.is_legend_gauntlet_active(), "gauntlet clears on completion")
	check_eq(GameState.get_current_location(), &"kenanga", "original fishing location restored")
	check_eq(GameState.get_legend_gauntlet_clears(), 1, "gauntlet clear recorded")
	check_eq(GameState.get_pending_gauntlet_reward(), PostgameSystem.GAUNTLET_REWARD, "reward queued for Market")

	var cash_before := GameState.get_cash()
	var paid := _market.claim_gauntlet_reward()
	check_eq(paid, PostgameSystem.GAUNTLET_REWARD, "MarketController pays out champion prize")
	check_eq(GameState.get_cash(), cash_before + PostgameSystem.GAUNTLET_REWARD, "cash increased by Rp 350,000")
	check_eq(GameState.get_pending_gauntlet_reward(), 0, "pending reward cleared after payout")
	check_eq(_market.claim_gauntlet_reward(), 0, "second claim pays nothing")
	return true


# --- 5. Achievements / Badges & Save Round-Trip -----------------------------

func test_all_15_badges_and_postgame_save_round_trip() -> bool:
	var initial := PostgameSystem.get_all_badges()
	check_eq(initial.size(), 15, "exactly 15 derived badges")
	for b: Dictionary in initial:
		check(not bool(b["unlocked"]), "fresh save unlocks no badges (%s)" % b["id"])
		check(TextDb.has_key(StringName("badge.%s.name" % b["id"])), "badge %s has title" % b["id"])
		check(TextDb.has_key(StringName("badge.%s.desc" % b["id"])), "badge %s has description" % b["id"])

	# Unlock several badges and save -> reload -> verify exact persistence.
	GameState.enter_postgame()
	GameState.debug_unlock_all_locations()
	for loc: StringName in ContentIds.LOCATION_IDS:
		GameState.mark_location_visited(loc)
	for i: int in 5:
		GameState.record_duel_streak_win()
	GameState.increment_orders_completed()
	GameState.record_legend_gauntlet_clear(0)
	GameState.mark_family_dream_seen(&"dream_roof")
	PostgameSystem.ensure_orders()

	check(SaveManager.save_game(&"postgame_test"), "save with postgame state succeeds")
	var orders_before := GameState.get_postgame_orders()
	GameState.clear_game()
	check(SaveManager.load_game(), "reload succeeds")

	check_eq(GameState.get_duel_streak(), 5, "duel_streak restored")
	check_eq(GameState.get_best_duel_streak(), 5, "best_duel_streak restored")
	check_eq(GameState.get_orders_completed(), 1, "orders_completed restored")
	check_eq(GameState.get_legend_gauntlet_clears(), 1, "legend_gauntlet_clears restored")
	check(GameState.is_family_dream_seen(&"dream_roof"), "family_dreams_seen restored")
	check_eq(GameState.get_postgame_orders().size(), orders_before.size(), "active orders restored")

	var unlocked_ids: Array[StringName] = []
	for b: Dictionary in PostgameSystem.get_all_badges():
		if bool(b["unlocked"]):
			unlocked_ids.append(b["id"])
	check(unlocked_ids.has(&"debt_free"), "debt_free unlocked")
	check(unlocked_ids.has(&"five_spots"), "five_spots unlocked")
	check(unlocked_ids.has(&"streak_5"), "streak_5 unlocked")
	check(unlocked_ids.has(&"gauntlet"), "gauntlet unlocked")
	return true


func test_postgame_skips_first_fish_talking_shock_dialogue() -> bool:
	var fishing_scene: GDScript = load("res://scripts/gameplay/fishing/fishing_scene.gd")

	# Normal new game still plays story_first_fish on the very first catch.
	var normal: Dictionary = fishing_scene.resolve_landing_dialogue(&"catfish_bruiser", 11)
	check(bool(normal["first_fish"]), "story_first_fish plays before post-game")
	check_eq((normal["lines"] as Array).size(), 7, "story_first_fish has its 7 intro lines")

	# Once Free Fishing Mode is active, neither story_first_fish nor the catfish
	# "fish can talk?!" first-meeting intro should ever play.
	GameState.enter_postgame()
	check(StoryDirector.is_event_seen(&"story_first_fish"), "entering post-game marks story_first_fish seen")
	for fid: StringName in [&"catfish_bruiser", &"baung_satpam"]:
		var resolved: Dictionary = fishing_scene.resolve_landing_dialogue(fid, 22)
		check(not bool(resolved["first_fish"]), "%s does not trigger story_first_fish in post-game" % fid)
		var lines: Array = resolved["lines"]
		check(not lines.is_empty(), "%s still gets landing dialogue" % fid)
		if fid == &"catfish_bruiser":
			check_eq(lines.size(), 1, "catfish uses a single normal LAND taunt instead of the talking-fish shock intro")
		else:
			check(lines.size() > 1, "other unseen fish still get their own species first-meeting conversation")
		for entry: Dictionary in lines:
			var text := str(entry.get("text", "")).to_lower()
			check(not text.contains("fish don't talk") and not text.contains("bisa ngomong"),
				"post-game never replays the 'fish can talk?!' shock line (%s)" % text)
	return true
