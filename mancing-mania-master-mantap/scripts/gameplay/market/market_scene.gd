extends Node
## Root of market.tscn: connects the rules (MarketController) to what the
## player sees and hears (world, ledger, audio) and to the rest of the game
## (pause, story queue, the way back to the lake).
##
## The Market is usable the moment it opens, starts on SELL and is only ever
## left through LEAVE MARKET (GDD 176.16). Leaving is where the story queue
## gets its one event per visit (GDD 177).

const TUTORIAL_ID := &"market_seen"
const UPGRADE_HINT_SEC := 6.0
## Play time is counted in capped steps, like at the lake.
const MAX_TIME_STEP_SEC := 0.1
const FIRST_MARKET_EVENT := &"story_first_market"
## Bu Yati and Darto trade a few words now and then: never on the first
## visit, never when a story event is waiting, at most once a visit.
const BANTER_EVERY_VISITS := 3

@onready var _controller: MarketController = $MarketController
@onready var _world: MarketWorld = $World
@onready var _hud: MarketHud = $MarketCanvas
@onready var _receipt: ReceiptOverlay = $ReceiptOverlay
@onready var _pause: PauseOverlay = $PauseOverlay

var _dialog: ModalDialog
var _leaving: bool = false
var _ad_busy: bool = false
var _save_prompt_open: bool = false
var _refresh_queued: bool = false
var _talk: DialogueBox
var _first_visit: bool = false
var _first_sale_spoken: bool = false


func _ready() -> void:
	_dialog = ModalDialog.new()
	_dialog.name = "NoticeDialog"
	add_child(_dialog)
	_talk = DialogueBox.new()
	_talk.name = "DialogueBox"
	add_child(_talk)
	_first_visit = not StoryDirector.is_event_seen(FIRST_MARKET_EVENT)

	# This scene routes after the visit itself, so it can show a notice first.
	_controller.auto_route = false
	_controller.transaction_completed.connect(_on_transaction_completed)
	_controller.save_failed.connect(_on_save_failed)
	_controller.market_left.connect(_on_market_left)

	_hud.leave_pressed.connect(_leave)
	_hud.pause_pressed.connect(_pause.open)
	_hud.tab_changed.connect(_on_tab_changed)
	_hud.sell_panel.sell_all_requested.connect(_controller.sell_all)
	_hud.sell_panel.sell_category_requested.connect(_controller.sell_category)
	_hud.sell_panel.ad_sale_bonus_requested.connect(_on_ad_sale_bonus_requested)
	_hud.sell_panel.ad_fee_waiver_requested.connect(_on_ad_fee_waiver_requested)
	_hud.sell_panel.order_claim_requested.connect(_controller.claim_order)
	_hud.sell_panel.order_reroll_ad_requested.connect(_on_order_reroll_ad_requested)
	_hud.upgrade_panel.upgrade_requested.connect(_controller.purchase_upgrade)
	_hud.upgrade_panel.gear_requested.connect(_controller.purchase_gear)
	_hud.debt_panel.payment_requested.connect(_controller.pay_debt)
	_hud.debt_panel.savings_requested.connect(_controller.deposit_savings)
	_hud.debt_panel.gauntlet_requested.connect(_on_gauntlet_requested)
	_receipt.pay_debt_requested.connect(_on_receipt_pay_debt)
	_pause.quit_requested.connect(_quit_to_menu)
	# Anything that changes the numbers from outside a transaction (the debug
	# overlay, for one) still reaches the pages.
	GameState.cash_changed.connect(_queue_refresh)
	GameState.debt_changed.connect(_queue_refresh)
	GameState.bucket_changed.connect(_queue_refresh)
	GameState.upgrade_changed.connect(_queue_refresh)
	GameState.locations_changed.connect(_queue_refresh)
	GameState.postgame_changed.connect(_queue_refresh)
	AdManager.rewarded_availability_changed.connect(_queue_refresh)

	var reload_ctx := SceneRouter.consume_reload_context()
	var preserve_visit := bool(reload_ctx.get("preserve_visit", false))
	if not preserve_visit:
		StoryDirector.begin_market_visit()
		AdManager.begin_market_visit()
	if GameState.is_postgame():
		PostgameSystem.ensure_orders()
	AudioManager.set_ambience_state(&"market")
	AudioManager.set_music_state(&"market")
	AudioManager.prewarm_sfx(AudioManager.MARKET_SFX_IDS)
	_refresh()
	if preserve_visit and reload_ctx.has("market_tab"):
		_hud.select_tab(StringName(reload_ctx["market_tab"]), false)
	_hud.focus_default()
	if GameState.get_pending_gauntlet_reward() > 0:
		_claim_pending_gauntlet_reward.call_deferred()
	elif not preserve_visit:
		_open_conversation()


