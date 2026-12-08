class_name HudChip
extends RefCounted
## The chips used by the in-game HUDs (GDD 93, 167.9): a cream pill with a
## round coloured badge holding an icon, and a bold value, readable over the
## 3D scene. The lake and the Market build theirs here, so cash looks the same
## wherever it is shown.

const BADGE_SIZE := 38.0
const HUD_BADGE_SIZE := 44.0
const HUD_STACK_BADGE_SIZE := 52.0
const HUD_PILL_HEIGHT := 36.0
const HUD_DEBT_HEIGHT := 24.0
const HUD_COMPACT_BADGE_SIZE := 28.0
const COMPACT_BADGE_SIZE := 28.0
const COMPACT_FONT_SIZE := 15
const DEBT_MINI_ICON_SIZE := 15.0

## Badge colour per icon: gold for money, periwinkle for the bucket, crust for
## the Market, teal for the rod. The badge shows a pastel of it.
const BADGE_COLORS: Dictionary = {
	IconPainter.CASH: UiTokens.SUN_500,
	IconPainter.BUCKET: UiTokens.BLUE_400,
	IconPainter.MARKET: UiTokens.TERRACOTTA_500,
	IconPainter.LEDGER: UiTokens.TERRACOTTA_500,
	IconPainter.ROD: UiTokens.LAKE_500,
	IconPainter.FISH: UiTokens.LAKE_500,
	IconPainter.MAP: UiTokens.LAKE_500,
	IconPainter.ARROW_UP: UiTokens.LAKE_500,
	IconPainter.ARROW_DOWN: UiTokens.LAKE_500,
}


## Background of a comic sticker HUD chip: milk-white pill with crisp ink outline.
## High Contrast HUD (GDD 189.4) makes it opaque with a heavier ink rim.
static func make_style() -> StyleBoxFlat:
	var fill := Color(UiTokens.CREAM_50, 1.0 if UiTokens.is_high_contrast() else 0.96)
	var box := UiSkin.pill(fill, 2, UiTokens.RADIUS_CHIP, Vector2(UiTokens.SPACE_8, 4.0), UiTokens.hud_border(UiTokens.BORDER_WIDTH))
	box.border_color = UiTokens.INK_900
	box.content_margin_right = UiTokens.SPACE_16
	return box


## Warning chip (overdue debt): coral-blush comic sticker with crisp ink/coral rim.
static func warning_style() -> StyleBoxFlat:
	var fill := UiTokens.RED_500.lerp(UiTokens.CREAM_50, 0.78)
	fill.a = 1.0 if UiTokens.is_high_contrast() else 0.98
	var box := UiSkin.pill(fill, 2, UiTokens.RADIUS_CHIP, Vector2(UiTokens.SPACE_8, 4.0), UiTokens.hud_border(UiTokens.BORDER_WIDTH))
	box.border_color = UiTokens.INK_900 if UiTokens.is_high_contrast() else UiTokens.RED_500.darkened(0.2)
	box.content_margin_right = UiTokens.SPACE_16
	return box


## Smaller secondary HUD chip (e.g. remaining debt): clean comic pill footprint.
static func make_compact_style(warning: bool = false) -> StyleBoxFlat:
	var fill := UiTokens.RED_500.lerp(UiTokens.CREAM_50, 0.76) if warning else UiTokens.PAPER_200.lerp(UiTokens.CREAM_50, 0.42)
	fill.a = 1.0 if UiTokens.is_high_contrast() else 0.98
	var box := UiSkin.pill(fill, 1, 16, Vector2(8.0, 2.0), UiTokens.hud_border(2))
	box.border_color = UiTokens.RED_500.darkened(0.22) if (warning and not UiTokens.is_high_contrast()) else UiTokens.INK_900
	box.content_margin_right = float(UiTokens.SPACE_12)
	return box


## Interactive capsule pill style used behind a protruding round HUD badge.
static func make_pill_style(state: String = UiSkin.STATE_NORMAL, pill_height: float = HUD_PILL_HEIGHT, left_pad: float = 12.0, right_pad: float = 12.0) -> StyleBoxFlat:
	var fill := Color(UiTokens.CREAM_50, 1.0 if UiTokens.is_high_contrast() else 0.96)
	var lip := 2
	var rim := UiTokens.hud_border(UiTokens.BORDER_WIDTH)
	var top_pad := float(rim) + 1.0
	if state == UiSkin.STATE_HOVER:
		fill = UiTokens.CREAM_50.lerp(UiTokens.SUN_500, 0.14)
		fill.a = 1.0 if UiTokens.is_high_contrast() else 0.98
	elif state == UiSkin.STATE_PRESSED:
		fill = UiTokens.CREAM_100.darkened(0.04)
		lip = 0
		top_pad += 1.5
	var radius := maxi(roundi(pill_height * 0.5), 16)
	var box := UiSkin.pill(fill, lip, radius, Vector2(left_pad, top_pad), rim)
	box.content_margin_right = right_pad
	box.content_margin_bottom = float(rim + lip) + 1.0
	if state == UiSkin.STATE_PRESSED:
		box.shadow_offset = Vector2(1.0, 1.0)
	return box


