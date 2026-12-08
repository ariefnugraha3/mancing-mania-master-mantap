@tool
extends RefCounted
## Generates the UI art from code (GDD 184.11): the project Theme built from
## StyleBoxFlat and the design tokens, and the application icon drawn from
## polygons and circles. Nothing here reads an external image; the Theme's
## fonts point at the two licensed font files (GDD 184.12, revision 6.3).

const GeneratorIo := preload("res://tools/generators/generator_io.gd")

const GENERATOR_ID := "ui_art_builder"
const GENERATOR_VERSION := 6

const THEME_PATH := "res://generated/ui/ui_theme.tres"
const ICON_PATH := "res://generated/ui/app_icon.png"
const ICON_FOREGROUND_PATH := "res://generated/ui/app_icon_foreground.png"
const ICON_BACKGROUND_PATH := "res://generated/ui/app_icon_background.png"
const ICON_SIZE := 512
const ADAPTIVE_SIZE := 432
const ADAPTIVE_SAFE_EMBLEM := 290
const ICON_SUPERSAMPLE := 2
const GRABBER_SIZE := 34


## Builds every UI asset and records it in `manifest`. Returns error messages.
func build(manifest: RefCounted) -> PackedStringArray:
	var errors := PackedStringArray()

	var theme := build_theme()
	var theme_error := GeneratorIo.save_text_resource(theme, THEME_PATH)
	if theme_error != OK:
		errors.append("ui_theme: could not save (%s)" % error_string(theme_error))
	else:
		manifest.register("ui_theme", GENERATOR_ID, GENERATOR_VERSION, 0, THEME_PATH)

	var icon := build_app_icon()
	var icon_error := icon.save_png(ICON_PATH)
	if icon_error != OK:
		errors.append("ui_app_icon: could not save (%s)" % error_string(icon_error))
	else:
		manifest.register("ui_app_icon", GENERATOR_ID, GENERATOR_VERSION, 0, ICON_PATH)

	var fg := build_adaptive_foreground(icon)
	var fg_error := fg.save_png(ICON_FOREGROUND_PATH)
	if fg_error != OK:
		errors.append("ui_app_icon_foreground: could not save (%s)" % error_string(fg_error))
	else:
		manifest.register("ui_app_icon_foreground", GENERATOR_ID, GENERATOR_VERSION, 0, ICON_FOREGROUND_PATH)

	var bg := build_adaptive_background()
	var bg_error := bg.save_png(ICON_BACKGROUND_PATH)
	if bg_error != OK:
		errors.append("ui_app_icon_background: could not save (%s)" % error_string(bg_error))
	else:
		manifest.register("ui_app_icon_background", GENERATOR_ID, GENERATOR_VERSION, 0, ICON_BACKGROUND_PATH)
	return errors


# --- Theme ------------------------------------------------------------------

func build_theme() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = UiTokens.FONT_BODY

	var regular := UiSkin.make_body_font(UiTokens.FONT_WEIGHT_REGULAR)
	_set_id(regular, "font_regular")
	theme.default_font = regular
	var bold := UiSkin.make_body_font(UiTokens.FONT_WEIGHT_BOLD)
	_set_id(bold, "font_bold")
	var heavy := UiSkin.make_display_font(bold)
	_set_id(heavy, "font_heavy")

	_style_labels(theme, bold, heavy)
	_style_buttons(theme, bold)
	_style_panels(theme, bold)
	_style_progress_bar(theme, bold)
	_style_slider(theme)
	_style_tabs(theme, bold)
	_style_scrollbars(theme)
	_style_misc(theme)
	return theme