func _exit_tree() -> void:
	if AdManager.rewarded_availability_changed.is_connected(_queue_refresh):
		AdManager.rewarded_availability_changed.disconnect(_queue_refresh)


## Preserves the active visit and tab when reloading the Market (e.g. after a
## language change from Pause -> Settings).
func get_reload_context() -> Dictionary:
	return {"preserve_visit": true, "market_tab": _hud.get_current_tab()}


## First visit: Bu Yati's welcome (GDD 183.5). Later visits: sometimes a
## short exchange (GDD 177.10).
func _open_conversation() -> void:
	var lines: Array[Dictionary] = []
	if _first_visit:
		lines = StoryTimelines.to_dialogue(StoryTimelines.get_timeline(FIRST_MARKET_EVENT).get("steps", []))
	else:
		lines = pick_banter(int(GameState.get_story_value(&"market_visit_serial")), StoryDirector.get_pending_events().size())
	if not lines.is_empty():
		_talk.play(lines)


## The banter for this visit, or nothing.
static func pick_banter(visit_serial: int, pending_events: int) -> Array[Dictionary]:
	var banter := StoryTimelines.get_banter()
	if banter.is_empty() or pending_events > 0 or visit_serial < 2 or visit_serial % BANTER_EVERY_VISITS != 0:
		return []
	var exchange: Array = banter[(visit_serial / BANTER_EVERY_VISITS - 1) % banter.size()]
	return StoryTimelines.to_dialogue(exchange)


func _process(delta: float) -> void:
	if _leaving:
		return
	GameState.add_play_time(minf(delta, MAX_TIME_STEP_SEC))
	if _refresh_queued:
		_refresh()
	if InputManager.consume_action_once(InputActions.PAUSE):
		_pause.open()


func _notification(what: int) -> void:
	if not is_node_ready() or _leaving:
		return
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			# Web tab or desktop window lost focus (GDD 176.4); ignore while an ad overlay owns focus.
			if not AdManager.is_showing_ad():
				_pause.open(true)
		NOTIFICATION_APPLICATION_PAUSED:
			# Android sent the app to the background: save first (GDD 176.5).
			SaveManager.save_game(&"background")
			if not AdManager.is_showing_ad():
				_pause.open(true)


# --- Showing state ----------------------------------------------------------

func _refresh() -> void:
	_refresh_queued = false
	_hud.sell_panel.show_preview(_controller.get_sell_preview())
	_hud.debt_panel.set_tutorial_offer(not GameState.is_tutorial_seen(TUTORIAL_ID) and not GameState.is_postgame())
	_hud.refresh_pages()
	_update_tutorial_hint()


## First visit only (GDD 183.5): sell, open the Debt tab, make one small
## payment. The hints point the way and never block anything else.
func _update_tutorial_hint() -> void:
	if GameState.is_tutorial_seen(TUTORIAL_ID) or GameState.is_postgame():
		return
	var hint := ""
	if GameState.get_bucket_total_count() > 0:
		hint = TextDb.t(&"market.hint.sell")
	elif _controller.get_max_debt_payment() >= MarketDebtPanel.TUTORIAL_AMOUNT:
		hint = TextDb.t(&"market.hint.pay" if _hud.get_current_tab() == MarketHud.TAB_DEBT else &"market.hint.debt_tab")
	_hud.show_hint(hint)


