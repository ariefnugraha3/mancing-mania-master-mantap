extends Node
## Runtime source of truth for progression (GDD 128, 169.2).
##
## The state is kept in save-schema-v5 shape, so a save file is just an export
## of this node. Scenes and UI go through the methods below and never touch the
## dictionary itself.

signal cash_changed(new_cash: int)
signal debt_changed(paid: int, remaining: int)
signal bucket_changed(total_items: int)
signal upgrade_changed(upgrade_id: StringName, level: int)
signal fish_book_changed(fish_id: StringName)
signal stats_changed()
signal story_state_changed()
signal settings_changed(key: StringName)
## The spot changed, a spot opened, gear was bought or a spot was visited.
signal locations_changed()
## Post-game state changed (White-Van orders, duel win streak, family dreams, gauntlet).
signal postgame_changed()
## Emitted after the whole state was swapped (new game, load, reset).
## Settings listeners re-read everything on this instead of per-key signals.
signal state_replaced()

## Runtime-only encounter context; never saved.
var current_fish: StringName = &""
var current_duel: StringName = &""
## The fish just landed and on its way to a duel: fish_id, weight_kg,
## is_big_one and seed. Empty outside an encounter.
var current_catch: Dictionary = {}
## Runtime-only 5-Legend Gauntlet state; empty when not in a gauntlet run.
var legend_gauntlet: Dictionary = {}
var session_seed: int = 0

var _data: Dictionary = {}
var _has_active_game: bool = false


func _ready() -> void:
	_data = SaveSchema.make_default(1)
	session_seed = RNGService.get_session_seed()


# --- Lifecycle --------------------------------------------------------------

## Starts a fresh game. Settings chosen so far are kept.
func new_game() -> void:
	var settings: Dictionary = _data.get("settings", SaveSchema.default_settings()).duplicate(true)
	_data = SaveSchema.make_default(int(RNGService.cosmetic.randi()))
	_data["settings"] = settings
	_has_active_game = true
	current_fish = &""
	current_duel = &""
	current_catch = {}
	legend_gauntlet = {}
	_bind_rng()
	_emit_all()
	GameLog.info(&"STATE", "new game", {"save_seed": _data["rng"]["save_seed"]})


## Replaces the state with a normalized save (see SaveManager.validate_save()).
func apply_loaded_save(data: Dictionary) -> void:
	if data.is_empty():
		GameLog.error(&"STATE", "refused to apply an empty save")
		return
	_data = data.duplicate(true)
	_has_active_game = true
	current_fish = &""
	current_duel = &""
	current_catch = {}
	legend_gauntlet = {}
	_bind_rng()
	_emit_all()


## A deep copy of the state in save-schema-v5 shape.
func export_save_state() -> Dictionary:
	var snapshot := _data.duplicate(true)
	snapshot["rng"] = RNGService.get_persist_state()
	return snapshot


## Drops the current game but keeps settings (used by RESET SAVE).
func clear_game() -> void:
	var settings: Dictionary = _data.get("settings", SaveSchema.default_settings()).duplicate(true)
	_data = SaveSchema.make_default(1)
	_data["settings"] = settings
	_has_active_game = false
	current_fish = &""
	current_duel = &""
	current_catch = {}
	legend_gauntlet = {}
	_emit_all()


## True once a game was started or loaded in this session.
func has_active_game() -> bool:
	return _has_active_game


# --- Cash -------------------------------------------------------------------

func get_cash() -> int:
	return int(_data["cash"])


func add_cash(amount: int) -> void:
	if amount <= 0:
		if amount < 0:
			GameLog.error(&"STATE", "add_cash rejected a negative amount", {"amount": amount})
		return
	_data["cash"] = get_cash() + amount
	cash_changed.emit(get_cash())


func can_spend(amount: int) -> bool:
	return amount >= 0 and get_cash() >= amount


func spend_cash(amount: int) -> bool:
	if amount < 0 or not can_spend(amount):
		return false
	if amount == 0:
		return true
	_data["cash"] = get_cash() - amount
	cash_changed.emit(get_cash())
	return true


# --- Debt -------------------------------------------------------------------

func get_debt_original() -> int:
	return int(_data["debt"]["original"])


func get_debt_paid() -> int:
	return int(_data["debt"]["paid"])


func get_debt_remaining() -> int:
	return int(_data["debt"]["remaining"])


## True once the ending has unlocked Free Fishing Mode (no debt obligations).
func is_postgame() -> bool:
	return bool(get_story_value(&"postgame_unlocked"))


