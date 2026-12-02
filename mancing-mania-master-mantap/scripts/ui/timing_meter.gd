class_name TimingMeter
extends Control
## A horizontal timing bar (revision 6.7): a sliding knob over a green zone
## with a brighter centre. Used by Tug of War (the swinging marker) and by
## Spinning Tops (aim and power). The zone has thick ticks at its ends and a
## striped centre, so it reads without colour (GDD 189.5).

const BAR_HEIGHT := 30.0
const KNOB_SIZE := Vector2(18.0, 48.0)

## Knob position, 0..1 along the bar.
var value: float = 0.0:
	set(next):
		if is_equal_approx(value, next):
			return
		value = next
		if visible:
			queue_redraw()
var zone_centre: float = 0.5:
	set(next):
		if is_equal_approx(zone_centre, next):
			return
		zone_centre = next
		if visible:
			queue_redraw()
var zone_half: float = 0.1:
	set(next):
		if is_equal_approx(zone_half, next):
			return
		zone_half = next
		if visible:
			queue_redraw()
## Share of the zone's half width drawn as its centre (0 for none).
var perfect_share: float = 0.35:
	set(next):
		if is_equal_approx(perfect_share, next):
			return
		perfect_share = next
		if visible:
			queue_redraw()
## Faded zone: the press is not available right now.
var dimmed: bool = false:
	set(next):
		if dimmed == next:
			return
		dimmed = next
		if visible:
			queue_redraw()
## Optional caption above the bar.
var caption: String = "":
	set(next):
		if caption == next:
			return
		caption = next
		if _caption != null:
			_caption.text = next
			_caption.visible = next != ""

var _caption: Label
var _outer_box: StyleBoxFlat
var _cream_box: StyleBoxFlat
var _paper_box: StyleBoxFlat
var _knob_box: StyleBoxFlat


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(220.0, KNOB_SIZE.y)
	var radius := int(BAR_HEIGHT * 0.5)
	_outer_box = UiSkin.rounded(UiTokens.INK_900, radius + 6)
	_outer_box.shadow_color = UiTokens.SHADOW
	_outer_box.shadow_size = 6
	_outer_box.shadow_offset = Vector2(0.0, 3.0)
	_cream_box = UiSkin.rounded(UiTokens.CREAM_50, radius + 3)
	_paper_box = UiSkin.rounded(UiTokens.PAPER_200, radius)
	_knob_box = UiSkin.rounded(UiTokens.SUN_500, 7, 3)
	_knob_box.border_width_bottom = 5
	_knob_box.shadow_color = UiTokens.SHADOW
	_knob_box.shadow_size = 4
	_knob_box.shadow_offset = Vector2(0.0, 2.0)
	_caption = Label.new()
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_caption.offset_top = -30.0
	_caption.offset_bottom = -2.0
	UiTokens.outline_text(_caption, UiTokens.FONT_BUTTON, UiTokens.CREAM_50, 7)
	_caption.text = caption
	_caption.visible = caption != ""
	add_child(_caption)


func _draw() -> void:
	var bar := Rect2(Vector2(0.0, (size.y - BAR_HEIGHT) * 0.5), Vector2(size.x, BAR_HEIGHT))
	draw_style_box(_outer_box, bar.grow(6.0))
	draw_style_box(_cream_box, bar.grow(3.0))
	draw_style_box(_paper_box, bar)
	var alpha := 0.45 if dimmed else 1.0
	var from := clampf(zone_centre - zone_half, 0.0, 1.0)
	var to := clampf(zone_centre + zone_half, 0.0, 1.0)
	var zone := Rect2(Vector2(bar.position.x + bar.size.x * from, bar.position.y), Vector2(bar.size.x * (to - from), bar.size.y))
	draw_rect(zone, Color(UiTokens.GRASS_500, alpha))
	if perfect_share > 0.0:
		var inner_half := zone_half * perfect_share
		var inner := Rect2(Vector2(bar.position.x + bar.size.x * (zone_centre - inner_half), bar.position.y), Vector2(bar.size.x * inner_half * 2.0, bar.size.y))
		draw_rect(inner, Color(UiTokens.GRASS_500.lightened(0.35), alpha))
		var x := inner.position.x + 3.0
		while x < inner.end.x - 3.0:
			draw_line(Vector2(x, inner.end.y - 3.0), Vector2(x + 6.0, inner.position.y + 3.0), Color(UiTokens.CREAM_50, 0.7 * alpha), 2.0)
			x += 9.0
	draw_line(Vector2(zone.position.x, bar.position.y - 5.0), Vector2(zone.position.x, bar.end.y + 5.0), Color(UiTokens.INK_900, alpha), 4.0)
	draw_line(Vector2(zone.end.x, bar.position.y - 5.0), Vector2(zone.end.x, bar.end.y + 5.0), Color(UiTokens.INK_900, alpha), 4.0)
	var knob_x := bar.position.x + bar.size.x * clampf(value, 0.0, 1.0)
	var knob := Rect2(Vector2(knob_x - KNOB_SIZE.x * 0.5, bar.get_center().y - KNOB_SIZE.y * 0.5), KNOB_SIZE)
	draw_style_box(_knob_box, knob.grow(2.0))
	draw_line(Vector2(knob_x, knob.position.y + 6.0), Vector2(knob_x, knob.end.y - 6.0), UiTokens.INK_900, 2.0)