func _on_tab_changed(_tab_id: StringName) -> void:
	_update_tutorial_hint()


func _on_receipt_pay_debt() -> void:
	_hud.select_tab(MarketHud.TAB_DEBT)


func _on_ad_sale_bonus_requested() -> void:
	if _leaving or _ad_busy or not AdManager.can_offer_sale_bonus():
		return
	_ad_busy = true
	_hud.sell_panel.set_ad_buttons_busy(true)
	var earned := await AdManager.show_rewarded(&"market_sale_bonus")
	if not is_inside_tree():
		return
	_ad_busy = false
	if earned:
		AdManager.activate_sale_bonus()
		AudioManager.play_ui(&"ui_purchase")
	_refresh()


func _on_ad_fee_waiver_requested() -> void:
	if _leaving or _ad_busy or not _controller.will_incur_collector_fee() or not AdManager.can_offer_fee_waiver():
		return
	_ad_busy = true
	_hud.sell_panel.set_ad_buttons_busy(true)
	var earned := await AdManager.show_rewarded(&"market_fee_waiver")
	if not is_inside_tree():
		return
	_ad_busy = false
	if earned:
		AdManager.activate_fee_waiver()
		AudioManager.play_ui(&"ui_purchase")
	_refresh()


func _on_order_reroll_ad_requested(slot_index: int) -> void:
	if _leaving or _ad_busy or not GameState.is_postgame():
		return
	if not AdManager.is_rewarded_ready(AdConfig.PLACEMENT_REWARDED_WARUNG):
		return
	_ad_busy = true
	_hud.sell_panel.set_ad_buttons_busy(true)
	var earned := await AdManager.show_rewarded(AdConfig.PLACEMENT_REWARDED_WARUNG)
	if not is_inside_tree():
		return
	_ad_busy = false
	if earned:
		var replaced := _controller.reroll_order(slot_index)
		if not replaced.is_empty():
			AudioManager.play_ui(&"ui_click")
			_hud.show_hint(TextDb.t(&"postgame.order.rerolled_hint"), 3.5)
	_refresh()


func _on_gauntlet_requested() -> void:
	if _leaving or _ad_busy or not GameState.is_postgame():
		return
	_leaving = true
	_hud.set_leave_enabled(false)
	var stage := PostgameSystem.start_legend_gauntlet()
	SceneRouter.goto_duel(stage["duel_id"], stage["fish_id"])


func _claim_pending_gauntlet_reward() -> void:
	if not is_inside_tree() or _leaving:
		return
	var reward := _controller.claim_gauntlet_reward()
	if reward <= 0:
		return
	_talk.play([
		{"speaker": TextDb.t(&"speaker.bu_yati"), "text": TextDb.tf(&"postgame.gauntlet.bu_yati_line", {"reward": Money.format_rp(reward)})},
		{"speaker": TextDb.t(&"speaker.darto"), "text": TextDb.t(&"postgame.gauntlet.darto_line")},
	])


## Several values can change in one transaction; the pages refresh once, on
## the next frame.
func _queue_refresh(_first: Variant = null, _second: Variant = null) -> void:
	_refresh_queued = true


# --- Transactions -----------------------------------------------------------