func _style_labels(theme: Theme, bold: FontVariation, heavy: FontVariation) -> void:
	theme.set_color(&"font_color", &"Label", UiTokens.INK_900)
	theme.set_constant(&"line_spacing", &"Label", 6)

	_label_variation(theme, UiTokens.TYPE_TITLE, UiTokens.FONT_HERO, UiTokens.INK_900, heavy)
	_label_variation(theme, UiTokens.TYPE_SCREEN_TITLE, UiTokens.FONT_SCREEN_TITLE, UiTokens.INK_900, heavy)
	_label_variation(theme, UiTokens.TYPE_HEADER, UiTokens.FONT_HEADER, UiTokens.INK_900, bold)
	_label_variation(theme, UiTokens.TYPE_SMALL, UiTokens.FONT_SMALL, UiTokens.INK_700, null)

	# Ribbon title on top of a card: bright milk-white Chewy letters with crisp ink outline.
	_label_variation(theme, UiTokens.TYPE_RIBBON_LABEL, UiTokens.FONT_HEADER, UiTokens.CREAM_50, heavy)
	theme.set_color(&"font_outline_color", UiTokens.TYPE_RIBBON_LABEL, UiTokens.INK_900)
	theme.set_constant(&"outline_size", UiTokens.TYPE_RIBBON_LABEL, 6)

	# The speaker's name tag on comic speech cards: punchy Mango Gold sticker with crisp dark ink text.
	_label_variation(theme, UiTokens.TYPE_NAME_TAG, UiTokens.FONT_BODY, UiTokens.INK_900, bold)
	var tag := UiSkin.pill(UiTokens.SUN_500, 2, 14, Vector2(UiTokens.SPACE_16, 3.0), 3)
	_set_id(tag, "name_tag")
	theme.set_stylebox(&"normal", UiTokens.TYPE_NAME_TAG, tag)

	# Section headers inside cards: clean mango-tinted comic label pill.
	_label_variation(theme, UiTokens.TYPE_SECTION, UiTokens.FONT_SMALL, UiTokens.INK_900, bold)
	var section := UiSkin.pill(UiTokens.SUN_500.lerp(UiTokens.CREAM_50, 0.62), 2, 12, Vector2(UiTokens.SPACE_12, 3.0), 2)
	section.shadow_size = 0
	_set_id(section, "section_tag")
	theme.set_stylebox(&"normal", UiTokens.TYPE_SECTION, section)


func _label_variation(theme: Theme, type_name: StringName, font_size: int, color: Color, font: Font) -> void:
	theme.set_type_variation(type_name, &"Label")
	theme.set_font_size(&"font_size", type_name, font_size)
	theme.set_color(&"font_color", type_name, color)
	if font != null:
		theme.set_font(&"font", type_name, font)


func _style_buttons(theme: Theme, bold: FontVariation) -> void:
	_button_family(theme, &"Button", "button", UiTokens.CREAM_50, UiTokens.INK_900, bold)

	theme.set_type_variation(UiTokens.TYPE_CTA_BUTTON, &"Button")
	_button_family(theme, UiTokens.TYPE_CTA_BUTTON, "cta", UiTokens.TERRACOTTA_500, UiTokens.CREAM_50, bold)

	theme.set_type_variation(UiTokens.TYPE_DANGER_BUTTON, &"Button")
	_button_family(theme, UiTokens.TYPE_DANGER_BUTTON, "danger", UiTokens.RED_500, UiTokens.CREAM_50, bold)

	theme.set_type_variation(UiTokens.TYPE_ACCENT_BUTTON, &"Button")
	_button_family(theme, UiTokens.TYPE_ACCENT_BUTTON, "accent", UiTokens.LAKE_500, UiTokens.CREAM_50, bold)

	# A round cream button for icons only (Pause).
	theme.set_type_variation(UiTokens.TYPE_ROUND_BUTTON, &"Button")
	_button_family(theme, UiTokens.TYPE_ROUND_BUTTON, "round", UiTokens.CREAM_50, UiTokens.INK_900, bold, 30, Vector2(12.0, 8.0))