## Activates Free Fishing Mode after the ending: unlocks post-game state and
## Fish Book and clears any leftover debt obligations (e.g. if reached via debug).
func enter_postgame() -> void:
	set_story_value(&"postgame_unlocked", true)
	set_story_value(&"ending_completed", true)
	set_story_value(&"chapter", "postgame")
	set_story_value(&"fish_book_unlocked", true)
	var seen := get_story_events(&"seen_events")
	if not seen.has(&"story_first_fish"):
		seen.append(&"story_first_fish")
		set_story_events(&"seen_events", seen)
	if get_debt_remaining() > 0:
		var debt: Dictionary = _data["debt"]
		debt["paid"] = get_debt_original()
		debt["remaining"] = 0
		debt["unpaid_sales"] = 0
		_data["stats"]["lifetime_debt_paid"] = int(debt["paid"])
		debt_changed.emit(get_debt_paid(), get_debt_remaining())
		stats_changed.emit()


## Consecutive Warung sales made without paying debt. Zero once debt is clear
## or once Free Fishing Mode is active.
func get_unpaid_sales() -> int:
	if get_debt_remaining() <= 0 or is_postgame():
		return 0
	return int(_data["debt"].get("unpaid_sales", 0))


## True when CepatCash's collector is harassing Darto at the fishing spot.
func is_debt_overdue() -> bool:
	return not is_postgame() and get_debt_remaining() > 0 and get_unpaid_sales() >= ContentIds.DEBT_HARASS_AFTER_SALES


## True when the next (or current) sale triggers CepatCash's reminder fee.
func is_debt_fee_active() -> bool:
	return not is_postgame() and get_debt_remaining() > 0 and get_unpaid_sales() >= ContentIds.DEBT_FEE_AFTER_SALES


## Counts a Warung sale while debt remains unpaid; returns the updated count.
func record_unpaid_sale() -> int:
	if get_debt_remaining() <= 0 or is_postgame():
		return 0
	var debt: Dictionary = _data["debt"]
	debt["unpaid_sales"] = int(debt.get("unpaid_sales", 0)) + 1
	debt_changed.emit(get_debt_paid(), get_debt_remaining())
	return int(debt["unpaid_sales"])


## Pays up to `amount` toward the debt and returns what was actually paid.
## The payment is capped by both the cash on hand and the remaining debt.
func pay_debt(amount: int) -> int:
	if amount <= 0:
		return 0
	var payment := mini(amount, mini(get_cash(), get_debt_remaining()))
	if payment <= 0:
		return 0
	_data["cash"] = get_cash() - payment
	var debt: Dictionary = _data["debt"]
	debt["paid"] = get_debt_paid() + payment
	debt["remaining"] = get_debt_original() - int(debt["paid"])
	if payment >= ContentIds.DEBT_MIN_RELIEF_PAYMENT or int(debt["remaining"]) <= 0:
		debt["unpaid_sales"] = 0
	_data["stats"]["lifetime_debt_paid"] = int(debt["paid"])
	cash_changed.emit(get_cash())
	debt_changed.emit(get_debt_paid(), get_debt_remaining())
	stats_changed.emit()
	return payment


# --- Bucket -----------------------------------------------------------------

func add_bucket_item(item_id: StringName, quantity: int = 1) -> void:
	if not GameData.is_bucket_item(item_id) or quantity <= 0:
		GameLog.error(&"STATE", "add_bucket_item rejected", {"item": item_id, "quantity": quantity})
		return
	var bucket: Dictionary = _data["bucket"]
	bucket[String(item_id)] = get_bucket_quantity(item_id) + quantity
	bucket_changed.emit(get_bucket_total_count())


func remove_bucket_item(item_id: StringName, quantity: int) -> bool:
	if quantity <= 0 or get_bucket_quantity(item_id) < quantity:
		return false
	var bucket: Dictionary = _data["bucket"]
	bucket[String(item_id)] = get_bucket_quantity(item_id) - quantity
	bucket_changed.emit(get_bucket_total_count())
	return true


func get_bucket_quantity(item_id: StringName) -> int:
	return int(_data["bucket"].get(String(item_id), 0))


func get_bucket_total_count() -> int:
	var total := 0
	for quantity: Variant in _data["bucket"].values():
		total += int(quantity)
	return total


