class_name UiSkin
extends RefCounted
## The "cozy warung card" look of the UI (GDD 167, revisions 6.1 and 6.3), as
## style boxes and fonts built from UiTokens. The generated Theme and every HUD that
## styles a control in code use these, so a chip, a tab and a button always
## share the same rim, lip, corners and shadow.
##
## The shape language follows the diorama world (VISUAL_STYLE_GUIDE.md):
## rounded and soft like dough, one warm colour per surface, and a darker lip
## under anything you can press, so buttons look like small wooden price tags
## you can push in. No gloss, no gradients, no neon (GDD 185.20).

const STATE_NORMAL := "normal"
const STATE_HOVER := "hover"
const STATE_PRESSED := "pressed"
const STATE_DISABLED := "disabled"

static var _regular: FontVariation
static var _bold: FontVariation
static var _heavy: FontVariation


## The comic ink rim and lip colour of a surface: crisp deep espresso ink keeps
## every button, chip and card unified like a hand-inked sticker.
static func edge_of(fill: Color) -> Color:
	if fill.get_luminance() > 0.78:
		return UiTokens.EDGE_CREAM
	return fill.lerp(UiTokens.INK_900, 0.72)


## A pressable comic-sticker button in one interaction state: bold ink outline,
## chunky bottom lip, crisp hard-offset shadow, and clean sink-in on press.
static func button_box(fill: Color, state: String = STATE_NORMAL, radius: int = UiTokens.RADIUS_BUTTON, lip: int = UiTokens.LIP, padding: Vector2 = Vector2(UiTokens.SPACE_24, 9.0)) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	var edge := edge_of(fill)
	var face := fill
	var bottom := lip
	var sink := 0.0
	match state:
		STATE_HOVER:
			face = fill.lightened(0.10)
		STATE_PRESSED:
			face = fill.darkened(0.06)
			bottom = UiTokens.LIP_PRESSED
			sink = float(lip - UiTokens.LIP_PRESSED)
		STATE_DISABLED:
			face = fill.lerp(UiTokens.PAPER_200, 0.65)
			face.a = 0.85
			edge = UiTokens.EDGE_PAPER
			edge.a = 0.72
			bottom = UiTokens.LIP_PRESSED + 1
			sink = float(lip - bottom)
	box.bg_color = face
	box.border_color = edge
	box.set_border_width_all(UiTokens.BORDER_WIDTH)
	box.border_width_bottom = bottom
	box.set_corner_radius_all(radius)
	box.expand_margin_top = -sink
	box.content_margin_left = padding.x
	box.content_margin_right = padding.x
	box.content_margin_top = padding.y + sink
	box.content_margin_bottom = padding.y + float(bottom)
	if state != STATE_DISABLED:
		box.shadow_color = Color(UiTokens.INK_900, 0.22)
		box.shadow_size = 1
		box.shadow_offset = Vector2(1.0, 2.0) if state == STATE_PRESSED else Vector2(2.0, 4.0)
	box.anti_aliasing = true
	return box


## The keyboard/gamepad focus ring: a bright mango comic outline around the button.
static func focus_box(radius: int = UiTokens.RADIUS_BUTTON) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.draw_center = false
	box.border_color = UiTokens.FOCUS_RING
	box.set_border_width_all(4)
	box.set_corner_radius_all(radius + 5)
	box.set_expand_margin_all(5.0)
	box.anti_aliasing = true
	return box


## A clean comic card: crisp espresso ink outline, chunky bottom ink lip, and a
## snappy hard-offset comic drop shadow (no blurry mud).
static func card(fill: Color = UiTokens.CREAM_50, radius: int = UiTokens.RADIUS_PANEL, margin: float = UiTokens.SPACE_24, rim: int = 3) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = UiTokens.INK_900
	box.set_border_width_all(rim)
	box.border_width_bottom = rim + 4
	box.set_corner_radius_all(radius)
	box.set_content_margin_all(margin)
	box.content_margin_bottom = margin + 4.0
	box.shadow_color = Color(UiTokens.INK_900, 0.24)
	box.shadow_size = 1
	box.shadow_offset = Vector2(4.0, 6.0)
	box.anti_aliasing = true
	return box


