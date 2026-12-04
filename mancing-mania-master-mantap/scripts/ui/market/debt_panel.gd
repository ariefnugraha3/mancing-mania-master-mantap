class_name MarketDebtPanel
extends MarketPanel
## DEBT LEDGER page (GDD 79): original, paid and remaining, a progress bar and
## the payment buttons. There is no interest, no fee and no deadline, and the
## page says so.
##
## A button is disabled when the cash on hand cannot cover it. Whatever is
## asked for, MarketController never pays more than the cash or the debt left.

signal payment_requested(amount: int)
## After the story the page becomes FAMILY SAVINGS (GDD 19, 183.15).
signal savings_requested(amount: int)
## Post-game 5-Legend Boss Rush Gauntlet launched from the Savings page.
signal gauntlet_requested()

const PRESET_AMOUNTS: Array[int] = [25000, 50000, 100000]
## The first payment taught by the Market tutorial (GDD 183.5).
const TUTORIAL_AMOUNT := 10000
const CUSTOM_STEPS: Dictionary[StringName, int] = {
	&"market.debt.step_minus_10k": -10000,
	&"market.debt.step_minus_1k": -1000,
	&"market.debt.step_plus_1k": 1000,
	&"market.debt.step_plus_10k": 10000,
}
const ACTION_FONT_SIZE := 18
const STEP_BUTTON_WIDTH := 62.0
## Debt milestones shown on the ledger so the player always sees what paying
## debt unlocks next (upgrades, fishing spots, Fish Book and debt freedom).
const MILESTONES: Array[Dictionary] = [
	{"target": 100_000, "key": &"market.debt.next_goal.100k"},
	{"target": 350_000, "key": &"market.debt.next_goal.350k"},
	{"target": 700_000, "key": &"market.debt.next_goal.700k"},
	{"target": 1_100_000, "key": &"market.debt.next_goal.1100k"},
	{"target": 1_500_000, "key": &"market.debt.next_goal.1500k"},
	{"target": 1_850_000, "key": &"market.debt.next_goal.1850k"},
]

var _original_label: Label
var _paid_label: Label
var _debt_rule: ColorRect
var _remaining_label: Label
var _progress: ProgressBar
var _milestone_label: Label
var _note_label: Label
var _available_label: Label
var _tutorial_button: GameButton
var _preset_buttons: Dictionary[int, GameButton] = {}
var _custom_button: GameButton
var _all_button: GameButton
var _custom_box: HFlowContainer
var _custom_confirm: GameButton
var _step_buttons: Dictionary[int, GameButton] = {}
var _custom_amount: int = 0
var _tutorial_offer: bool = false
var _savings_root: VBoxContainer
var _saved_label: Label
var _dream_progress: ProgressBar
var _dream_next_label: Label
var _savings_buttons: Dictionary[int, GameButton] = {}
var _save_all_button: GameButton
var _dreams_list: VBoxContainer
var _gauntlet_clears_label: Label
var _gauntlet_button: GameButton


