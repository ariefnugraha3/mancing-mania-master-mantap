class_name MarketSellPanel
extends MarketPanel
## SELL page (GDD 74, 75): what is in the Bucket, what each item pays and the
## total, with SELL ALL as the main action and one button per category.
##
## The page shows the same sale preview MarketController would pay out, so the
## number on screen and the cash received can never differ.

signal sell_all_requested()
signal sell_category_requested(category: StringName)
signal ad_sale_bonus_requested()
signal ad_fee_waiver_requested()

var _total_label: Label
var _bonus_status_label: Label
var _waiver_status_label: Label
var _sell_all: GameButton
var _sell_fish: GameButton
var _sell_trash: GameButton
var _ad_box: VBoxContainer
var _ad_sale_bonus_button: GameButton
var _ad_fee_waiver_button: GameButton


func build() -> void:
	set_heading(TextDb.t(&"market.sell.title"))

	_total_label = add_value_row(actions, TextDb.t(&"market.sell.total"), UiTokens.TYPE_HEADER)

	var boost_color := UiTokens.GRASS_500.darkened(0.24)
	_bonus_status_label = make_label("", UiTokens.TYPE_SMALL)
	_bonus_status_label.name = "AdBonusActiveLabel"
	_bonus_status_label.add_theme_color_override(&"font_color", boost_color)
	_bonus_status_label.visible = false
	actions.add_child(_bonus_status_label)

	_waiver_status_label = make_label("", UiTokens.TYPE_SMALL)
	_waiver_status_label.name = "AdFeeWaiverActiveLabel"
	_waiver_status_label.add_theme_color_override(&"font_color", boost_color)
	_waiver_status_label.visible = false
	actions.add_child(_waiver_status_label)

	_sell_all = make_button(TextDb.t(&"market.sell.sell_all"), UiTokens.TYPE_CTA_BUTTON)
	_sell_all.icon_id = IconPainter.CASH
	_sell_all.name = "SellAllButton"
	_sell_all.custom_minimum_size.y = 64.0
	_sell_all.add_theme_font_size_override(&"font_size", UiTokens.FONT_HEADER)
	_sell_all.pressed.connect(func() -> void: sell_all_requested.emit())
	actions.add_child(_sell_all)

	# The two sell buttons share a line, or stack when the text is large.
	var row := HFlowContainer.new()
	row.name = "SellRow"
	row.add_theme_constant_override(&"h_separation", UiTokens.SPACE_8)
	row.add_theme_constant_override(&"v_separation", UiTokens.SPACE_8)
	actions.add_child(row)
	_sell_fish = make_button(TextDb.t(&"market.sell.sell_fish"))
	_sell_fish.name = "SellFishButton"
	_sell_fish.pressed.connect(func() -> void: sell_category_requested.emit(MarketController.CATEGORY_FISH))
	row.add_child(_sell_fish)
	_sell_trash = make_button(TextDb.t(&"market.sell.sell_trash"))
	_sell_trash.name = "SellTrashButton"
	_sell_trash.pressed.connect(func() -> void: sell_category_requested.emit(MarketController.CATEGORY_TRASH))
	row.add_child(_sell_trash)

	_ad_box = VBoxContainer.new()
	_ad_box.name = "AdBoostBox"
	_ad_box.add_theme_constant_override(&"separation", UiTokens.SPACE_8)
	_ad_box.visible = false
	actions.add_child(_ad_box)

	_ad_sale_bonus_button = make_button(TextDb.t(&"market.ad.sale_bonus"), UiTokens.TYPE_ACCENT_BUTTON)
	_ad_sale_bonus_button.name = "AdSaleBonusButton"
	_ad_sale_bonus_button.icon_id = IconPainter.SPARKLE
	_ad_sale_bonus_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ad_sale_bonus_button.add_theme_font_size_override(&"font_size", UiTokens.FONT_SMALL)
	_ad_sale_bonus_button.custom_minimum_size = Vector2(0.0, float(UiTokens.TOUCH_TARGET_MIN))
	_ad_sale_bonus_button.pressed.connect(func() -> void: ad_sale_bonus_requested.emit())
	_ad_box.add_child(_ad_sale_bonus_button)
	make_compact(_ad_sale_bonus_button, 10)

	_ad_fee_waiver_button = make_button(TextDb.t(&"market.ad.fee_waiver"), UiTokens.TYPE_ACCENT_BUTTON)
	_ad_fee_waiver_button.name = "AdFeeWaiverButton"
	_ad_fee_waiver_button.icon_id = IconPainter.SHIELD
	_ad_fee_waiver_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ad_fee_waiver_button.add_theme_font_size_override(&"font_size", UiTokens.FONT_SMALL)
	_ad_fee_waiver_button.custom_minimum_size = Vector2(0.0, float(UiTokens.TOUCH_TARGET_MIN))
	_ad_fee_waiver_button.pressed.connect(func() -> void: ad_fee_waiver_requested.emit())
	_ad_box.add_child(_ad_fee_waiver_button)
	make_compact(_ad_fee_waiver_button, 10)