## How many catches the bucket holds: 5, then 10, 15 and 20 with Big Bucket
## (revision 6.12).
func get_bucket_capacity() -> int:
	return UpgradeEffects.bucket_capacity(get_upgrade_level(&"bucket"))


## A full bucket stops the next cast until Darto sells at the Market. A save
## from before the limit may hold more; it simply waits for a sale.
func is_bucket_full() -> bool:
	return get_bucket_total_count() >= get_bucket_capacity()


## Empties the given items and returns what was removed as { item_id: quantity }.
func clear_bucket_items(item_ids: Array[StringName]) -> Dictionary:
	var removed := {}
	var bucket: Dictionary = _data["bucket"]
	for item_id: StringName in item_ids:
		var quantity := get_bucket_quantity(item_id)
		if quantity > 0:
			removed[item_id] = quantity
			bucket[String(item_id)] = 0
	if not removed.is_empty():
		bucket_changed.emit(get_bucket_total_count())
	return removed


# --- Upgrades ---------------------------------------------------------------

func get_upgrade_level(upgrade_id: StringName) -> int:
	return int(_data["upgrades"].get(String(upgrade_id), 0))


## Debt that must have been paid before the next level of `upgrade_id` opens.
func get_upgrade_debt_requirement(upgrade_id: StringName) -> int:
	if not ContentIds.UPGRADE_IDS.has(upgrade_id):
		return 0
	var next_level := get_upgrade_level(upgrade_id) + 1
	if next_level > ContentIds.UPGRADE_MAX_LEVEL:
		return 0
	return ContentIds.upgrade_required_debt_paid(next_level)


func is_upgrade_locked_by_debt(upgrade_id: StringName) -> bool:
	if is_postgame():
		return false
	var required := get_upgrade_debt_requirement(upgrade_id)
	return required > 0 and get_debt_paid() < required


func can_buy_upgrade(upgrade_id: StringName) -> bool:
	if is_upgrade_locked_by_debt(upgrade_id):
		return false
	var price := _next_upgrade_price(upgrade_id)
	return price >= 0 and can_spend(price)


func buy_next_upgrade(upgrade_id: StringName) -> bool:
	if is_upgrade_locked_by_debt(upgrade_id):
		return false
	var price := _next_upgrade_price(upgrade_id)
	if price < 0 or not spend_cash(price):
		return false
	var level := get_upgrade_level(upgrade_id) + 1
	_data["upgrades"][String(upgrade_id)] = level
	upgrade_changed.emit(upgrade_id, level)
	return true


# --- Fishing spots (revision 6.7) ---------------------------------------------

func get_current_location() -> StringName:
	return StringName(_data["locations"]["current"])


## Moves Darto to `location_id`. Refused unless the spot is open and its gear
## is owned.
func set_current_location(location_id: StringName) -> bool:
	if not can_fish_at(location_id):
		return false
	if get_current_location() == location_id:
		return true
	_data["locations"]["current"] = String(location_id)
	locations_changed.emit()
	return true


func is_location_unlocked(location_id: StringName) -> bool:
	return (_data["locations"]["unlocked"] as Array).has(String(location_id))


## Opens a spot (its story event finished). Returns true the first time.
func unlock_location(location_id: StringName) -> bool:
	if not ContentIds.LOCATION_IDS.has(location_id) or is_location_unlocked(location_id):
		return false
	(_data["locations"]["unlocked"] as Array).append(String(location_id))
	locations_changed.emit()
	return true


func has_location_gear(location_id: StringName) -> bool:
	return location_id == ContentIds.START_LOCATION or (_data["locations"]["gear"] as Array).has(String(location_id))


## True when the gear for an open spot can be bought right now.
func can_buy_location_gear(location_id: StringName) -> bool:
	var location := GameData.get_location(location_id)
	return location != null and is_location_unlocked(location_id) and not has_location_gear(location_id) and can_spend(location.access_price)


## Buys the access gear at the warung. Refused for a closed spot, gear that is
## already owned, or without the cash.
func buy_location_gear(location_id: StringName) -> bool:
	if not can_buy_location_gear(location_id):
		return false
	if not spend_cash(GameData.get_location(location_id).access_price):
		return false
	(_data["locations"]["gear"] as Array).append(String(location_id))
	locations_changed.emit()
	return true


func can_fish_at(location_id: StringName) -> bool:
	return SaveSchema.can_fish_at(_data["locations"], location_id)


func is_location_visited(location_id: StringName) -> bool:
	return (_data["locations"]["visited"] as Array).has(String(location_id))


