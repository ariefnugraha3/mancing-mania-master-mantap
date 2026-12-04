class_name MarketFishBookPanel
extends MarketPanel
## FISH BOOK page (GDD 81, 82, 174.9). The book opens when the story hands it
## over. A fish gets its name, portrait and description once Darto has beaten
## it; until then it is an ink silhouette with a row of question marks.
##
## The book only reads GameState. Nothing here can change a record.

const PORTRAIT_SIZE := Vector2(144.0, 81.0)
const SILHOUETTE_SHADER := preload("res://shaders/ui_silhouette.gdshader")

static var _silhouette_mat: ShaderMaterial


static func _shared_silhouette_mat() -> ShaderMaterial:
	if _silhouette_mat == null:
		_silhouette_mat = ShaderMaterial.new()
		_silhouette_mat.shader = SILHOUETTE_SHADER
	return _silhouette_mat


func build() -> void:
	set_heading(TextDb.t(&"market.book.title"))


func refresh() -> void:
	clear_children(body)
	if not is_unlocked():
		body.add_child(make_label(TextDb.t(&"market.book.locked"), UiTokens.TYPE_SMALL))
		return
	body.add_child(_make_summary_card())
	body.add_child(make_rule())
	# One page per spot, in the order they open (revision 6.7). A spot that
	# has not opened keeps its page closed, names and all.
	for location_id: StringName in ContentIds.LOCATION_IDS:
		var open := GameState.is_location_unlocked(location_id)
		var spot_row := HBoxContainer.new()
		spot_row.name = "SpotRow_%s" % location_id
		spot_row.add_theme_constant_override(&"separation", UiTokens.SPACE_8)
		var heading_text := TextDb.t(&"travel.locked_name")
		if open:
			var count := PostgameSystem.get_spot_discovered_count(location_id)
			var total := ContentIds.fish_of_location(location_id).size()
			heading_text = "%s (%d/%d)" % [TextDb.t(StringName("location.%s.name" % location_id)).to_upper(), count, total]
		var heading := make_label(heading_text, UiTokens.TYPE_SECTION)
		heading.name = "Spot_%s" % location_id
		heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		spot_row.add_child(heading)
		if open and PostgameSystem.is_spot_mastered(location_id):
			spot_row.add_child(_make_pill_tag("SpotMasterTag", TextDb.t(&"market.book.spot_master"), UiTokens.GRASS_500, UiTokens.CREAM_50))
		body.add_child(spot_row)
		if not open:
			body.add_child(make_label(TextDb.t(&"market.book.spot_locked"), UiTokens.TYPE_SMALL))
			body.add_child(make_rule())
			continue
		for fish_id: StringName in ContentIds.fish_of_location(location_id):
			body.add_child(_make_entry(fish_id))
			body.add_child(make_rule())


func _make_summary_card() -> PanelContainer:
	var summary := PostgameSystem.get_fish_book_summary()
	var card := PanelContainer.new()
	card.name = "FishBookSummary"
	var box := UiSkin.card(UiTokens.CREAM_100, 16, UiTokens.SPACE_12, 2)
	box.border_width_bottom = 5
	box.content_margin_bottom = UiTokens.SPACE_12 + 3.0
	box.shadow_size = 1
	box.shadow_offset = Vector2(2.0, 3.0)
	card.add_theme_stylebox_override(&"panel", box)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override(&"separation", 4)
	card.add_child(stack)

	var stats_label := make_label(TextDb.tf(&"market.book.summary", {
		"discovered": int(summary["discovered"]),
		"total": int(summary["total_fish"]),
		"legends": int(summary["legends"]),
		"total_legends": int(summary["total_legends"]),
		"crowns": int(summary["crowns"]),
	}), UiTokens.TYPE_SMALL)
	stats_label.add_theme_font_override(&"font", UiSkin.bold_font())
	stack.add_child(stats_label)

	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = float(maxi(int(summary["total_fish"]), 1))
	bar.value = float(int(summary["discovered"]))
	bar.show_percentage = false
	bar.custom_minimum_size.y = 12.0
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(bar)

	var note := make_label(TextDb.tf(&"market.book.mastery_note", {
		"mastered": int(summary["mastered_spots"]),
		"total_spots": int(summary["total_spots"]),
	}), UiTokens.TYPE_SMALL)
	stack.add_child(note)
	return card