## Shows a sale preview from MarketController.get_sell_preview().
func show_preview(preview: Dictionary) -> void:
	clear_children(body)
	var lines: Array = preview["lines"]
	for line: Dictionary in lines:
		body.add_child(make_sale_line(line))
		body.add_child(make_rule())
	if lines.is_empty():
		body.add_child(make_label(TextDb.t(&"market.sell.empty"), UiTokens.TYPE_SMALL))

	var base_total := int(preview["total"])
	var ad_bonus := int(preview.get("ad_bonus", 0))
	_total_label.text = Money.format_rp(base_total + ad_bonus)
	var fish_count := 0
	var trash_count := 0
	for line: Dictionary in lines:
		if line["category"] == MarketController.CATEGORY_FISH:
			fish_count += int(line["quantity"])
		else:
			trash_count += int(line["quantity"])
	var has_items := fish_count + trash_count > 0
	_sell_all.disabled = not has_items
	_sell_fish.disabled = fish_count == 0
	_sell_trash.disabled = trash_count == 0

	var bonus_active := AdManager.is_sale_bonus_active()
	_bonus_status_label.visible = bonus_active and has_items
	if _bonus_status_label.visible:
		_bonus_status_label.text = TextDb.tf(&"market.ad.sale_bonus_active", {"bonus": Money.format_rp(ad_bonus)})

	var expected_fee := int(preview.get("expected_collector_fee", 0))
	var waiver_active := AdManager.is_fee_waiver_active()
	_waiver_status_label.visible = waiver_active and has_items and expected_fee > 0
	if _waiver_status_label.visible:
		_waiver_status_label.text = TextDb.t(&"market.ad.fee_waiver_active")

	var show_bonus_btn := has_items and AdManager.can_offer_sale_bonus()
	var show_waiver_btn := has_items and expected_fee > 0 and AdManager.can_offer_fee_waiver()
	_ad_sale_bonus_button.visible = show_bonus_btn
	_ad_sale_bonus_button.disabled = not show_bonus_btn
	_ad_fee_waiver_button.visible = show_waiver_btn
	_ad_fee_waiver_button.disabled = not show_waiver_btn
	if show_waiver_btn:
		_ad_fee_waiver_button.text = TextDb.tf(&"market.ad.fee_waiver", {"fee": Money.format_rp(expected_fee)})
	_ad_box.visible = show_bonus_btn or show_waiver_btn


func set_ad_buttons_busy(busy: bool) -> void:
	if is_instance_valid(_ad_sale_bonus_button) and _ad_sale_bonus_button.visible:
		_ad_sale_bonus_button.disabled = busy
	if is_instance_valid(_ad_fee_waiver_button) and _ad_fee_waiver_button.visible:
		_ad_fee_waiver_button.disabled = busy


func get_sell_all_button() -> GameButton:
	return _sell_all


## One line of a sale: "3x Bruiser Catfish ..... Rp 54,000" with the unit
## price underneath. The boss fish shows how its multiplier is applied.
## The receipt uses the same line, so both read exactly alike.
static func make_sale_line(line: Dictionary) -> VBoxContainer:
	var block := VBoxContainer.new()
	block.add_theme_constant_override(&"separation", 0)

	var row := HBoxContainer.new()
	block.add_child(row)
	var name_label := Label.new()
	name_label.text = TextDb.tf(&"market.sell.row", {"count": line["quantity"], "name": line["name"]})
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_label)
	var value_label := Label.new()
	value_label.text = Money.format_rp(int(line["subtotal"]))
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value_label)

	var unit_label := Label.new()
	unit_label.theme_type_variation = UiTokens.TYPE_SMALL
	unit_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	unit_label.text = TextDb.tf(&"market.sell.each", {"value": Money.format_rp(int(line["unit_value"]))})
	var multiplier := float(line["multiplier"])
	if not is_equal_approx(multiplier, 1.0):
		unit_label.text = TextDb.tf(&"market.sell.boss", {
			"base": Money.format_rp(int(line["base_value"])),
			# Exact, without padding: 1.25 stays 1.25 and 2.0 becomes 2.
			"multiplier": String.num(multiplier, 2),
			"value": Money.format_rp(int(line["unit_value"])),
		})
	block.add_child(unit_label)
	return block