## Records a first arrival. Returns true the first time.
func mark_location_visited(location_id: StringName) -> bool:
	if not ContentIds.LOCATION_IDS.has(location_id) or is_location_visited(location_id):
		return false
	(_data["locations"]["visited"] as Array).append(String(location_id))
	locations_changed.emit()
	return true


func get_visited_location_count() -> int:
	return (_data["locations"]["visited"] as Array).size()


# --- Post-game & Endgame Systems --------------------------------------------

func _postgame_block() -> Dictionary:
	if not _data.has("postgame") or typeof(_data["postgame"]) != TYPE_DICTIONARY:
		_data["postgame"] = SaveSchema.default_postgame()
	return _data["postgame"]


func get_duel_streak() -> int:
	return int(_postgame_block().get("duel_streak", 0))


func get_best_duel_streak() -> int:
	return int(_postgame_block().get("best_duel_streak", 0))


func record_duel_streak_win() -> int:
	var pg := _postgame_block()
	var next := int(pg.get("duel_streak", 0)) + 1
	pg["duel_streak"] = next
	if next > int(pg.get("best_duel_streak", 0)):
		pg["best_duel_streak"] = next
	postgame_changed.emit()
	return next


func reset_duel_streak() -> void:
	var pg := _postgame_block()
	if int(pg.get("duel_streak", 0)) == 0:
		return
	pg["duel_streak"] = 0
	postgame_changed.emit()


func get_postgame_orders() -> Array:
	return (_postgame_block().get("orders", []) as Array).duplicate(true)


func set_postgame_orders(orders: Array) -> void:
	_postgame_block()["orders"] = orders.duplicate(true)
	postgame_changed.emit()


func next_order_serial() -> int:
	var pg := _postgame_block()
	var serial := int(pg.get("order_serial", 0)) + 1
	pg["order_serial"] = serial
	return serial


func get_orders_completed() -> int:
	return int(_postgame_block().get("orders_completed", 0))


func increment_orders_completed() -> int:
	var pg := _postgame_block()
	var next := int(pg.get("orders_completed", 0)) + 1
	pg["orders_completed"] = next
	postgame_changed.emit()
	return next


func is_family_dream_seen(dream_id: StringName) -> bool:
	return (_postgame_block().get("family_dreams_seen", []) as Array).has(String(dream_id))


func mark_family_dream_seen(dream_id: StringName) -> bool:
	var seen: Array = _postgame_block().get("family_dreams_seen", [])
	if seen.has(String(dream_id)):
		return false
	seen.append(String(dream_id))
	_postgame_block()["family_dreams_seen"] = seen
	postgame_changed.emit()
	return true


func get_legend_gauntlet_clears() -> int:
	return int(_postgame_block().get("legend_gauntlet_clears", 0))


func record_legend_gauntlet_clear(reward_amount: int) -> void:
	var pg := _postgame_block()
	pg["legend_gauntlet_clears"] = int(pg.get("legend_gauntlet_clears", 0)) + 1
	pg["pending_gauntlet_reward"] = int(pg.get("pending_gauntlet_reward", 0)) + maxi(reward_amount, 0)
	postgame_changed.emit()


func get_pending_gauntlet_reward() -> int:
	return int(_postgame_block().get("pending_gauntlet_reward", 0))


func consume_pending_gauntlet_reward() -> int:
	var pg := _postgame_block()
	var amount := int(pg.get("pending_gauntlet_reward", 0))
	if amount <= 0:
		return 0
	pg["pending_gauntlet_reward"] = 0
	postgame_changed.emit()
	return amount


func is_legend_gauntlet_active() -> bool:
	return not legend_gauntlet.is_empty() and bool(legend_gauntlet.get("active", false))


func clear_legend_gauntlet(restore_location: bool = true) -> void:
	if legend_gauntlet.is_empty():
		return
	var prev_loc := StringName(legend_gauntlet.get("return_location", ""))
	legend_gauntlet = {}
	if restore_location and prev_loc != &"" and can_fish_at(prev_loc):
		set_current_location(prev_loc)
	postgame_changed.emit()


# --- Fish Book --------------------------------------------------------------

func record_encounter(fish_id: StringName) -> void:
	var entry := _fish_entry(fish_id)
	if entry.is_empty():
		return
	entry["encounters"] = int(entry["encounters"]) + 1
	fish_book_changed.emit(fish_id)