func build() -> void:
	set_heading(TextDb.t(&"market.debt.title"))

	_original_label = add_value_row(body, TextDb.t(&"market.debt.original"))
	_paid_label = add_value_row(body, TextDb.t(&"market.debt.paid"))
	_debt_rule = make_rule()
	body.add_child(_debt_rule)
	_remaining_label = add_value_row(body, TextDb.t(&"market.debt.remaining"), UiTokens.TYPE_HEADER)

	_progress = ProgressBar.new()
	_progress.name = "DebtProgress"
	_progress.custom_minimum_size.y = 24.0
	_progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(_progress)
	_milestone_label = make_label("", UiTokens.TYPE_SMALL)
	_milestone_label.name = "MilestoneLabel"
	_milestone_label.add_theme_font_override(&"font", UiSkin.bold_font())
	body.add_child(_milestone_label)
	_note_label = make_label("", UiTokens.TYPE_SMALL)
	body.add_child(_note_label)

	_available_label = make_label("", UiTokens.TYPE_SMALL)
	actions.add_child(_available_label)

	_tutorial_button = _action_button(TextDb.tf(&"market.debt.pay_amount", {"amount": Money.format_rp(TUTORIAL_AMOUNT)}), UiTokens.TYPE_CTA_BUTTON)
	_tutorial_button.name = "TutorialPayButton"
	_tutorial_button.pressed.connect(func() -> void: payment_requested.emit(TUTORIAL_AMOUNT))
	actions.add_child(_tutorial_button)

	var presets := HFlowContainer.new()
	presets.name = "Presets"
	presets.add_theme_constant_override(&"h_separation", UiTokens.SPACE_8)
	presets.add_theme_constant_override(&"v_separation", UiTokens.SPACE_8)
	actions.add_child(presets)
	for amount: int in PRESET_AMOUNTS:
		var button := _action_button(TextDb.tf(&"market.debt.pay_amount", {"amount": Money.group_thousands(amount)}))
		button.name = "Pay%d" % amount
		button.pressed.connect(func() -> void: payment_requested.emit(amount))
		presets.add_child(button)
		_preset_buttons[amount] = button

	var extras := HFlowContainer.new()
	extras.name = "Extras"
	extras.add_theme_constant_override(&"h_separation", UiTokens.SPACE_8)
	extras.add_theme_constant_override(&"v_separation", UiTokens.SPACE_8)
	actions.add_child(extras)
	_custom_button = _action_button(TextDb.t(&"market.debt.pay_custom"))
	_custom_button.name = "PayCustomButton"
	_custom_button.pressed.connect(_toggle_custom)
	extras.add_child(_custom_button)
	_all_button = _action_button(TextDb.t(&"market.debt.pay_all"), UiTokens.TYPE_CTA_BUTTON)
	_all_button.name = "PayAllButton"
	_all_button.size_flags_stretch_ratio = 1.5
	_all_button.pressed.connect(func() -> void: payment_requested.emit(_max_payment()))
	extras.add_child(_all_button)

	# PAY CUSTOM: step the amount down or up around the button that pays it.
	_custom_box = HFlowContainer.new()
	_custom_box.name = "Custom"
	_custom_box.visible = false
	_custom_box.add_theme_constant_override(&"h_separation", UiTokens.SPACE_8)
	_custom_box.add_theme_constant_override(&"v_separation", UiTokens.SPACE_8)
	actions.add_child(_custom_box)
	_custom_confirm = _action_button("", UiTokens.TYPE_CTA_BUTTON)
	_custom_confirm.name = "PayCustomConfirm"
	_custom_confirm.pressed.connect(func() -> void: payment_requested.emit(_custom_amount))
	for text_key: StringName in CUSTOM_STEPS:
		var step: int = CUSTOM_STEPS[text_key]
		if step > 0 and _custom_confirm.get_parent() == null:
			_custom_box.add_child(_custom_confirm)
		var button := _action_button(TextDb.t(text_key))
		button.name = "Step%d" % step
		button.size_flags_horizontal = Control.SIZE_FILL
		button.custom_minimum_size.x = STEP_BUTTON_WIDTH
		make_compact(button)
		button.pressed.connect(_step_custom.bind(step))
		_custom_box.add_child(button)
		_step_buttons[step] = button
	make_compact(_custom_confirm)
	_build_savings()