## One button look in all five interaction states (GDD 167.5): a face, a rim,
## a darker lip that the face sinks into when pressed, and a gold focus ring.
func _button_family(theme: Theme, type_name: StringName, id_prefix: String, fill: Color, text: Color, font: Font,
		radius: int = UiTokens.RADIUS_BUTTON, padding: Vector2 = Vector2(UiTokens.SPACE_24, 9.0)) -> void:
	for state: String in [UiSkin.STATE_NORMAL, UiSkin.STATE_HOVER, UiSkin.STATE_PRESSED, UiSkin.STATE_DISABLED]:
		var box := UiSkin.button_box(fill, state, radius, UiTokens.LIP, padding)
		_set_id(box, "%s_%s" % [id_prefix, state])
		theme.set_stylebox(StringName(state), type_name, box)
		if state == UiSkin.STATE_PRESSED:
			# Hover while held looks like pressed.
			theme.set_stylebox(&"hover_pressed", type_name, box)
	var focus := UiSkin.focus_box(radius)
	_set_id(focus, "%s_focus" % id_prefix)
	theme.set_stylebox(&"focus", type_name, focus)

	theme.set_font(&"font", type_name, font)
	theme.set_font_size(&"font_size", type_name, UiTokens.FONT_BUTTON)
	var light_text := text.get_luminance() > 0.6
	for color_name: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_focus_color", &"font_hover_pressed_color"]:
		theme.set_color(color_name, type_name, text)
	# Sticker icons keep their own colours (IconPainter, revision 6.4): white
	# leaves them as drawn, and a faded white draws the muted disabled look.
	for color_name: StringName in [&"icon_normal_color", &"icon_hover_color", &"icon_pressed_color", &"icon_focus_color", &"icon_hover_pressed_color"]:
		theme.set_color(color_name, type_name, Color.WHITE)
	theme.set_color(&"font_disabled_color", type_name, Color(UiTokens.INK_700, 0.55))
	theme.set_color(&"icon_disabled_color", type_name, Color(1.0, 1.0, 1.0, 0.45))
	# White letters on a vivid comic button get a crisp espresso ink outline.
	theme.set_color(&"font_outline_color", type_name, UiTokens.INK_900 if light_text else Color(0, 0, 0, 0))
	theme.set_constant(&"outline_size", type_name, 5 if light_text else 0)
	theme.set_constant(&"h_separation", type_name, UiTokens.SPACE_12)
	theme.set_constant(&"icon_max_width", type_name, 28)


func _style_panels(theme: Theme, bold: FontVariation) -> void:
	var panel := UiSkin.card()
	_set_id(panel, "panel")
	theme.set_stylebox(&"panel", &"PanelContainer", panel)
	theme.set_stylebox(&"panel", &"Panel", panel)

	# A smaller card inside a card (price cards, list rows).
	theme.set_type_variation(UiTokens.TYPE_CARD_PANEL, &"PanelContainer")
	var inner := UiSkin.card(UiTokens.CREAM_100, 18, UiTokens.SPACE_12, 2)
	inner.border_width_bottom = 4
	inner.content_margin_bottom = UiTokens.SPACE_12 + 2.0
	inner.shadow_size = 1
	inner.shadow_offset = Vector2(2.0, 2.5)
	_set_id(inner, "card_panel")
	theme.set_stylebox(&"panel", UiTokens.TYPE_CARD_PANEL, inner)

	theme.set_type_variation(UiTokens.TYPE_WELL_PANEL, &"PanelContainer")
	var well := UiSkin.well(Color(UiTokens.PAPER_200, 0.7))
	_set_id(well, "well_panel")
	theme.set_stylebox(&"panel", UiTokens.TYPE_WELL_PANEL, well)

	theme.set_type_variation(UiTokens.TYPE_RIBBON_PANEL, &"PanelContainer")
	var ribbon := UiSkin.ribbon()
	_set_id(ribbon, "ribbon_panel")
	theme.set_stylebox(&"panel", UiTokens.TYPE_RIBBON_PANEL, ribbon)

	theme.set_constant(&"separation", &"VBoxContainer", UiTokens.SPACE_12)
	theme.set_constant(&"separation", &"HBoxContainer", UiTokens.SPACE_12)
	theme.set_constant(&"h_separation", &"GridContainer", UiTokens.SPACE_16)
	theme.set_constant(&"v_separation", &"GridContainer", UiTokens.SPACE_12)

	var tooltip := UiSkin.pill(UiTokens.INK_900, 0, 12, Vector2(UiTokens.SPACE_12, UiTokens.SPACE_8))
	_set_id(tooltip, "tooltip")
	theme.set_stylebox(&"panel", &"TooltipPanel", tooltip)
	theme.set_color(&"font_color", &"TooltipLabel", UiTokens.CREAM_50)
	theme.set_font(&"font", &"TooltipLabel", bold)