func record_fish_win(fish_id: StringName, weight_kg: float, duel_id: StringName) -> void:
	var entry := _fish_entry(fish_id)
	if entry.is_empty():
		return
	if not ContentIds.DUEL_IDS.has(duel_id):
		GameLog.error(&"STATE", "record_fish_win got an unknown duel", {"duel": duel_id})
		return
	entry["discovered"] = true
	entry["wins"] = int(entry["wins"]) + 1
	entry["best_weight_kg"] = maxf(float(entry["best_weight_kg"]), weight_kg)
	var duel_wins: Dictionary = entry["duel_wins"]
	duel_wins[String(duel_id)] = int(duel_wins[String(duel_id)]) + 1
	entry["favourite_duel"] = SaveSchema.favourite_duel_from_wins(duel_wins)

	var stats: Dictionary = _data["stats"]
	if weight_kg > float(stats["largest_fish_weight_kg"]):
		stats["largest_fish_weight_kg"] = weight_kg
		stats["largest_fish_id"] = String(fish_id)
		stats_changed.emit()
	fish_book_changed.emit(fish_id)


func record_fish_loss(fish_id: StringName) -> void:
	var entry := _fish_entry(fish_id)
	if entry.is_empty():
		return
	entry["losses"] = int(entry["losses"]) + 1
	fish_book_changed.emit(fish_id)


func is_fish_discovered(fish_id: StringName) -> bool:
	return bool(_data["fish_book"].get(String(fish_id), {}).get("discovered", false))


## A copy of one Fish Book entry, or an empty dictionary for an unknown fish.
func get_fish_book_entry(fish_id: StringName) -> Dictionary:
	return _data["fish_book"].get(String(fish_id), {}).duplicate(true)


# --- Stats ------------------------------------------------------------------

func increment_stat(stat_id: StringName, amount: int = 1) -> void:
	var key := String(stat_id)
	if not SaveSchema.INT_STAT_KEYS.has(key) or amount < 0:
		GameLog.error(&"STATE", "increment_stat rejected", {"stat": stat_id, "amount": amount})
		return
	if amount == 0:
		return
	_data["stats"][key] = int(_data["stats"][key]) + amount
	stats_changed.emit()


func add_play_time(seconds: float) -> void:
	if seconds <= 0.0:
		return
	_data["stats"]["play_time_sec"] = float(_data["stats"]["play_time_sec"]) + seconds


func get_stat(stat_id: StringName) -> Variant:
	return _data["stats"].get(String(stat_id))


# --- Story and tutorials ----------------------------------------------------

func get_story_value(key: StringName) -> Variant:
	return _data["story"].get(String(key))


func set_story_value(key: StringName, value: Variant) -> void:
	var id := String(key)
	var story: Dictionary = _data["story"]
	if not story.has(id) or typeof(story[id]) != typeof(value):
		GameLog.error(&"STATE", "set_story_value rejected", {"key": key, "value": value})
		return
	if typeof(value) == TYPE_ARRAY:
		GameLog.error(&"STATE", "use set_story_events for event lists", {"key": key})
		return
	if story[id] == value:
		return
	story[id] = value
	story_state_changed.emit()


## `key` is &"seen_events" or &"pending_events".
func get_story_events(key: StringName) -> Array[StringName]:
	var events: Array[StringName] = []
	for event_id: Variant in _data["story"].get(String(key), []):
		events.append(StringName(event_id))
	return events


func set_story_events(key: StringName, events: Array[StringName]) -> void:
	var id := String(key)
	if id != "seen_events" and id != "pending_events":
		GameLog.error(&"STATE", "set_story_events rejected", {"key": key})
		return
	var serialized: Array = []
	for event_id: StringName in events:
		if ContentIds.STORY_EVENT_IDS.has(event_id) and not serialized.has(String(event_id)):
			serialized.append(String(event_id))
	_data["story"][id] = serialized
	story_state_changed.emit()


func is_tutorial_seen(tutorial_id: StringName) -> bool:
	return bool(_data["tutorials"].get(String(tutorial_id), false))


func set_tutorial_seen(tutorial_id: StringName, seen: bool = true) -> void:
	var id := String(tutorial_id)
	if not _data["tutorials"].has(id):
		GameLog.error(&"STATE", "unknown tutorial flag", {"tutorial": tutorial_id})
		return
	_data["tutorials"][id] = seen


# --- Settings ---------------------------------------------------------------

func get_setting(key: StringName) -> Variant:
	return _data["settings"].get(String(key))