## A quiet sunken well inside a card (lists, tracks): soft warm border so inner
## content stays super simple and calm.
static func well(fill: Color = UiTokens.PAPER_200, radius: int = 16, margin: float = UiTokens.SPACE_12) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = UiTokens.EDGE_PAPER
	box.set_border_width_all(2)
	box.border_width_top = 3
	box.set_corner_radius_all(radius)
	box.set_content_margin_all(margin)
	box.anti_aliasing = true
	return box


## A comic sticker pill (chips, ribbons, tags): bold ink rim, chunky lip, hard shadow.
static func pill(fill: Color, lip: int = 4, radius: int = UiTokens.RADIUS_CHIP, padding: Vector2 = Vector2(UiTokens.SPACE_16, UiTokens.SPACE_4), rim: int = UiTokens.BORDER_WIDTH) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = UiTokens.INK_900
	box.set_border_width_all(rim)
	box.border_width_bottom = rim + lip
	box.set_corner_radius_all(radius)
	box.content_margin_left = padding.x
	box.content_margin_right = padding.x
	box.content_margin_top = padding.y
	box.content_margin_bottom = padding.y + float(lip)
	box.shadow_color = Color(UiTokens.INK_900, 0.22)
	box.shadow_size = 1
	box.shadow_offset = Vector2(2.0, 3.0)
	box.anti_aliasing = true
	return box


## The playful comic title sticker that sits atop a popup card.
static func ribbon(fill: Color = UiTokens.TERRACOTTA_500) -> StyleBoxFlat:
	return pill(fill, 5, 22, Vector2(28.0, 5.0), 3)


## A round sticker badge (icon holders, pause button face).
static func badge(fill: Color, diameter: float) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = UiTokens.INK_900
	box.set_border_width_all(2)
	box.set_corner_radius_all(int(ceil(diameter * 0.5)) + 2)
	box.set_content_margin_all(0.0)
	box.anti_aliasing = true
	return box


## A comic notebook tab on top of a card. The active tab pops forward in clean
## milk-white and merges seamlessly into the page.
static func tab(active: bool, hover: bool, fill_active: Color = UiTokens.CREAM_50) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	var fill := fill_active if active else (UiTokens.PAPER_200.lightened(0.08) if hover else UiTokens.PAPER_200)
	box.bg_color = fill
	box.border_color = UiTokens.INK_900 if active else UiTokens.INK_700
	box.set_border_width_all(3 if active else 2)
	box.border_width_bottom = 0
	box.corner_radius_top_left = 18
	box.corner_radius_top_right = 18
	box.content_margin_left = UiTokens.SPACE_12
	box.content_margin_right = UiTokens.SPACE_12
	box.content_margin_top = 9.0 if active else 11.0
	box.content_margin_bottom = 11.0 if active else 8.0
	box.expand_margin_top = 4.0 if active else 0.0
	box.anti_aliasing = true
	return box


## A sleek comic pill progress track.
static func bar_background(fill: Color = UiTokens.CREAM_100) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = UiTokens.INK_900
	box.set_border_width_all(2)
	box.border_width_top = 3
	box.set_corner_radius_all(14)
	box.set_content_margin_all(0.0)
	box.anti_aliasing = true
	return box


