class_name TelegraphWidget
extends Control
## The boxing read-out (GDD 46, 47, 176.14, 189.5): which way to dodge, how
## long is left, and when the counter window is open.
##
## Nothing here relies on colour alone. The dodge direction is a chevron, the
## side of the widget it sits on and the words next to it. The Perfect Dodge
## moment is a second chevron and a marked end section on the timing bar.

const BAR_SIZE := Vector2(280.0, 14.0)
const CHEVRON_HEIGHT := 78.0
const OUTLINE := 5.0

enum Mode { HIDDEN, TELEGRAPH, COUNTER }

var _mode: Mode = Mode.HIDDEN
var _direction: StringName = &""
var _ratio: float = 0.0
var _perfect_ratio: float = 0.0
var _emphasis: bool = false
var _label: Label
var _outer_box: StyleBoxFlat
var _track_box: StyleBoxFlat
var _fill_box: StyleBoxFlat
var _emph_box: StyleBoxFlat
var _chev_pts: PackedVector2Array = PackedVector2Array()
var _chev_line: PackedVector2Array = PackedVector2Array()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var radius := int(minf(BAR_SIZE.y * 0.5, 8.0))
	_outer_box = UiSkin.rounded(UiTokens.INK_900, radius + 3)
	_track_box = UiSkin.rounded(UiTokens.CREAM_100, radius)
	_fill_box = UiSkin.rounded(UiTokens.LAKE_500, radius)
	_emph_box = UiSkin.rounded(UiTokens.SUN_500, radius)
	_chev_pts.resize(6)
	_chev_line.resize(7)
	_label = Label.new()
	_label.name = "Prompt"
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_label.offset_bottom = CHEVRON_HEIGHT
	UiTokens.outline_text(_label, 34)
	add_child(_label)
	visible = false


## The fish is winding up. `left_ratio` runs from 1 to 0 at the impact and
## `perfect_ratio` is the share of the telegraph that is the perfect window.
func show_telegraph(direction: StringName, left_ratio: float, perfect_ratio: float, in_perfect_window: bool) -> void:
	_mode = Mode.TELEGRAPH
	_direction = direction
	_ratio = clampf(left_ratio, 0.0, 1.0)
	_perfect_ratio = clampf(perfect_ratio, 0.0, 1.0)
	_emphasis = in_perfect_window
	var next_text := TextDb.t(&"boxing.prompt.dodge_left" if direction == BoxingController.DIRECTION_LEFT else &"boxing.prompt.dodge_right")
	if _label.text != next_text:
		_label.text = next_text
	_refresh()


## The counter window is open. `left_ratio` runs from 1 to 0 as it closes.
func show_counter(perfect: bool, left_ratio: float) -> void:
	_mode = Mode.COUNTER
	_ratio = clampf(left_ratio, 0.0, 1.0)
	_emphasis = perfect
	var next_text := TextDb.t(&"boxing.prompt.perfect" if perfect else &"boxing.prompt.counter")
	if _label.text != next_text:
		_label.text = next_text
	_refresh()


func clear() -> void:
	if _mode == Mode.HIDDEN:
		return
	_mode = Mode.HIDDEN
	_refresh()


func get_prompt_text() -> String:
	return _label.text if visible else ""


func get_shown_direction() -> StringName:
	return _direction if _mode == Mode.TELEGRAPH else &""


func _refresh() -> void:
	visible = _mode != Mode.HIDDEN
	queue_redraw()


func _draw() -> void:
	if _mode == Mode.HIDDEN:
		return
	var centre_x := size.x * 0.5
	if _mode == Mode.TELEGRAPH:
		var side := -1.0 if _direction == BoxingController.DIRECTION_LEFT else 1.0
		var edge := centre_x + side * (size.x * 0.5 - 46.0)
		_draw_chevron(Vector2(edge, CHEVRON_HEIGHT * 0.5), side)
		if _emphasis:
			# The Perfect Dodge moment adds a second chevron: a change of shape.
			_draw_chevron(Vector2(edge - side * 40.0, CHEVRON_HEIGHT * 0.5), side)

	var bar_size := Vector2(minf(BAR_SIZE.x, size.x - 48.0), BAR_SIZE.y)
	var bar := Rect2(Vector2(centre_x - bar_size.x * 0.5, CHEVRON_HEIGHT + 8.0), bar_size)
	draw_style_box(_outer_box, bar.grow(3.0))
	draw_style_box(_track_box, bar)
	var fill := Rect2(bar.position, Vector2(bar.size.x * _ratio, bar.size.y))
	if fill.size.x > 1.0:
		draw_style_box(_emph_box if _emphasis else _fill_box, fill)
	if _mode == Mode.TELEGRAPH and _perfect_ratio > 0.0:
		# The last part of the bar is the Perfect Dodge window: notched off
		# and hatched, so it reads without its colour.
		var notch := bar.position.x + bar.size.x * _perfect_ratio
		draw_line(Vector2(notch, bar.position.y - 5.0), Vector2(notch, bar.end.y + 5.0), UiTokens.INK_900, 3.0)
		var x := bar.position.x + 4.0
		while x < notch - 2.0:
			draw_line(Vector2(x, bar.end.y), Vector2(x + 5.0, bar.position.y), Color(UiTokens.INK_900, 0.55), 1.5)
			x += 7.0


## A thick chevron pointing along `side` (-1 left, +1 right).
func _draw_chevron(centre: Vector2, side: float) -> void:
	var half := CHEVRON_HEIGHT * 0.5
	var depth := 30.0
	var thickness := 20.0
	_chev_pts[0] = centre + Vector2(side * depth, 0.0)
	_chev_pts[1] = centre + Vector2(-side * 4.0, -half)
	_chev_pts[2] = centre + Vector2(-side * (4.0 + thickness), -half)
	_chev_pts[3] = centre + Vector2(side * (depth - thickness - 8.0), 0.0)
	_chev_pts[4] = centre + Vector2(-side * (4.0 + thickness), half)
	_chev_pts[5] = centre + Vector2(-side * 4.0, half)
	for i: int in 6:
		_chev_line[i] = _chev_pts[i]
	_chev_line[6] = _chev_pts[0]
	draw_colored_polygon(_chev_pts, UiTokens.SUN_500 if _emphasis else UiTokens.CREAM_50)
	draw_polyline(_chev_line, UiTokens.INK_900, OUTLINE, true)