func _style_progress_bar(theme: Theme, bold: FontVariation) -> void:
	var background := UiSkin.bar_background()
	_set_id(background, "progress_background")
	var fill := UiSkin.bar_fill(UiTokens.LAKE_500)
	_set_id(fill, "progress_fill")
	theme.set_stylebox(&"background", &"ProgressBar", background)
	theme.set_stylebox(&"fill", &"ProgressBar", fill)
	theme.set_color(&"font_color", &"ProgressBar", UiTokens.INK_900)
	theme.set_color(&"font_outline_color", &"ProgressBar", UiTokens.CREAM_50)
	theme.set_constant(&"outline_size", &"ProgressBar", 4)
	theme.set_font(&"font", &"ProgressBar", bold)
	theme.set_font_size(&"font_size", &"ProgressBar", UiTokens.FONT_SMALL)


func _style_slider(theme: Theme) -> void:
	var track := UiSkin.well(UiTokens.PAPER_200, 10, 0.0)
	_set_id(track, "slider_track")
	track.content_margin_top = 7.0
	track.content_margin_bottom = 7.0

	var filled := UiSkin.bar_fill(UiTokens.LAKE_500)
	_set_id(filled, "slider_filled")
	filled.border_width_bottom = 2
	filled.set_corner_radius_all(10)

	theme.set_stylebox(&"slider", &"HSlider", track)
	theme.set_stylebox(&"grabber_area", &"HSlider", filled)
	theme.set_stylebox(&"grabber_area_highlight", &"HSlider", filled)

	theme.set_icon(&"grabber", &"HSlider", _grabber_texture("slider_grabber", UiTokens.TERRACOTTA_500))
	theme.set_icon(&"grabber_highlight", &"HSlider", _grabber_texture("slider_grabber_highlight", UiTokens.SUN_500))
	theme.set_icon(&"grabber_disabled", &"HSlider", _grabber_texture("slider_grabber_disabled", UiTokens.PAPER_200))


## A round slider knob described purely by numbers: a radial gradient with a
## cream centre dot, the knob colour, a darker rim and a transparent outside.
## A parametric texture keeps the saved theme small and byte-identical between
## runs, which embedded pixel data would not.
func _grabber_texture(id: String, fill: Color) -> GradientTexture2D:
	var rim := UiSkin.edge_of(fill)
	var gradient := Gradient.new()
	_set_id(gradient, "%s_gradient" % id)
	gradient.offsets = PackedFloat32Array([0.0, 0.26, 0.32, 0.7, 0.76, 0.9, 0.97])
	gradient.colors = PackedColorArray([UiTokens.CREAM_50, UiTokens.CREAM_50, fill, fill, rim, rim, Color(rim, 0.0)])

	var texture := GradientTexture2D.new()
	_set_id(texture, id)
	texture.gradient = gradient
	texture.width = GRABBER_SIZE
	texture.height = GRABBER_SIZE
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	return texture


func _style_tabs(theme: Theme, bold: FontVariation) -> void:
	var selected := UiSkin.tab(true, false, UiTokens.CREAM_50)
	_set_id(selected, "tab_selected")
	var unselected := UiSkin.tab(false, false)
	_set_id(unselected, "tab_unselected")
	var hovered := UiSkin.tab(false, true)
	_set_id(hovered, "tab_hovered")
	var focus := UiSkin.focus_box(16)
	_set_id(focus, "tab_focus")

	for type_name: StringName in [&"TabBar", &"TabContainer"]:
		theme.set_stylebox(&"tab_selected", type_name, selected)
		theme.set_stylebox(&"tab_unselected", type_name, unselected)
		theme.set_stylebox(&"tab_hovered", type_name, hovered)
		theme.set_stylebox(&"tab_focus", type_name, focus)
		theme.set_color(&"font_selected_color", type_name, UiTokens.INK_900)
		theme.set_color(&"font_unselected_color", type_name, UiTokens.INK_700)
		theme.set_color(&"font_hovered_color", type_name, UiTokens.INK_900)
		theme.set_font(&"font", type_name, bold)
		theme.set_font_size(&"font_size", type_name, UiTokens.FONT_SMALL)
		theme.set_constant(&"h_separation", type_name, UiTokens.SPACE_4)

	var body := UiSkin.well(UiTokens.CREAM_100, 18, float(UiTokens.SPACE_16))
	_set_id(body, "tab_panel")
	body.border_color = UiTokens.EDGE_PAPER
	body.set_border_width_all(2)
	body.border_width_top = 3
	body.shadow_size = 0
	theme.set_stylebox(&"panel", &"TabContainer", body)