func _build_savings() -> void:
	_savings_root = VBoxContainer.new()
	_savings_root.name = "Savings"
	_savings_root.add_theme_constant_override(&"separation", UiTokens.SPACE_12)
	_savings_root.visible = false
	body.add_child(_savings_root)
	_saved_label = add_value_row(_savings_root, TextDb.t(&"market.savings.total"), UiTokens.TYPE_HEADER)

	_dream_progress = ProgressBar.new()
	_dream_progress.name = "DreamProgress"
	_dream_progress.custom_minimum_size.y = 20.0
	_dream_progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_savings_root.add_child(_dream_progress)

	_dream_next_label = make_label("", UiTokens.TYPE_SMALL)
	_dream_next_label.name = "DreamNextLabel"
	_dream_next_label.add_theme_font_override(&"font", UiSkin.bold_font())
	_savings_root.add_child(_dream_next_label)

	_savings_root.add_child(make_label(TextDb.t(&"market.savings.terms"), UiTokens.TYPE_SMALL))
	var presets := HFlowContainer.new()
	presets.name = "SavePresets"
	presets.add_theme_constant_override(&"h_separation", UiTokens.SPACE_8)
	presets.add_theme_constant_override(&"v_separation", UiTokens.SPACE_8)
	_savings_root.add_child(presets)
	for amount: int in PRESET_AMOUNTS:
		var button := _action_button(TextDb.tf(&"market.savings.deposit", {"amount": Money.group_thousands(amount)}))
		button.name = "Save%d" % amount
		button.pressed.connect(func() -> void: savings_requested.emit(amount))
		presets.add_child(button)
		_savings_buttons[amount] = button
	_save_all_button = _action_button(TextDb.t(&"market.savings.deposit_all"), UiTokens.TYPE_CTA_BUTTON)
	_save_all_button.name = "SaveAllButton"
	_save_all_button.pressed.connect(func() -> void: savings_requested.emit(GameState.get_cash()))
	_savings_root.add_child(_save_all_button)

	_savings_root.add_child(make_rule())
	var dreams_heading := make_label(TextDb.t(&"postgame.dream.list_title"), UiTokens.TYPE_SECTION)
	dreams_heading.name = "FamilyDreamsHeading"
	_savings_root.add_child(dreams_heading)
	_dreams_list = VBoxContainer.new()
	_dreams_list.name = "FamilyDreamsList"
	_dreams_list.add_theme_constant_override(&"separation", 6)
	_savings_root.add_child(_dreams_list)

	_savings_root.add_child(make_rule())
	var gauntlet_card := PanelContainer.new()
	gauntlet_card.name = "LegendGauntletCard"
	var card_style := UiSkin.card(UiTokens.SUN_500.lerp(UiTokens.CREAM_50, 0.72), 18, UiTokens.SPACE_12, 3)
	card_style.border_width_bottom = 6
	card_style.content_margin_bottom = UiTokens.SPACE_12 + 3.0
	card_style.shadow_size = 1
	card_style.shadow_offset = Vector2(3.0, 4.0)
	gauntlet_card.add_theme_stylebox_override(&"panel", card_style)
	_savings_root.add_child(gauntlet_card)

	var g_box := VBoxContainer.new()
	g_box.add_theme_constant_override(&"separation", 6)
	gauntlet_card.add_child(g_box)

	var g_title := make_label(TextDb.t(&"postgame.gauntlet.card_title"), UiTokens.TYPE_HEADER)
	g_title.add_theme_color_override(&"font_color", UiTokens.TERRACOTTA_500.darkened(0.20))
	g_box.add_child(g_title)

	g_box.add_child(make_label(TextDb.tf(&"postgame.gauntlet.card_desc", {
		"reward": Money.format_rp(PostgameSystem.GAUNTLET_REWARD),
	}), UiTokens.TYPE_SMALL))

	_gauntlet_clears_label = make_label("", UiTokens.TYPE_SMALL)
	_gauntlet_clears_label.name = "GauntletClearsLabel"
	_gauntlet_clears_label.add_theme_font_override(&"font", UiSkin.bold_font())
	g_box.add_child(_gauntlet_clears_label)

	_gauntlet_button = make_button(TextDb.t(&"postgame.gauntlet.start"), UiTokens.TYPE_CTA_BUTTON)
	_gauntlet_button.name = "StartGauntletButton"
	_gauntlet_button.icon_id = IconPainter.TROPHY
	_gauntlet_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_gauntlet_button.add_theme_font_size_override(&"font_size", UiTokens.FONT_SMALL)
	_gauntlet_button.custom_minimum_size = Vector2(0.0, float(UiTokens.TOUCH_TARGET_MIN))
	_gauntlet_button.pressed.connect(func() -> void: gauntlet_requested.emit())
	g_box.add_child(_gauntlet_button)
	make_compact(_gauntlet_button, 10)


## True once the post-game has turned the ledger into savings.
static func is_savings_mode() -> bool:
	return bool(GameState.get_story_value(&"postgame_unlocked"))


func get_save_button(amount: int) -> GameButton:
	return _savings_buttons.get(amount)


func get_save_all_button() -> GameButton:
	return _save_all_button


func get_gauntlet_button() -> GameButton:
	return _gauntlet_button


