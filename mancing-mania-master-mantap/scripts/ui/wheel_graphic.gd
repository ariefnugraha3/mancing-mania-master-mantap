class_name WheelGraphic
extends Control
## The painted Wheel of Fate (GDD 38, 167.9): eight segments, two per duel,
## each with its name and its own pattern, in the UI palette. It is a painted
## wooden wheel, not a casino one: a cream rim with wooden pegs, no lights,
## no coin shower.

const DUEL_COLORS: Dictionary = {
	&"boxing": UiTokens.TERRACOTTA_500, &"arm_wrestle": UiTokens.GRASS_500,
	&"dance": UiTokens.SUN_500, &"suwit": UiTokens.LAKE_500,
	&"silat": UiTokens.RED_500, &"tambang": UiTokens.BLUE_400,
	&"gasing": DioramaStyle.CRUST, &"pinang": DioramaStyle.PINE,
}
## Each duel's icon on its segments (revision 6.12).
const DUEL_ICONS: Dictionary = {
	&"boxing": IconPainter.GLOVE, &"arm_wrestle": IconPainter.DUEL_ARM,
	&"dance": IconPainter.MUSIC, &"suwit": IconPainter.SCISSORS,
	&"silat": IconPainter.DUEL_KERIS, &"tambang": IconPainter.DUEL_ROPE,
	&"gasing": IconPainter.DUEL_TOP, &"pinang": IconPainter.DUEL_POLE,
}
## Width of the cream rim around the segments.
const RIM := 14.0

## Rotation in turns; segment `i` is under the top pointer at i / 8.
var turns: float = 0.0:
	set(value):
		if is_equal_approx(turns, value):
			return
		turns = value
		_sync_disc_rotation()
var highlight: int = -1:
	set(value):
		if highlight == value:
			return
		highlight = value
		if _disc != null:
			_disc.queue_redraw()
## The segments to paint, clockwise from the top (the spot's wheel).
var segments: Array[StringName] = WheelController.SEGMENTS:
	set(value):
		segments = value
		if _disc != null:
			_disc.queue_redraw()

## Rotating wheel face drawn once per resize/highlight and rotated on GPU
## instead of re-tessellating 8 slices, icons, and labels every frame.
var _disc: Control
var _hub: Control


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_disc = Control.new()
	_disc.name = "WheelDisc"
	_disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_disc.set_anchors_preset(Control.PRESET_FULL_RECT)
	_disc.draw.connect(_draw_disc)
	add_child(_disc)

	_hub = Control.new()
	_hub.name = "WheelHub"
	_hub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hub.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hub.draw.connect(_draw_hub)
	add_child(_hub)

	resized.connect(_on_resized)
	_on_resized()


func _on_resized() -> void:
	if _disc != null:
		_disc.pivot_offset = size * 0.5
		_disc.rotation = -turns * TAU
		_disc.queue_redraw()
	if _hub != null:
		_hub.queue_redraw()
	queue_redraw()


func _sync_disc_rotation() -> void:
	if _disc == null:
		return
	_disc.pivot_offset = size * 0.5
	_disc.rotation = -turns * TAU


func _draw() -> void:
	var centre := size * 0.5
	var radius := minf(size.x, size.y) * 0.5 - RIM - 4.0
	if radius <= 4.0:
		return
	# Stationary shadow and painted wooden rim.
	draw_circle(centre + Vector2(0.0, radius * 0.045), radius + RIM + 4.0, Color(UiTokens.INK_900, 0.28))
	draw_circle(centre, radius + RIM + 3.0, UiTokens.INK_900)
	draw_circle(centre, radius + RIM, UiTokens.CREAM_100)
	draw_arc(centre, radius + RIM * 0.5, 0.0, TAU, 48, UiTokens.EDGE_CREAM, 2.0, true)
	draw_circle(centre, radius + 2.0, UiTokens.INK_900)


