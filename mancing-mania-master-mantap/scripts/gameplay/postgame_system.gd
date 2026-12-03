class_name PostgameSystem
extends RefCounted
## Rules and definitions for Free Fishing Mode endgame retention:
##   1. Family Dreams savings ladder (story-tied milestones + warm dialogue)
##   2. White-Van Restaurant Orders (rotating contracts across all 5 spots & 8 duels)
##   3. Fish Book mastery (+15% spot mastery sale bonus) & Gold Crowns (Big One weight)
##   4. Duel Win Streak (+5% / +10% / +15% fish sale bonus) & 5-Legend Gauntlet Boss Rush
##   5. 15 derived Achievements / Titles shown in Records

const MAX_ACTIVE_ORDERS := 3
const CROWN_WEIGHT_SHARE := 0.85
const SPOT_MASTERY_BONUS_RATE := 0.15
const GAUNTLET_REWARD := 350_000

const ORDER_CATCH_FISH := &"catch_fish"
const ORDER_BIG_CATCH := &"big_catch"
const ORDER_DUEL_WINS := &"duel_wins"
const ORDER_SPOT_CATCHES := &"spot_catches"

## Family Dreams milestones funded through Family Savings in post-game.
const FAMILY_DREAMS: Array[Dictionary] = [
	{"id": &"dream_roof", "target": 250_000},
	{"id": &"dream_nisa", "target": 500_000},
	{"id": &"dream_bike", "target": 1_000_000},
	{"id": &"dream_warung", "target": 2_000_000},
	{"id": &"dream_vacation", "target": 3_500_000},
]

## The 5-Legend Gauntlet: every spot's Legend fought back-to-back in its own
## signature duel.
const LEGEND_GAUNTLET_STAGES: Array[Dictionary] = [
	{"location": &"cempaka", "fish_id": &"arowana_don", "duel_id": &"boxing"},
	{"location": &"kenanga", "fish_id": &"belida_pendekar", "duel_id": &"silat"},
	{"location": &"melati", "fish_id": &"toman_jenderal", "duel_id": &"tambang"},
	{"location": &"anggrek", "fish_id": &"sembilang_tua", "duel_id": &"gasing"},
	{"location": &"mawar", "fish_id": &"layaran_kapten", "duel_id": &"pinang"},
]

const ORDER_KINDS: Array[StringName] = [
	ORDER_CATCH_FISH,
	ORDER_SPOT_CATCHES,
	ORDER_DUEL_WINS,
	ORDER_BIG_CATCH,
]

## Runtime notice queue for order progress/completion (displayed cleanly on return).
static var pending_order_notices: Array[String] = []


# --- 1. Family Dreams -------------------------------------------------------

static func next_family_dream(saved: int) -> Dictionary:
	for dream: Dictionary in FAMILY_DREAMS:
		if saved < int(dream["target"]):
			return dream
	return {}


static func get_completed_dreams_count(saved: int = -1) -> int:
	var amount := saved if saved >= 0 else int(GameState.get_stat(&"family_savings"))
	var count := 0
	for dream: Dictionary in FAMILY_DREAMS:
		if amount >= int(dream["target"]):
			count += 1
	return count


## Marks and returns any Family Dreams newly reached by current family_savings.
static func collect_newly_unlocked_dreams() -> Array[StringName]:
	var unlocked: Array[StringName] = []
	var saved := int(GameState.get_stat(&"family_savings"))
	for dream: Dictionary in FAMILY_DREAMS:
		var dream_id: StringName = dream["id"]
		if saved >= int(dream["target"]) and not GameState.is_family_dream_seen(dream_id):
			GameState.mark_family_dream_seen(dream_id)
			unlocked.append(dream_id)
	return unlocked