## Transparent button style so a GameButton can host its own protruding circle + pill.
static func make_empty_style() -> StyleBoxEmpty:
	return StyleBoxEmpty.new()


## Builds a protruding left circle badge over an extending pill inside a clickable
## GameButton (`BucketWidget`, `MapWidget`). Keeping both inside the button makes
## the badge and pill respond together to taps, press squash, and reel shake.
static func build_badged_button(button: GameButton, icon_id: StringName, badge_size: float = HUD_BADGE_SIZE) -> Dictionary:
	button.focus_mode = Control.FOCUS_NONE
	button.min_height = UiTokens.TOUCH_TARGET_MIN
	var empty := make_empty_style()
	for state_name: StringName in [&"normal", &"hover", &"pressed", &"disabled", &"focus"]:
		button.add_theme_stylebox_override(state_name, empty)

	var pill := PanelContainer.new()
	pill.name = "Pill"
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(pill)

	var label := Label.new()
	label.name = "ValueLabel"
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	label.add_theme_font_override(&"font", UiSkin.bold_font())
	label.add_theme_color_override(&"font_color", UiTokens.INK_900)
	pill.add_child(label)

	var badge := make_hud_badge(icon_id, badge_size)
	button.add_child(badge)

	var refs := {
		"root": button,
		"pill": pill,
		"label": label,
		"badge": badge,
		"icon": badge.get_child(0) as UiIcon,
		"pill_h": HUD_PILL_HEIGHT,
		"left_pad": 20.0,
		"right_pad": 12.0,
		"hovered": false,
		"pressed": false,
	}
	var refresh_pill := func() -> void:
		var st := UiSkin.STATE_PRESSED if bool(refs["pressed"]) else (UiSkin.STATE_HOVER if bool(refs["hovered"]) else UiSkin.STATE_NORMAL)
		pill.add_theme_stylebox_override(&"panel", make_pill_style(st, float(refs["pill_h"]), float(refs["left_pad"]), float(refs["right_pad"])))
	button.mouse_entered.connect(func() -> void:
		refs["hovered"] = true
		refresh_pill.call())
	button.mouse_exited.connect(func() -> void:
		refs["hovered"] = false
		refs["pressed"] = false
		refresh_pill.call())
	button.button_down.connect(func() -> void:
		refs["pressed"] = true
		refresh_pill.call())
	button.button_up.connect(func() -> void:
		refs["pressed"] = false
		refresh_pill.call())
	refresh_pill.call()
	return refs


## Builds a protruding left circle badge over a non-button pill (`MarketHud` CashWidget,
## `FishingHud` TideWidget) inside a PanelContainer wrapper.
static func build_badged_panel(container: PanelContainer, icon_id: StringName, badge_size: float = HUD_BADGE_SIZE) -> Dictionary:
	container.add_theme_stylebox_override(&"panel", make_empty_style())
	var body := Control.new()
	body.name = "Body"
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.set_anchors_preset(Control.PRESET_FULL_RECT)
	container.add_child(body)

	var pill := PanelContainer.new()
	pill.name = "Pill"
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(pill)

	var label := Label.new()
	label.name = "ValueLabel"
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	label.add_theme_font_override(&"font", UiSkin.bold_font())
	label.add_theme_color_override(&"font_color", UiTokens.INK_900)
	pill.add_child(label)

	var badge := make_hud_badge(icon_id, badge_size)
	body.add_child(badge)

	return {
		"root": container,
		"body": body,
		"pill": pill,
		"label": label,
		"badge": badge,
		"icon": badge.get_child(0) as UiIcon,
		"pill_h": HUD_PILL_HEIGHT,
		"left_pad": 20.0,
		"right_pad": 12.0,
	}