func _on_transaction_completed(kind: StringName, result: Dictionary) -> void:
	match kind:
		MarketController.KIND_SELL:
			AudioManager.play_ui(&"ui_sell")
			_world.react_sale()
			_receipt.open(result)
		MarketController.KIND_UPGRADE, MarketController.KIND_GEAR:
			AudioManager.play_ui(&"ui_purchase")
			_world.react_purchase()
		MarketController.KIND_DEBT:
			# One soft ding. No confetti (GDD 183.5).
			AudioManager.play_ui(&"ui_debt_ding")
			_world.react_payment()
		MarketController.KIND_SAVINGS:
			AudioManager.play_ui(&"ui_debt_ding")
			_world.react_payment()
			var dreams: Array = result.get("unlocked_dreams", [])
			if not dreams.is_empty():
				AudioManager.play_ui(&"ui_purchase")
				var dream_lines: Array[Dictionary] = []
				for dream_id: Variant in dreams:
					dream_lines.append_array(PostgameSystem.get_dream_dialogue(StringName(dream_id)))
				if not dream_lines.is_empty():
					_talk.play(dream_lines)
		MarketController.KIND_ORDER:
			AudioManager.play_ui(&"ui_sell")
			_world.react_sale()
		MarketController.KIND_GAUNTLET:
			AudioManager.play_ui(&"ui_sell")
			_world.react_sale()
	var first_payment := kind == MarketController.KIND_DEBT and not GameState.is_tutorial_seen(TUTORIAL_ID)
	if _first_visit:
		var timeline := StoryTimelines.get_timeline(FIRST_MARKET_EVENT)
		if kind == MarketController.KIND_SELL and not _first_sale_spoken:
			_first_sale_spoken = true
			_talk.play(StoryTimelines.to_dialogue(timeline.get("after_sale", [])))
		elif first_payment:
			_talk.play(StoryTimelines.to_dialogue(timeline.get("after_payment", [])))
	if first_payment:
		GameState.set_tutorial_seen(TUTORIAL_ID)
		if not SaveManager.save_game(&"tutorial"):
			_on_save_failed()
	_refresh()
	if first_payment:
		_hud.show_hint(TextDb.t(&"market.hint.upgrades"), UPGRADE_HINT_SEC)
	elif kind == MarketController.KIND_DEBT and bool(result.get("cleared_overdue", false)):
		_hud.show_hint(TextDb.t(&"market.debt.collector_cleared"), UPGRADE_HINT_SEC)
	elif kind == MarketController.KIND_ORDER:
		_hud.show_hint(TextDb.tf(&"postgame.order.claimed_hint", {"reward": Money.format_rp(int(result.get("reward", 0)))}), 4.5)
	elif kind == MarketController.KIND_GAUNTLET:
		_hud.show_hint(TextDb.tf(&"postgame.gauntlet.claimed_hint", {"reward": Money.format_rp(int(result.get("reward", 0)))}), 5.0)


## The save after a transaction failed. The game state is kept in memory and
## the player decides whether to retry (GDD 176.8).
func _on_save_failed() -> void:
	if _save_prompt_open:
		return
	_save_prompt_open = true
	while true:
		var choice: StringName = await _dialog.prompt(
			TextDb.t(&"error.save_failed.title"), TextDb.t(&"error.save_failed.body"), [
				ModalDialog.option(&"continue", TextDb.t(&"error.save_failed.continue"), &"", true),
				ModalDialog.option(&"retry", TextDb.t(&"error.save_failed.retry"), UiTokens.TYPE_CTA_BUTTON),
			])
		if choice != &"retry" or SaveManager.save_game(&"retry"):
			break
	_save_prompt_open = false


# --- Leaving ----------------------------------------------------------------

func _leave() -> void:
	if _leaving:
		return
	_leaving = true
	_hud.set_leave_enabled(false)
	_controller.leave_market()


## The visit is over: the Story scene plays this visit's event, if any.
## A build without it announces an unlock with a short notice instead.
func _on_market_left(event_id: StringName) -> void:
	while _save_prompt_open:
		await get_tree().process_frame
	if event_id != &"" and SceneRouter.has_scene(SceneRouter.SCENE_STORY):
		StoryDirector.play_event(event_id)
		return
	var title_key := StringName("story.notice.%s.title" % event_id)
	if event_id != &"" and TextDb.has_key(title_key):
		await _dialog.prompt(TextDb.t(title_key), TextDb.t(StringName("story.notice.%s.body" % event_id)), [
			ModalDialog.option(&"ok", TextDb.t(&"common.ok"), UiTokens.TYPE_CTA_BUTTON, true),
		])
	elif event_id == &"" and AdManager.is_ads_enabled():
		await AdManager.maybe_show_interstitial(&"market_exit")
		if not is_inside_tree():
			return
	SceneRouter.goto_fishing()


func _quit_to_menu() -> void:
	_leaving = true
	get_tree().paused = false
	SceneRouter.goto_main_menu()