## Stores a setting after normalizing it. Returns false for an unknown key.
func set_setting(key: StringName, value: Variant) -> bool:
	var id := String(key)
	var normalized: Variant = SaveSchema.normalize_setting(id, value)
	if normalized == null:
		GameLog.error(&"STATE", "unknown setting", {"key": key})
		return false
	var settings: Dictionary = _data["settings"]
	if typeof(settings[id]) == typeof(normalized) and settings[id] == normalized:
		return true
	settings[id] = normalized
	settings_changed.emit(key)
	return true


# --- Debug mutations (debug builds only, routed through DebugService) -------

func debug_set_cash(value: int) -> void:
	if not OS.is_debug_build():
		return
	_data["cash"] = maxi(value, 0)
	cash_changed.emit(get_cash())


func debug_set_debt_remaining(value: int) -> void:
	if not OS.is_debug_build():
		return
	var debt: Dictionary = _data["debt"]
	debt["remaining"] = clampi(value, 0, get_debt_original())
	debt["paid"] = get_debt_original() - int(debt["remaining"])
	if int(debt["remaining"]) <= 0:
		debt["unpaid_sales"] = 0
	_data["stats"]["lifetime_debt_paid"] = int(debt["paid"])
	debt_changed.emit(get_debt_paid(), get_debt_remaining())
	stats_changed.emit()


## Opens a spot with its gear and moves Darto there (debug tools, tests).
func debug_open_location(location_id: StringName) -> void:
	if not OS.is_debug_build() or not ContentIds.LOCATION_IDS.has(location_id):
		return
	var locations: Dictionary = _data["locations"]
	for key: String in ["unlocked", "gear"]:
		if not (locations[key] as Array).has(String(location_id)):
			(locations[key] as Array).append(String(location_id))
	locations["current"] = String(location_id)
	locations_changed.emit()


## Opens every spot and grants its access gear without moving Darto (debug tools).
func debug_unlock_all_locations() -> void:
	if not OS.is_debug_build():
		return
	var locations: Dictionary = _data["locations"]
	for location_id: StringName in ContentIds.LOCATION_IDS:
		for key: String in ["unlocked", "gear"]:
			if not (locations[key] as Array).has(String(location_id)):
				(locations[key] as Array).append(String(location_id))
	locations_changed.emit()


func debug_set_unpaid_sales(count: int) -> void:
	if not OS.is_debug_build():
		return
	var debt: Dictionary = _data["debt"]
	debt["unpaid_sales"] = 0 if get_debt_remaining() <= 0 else maxi(count, 0)
	debt_changed.emit(get_debt_paid(), get_debt_remaining())


func debug_set_upgrade_level(upgrade_id: StringName, level: int) -> void:
	if not OS.is_debug_build() or not ContentIds.UPGRADE_IDS.has(upgrade_id):
		return
	_data["upgrades"][String(upgrade_id)] = clampi(level, 0, ContentIds.UPGRADE_MAX_LEVEL)
	upgrade_changed.emit(upgrade_id, get_upgrade_level(upgrade_id))


# --- Internals --------------------------------------------------------------

func _next_upgrade_price(upgrade_id: StringName) -> int:
	if not ContentIds.UPGRADE_IDS.has(upgrade_id):
		return -1
	var upgrade := GameData.get_upgrade(upgrade_id)
	if upgrade == null:
		return -1
	return upgrade.get_price_for_level(get_upgrade_level(upgrade_id))


func _fish_entry(fish_id: StringName) -> Dictionary:
	if not ContentIds.FISH_IDS.has(fish_id):
		GameLog.error(&"STATE", "unknown fish", {"fish": fish_id})
		return {}
	return _data["fish_book"][String(fish_id)]


func _bind_rng() -> void:
	var rng: Dictionary = _data["rng"]
	RNGService.initialize_session(int(rng["save_seed"]))
	RNGService.restore_counters(int(rng["encounter_counter"]), int(rng["duel_counter"]))


func _emit_all() -> void:
	state_replaced.emit()
	cash_changed.emit(get_cash())
	debt_changed.emit(get_debt_paid(), get_debt_remaining())
	bucket_changed.emit(get_bucket_total_count())
	for upgrade_id: StringName in ContentIds.UPGRADE_IDS:
		upgrade_changed.emit(upgrade_id, get_upgrade_level(upgrade_id))
	stats_changed.emit()
	story_state_changed.emit()
	locations_changed.emit()
	postgame_changed.emit()