## Soft rounded scroll bars in the paper colours instead of the engine grey.
func _style_scrollbars(theme: Theme) -> void:
	for type_name: StringName in [&"VScrollBar", &"HScrollBar"]:
		var vertical := type_name == &"VScrollBar"
		var track := StyleBoxFlat.new()
		_set_id(track, "%s_track" % type_name)
		track.bg_color = Color(UiTokens.PAPER_200, 0.7)
		track.set_corner_radius_all(8)
		if vertical:
			track.content_margin_left = 6.0
			track.content_margin_right = 6.0
		else:
			track.content_margin_top = 6.0
			track.content_margin_bottom = 6.0
		theme.set_stylebox(&"scroll", type_name, track)
		theme.set_stylebox(&"scroll_focus", type_name, track)
		for item: Array in [[&"grabber", UiTokens.EDGE_PAPER], [&"grabber_highlight", UiTokens.INK_700], [&"grabber_pressed", UiTokens.INK_900]]:
			var grab := StyleBoxFlat.new()
			_set_id(grab, "%s_%s" % [type_name, item[0]])
			grab.bg_color = item[1]
			grab.set_corner_radius_all(8)
			grab.anti_aliasing = true
			theme.set_stylebox(item[0], type_name, grab)


func _style_misc(theme: Theme) -> void:
	var separator := StyleBoxLine.new()
	_set_id(separator, "separator")
	separator.color = Color(UiTokens.INK_900, 0.14)
	separator.thickness = 2
	theme.set_stylebox(&"separator", &"HSeparator", separator)
	theme.set_constant(&"separation", &"HSeparator", UiTokens.SPACE_12)


## Fixed sub-resource IDs keep the saved .tres identical between runs.
func _set_id(resource: Resource, id: String) -> void:
	resource.resource_scene_unique_id = id


# --- Application icon -------------------------------------------------------

## Vintage Catch and Brawl emblem (IconPainter.EMBLEM) rasterised from vector
## commands at supersampled resolution and Lanczos-downscaled to 512x512.
func build_app_icon() -> Image:
	var canvas_size := ICON_SIZE * ICON_SUPERSAMPLE
	var image := Image.create(canvas_size, canvas_size, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.0, 0.0, 0.0, 0.0))
	# EMBLEM's 1.5-unit outline on radius 10.6 spans [-0.1..24.1] on the 24-unit grid.
	var grid_span := 24.7
	var scale := float(canvas_size) / grid_span
	var origin := Vector2.ONE * (0.35 * scale)
	for command: Array in IconPainter.commands_for(IconPainter.EMBLEM):
		if command[0] == IconPainter.CMD_POLYGON:
			var pts := _transform_points(command[1] as PackedVector2Array, origin, scale)
			_fill_polygon_scanline(image, pts, command[2] as Color)
		else:
			var pts := _transform_points(command[1] as PackedVector2Array, origin, scale)
			var radius := maxf(float(command[3]) * 0.5, 0.14) * scale
			_fill_polyline(image, pts, radius, command[2] as Color, bool(command[4]))
	image.resize(ICON_SIZE, ICON_SIZE, Image.INTERPOLATE_LANCZOS)
	return image


## Android adaptive icon foreground layer (432x432): emblem sized cleanly
## inside the 288px circular safe aperture.
func build_adaptive_foreground(source_icon: Image = null) -> Image:
	var icon := source_icon if source_icon != null else build_app_icon()
	var inner := icon.duplicate() as Image
	inner.resize(ADAPTIVE_SAFE_EMBLEM, ADAPTIVE_SAFE_EMBLEM, Image.INTERPOLATE_LANCZOS)
	var foreground := Image.create(ADAPTIVE_SIZE, ADAPTIVE_SIZE, false, Image.FORMAT_RGBA8)
	foreground.fill(Color(0.0, 0.0, 0.0, 0.0))
	var offset := (ADAPTIVE_SIZE - ADAPTIVE_SAFE_EMBLEM) / 2
	foreground.blend_rect(inner, Rect2i(Vector2i.ZERO, inner.get_size()), Vector2i(offset, offset))
	return foreground