## The vivid comic fill of a progress bar.
static func bar_fill(fill: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = UiTokens.INK_900
	box.set_border_width_all(2)
	box.border_width_bottom = 4
	box.set_corner_radius_all(14)
	box.anti_aliasing = true
	return box


## A plain rounded face with an optional rim, for widgets that draw
## themselves (position bar, telegraph bar, reel track).
static func rounded(fill: Color, radius: int, rim: int = 0, rim_color: Color = UiTokens.INK_900) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = rim_color
	box.set_border_width_all(rim)
	box.set_corner_radius_all(radius)
	box.anti_aliasing = true
	return box


## Running text: Fredoka at its regular weight. The Theme's default font.
static func regular_font() -> FontVariation:
	if _regular == null:
		_regular = make_body_font(UiTokens.FONT_WEIGHT_REGULAR)
	return _regular


## Buttons, tabs, headers, name tags and chip values: Fredoka SemiBold.
static func bold_font() -> FontVariation:
	if _bold == null:
		_bold = make_body_font(UiTokens.FONT_WEIGHT_BOLD)
	return _bold


## The logo, big titles and painted-sign text: Chewy, the comic display face.
static func heavy_font() -> FontVariation:
	if _heavy == null:
		_heavy = make_display_font(bold_font())
	return _heavy


## Fredoka at `weight` on its variable weight axis.
static func make_body_font(weight: int) -> FontVariation:
	var font := FontVariation.new()
	font.base_font = load(UiTokens.FONT_BODY_FILE) as FontFile
	font.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
	return font


## Chewy with a hair of extra letter spacing, so thick sign outlines do not
## fuse the letters. `fallback` draws any glyph Chewy does not have.
static func make_display_font(fallback: Font) -> FontVariation:
	var font := FontVariation.new()
	font.base_font = load(UiTokens.FONT_DISPLAY_FILE) as FontFile
	font.spacing_glyph = 1
	var fallbacks: Array[Font] = [fallback]
	font.fallbacks = fallbacks
	return font


## Drops the bitmap letter atlases Fredoka has drawn so far (revision 6.12).
## Chewy uses a single resolution-independent MSDF atlas that stays warm across
## scene changes so mobile CPUs never stall recomputing signed distance fields.
static func release_glyph_caches() -> int:
	var dropped := 0
	var file := load(UiTokens.FONT_BODY_FILE) as FontFile
	if file != null:
		for index: int in file.get_cache_count():
			dropped += file.get_size_cache_list(index).size()
			file.clear_size_cache(index)
	return dropped


## Bytes of the letter atlases the game's two fonts hold right now.
static func glyph_cache_bytes() -> int:
	var bytes := 0
	for path: String in [UiTokens.FONT_BODY_FILE, UiTokens.FONT_DISPLAY_FILE]:
		var file := load(path) as FontFile
		if file == null:
			continue
		for index: int in file.get_cache_count():
			for size: Vector2i in file.get_size_cache_list(index):
				for page: int in file.get_texture_count(index, size):
					var image := file.get_texture_image(index, size, page)
					if image != null:
						bytes += image.get_data_size()
	return bytes


## Big friendly text over the 3D scene: a filled face, a thick cocoa outline
## and a soft drop shadow, like painted letters on a sign.
static func sign_text(label: Label, font_size: int, fill: Color = UiTokens.CREAM_50, outline: int = 12) -> void:
	label.set_meta(&"_base_font_size", font_size)
	label.add_theme_font_override(&"font", heavy_font())
	label.add_theme_font_size_override(&"font_size", DisplaySettings.text_size(font_size))
	label.add_theme_color_override(&"font_color", fill)
	label.add_theme_color_override(&"font_outline_color", UiTokens.INK_900)
	label.add_theme_constant_override(&"outline_size", outline + (4 if UiTokens.is_high_contrast() else 0))
	label.add_theme_color_override(&"font_shadow_color", Color(UiTokens.INK_900, 0.92))
	label.add_theme_constant_override(&"shadow_offset_x", maxi(2, font_size / 18))
	label.add_theme_constant_override(&"shadow_offset_y", maxi(4, font_size / 9))
	label.add_theme_constant_override(&"shadow_outline_size", outline)


## Shrinks `label`'s font size from `base_size` (scaled by DisplaySettings)
## down to `min_size` until `label.text` fits on one line inside `max_width`,
## leaving room for thick sign outlines and any StyleBox padding.
static func fit_single_line(label: Label, max_width: float, base_size: int, min_size: int = 12) -> int:
	var target := DisplaySettings.text_size(base_size)
	var font := label.get_theme_font(&"font")
	if max_width <= 0.0 or label.text == "" or font == null:
		label.add_theme_font_size_override(&"font_size", target)
		return target
	var room := _label_text_room(label, max_width)
	var fitted := target
	if fitted > min_size and font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fitted).x > room:
		var lo := min_size
		var hi := fitted - 1
		fitted = min_size
		while lo <= hi:
			var mid := (lo + hi) >> 1
			if font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, mid).x <= room:
				fitted = mid
				lo = mid + 1
			else:
				hi = mid - 1
	label.add_theme_font_size_override(&"font_size", fitted)
	return fitted