static func get_dream_dialogue(dream_id: StringName) -> Array[Dictionary]:
	match dream_id:
		&"dream_roof":
			return [
				{"speaker": TextDb.t(&"speaker.rini"), "text": TextDb.t(&"postgame.dream.roof.line1")},
				{"speaker": TextDb.t(&"speaker.darto"), "text": TextDb.t(&"postgame.dream.roof.line2")},
			]
		&"dream_nisa":
			return [
				{"speaker": TextDb.t(&"speaker.nisa"), "text": TextDb.t(&"postgame.dream.nisa.line1")},
				{"speaker": TextDb.t(&"speaker.darto"), "text": TextDb.t(&"postgame.dream.nisa.line2")},
			]
		&"dream_bike":
			return [
				{"speaker": TextDb.t(&"speaker.darto"), "text": TextDb.t(&"postgame.dream.bike.line1")},
				{"speaker": TextDb.t(&"speaker.rini"), "text": TextDb.t(&"postgame.dream.bike.line2")},
			]
		&"dream_warung":
			return [
				{"speaker": TextDb.t(&"speaker.bu_yati"), "text": TextDb.t(&"postgame.dream.warung.line1")},
				{"speaker": TextDb.t(&"speaker.darto"), "text": TextDb.t(&"postgame.dream.warung.line2")},
			]
		&"dream_vacation":
			return [
				{"speaker": TextDb.t(&"speaker.rini"), "text": TextDb.t(&"postgame.dream.vacation.line1")},
				{"speaker": TextDb.t(&"speaker.nisa"), "text": TextDb.t(&"postgame.dream.vacation.line2")},
				{"speaker": TextDb.t(&"speaker.darto"), "text": TextDb.t(&"postgame.dream.vacation.line3")},
			]
	return []


# --- 2. White-Van Restaurant Orders -----------------------------------------

## Ensures 3 active White-Van orders exist once Free Fishing Mode is unlocked.
static func ensure_orders() -> Array:
	if not GameState.is_postgame():
		return []
	var orders := GameState.get_postgame_orders()
	var changed := false
	while orders.size() < MAX_ACTIVE_ORDERS:
		orders.append(_roll_order(orders))
		changed = true
	if changed:
		GameState.set_postgame_orders(orders)
	return orders


static func is_order_complete(order: Dictionary) -> bool:
	return int(order.get("progress", 0)) >= int(order.get("target", 1))


static func count_claimable_orders() -> int:
	if not GameState.is_postgame():
		return 0
	var count := 0
	for order: Dictionary in GameState.get_postgame_orders():
		if is_order_complete(order):
			count += 1
	return count


## Replaces an incomplete order slot with a fresh contract.
static func reroll_order(slot_index: int) -> Dictionary:
	if not GameState.is_postgame():
		return {}
	var orders := ensure_orders()
	if slot_index < 0 or slot_index >= orders.size():
		return {}
	if is_order_complete(orders[slot_index]):
		return {}
	var others: Array = []
	for i: int in orders.size():
		if i != slot_index:
			others.append(orders[i])
	var replacement := _roll_order(others, orders[slot_index])
	orders[slot_index] = replacement
	GameState.set_postgame_orders(orders)
	return replacement


## Validates that `slot_index` holds a completed order, replaces it with a fresh
## contract, and returns the claimed order dictionary (or {} if not claimable).
static func claim_and_replace_order(slot_index: int) -> Dictionary:
	if not GameState.is_postgame():
		return {}
	var orders := ensure_orders()
	if slot_index < 0 or slot_index >= orders.size():
		return {}
	var claimed: Dictionary = orders[slot_index]
	if not is_order_complete(claimed):
		return {}
	var claimed_copy := claimed.duplicate(true)
	var others: Array = []
	for i: int in orders.size():
		if i != slot_index:
			others.append(orders[i])
	orders[slot_index] = _roll_order(others, claimed_copy)
	GameState.set_postgame_orders(orders)
	return claimed_copy


## Advances all matching active White-Van orders after winning a duel. Returns
## the orders that became newly claimable on this win.
static func record_duel_win_for_orders(
	fish_id: StringName,
	duel_id: StringName,
	weight_kg: float,
	is_big_one: bool
) -> Array[Dictionary]:
	if not GameState.is_postgame():
		return []
	var orders := ensure_orders()
	var fish_loc := ContentIds.location_of_fish(fish_id)
	var fish := GameData.get_fish(fish_id)
	var counts_as_big := is_big_one or (fish != null and weight_kg >= crown_threshold_kg(fish))
	var changed := false
	var newly_completed: Array[Dictionary] = []
	for i: int in orders.size():
		var order: Dictionary = orders[i]
		if is_order_complete(order):
			continue
		var matched := false
		match StringName(order.get("kind", "")):
			ORDER_CATCH_FISH:
				matched = StringName(order.get("fish_id", "")) == fish_id
			ORDER_BIG_CATCH:
				matched = counts_as_big and StringName(order.get("location_id", "")) == fish_loc
			ORDER_DUEL_WINS:
				matched = StringName(order.get("duel_id", "")) == duel_id
			ORDER_SPOT_CATCHES:
				matched = StringName(order.get("location_id", "")) == fish_loc
		if not matched:
			continue
		order["progress"] = mini(int(order["progress"]) + 1, int(order["target"]))
		orders[i] = order
		changed = true
		if is_order_complete(order):
			newly_completed.append(order.duplicate(true))
			pending_order_notices.append(TextDb.tf(&"postgame.order.completed_toast", {
				"order": describe_order(order),
				"reward": Money.format_rp(int(order["reward"])),
			}))
	if changed:
		GameState.set_postgame_orders(orders)
	return newly_completed