func _make_pill_tag(node_name: String, label_text: String, bg: Color, text_color: Color, icon_id: StringName = &"") -> PanelContainer:
	var tag := PanelContainer.new()
	tag.name = node_name
	tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tag.add_theme_stylebox_override(&"panel", UiSkin.pill(bg, 2, 12, Vector2(8.0, 1.0), 2))
	var inner := HBoxContainer.new()
	inner.add_theme_constant_override(&"separation", 4)
	tag.add_child(inner)
	if icon_id != &"":
		var icon := UiIcon.new()
		icon.icon_id = icon_id
		icon.icon_size = 14.0
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		inner.add_child(icon)
	var tag_label := Label.new()
	tag_label.text = label_text
	tag_label.theme_type_variation = UiTokens.TYPE_SMALL
	tag_label.add_theme_font_override(&"font", UiSkin.bold_font())
	tag_label.add_theme_color_override(&"font_color", text_color)
	inner.add_child(tag_label)
	return tag


static func is_unlocked() -> bool:
	return bool(GameState.get_story_value(&"fish_book_unlocked"))


func _make_entry(fish_id: StringName) -> HBoxContainer:
	var fish := GameData.get_fish(fish_id)
	var entry := GameState.get_fish_book_entry(fish_id)
	var discovered := bool(entry.get("discovered", false))

	var row := HBoxContainer.new()
	row.name = "Entry_%s" % fish_id
	row.add_theme_constant_override(&"separation", UiTokens.SPACE_12)

	var portrait := TextureRect.new()
	portrait.name = "Portrait"
	portrait.texture = fish.portrait_texture
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.custom_minimum_size = PORTRAIT_SIZE
	portrait.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not discovered:
		portrait.material = _shared_silhouette_mat()
	row.add_child(portrait)

	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override(&"separation", 2)
	row.add_child(column)

	var name_label := make_label(fish.get_display_name().to_upper() if discovered else TextDb.t(&"market.book.unknown"))
	name_label.name = "Name"
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.add_theme_font_size_override(&"font_size", UiTokens.FONT_BUTTON)
	column.add_child(name_label)

	var has_crown := discovered and PostgameSystem.has_gold_crown(fish_id)
	if discovered and (fish.is_legend() or has_crown):
		var tags := HFlowContainer.new()
		tags.name = "TagRow"
		tags.add_theme_constant_override(&"h_separation", 6)
		tags.add_theme_constant_override(&"v_separation", 4)
		if fish.is_legend():
			tags.add_child(_make_pill_tag("LegendTag", TextDb.t(&"market.book.legend"), UiTokens.SUN_500, UiTokens.INK_900))
		if has_crown:
			tags.add_child(_make_pill_tag("CrownTag", TextDb.t(&"market.book.crown"), UiTokens.SUN_500.lerp(UiTokens.TERRACOTTA_500, 0.22), UiTokens.INK_900, IconPainter.SPARKLE))
		column.add_child(tags)

	if discovered:
		column.add_child(make_label(fish.get_species_label(), UiTokens.TYPE_SMALL))
		var description := make_label(TextDb.t(StringName("fish.%s.description" % fish_id)))
		description.add_theme_font_size_override(&"font_size", UiTokens.FONT_SMALL)
		column.add_child(description)
	else:
		column.add_child(make_label(TextDb.t(&"market.book.undiscovered"), UiTokens.TYPE_SMALL))

	if int(entry.get("encounters", 0)) > 0:
		column.add_child(make_label(TextDb.tf(&"market.book.stats", {
			"weight": Money.decimal(float(entry.get("best_weight_kg", 0.0))),
			"encounters": int(entry.get("encounters", 0)),
			"wins": int(entry.get("wins", 0)),
			"losses": int(entry.get("losses", 0)),
		}), UiTokens.TYPE_SMALL))
	if discovered:
		var favourite := str(entry.get("favourite_duel", ""))
		if favourite == "":
			column.add_child(make_label(TextDb.t(&"market.book.favourite_none"), UiTokens.TYPE_SMALL))
		else:
			column.add_child(make_label(TextDb.tf(&"market.book.favourite", {
				"duel": TextDb.t(StringName("duel.%s" % favourite))}), UiTokens.TYPE_SMALL))
	return row