## Shrinks a wrapping label's font size down to `min_size` until its longest
## word fits inside `max_width` and, when `max_lines > 0`, the whole text fits
## within `max_lines` lines.
static func fit_wrapped(label: Label, max_width: float, base_size: int, min_size: int = 14, max_lines: int = 0) -> int:
	var target := DisplaySettings.text_size(base_size)
	var font := label.get_theme_font(&"font")
	if max_width <= 0.0 or label.text == "" or font == null:
		label.add_theme_font_size_override(&"font_size", target)
		return target
	var room := _label_text_room(label, max_width)
	var fitted := target
	if fitted > min_size and not _wrapped_fits(font, label.text, label.horizontal_alignment, room, fitted, max_lines):
		var lo := min_size
		var hi := fitted - 1
		fitted = min_size
		while lo <= hi:
			var mid := (lo + hi) >> 1
			if _wrapped_fits(font, label.text, label.horizontal_alignment, room, mid, max_lines):
				fitted = mid
				lo = mid + 1
			else:
				hi = mid - 1
	label.add_theme_font_size_override(&"font_size", fitted)
	return fitted


static func _wrapped_fits(font: Font, text: String, alignment: HorizontalAlignment, room: float, font_size: int, max_lines: int) -> bool:
	if OverlayPanel.longest_word_width(font, font_size, text) > room:
		return false
	if max_lines <= 0:
		return true
	var line_h := maxf(font.get_height(font_size), 1.0)
	var total_h := font.get_multiline_string_size(text, alignment, room, font_size).y
	return total_h / line_h <= float(max_lines) + 0.08


## Fits a display headline onto one clean line down to `min_single_size`; if a
## very long name still cannot fit (for example at 150% text scale), wraps it
## cleanly across at most `max_lines` without breaking a word or clipping edges.
static func fit_sign_line_or_wrap(label: Label, max_width: float, base_size: int, min_single_size: int, min_wrapped_size: int = 18, max_lines: int = 2) -> int:
	var target := DisplaySettings.text_size(base_size)
	var font := label.get_theme_font(&"font")
	if max_width <= 0.0 or label.text == "" or font == null:
		label.add_theme_font_size_override(&"font_size", target)
		return target
	var room := _label_text_room(label, max_width)
	if target >= min_single_size:
		if font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, target).x <= room:
			label.add_theme_font_size_override(&"font_size", target)
			return target
		if font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, min_single_size).x <= room:
			var lo := min_single_size
			var hi := target - 1
			var fitted := min_single_size
			while lo <= hi:
				var mid := (lo + hi) >> 1
				if font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, mid).x <= room:
					fitted = mid
					lo = mid + 1
				else:
					hi = mid - 1
			label.add_theme_font_size_override(&"font_size", fitted)
			return fitted
	return fit_wrapped(label, max_width, base_size, min_wrapped_size, max_lines)


static func _label_text_room(label: Label, max_width: float) -> float:
	var outline := maxi(label.get_theme_constant(&"outline_size"), 0)
	var style := label.get_theme_stylebox(&"normal")
	var pad := style.get_minimum_size().x if style != null else 0.0
	return maxf(max_width - pad - float(outline) - 8.0, 1.0)