static func pop_order_notice() -> String:
	if pending_order_notices.is_empty():
		return ""
	return str(pending_order_notices.pop_front())


static func describe_order(order: Dictionary) -> String:
	var target := int(order.get("target", 1))
	match StringName(order.get("kind", "")):
		ORDER_CATCH_FISH:
			var fish_id := StringName(order.get("fish_id", ""))
			var loc_id := ContentIds.location_of_fish(fish_id)
			return TextDb.tf(&"postgame.order.desc.catch_fish", {
				"count": target,
				"fish": GameData.get_item_display_name(fish_id),
				"spot": _spot_name(loc_id),
			})
		ORDER_BIG_CATCH:
			var loc_id := StringName(order.get("location_id", ""))
			return TextDb.tf(&"postgame.order.desc.big_catch", {
				"count": target,
				"spot": _spot_name(loc_id),
			})
		ORDER_DUEL_WINS:
			var duel_id := StringName(order.get("duel_id", ""))
			return TextDb.tf(&"postgame.order.desc.duel_wins", {
				"count": target,
				"duel": TextDb.t(StringName("duel.%s" % duel_id)),
			})
		ORDER_SPOT_CATCHES:
			var loc_id := StringName(order.get("location_id", ""))
			return TextDb.tf(&"postgame.order.desc.spot_catches", {
				"count": target,
				"spot": _spot_name(loc_id),
			})
	return ""


static func _roll_order(existing: Array, avoid: Dictionary = {}) -> Dictionary:
	var serial := GameState.next_order_serial()
	var seed := int(RNGService.get_persist_state().get("save_seed", 1)) ^ (serial * 2654435761)
	var open_spots: Array[StringName] = []
	for loc: StringName in ContentIds.LOCATION_IDS:
		if GameState.can_fish_at(loc):
			open_spots.append(loc)
	if open_spots.is_empty():
		open_spots.append(ContentIds.START_LOCATION)

	# Collect available duels across currently reachable spots.
	var open_duels: Array[StringName] = []
	for loc: StringName in open_spots:
		var loc_data := GameData.get_location(loc)
		if loc_data == null:
			continue
		for duel_id: StringName in loc_data.wheel_segments:
			if not open_duels.has(duel_id):
				open_duels.append(duel_id)
	if open_duels.is_empty():
		open_duels = [&"boxing", &"arm_wrestle", &"dance", &"suwit"]

	var used_kinds: Array[String] = []
	var used_signatures: Array[String] = []
	for item: Variant in existing:
		if typeof(item) == TYPE_DICTIONARY:
			var d: Dictionary = item
			used_kinds.append(str(d.get("kind", "")))
			used_signatures.append(_order_signature(d))
	if not avoid.is_empty():
		used_signatures.append(_order_signature(avoid))

	# Prefer a kind not yet on the board so the 3 slots feel diverse.
	var candidate_kinds: Array[StringName] = []
	for k: StringName in ORDER_KINDS:
		if not used_kinds.has(String(k)):
			candidate_kinds.append(k)
	if candidate_kinds.is_empty():
		candidate_kinds = ORDER_KINDS.duplicate()

	for attempt: int in 8:
		var step_seed := seed + attempt * 997
		var kind := candidate_kinds[RNGService.choose_index(&"order_kind", step_seed, candidate_kinds.size())]
		var order := _build_order_of_kind(serial, kind, step_seed, open_spots, open_duels)
		if not used_signatures.has(_order_signature(order)) or attempt == 7:
			return order
	return _build_order_of_kind(serial, ORDER_SPOT_CATCHES, seed, open_spots, open_duels)