## Positions a badged button or panel (`refs` from `build_badged_*`) to exact
## `total_width` × `outer_height`, keeping the circle anchored left over the pill
## and fitting single-line text safely inside the pill padding.
static func layout_badged(refs: Dictionary, total_width: float, outer_height: float, badge_size: float, pill_height: float, base_font: int, min_font: int = 10, pill_top: float = -1.0, badge_top: float = -1.0) -> void:
	var root := refs["root"] as Control
	var pill := refs["pill"] as PanelContainer
	var badge := refs["badge"] as PanelContainer
	var label := refs["label"] as Label
	var icon := refs["icon"] as UiIcon

	var pill_x := roundf(badge_size * 0.44)
	var badge_y := roundf((outer_height - badge_size) * 0.5) if badge_top < 0.0 else badge_top
	var resolved_pill_y := roundf((outer_height - pill_height) * 0.5) if pill_top < 0.0 else pill_top
	var left_pad := maxf((badge_size - pill_x) + 6.0, 14.0)
	var right_pad := float(UiTokens.SPACE_12)
	refs["pill_h"] = pill_height
	refs["left_pad"] = left_pad
	refs["right_pad"] = right_pad

	badge.custom_minimum_size = Vector2(badge_size, badge_size)
	badge.size = Vector2(badge_size, badge_size)
	badge.position = Vector2(0.0, badge_y)
	var fill: Color = (BADGE_COLORS.get(icon.icon_id, UiTokens.LAKE_500) as Color).lerp(UiTokens.CREAM_50, 0.42)
	badge.add_theme_stylebox_override(&"panel", make_badge_style(fill, badge_size))
	icon.icon_size = badge_size * 0.68
	icon.custom_minimum_size = Vector2(icon.icon_size, icon.icon_size)

	var pill_w := maxf(total_width - pill_x, left_pad + right_pad + 16.0)
	var st := UiSkin.STATE_PRESSED if bool(refs.get("pressed", false)) else (UiSkin.STATE_HOVER if bool(refs.get("hovered", false)) else UiSkin.STATE_NORMAL)
	pill.add_theme_stylebox_override(&"panel", make_pill_style(st, pill_height, left_pad, right_pad))
	pill.position = Vector2(pill_x, resolved_pill_y)
	pill.size = Vector2(pill_w, pill_height)

	var text_room := maxf(pill_w - left_pad - right_pad - float(UiTokens.hud_border(UiTokens.BORDER_WIDTH) * 2), 16.0)
	fit_label_single_line(label, text_room, base_font, min_font)

	root.custom_minimum_size = Vector2(pill_x + pill_w, outer_height)


## Computes the natural width of a protruding-badge pill widget for `sample_text`.
static func measure_badged_width(sample_text: String, badge_size: float, font: Font, font_size: int, right_pad: float = float(UiTokens.SPACE_12)) -> float:
	var pill_x := roundf(badge_size * 0.44)
	var left_pad := maxf((badge_size - pill_x) + 6.0, 14.0)
	var border_w := float(UiTokens.hud_border(UiTokens.BORDER_WIDTH) * 2)
	var text_w := font.get_string_size(sample_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x if (font != null and sample_text != "") else 32.0
	return ceilf(pill_x + left_pad + text_w + right_pad + border_w + 4.0)


## Shrinks `label`'s font size down to `min_size` so single-line HUD values stay
## cleanly inside `text_room` without overflowing or pushing neighbor widgets down.
static func fit_label_single_line(label: Label, text_room: float, base_size: int, min_size: int = 10) -> int:
	var target := DisplaySettings.text_size(base_size)
	var min_scaled := maxi(min_size, roundi(float(min_size) * minf(float(GameState.get_setting(&"text_scale")), 1.25)))
	min_scaled = mini(min_scaled, target)
	var font := label.get_theme_font(&"font")
	if text_room <= 0.0 or label.text == "" or font == null:
		label.add_theme_font_size_override(&"font_size", target)
		return target
	var fitted := target
	var room := maxf(text_room - 2.0, 8.0)
	if fitted > min_scaled and font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fitted).x > room:
		var lo := min_scaled
		var hi := fitted - 1
		fitted = min_scaled
		while lo <= hi:
			var mid := (lo + hi) >> 1
			if font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, mid).x <= room:
				fitted = mid
				lo = mid + 1
			else:
				hi = mid - 1
	label.add_theme_font_size_override(&"font_size", fitted)
	return fitted


## Prominent round sticker badge style for HUD clusters (crisp espresso ink rim + light lip).
static func make_badge_style(fill: Color, diameter: float) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	var rim := UiTokens.hud_border(UiTokens.BORDER_WIDTH)
	box.bg_color = fill
	box.border_color = UiTokens.INK_900
	box.set_border_width_all(rim)
	box.border_width_bottom = rim + 1
	box.set_corner_radius_all(int(ceil(diameter * 0.5)) + 4)
	box.set_content_margin_all(0.0)
	box.content_margin_bottom = 1.0
	box.shadow_color = Color(UiTokens.INK_900, 0.20)
	box.shadow_size = 1
	box.shadow_offset = Vector2(1.0, 2.0)
	box.anti_aliasing = true
	return box


