class_name ClimbGauge
extends Control
## A tall climb gauge for the Greased Pole (revision 6.7): a rounded tube
## that fills from the bottom, with a flag at the top and notches every
## quarter, and the climber's name over it.

const TUBE_WIDTH := 30.0
const CAPTION_WIDTH := 132.0

var value: float = 0.0:
	set(next):
		if is_equal_approx(value, next):
			return
		value = next
		queue_redraw()
var fill: Color = UiTokens.GRASS_500:
	set(next):
		if fill == next:
			return
		fill = next
		if _fill_box != null:
			_fill_box.bg_color = next
		queue_redraw()
var align_right: bool = false:
	set(next):
		align_right = next
		_place_label()
var caption: String = "":
	set(next):
		if caption == next:
			return
		caption = next
		if _label != null:
			_label.text = next
			_fit_label()

var _label: Label
var _outer_box: StyleBoxFlat
var _cream_box: StyleBoxFlat
var _paper_box: StyleBoxFlat
var _fill_box: StyleBoxFlat
var _flag_pts: PackedVector2Array = PackedVector2Array()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(56.0, 160.0)
	var radius := int(TUBE_WIDTH * 0.5)
	_outer_box = UiSkin.rounded(UiTokens.INK_900, radius + 5)
	_outer_box.shadow_color = UiTokens.SHADOW
	_outer_box.shadow_size = 5
	_outer_box.shadow_offset = Vector2(0.0, 3.0)
	_cream_box = UiSkin.rounded(UiTokens.CREAM_50, radius + 2)
	_paper_box = UiSkin.rounded(UiTokens.PAPER_200, radius)
	_fill_box = UiSkin.rounded(fill, radius)
	_flag_pts.resize(3)
	_label = Label.new()
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UiTokens.outline_text(_label, 13, UiTokens.CREAM_50, 5)
	_label.text = caption
	add_child(_label)
	resized.connect(_place_label)
	_place_label()


func _place_label() -> void:
	if _label == null:
		return
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if align_right else HORIZONTAL_ALIGNMENT_LEFT
	_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_label.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_label.anchor_top = 1.0
	_label.anchor_bottom = 1.0
	_label.offset_top = 2.0
	_label.offset_bottom = 48.0
	if align_right:
		_label.anchor_left = 1.0
		_label.anchor_right = 1.0
		_label.offset_left = -CAPTION_WIDTH
		_label.offset_right = 0.0
	else:
		_label.anchor_left = 0.0
		_label.anchor_right = 0.0
		_label.offset_left = 0.0
		_label.offset_right = CAPTION_WIDTH
	_fit_label()


func _fit_label() -> void:
	if _label == null:
		return
	UiSkin.fit_wrapped(_label, CAPTION_WIDTH, 13, 9, 2)


func _draw() -> void:
	var tube := Rect2(Vector2((size.x - TUBE_WIDTH) * 0.5, 22.0), Vector2(TUBE_WIDTH, size.y - 22.0))
	draw_style_box(_outer_box, tube.grow(5.0))
	draw_style_box(_cream_box, tube.grow(2.0))
	draw_style_box(_paper_box, tube)
	var level := clampf(value, 0.0, 1.0)
	if level > 0.0:
		var height := maxf(tube.size.y * level, TUBE_WIDTH)
		var filled := Rect2(Vector2(tube.position.x, tube.end.y - height), Vector2(tube.size.x, height))
		draw_style_box(_fill_box, filled)
	for quarter: int in range(1, 4):
		var y := tube.end.y - tube.size.y * float(quarter) * 0.25
		draw_line(Vector2(tube.position.x + 4.0, y), Vector2(tube.end.x - 4.0, y), Color(UiTokens.INK_900, 0.45), 2.0)
	# A little prize flag on top.
	var pole_x := size.x * 0.5
	draw_line(Vector2(pole_x, 0.0), Vector2(pole_x, 20.0), UiTokens.INK_900, 3.0)
	_flag_pts[0] = Vector2(pole_x, 1.0)
	_flag_pts[1] = Vector2(pole_x + 16.0, 6.0)
	_flag_pts[2] = Vector2(pole_x, 11.0)
	draw_colored_polygon(_flag_pts, UiTokens.RED_500)