static func _build_order_of_kind(
	serial: int,
	kind: StringName,
	seed: int,
	open_spots: Array[StringName],
	open_duels: Array[StringName]
) -> Dictionary:
	var loc := open_spots[RNGService.choose_index(&"order_spot", seed, open_spots.size())]
	var spot_tier := ContentIds.LOCATION_IDS.find(loc)
	var tier_bonus := maxi(spot_tier, 0) * 10_000
	match kind:
		ORDER_CATCH_FISH:
			var pool: Array[StringName] = []
			for fid: StringName in ContentIds.fish_of_location(loc):
				if not ContentIds.LEGEND_FISH_IDS.has(fid):
					pool.append(fid)
			if pool.is_empty():
				pool.append(&"catfish_bruiser")
			var fish_id := pool[RNGService.choose_index(&"order_fish", seed, pool.size())]
			var target := 2
			var unit := GameData.get_item_sale_value(fish_id)
			var reward := maxi(45_000, roundi(float(unit * target) * 0.75 / 5000.0) * 5000)
			return {
				"id": serial,
				"kind": String(ORDER_CATCH_FISH),
				"fish_id": String(fish_id),
				"duel_id": "",
				"location_id": String(loc),
				"target": target,
				"progress": 0,
				"reward": reward,
			}
		ORDER_BIG_CATCH:
			return {
				"id": serial,
				"kind": String(ORDER_BIG_CATCH),
				"fish_id": "",
				"duel_id": "",
				"location_id": String(loc),
				"target": 1,
				"progress": 0,
				"reward": 75_000 + tier_bonus,
			}
		ORDER_DUEL_WINS:
			var duel_id := open_duels[RNGService.choose_index(&"order_duel", seed, open_duels.size())]
			return {
				"id": serial,
				"kind": String(ORDER_DUEL_WINS),
				"fish_id": "",
				"duel_id": String(duel_id),
				"location_id": "",
				"target": 2,
				"progress": 0,
				"reward": 65_000,
			}
		_:
			return {
				"id": serial,
				"kind": String(ORDER_SPOT_CATCHES),
				"fish_id": "",
				"duel_id": "",
				"location_id": String(loc),
				"target": 3,
				"progress": 0,
				"reward": 60_000 + tier_bonus,
			}


static func _order_signature(order: Dictionary) -> String:
	return "%s:%s:%s:%s" % [
		order.get("kind", ""),
		order.get("fish_id", ""),
		order.get("duel_id", ""),
		order.get("location_id", ""),
	]


# --- 3. Fish Book Mastery & Gold Crowns -------------------------------------

static func crown_threshold_kg(fish: FishData) -> float:
	if fish == null:
		return 0.0
	return snappedf(lerpf(fish.weight_min_kg, fish.weight_max_kg, CROWN_WEIGHT_SHARE), 0.01)


static func has_gold_crown(fish_id: StringName) -> bool:
	var fish := GameData.get_fish(fish_id)
	if fish == null:
		return false
	var entry := GameState.get_fish_book_entry(fish_id)
	if not bool(entry.get("discovered", false)):
		return false
	return float(entry.get("best_weight_kg", 0.0)) >= crown_threshold_kg(fish)


static func get_spot_discovered_count(location_id: StringName) -> int:
	var count := 0
	for fish_id: StringName in ContentIds.fish_of_location(location_id):
		if GameState.is_fish_discovered(fish_id):
			count += 1
	return count


static func is_spot_mastered(location_id: StringName) -> bool:
	var species := ContentIds.fish_of_location(location_id)
	if species.is_empty():
		return false
	return get_spot_discovered_count(location_id) >= species.size()


static func get_fish_book_summary() -> Dictionary:
	var discovered := 0
	var legends := 0
	var crowns := 0
	for fish_id: StringName in ContentIds.FISH_IDS:
		if GameState.is_fish_discovered(fish_id):
			discovered += 1
			if ContentIds.LEGEND_FISH_IDS.has(fish_id):
				legends += 1
			if has_gold_crown(fish_id):
				crowns += 1
	var mastered_spots := 0
	for loc: StringName in ContentIds.LOCATION_IDS:
		if is_spot_mastered(loc):
			mastered_spots += 1
	return {
		"discovered": discovered,
		"total_fish": ContentIds.FISH_IDS.size(),
		"legends": legends,
		"total_legends": ContentIds.LEGEND_FISH_IDS.size(),
		"crowns": crowns,
		"mastered_spots": mastered_spots,
		"total_spots": ContentIds.LOCATION_IDS.size(),
	}


# --- 4. Duel Win Streak & 5-Legend Gauntlet ---------------------------------

static func get_streak_bonus_rate(streak: int = -1) -> float:
	var value := streak if streak >= 0 else GameState.get_duel_streak()
	if value >= 10:
		return 0.15
	if value >= 5:
		return 0.10
	if value >= 3:
		return 0.05
	return 0.0


## Starts a fresh 5-Legend Gauntlet run and prepares stage 0 for routing.
static func start_legend_gauntlet() -> Dictionary:
	GameState.legend_gauntlet = {
		"active": true,
		"stage": 0,
		"total": LEGEND_GAUNTLET_STAGES.size(),
		"return_location": String(GameState.get_current_location()),
	}
	return prepare_gauntlet_stage(0)