## Builds a freestanding Pop-Comic HUD circular badge overlapping pill clusters.
static func make_hud_badge(icon_id: StringName, diameter: float = HUD_BADGE_SIZE) -> PanelContainer:
	var fill: Color = (BADGE_COLORS.get(icon_id, UiTokens.LAKE_500) as Color).lerp(UiTokens.CREAM_50, 0.42)
	var badge := PanelContainer.new()
	badge.name = "Badge"
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.custom_minimum_size = Vector2(diameter, diameter)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.add_theme_stylebox_override(&"panel", make_badge_style(fill, diameter))
	var icon := UiIcon.new()
	icon.icon_id = icon_id
	icon.icon_size = diameter * 0.68
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.add_child(icon)
	return badge


## A duel timer chip; urgent time turns it gold with a heavier ink rim.
static func timer_style(urgent: bool) -> StyleBoxFlat:
	var box := make_style()
	box.content_margin_left = UiTokens.SPACE_16
	if urgent:
		box.bg_color = UiTokens.SUN_500
		box.border_color = UiTokens.INK_900
		box.set_border_width_all(4)
		box.border_width_bottom = 6
	return box


## A HUD bar (HP, stamina, strike window): a dark sunken track with a cream
## rim drawn just outside it, and a rounded coloured fill with its own darker
## lip, so the empty part still reads over the lake.
static func style_bar(bar: ProgressBar, fill: Color, radius: int = 11) -> void:
	var rim := UiTokens.hud_border(3)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(UiTokens.INK_900, 0.78 if UiTokens.is_high_contrast() else 0.6)
	back.border_color = UiTokens.CREAM_50
	back.set_border_width_all(rim)
	back.set_expand_margin_all(float(rim))
	back.set_corner_radius_all(radius + rim)
	back.shadow_color = UiTokens.SHADOW
	back.shadow_size = 4
	back.shadow_offset = Vector2(0.0, 2.0)
	back.anti_aliasing = true
	bar.add_theme_stylebox_override(&"background", back)
	var front := UiSkin.bar_fill(fill)
	front.set_corner_radius_all(radius)
	bar.add_theme_stylebox_override(&"fill", front)


## Adds a badged icon and a label, centred, to a chip or button. Returns the label.
static func add_content(parent: Control, icon_id: StringName, badge_size: float = BADGE_SIZE, font_size: int = UiTokens.FONT_BUTTON, separation: int = UiTokens.SPACE_8) -> Label:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override(&"separation", separation)
	if parent is Button:
		row.set_anchors_preset(Control.PRESET_FULL_RECT)
		row.offset_left = UiTokens.SPACE_8
		row.offset_right = -UiTokens.SPACE_16
		row.offset_bottom = -float(UiTokens.LIP)
	parent.add_child(row)
	row.add_child(make_badge(icon_id, badge_size))
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override(&"font", UiSkin.bold_font())
	label.add_theme_font_size_override(&"font_size", font_size)
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(label)
	return label


## Compact variant of add_content() paired with make_compact_style().
static func add_compact_content(parent: Control, icon_id: StringName) -> Label:
	return add_content(parent, icon_id, COMPACT_BADGE_SIZE, COMPACT_FONT_SIZE, 6)


## A badge over a short bold caption, centred in a square-ish button (the
## Market button of the thumb row). Returns the caption label.
static func add_stacked_content(parent: Control, icon_id: StringName) -> Label:
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override(&"separation", 2)
	column.set_anchors_preset(Control.PRESET_FULL_RECT)
	column.offset_bottom = -float(UiTokens.LIP)
	parent.add_child(column)
	var badge := make_badge(icon_id, 34.0)
	badge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(badge)
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_override(&"font", UiSkin.bold_font())
	label.add_theme_font_size_override(&"font_size", DisplaySettings.text_size(UiTokens.FONT_SMALL - 2))
	column.add_child(label)
	return label


## A round sticker badge with a colourful comic icon in it.
static func make_badge(icon_id: StringName, diameter: float = BADGE_SIZE) -> PanelContainer:
	var fill: Color = (BADGE_COLORS.get(icon_id, UiTokens.LAKE_500) as Color).lerp(UiTokens.CREAM_50, 0.48)
	var badge := PanelContainer.new()
	badge.name = "Badge"
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.custom_minimum_size = Vector2(diameter, diameter)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.add_theme_stylebox_override(&"panel", UiSkin.badge(fill, diameter))
	var icon := UiIcon.new()
	icon.icon_id = icon_id
	icon.icon_size = diameter * 0.74
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.add_child(icon)
	return badge


## Turns a button into the round Pause button every HUD has top right.
static func make_pause_button(button: GameButton) -> void:
	button.focus_mode = Control.FOCUS_NONE
	button.theme_type_variation = UiTokens.TYPE_ROUND_BUTTON
	button.custom_minimum_size = Vector2(UiTokens.TOUCH_TARGET_PREFERRED + 4, UiTokens.TOUCH_TARGET_PREFERRED + 4)
	button.click_sfx = &"ui_back"
	button.icon_id = IconPainter.PAUSE
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.add_theme_constant_override(&"icon_max_width", 26)