func _draw_disc() -> void:
	var centre := _disc.size * 0.5
	var radius := minf(_disc.size.x, _disc.size.y) * 0.5 - RIM - 4.0
	if radius <= 4.0:
		return
	var count := segments.size()
	if count <= 0:
		return
	var step := TAU / float(count)
	var font := UiSkin.bold_font()
	var text_radius := radius * 0.73
	var room := 2.0 * text_radius * sin(step * 0.5) * 0.86
	var base_font_size := int(radius * 0.085)
	for index: int in count:
		var duel: StringName = segments[index]
		# Segment i is centred at i / 8 of a turn clockwise from the top.
		var middle := (float(index) / float(count)) * TAU - PI * 0.5
		var points := PackedVector2Array([centre])
		var band := PackedVector2Array()
		for arc: int in 13:
			var angle := middle - step * 0.5 + step * float(arc) / 12.0
			var dir := Vector2(cos(angle), sin(angle))
			points.append(centre + dir * radius)
			band.append(centre + dir * (radius - 7.0))
		var color: Color = DUEL_COLORS[duel]
		if index == highlight:
			color = color.lightened(0.3)
		_disc.draw_colored_polygon(points, color)
		# A lighter band along the outer edge, like paint catching the light.
		_disc.draw_polyline(band, color.lightened(0.22), 8.0, true)
		var border := points
		border.append(centre)
		_disc.draw_polyline(border, UiTokens.INK_900, 3.0, true)
		if index == highlight:
			_disc.draw_polyline(border, UiTokens.CREAM_50, 6.0, true)
		# The duel's own icon (revision 6.12), turned with its segment like
		# the name, so segments differ by more than colour.
		var mark := centre + Vector2(cos(middle), sin(middle)) * radius * 0.42
		var icon_size := radius * 0.26
		_disc.draw_set_transform(mark, middle + PI * 0.5, Vector2.ONE)
		IconPainter.paint(_disc.get_canvas_item(), DUEL_ICONS.get(duel, IconPainter.SPARKLE), Rect2(Vector2(-icon_size, -icon_size) * 0.5, Vector2(icon_size, icon_size)))
		_disc.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		var label := TextDb.t(StringName("duel.%s.upper" % duel))
		var font_size := base_font_size
		var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		if width > room and width > 0.0:
			font_size = int(floor(float(font_size) * room / width))
			width = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		if font_size < 6:
			continue
		var text_at := centre + Vector2(cos(middle), sin(middle)) * text_radius
		_disc.draw_set_transform(text_at, middle + PI * 0.5, Vector2.ONE)
		_disc.draw_string_outline(font, Vector2(-width * 0.5, font_size * 0.35), label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 5, UiTokens.INK_900)
		_disc.draw_string(font, Vector2(-width * 0.5, font_size * 0.35), label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, UiTokens.CREAM_50)
		_disc.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Wooden pegs on the rim between segments (rotate with the wheel).
	for index: int in count:
		var boundary := (float(index) / float(count)) * TAU - PI * 0.5 + step * 0.5
		var peg := centre + Vector2(cos(boundary), sin(boundary)) * (radius + RIM * 0.5)
		_disc.draw_circle(peg, RIM * 0.55, UiTokens.INK_900)
		_disc.draw_circle(peg, RIM * 0.38, UiTokens.SUN_500)


func _draw_hub() -> void:
	var centre := _hub.size * 0.5
	var radius := minf(_hub.size.x, _hub.size.y) * 0.5 - RIM - 4.0
	if radius <= 4.0:
		return
	# Stationary hub so the top-left specular shine stays fixed while spinning.
	_hub.draw_circle(centre, radius * 0.16, UiTokens.INK_900)
	_hub.draw_circle(centre, radius * 0.135, UiTokens.CREAM_100)
	_hub.draw_circle(centre, radius * 0.07, UiTokens.SUN_500)
	_hub.draw_arc(centre, radius * 0.07, 0.0, TAU, 24, UiSkin.edge_of(UiTokens.SUN_500), 2.5, true)
	_hub.draw_circle(centre + Vector2(-radius * 0.022, -radius * 0.022), radius * 0.018, UiTokens.CREAM_50)