## Describes the next reward waiting on the debt ladder, or the final payoff.
static func next_milestone_text(paid: int, original: int = ContentIds.DEBT_ORIGINAL) -> String:
	if paid >= original:
		return ""
	for step: Dictionary in MILESTONES:
		var target := int(step["target"])
		if paid < target and target < original:
			return TextDb.tf(step["key"] as StringName, {
				"target": Money.format_rp(target),
				"need": Money.format_rp(target - paid),
			})
	return TextDb.tf(&"market.debt.next_goal.final", {
		"target": Money.format_rp(original),
		"need": Money.format_rp(original - paid),
	})


func refresh() -> void:
	var savings := is_savings_mode()
	set_heading(TextDb.t(&"market.savings.title" if savings else &"market.debt.title"))
	_savings_root.visible = savings
	for row: Control in [_original_label.get_parent(), _paid_label.get_parent(), _debt_rule, _remaining_label.get_parent(), _progress, _milestone_label, _note_label]:
		row.visible = not savings
	if savings:
		actions.visible = false
		var cash_now := GameState.get_cash()
		var saved_total := int(GameState.get_stat(&"family_savings"))
		_saved_label.text = Money.format_rp(saved_total)
		for amount: int in _savings_buttons:
			_savings_buttons[amount].disabled = cash_now < amount
		_save_all_button.disabled = cash_now <= 0
		_refresh_family_dreams(saved_total)
		var clears := GameState.get_legend_gauntlet_clears()
		_gauntlet_clears_label.text = TextDb.tf(&"postgame.gauntlet.clears", {"count": clears})
		if clears > 0:
			_gauntlet_clears_label.add_theme_color_override(&"font_color", UiTokens.GRASS_500.darkened(0.24))
		else:
			_gauntlet_clears_label.remove_theme_color_override(&"font_color")
		return
	var original := GameState.get_debt_original()
	var paid := GameState.get_debt_paid()
	var remaining := GameState.get_debt_remaining()
	var cash := GameState.get_cash()
	var available := _max_payment()
	var cleared := remaining <= 0

	_original_label.text = Money.format_rp(original)
	_paid_label.text = Money.format_rp(paid)
	_remaining_label.text = Money.format_rp(remaining)
	_progress.max_value = float(maxi(original, 1))
	_progress.value = float(paid)
	var goal_text := next_milestone_text(paid, original)
	_milestone_label.text = goal_text
	_milestone_label.visible = not cleared and goal_text != ""
	if cleared:
		_note_label.text = TextDb.t(&"market.debt.cleared")
		_note_label.remove_theme_color_override(&"font_color")
	elif GameState.is_debt_fee_active():
		_note_label.text = TextDb.tf(&"market.debt.overdue_fee", {
			"fee": Money.format_rp(ContentIds.DEBT_REMINDER_FEE),
			"relief": Money.format_rp(ContentIds.DEBT_MIN_RELIEF_PAYMENT),
		})
		_note_label.add_theme_color_override(&"font_color", UiTokens.RED_500.darkened(0.18))
	elif GameState.is_debt_overdue():
		_note_label.text = TextDb.tf(&"market.debt.overdue", {
			"fee": Money.format_rp(ContentIds.DEBT_REMINDER_FEE),
			"relief": Money.format_rp(ContentIds.DEBT_MIN_RELIEF_PAYMENT),
		})
		_note_label.add_theme_color_override(&"font_color", UiTokens.RED_500.darkened(0.18))
	else:
		_note_label.text = TextDb.t(&"market.debt.terms")
		_note_label.remove_theme_color_override(&"font_color")

	actions.visible = not cleared
	_available_label.text = TextDb.tf(&"market.debt.available", {"amount": Money.format_rp(available)})
	_tutorial_button.visible = _tutorial_offer and available >= TUTORIAL_AMOUNT
	for amount: int in _preset_buttons:
		# Enough cash for the amount, or enough to finish a smaller remainder.
		_preset_buttons[amount].disabled = cash < mini(amount, remaining) or available <= 0
	_all_button.disabled = available <= 0
	_custom_button.disabled = available <= 0
	if available <= 0:
		_custom_box.visible = false

	_custom_amount = clampi(_custom_amount, 0, available)
	_custom_confirm.text = TextDb.tf(&"market.debt.pay_amount", {"amount": Money.format_rp(_custom_amount)})
	_custom_confirm.disabled = _custom_amount <= 0
	for step: int in _step_buttons:
		var stepped := clampi(_custom_amount + step, 0, available)
		_step_buttons[step].disabled = stepped == _custom_amount


