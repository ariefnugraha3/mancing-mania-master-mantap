class_name MarketRecordsPanel
extends MarketPanel
## RECORDS page (GDD 83): lifetime numbers, read straight from the save. It is
## a quiet page of facts; none of them is a goal the game asks for.

## Counters shown as plain numbers, in display order.
const COUNT_ROWS: Array[StringName] = [
	&"total_casts", &"successful_strikes", &"lines_broken", &"trash_caught",
	&"fish_landed", &"duel_wins", &"duel_losses", &"boxing_wins",
	&"arm_wrestle_wins", &"dance_wins", &"suwit_wins", &"silat_wins", &"tambang_wins",
	&"gasing_wins", &"pinang_wins", &"don_arowana_defeated", &"legends_defeated",
]
## Counters shown as money.
const MONEY_ROWS: Array[StringName] = [&"lifetime_sales", &"lifetime_debt_paid"]

## row id -> value label
var _values: Dictionary[StringName, Label] = {}
var _badges_heading: Label
var _badges_list: VBoxContainer


func build() -> void:
	set_heading(TextDb.t(&"market.records.title"))

	_badges_heading = make_label("", UiTokens.TYPE_SECTION)
	_badges_heading.name = "BadgesHeading"
	body.add_child(_badges_heading)

	_badges_list = VBoxContainer.new()
	_badges_list.name = "BadgesList"
	_badges_list.add_theme_constant_override(&"separation", 6)
	body.add_child(_badges_list)

	body.add_child(make_rule())
	var stats_heading := make_label(TextDb.t(&"records.stats_title"), UiTokens.TYPE_SECTION)
	stats_heading.name = "StatsHeading"
	body.add_child(stats_heading)

	for row_id: StringName in COUNT_ROWS:
		_add_row(row_id)
	_add_row(&"best_duel_streak")
	_add_row(&"orders_completed")
	_add_row(&"legend_gauntlet_clears")
	_add_row(&"spots_visited")
	_add_row(&"largest_fish")
	for row_id: StringName in MONEY_ROWS:
		_add_row(row_id)
	_add_row(&"play_time")


func refresh() -> void:
	_refresh_badges()
	for row_id: StringName in COUNT_ROWS:
		_values[row_id].text = Money.group_thousands(int(GameState.get_stat(row_id)))
	_values[&"best_duel_streak"].text = Money.group_thousands(GameState.get_best_duel_streak())
	_values[&"orders_completed"].text = Money.group_thousands(GameState.get_orders_completed())
	_values[&"legend_gauntlet_clears"].text = Money.group_thousands(GameState.get_legend_gauntlet_clears())
	for row_id: StringName in MONEY_ROWS:
		_values[row_id].text = Money.format_rp(int(GameState.get_stat(row_id)))
	_values[&"spots_visited"].text = "%d / %d" % [GameState.get_visited_location_count(), ContentIds.LOCATION_IDS.size()]
	_values[&"largest_fish"].text = _largest_fish_text()
	_values[&"play_time"].text = format_play_time(float(GameState.get_stat(&"play_time_sec")))


func _refresh_badges() -> void:
	clear_children(_badges_list)
	var badges := PostgameSystem.get_all_badges()
	var unlocked_count := 0
	for badge: Dictionary in badges:
		if bool(badge["unlocked"]):
			unlocked_count += 1
	_badges_heading.text = TextDb.tf(&"records.badges_title", {
		"unlocked": unlocked_count,
		"total": badges.size(),
	})
	var done_color := UiTokens.GRASS_500.darkened(0.24)
	for badge: Dictionary in badges:
		var badge_id: StringName = badge["id"]
		var unlocked := bool(badge["unlocked"])
		var progress := int(badge["progress"])
		var target := maxi(int(badge["target"]), 1)
		var is_money := bool(badge.get("is_money", false))

		var card := PanelContainer.new()
		card.name = "Badge_%s" % badge_id
		var style := UiSkin.card(UiTokens.CREAM_100, 14, UiTokens.SPACE_8, 2)
		style.border_width_bottom = 4
		style.content_margin_bottom = UiTokens.SPACE_8 + 2.0
		style.shadow_size = 1
		style.shadow_offset = Vector2(2.0, 3.0)
		if unlocked:
			style.bg_color = UiTokens.GRASS_500.lerp(UiTokens.CREAM_50, 0.82)
			style.border_color = UiTokens.GRASS_500.darkened(0.25)
		card.add_theme_stylebox_override(&"panel", style)

		var stack := VBoxContainer.new()
		stack.add_theme_constant_override(&"separation", 3)
		card.add_child(stack)

		var top := HBoxContainer.new()
		top.add_theme_constant_override(&"separation", UiTokens.SPACE_8)
		stack.add_child(top)

		var badge_icon := UiIcon.new()
		badge_icon.icon_id = IconPainter.TROPHY
		badge_icon.icon_size = 18.0
		badge_icon.tint = Color.WHITE if unlocked else Color(1.0, 1.0, 1.0, 0.32)
		badge_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top.add_child(badge_icon)

		var title := make_label(TextDb.t(StringName("badge.%s.name" % badge_id)), UiTokens.TYPE_SMALL)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title.add_theme_font_override(&"font", UiSkin.bold_font())
		if unlocked:
			title.add_theme_color_override(&"font_color", done_color)
		top.add_child(title)

		var status := Label.new()
		status.theme_type_variation = UiTokens.TYPE_SMALL
		status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		if unlocked:
			status.text = TextDb.t(&"records.badge_unlocked")
			status.add_theme_font_override(&"font", UiSkin.bold_font())
			status.add_theme_color_override(&"font_color", done_color)
		elif is_money:
			status.text = "%s / %s" % [Money.format_rp(progress), Money.format_rp(target)]
		else:
			status.text = "%d / %d" % [progress, target]
		top.add_child(status)

		var desc := make_label(TextDb.t(StringName("badge.%s.desc" % badge_id)), UiTokens.TYPE_SMALL)
		stack.add_child(desc)

		if not unlocked:
			var bar := ProgressBar.new()
			bar.min_value = 0.0
			bar.max_value = float(target)
			bar.value = float(progress)
			bar.show_percentage = false
			bar.custom_minimum_size.y = 6.0
			bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
			stack.add_child(bar)

		_badges_list.add_child(card)


func get_value_text(row_id: StringName) -> String:
	return _values[row_id].text if _values.has(row_id) else ""


## Hours, minutes and seconds as H:MM:SS.
static func format_play_time(seconds: float) -> String:
	var total := int(maxf(seconds, 0.0))
	@warning_ignore("integer_division")
	return "%d:%02d:%02d" % [total / 3600, (total / 60) % 60, total % 60]


func _add_row(row_id: StringName) -> void:
	_values[row_id] = add_value_row(body, TextDb.t(StringName("records.%s" % row_id)))
	body.add_child(make_rule())


func _largest_fish_text() -> String:
	var fish_id := str(GameState.get_stat(&"largest_fish_id"))
	if fish_id == "":
		return TextDb.t(&"records.largest_none")
	return TextDb.tf(&"records.largest_value", {
		"weight": Money.decimal(float(GameState.get_stat(&"largest_fish_weight_kg"))),
		"name": GameData.get_item_display_name(StringName(fish_id)),
	})