static func prepare_gauntlet_stage(stage_index: int) -> Dictionary:
	var clamped := clampi(stage_index, 0, LEGEND_GAUNTLET_STAGES.size() - 1)
	var stage: Dictionary = LEGEND_GAUNTLET_STAGES[clamped]
	var fish_id: StringName = stage["fish_id"]
	var duel_id: StringName = stage["duel_id"]
	var loc_id: StringName = stage["location"]
	if GameState.can_fish_at(loc_id):
		GameState.set_current_location(loc_id)
	var fish := GameData.get_fish(fish_id)
	var seed := RNGService.next_duel_seed()
	var weight_kg := snappedf(lerpf(fish.weight_min_kg, fish.weight_max_kg, 0.92), 0.01) if fish != null else 5.0
	GameState.legend_gauntlet["stage"] = clamped
	GameState.current_fish = fish_id
	GameState.current_duel = duel_id
	GameState.current_catch = {
		"fish_id": fish_id,
		"weight_kg": weight_kg,
		"is_big_one": true,
		"seed": seed,
		"gauntlet_stage": clamped,
	}
	return stage


## Called when the player wins a duel inside the 5-Legend Gauntlet.
static func advance_gauntlet_on_win() -> Dictionary:
	if not GameState.is_legend_gauntlet_active():
		return {"active": false}
	var stage := int(GameState.legend_gauntlet.get("stage", 0))
	var next_stage := stage + 1
	if next_stage >= LEGEND_GAUNTLET_STAGES.size():
		GameState.record_legend_gauntlet_clear(GAUNTLET_REWARD)
		GameState.clear_legend_gauntlet(true)
		SaveManager.save_game(&"gauntlet_clear")
		return {"active": true, "finished": true, "reward": GAUNTLET_REWARD}
	return {
		"active": true,
		"finished": false,
		"next_stage": next_stage,
		"stage_data": LEGEND_GAUNTLET_STAGES[next_stage],
	}


# --- 5. Achievements / Titles (15 derived badges) ---------------------------

static func get_all_badges() -> Array[Dictionary]:
	var summary := get_fish_book_summary()
	var fish_landed := int(GameState.get_stat(&"fish_landed"))
	var spots_visited := GameState.get_visited_location_count()
	var discovered := int(summary["discovered"])
	var crowns := int(summary["crowns"])
	var legends := int(summary["legends"])
	var gauntlet_clears := GameState.get_legend_gauntlet_clears()
	var dance_wins := int(GameState.get_stat(&"dance_wins"))
	var silat_wins := int(GameState.get_stat(&"silat_wins"))
	var best_streak := GameState.get_best_duel_streak()
	var orders_done := GameState.get_orders_completed()
	var trash_caught := int(GameState.get_stat(&"trash_caught"))
	var savings := int(GameState.get_stat(&"family_savings"))
	var lifetime_sales := int(GameState.get_stat(&"lifetime_sales"))

	return [
		_badge(&"first_catch", fish_landed, 1),
		_badge(&"debt_free", 1 if GameState.is_postgame() else 0, 1),
		_badge(&"five_spots", spots_visited, ContentIds.LOCATION_IDS.size()),
		_badge(&"fish_book_half", discovered, 13),
		_badge(&"fish_book_all", discovered, ContentIds.FISH_IDS.size()),
		_badge(&"crown_hunter", crowns, 5),
		_badge(&"all_legends", legends, ContentIds.LEGEND_FISH_IDS.size()),
		_badge(&"gauntlet", gauntlet_clears, 1),
		_badge(&"koplo_king", dance_wins, 5),
		_badge(&"silat_master", silat_wins, 5),
		_badge(&"streak_5", best_streak, 5),
		_badge(&"orders_5", orders_done, 5),
		_badge(&"sandal_collector", trash_caught, 10),
		_badge(&"dream_family", get_completed_dreams_count(savings), FAMILY_DREAMS.size()),
		_badge(&"millionaire", mini(lifetime_sales, 5_000_000), 5_000_000, true),
	]


static func _badge(id: StringName, progress: int, target: int, is_money: bool = false) -> Dictionary:
	var clamped := mini(maxi(progress, 0), target)
	return {
		"id": id,
		"progress": clamped,
		"target": target,
		"unlocked": clamped >= target,
		"is_money": is_money,
	}


static func _spot_name(location_id: StringName) -> String:
	var key := StringName("location.%s.name" % location_id)
	return TextDb.t(key) if TextDb.has_key(key) else String(location_id)