## During the first visit the page offers the small tutorial payment.
func set_tutorial_offer(offered: bool) -> void:
	_tutorial_offer = offered
	if is_node_ready():
		refresh()


func get_custom_amount() -> int:
	return _custom_amount


func get_pay_button(amount: int) -> GameButton:
	if amount == TUTORIAL_AMOUNT:
		return _tutorial_button
	return _preset_buttons.get(amount)


func get_pay_all_button() -> GameButton:
	return _all_button


func _refresh_family_dreams(saved_total: int) -> void:
	var next_dream := PostgameSystem.next_family_dream(saved_total)
	if next_dream.is_empty():
		_dream_progress.max_value = 1.0
		_dream_progress.value = 1.0
		_dream_next_label.text = TextDb.t(&"postgame.dream.all_done")
		_dream_next_label.add_theme_color_override(&"font_color", UiTokens.GRASS_500.darkened(0.24))
	else:
		var target := maxi(int(next_dream["target"]), 1)
		_dream_progress.max_value = float(target)
		_dream_progress.value = float(mini(saved_total, target))
		var title_key := StringName("postgame.dream.%s.title" % next_dream["id"])
		_dream_next_label.text = TextDb.tf(&"postgame.dream.next_goal", {
			"dream": TextDb.t(title_key),
			"need": Money.format_rp(target - saved_total),
		})
		_dream_next_label.remove_theme_color_override(&"font_color")

	clear_children(_dreams_list)
	var done_color := UiTokens.GRASS_500.darkened(0.24)
	for dream: Dictionary in PostgameSystem.FAMILY_DREAMS:
		var dream_id: StringName = dream["id"]
		var target := int(dream["target"])
		var reached := saved_total >= target
		var row := HBoxContainer.new()
		row.name = "Dream_%s" % dream_id
		row.add_theme_constant_override(&"separation", UiTokens.SPACE_8)

		var icon := UiIcon.new()
		icon.icon_id = IconPainter.CHECK if reached else IconPainter.HEART
		icon.icon_size = 18.0
		icon.tint = Color.WHITE if reached else Color(1.0, 1.0, 1.0, 0.35)
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(icon)

		var title := make_label(TextDb.t(StringName("postgame.dream.%s.title" % dream_id)), UiTokens.TYPE_SMALL)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if reached:
			title.add_theme_font_override(&"font", UiSkin.bold_font())
			title.add_theme_color_override(&"font_color", done_color)
		row.add_child(title)

		var target_label := Label.new()
		target_label.theme_type_variation = UiTokens.TYPE_SMALL
		target_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		target_label.text = TextDb.t(&"postgame.dream.done_tag") if reached else Money.format_rp(target)
		if reached:
			target_label.add_theme_font_override(&"font", UiSkin.bold_font())
			target_label.add_theme_color_override(&"font_color", done_color)
		row.add_child(target_label)
		_dreams_list.add_child(row)


func _max_payment() -> int:
	return mini(GameState.get_cash(), GameState.get_debt_remaining())


func _toggle_custom() -> void:
	_custom_box.visible = not _custom_box.visible
	if _custom_box.visible and _custom_amount <= 0:
		# Start from a sensible amount instead of zero.
		_custom_amount = mini(TUTORIAL_AMOUNT, _max_payment())
	refresh()


func _step_custom(step: int) -> void:
	_custom_amount = clampi(_custom_amount + step, 0, _max_payment())
	refresh()


func _action_button(text: String, type_variation: StringName = &"") -> GameButton:
	var button := make_button(text, type_variation)
	# This page has many buttons; the smaller touch height keeps the ledger
	# rows above them in view.
	button.min_height = UiTokens.TOUCH_TARGET_MIN
	button.add_theme_font_size_override(&"font_size", DisplaySettings.text_size(ACTION_FONT_SIZE))
	# Whole labels: on a narrow phone the buttons of a row wrap onto a second
	# line instead of cutting their text.
	button.clip_text = false
	button.set_side_padding(UiTokens.SPACE_12)
	return button