## Android adaptive icon background layer (432x432): warm cream card fill.
func build_adaptive_background() -> Image:
	var background := Image.create(ADAPTIVE_SIZE, ADAPTIVE_SIZE, false, Image.FORMAT_RGBA8)
	background.fill(UiTokens.CREAM_50)
	return background


func _transform_points(points: PackedVector2Array, origin: Vector2, scale: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(points.size())
	for i: int in points.size():
		out[i] = origin + points[i] * scale
	return out


func _fill_polygon_scanline(image: Image, polygon: PackedVector2Array, color: Color) -> void:
	if polygon.size() < 3 or color.a <= 0.0:
		return
	var width := image.get_width()
	var height := image.get_height()
	var min_y := polygon[0].y
	var max_y := polygon[0].y
	for point: Vector2 in polygon:
		min_y = minf(min_y, point.y)
		max_y = maxf(max_y, point.y)
	var y_start := clampi(int(floor(min_y)), 0, height - 1)
	var y_end := clampi(int(ceil(max_y)), 0, height - 1)
	var opaque := color.a >= 0.999
	var count := polygon.size()
	var xs: Array[float] = []
	for y: int in range(y_start, y_end + 1):
		var yf := float(y) + 0.5
		xs.clear()
		for i: int in count:
			var a := polygon[i]
			var b := polygon[(i + 1) % count]
			if (a.y <= yf and b.y > yf) or (b.y <= yf and a.y > yf):
				xs.append(a.x + (yf - a.y) * (b.x - a.x) / (b.y - a.y))
		xs.sort()
		var pair := 0
		while pair + 1 < xs.size():
			var x0 := clampi(int(ceil(xs[pair] - 0.5)), 0, width - 1)
			var x1 := clampi(int(floor(xs[pair + 1] - 0.5)), -1, width - 1)
			if x1 >= x0:
				if opaque:
					image.fill_rect(Rect2i(x0, y, x1 - x0 + 1, 1), color)
				else:
					for x: int in range(x0, x1 + 1):
						image.set_pixel(x, y, image.get_pixel(x, y).blend(color))
			pair += 2


func _fill_polyline(image: Image, points: PackedVector2Array, radius: float, color: Color, closed: bool) -> void:
	var count := points.size()
	if count < 2 or radius <= 0.0 or color.a <= 0.0:
		return
	var segments := count if closed else count - 1
	for i: int in segments:
		_fill_segment_capsule(image, points[i], points[(i + 1) % count], radius, color)


func _fill_segment_capsule(image: Image, a: Vector2, b: Vector2, radius: float, color: Color) -> void:
	var width := image.get_width()
	var height := image.get_height()
	var min_x := clampi(int(floor(minf(a.x, b.x) - radius)), 0, width - 1)
	var max_x := clampi(int(ceil(maxf(a.x, b.x) + radius)), 0, width - 1)
	var min_y := clampi(int(floor(minf(a.y, b.y) - radius)), 0, height - 1)
	var max_y := clampi(int(ceil(maxf(a.y, b.y) + radius)), 0, height - 1)
	var ab := b - a
	var ab_len_sq := ab.length_squared()
	var r_sq := radius * radius
	var opaque := color.a >= 0.999
	for y: int in range(min_y, max_y + 1):
		var py := float(y) + 0.5
		for x: int in range(min_x, max_x + 1):
			var ap := Vector2(float(x) + 0.5 - a.x, py - a.y)
			var t := clampf(ap.dot(ab) / ab_len_sq, 0.0, 1.0) if ab_len_sq > 0.000001 else 0.0
			var d := ap - ab * t
			if d.length_squared() <= r_sq:
				if opaque:
					image.set_pixel(x, y, color)
				else:
					image.set_pixel(x, y, image.get_pixel(x, y).blend(color))
