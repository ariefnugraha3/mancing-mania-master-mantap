class_name NoteField
extends Control
## The four falling-note lanes (GDD 57, 59, 62, 176.12, 189.5, 189.9).
##
## Notes are drawn from the song clock: a note reaches the hit line exactly
## at its time, and Black Coffee only changes how long it is visible before
## that. Every lane has its own shape as well as its own colour, so lanes
## never depend on colour alone.

const LANES := 4
const HIT_LINE_FROM_BOTTOM := 96.0
const NOTE_HEIGHT := 26.0
const LANE_GAP := 8.0
## Teal, grass, sun and crust: the UI palette, one per lane.
const LANE_COLORS: Array[Color] = [
	Color("4f9a91"), Color("7fa65a"), Color("f2b44a"), Color("e0784c"),
]
const LANE_RADIUS := 18
const KEY_CAP_SIZE := Vector2(34.0, 32.0)
## How long a judged note lingers, fading, at the hit line.
const HIT_FADE_SEC := 0.18

var notes: Array = []
var judgments: Array = []
var song_time: float = 0.0
var approach_sec: float = 1.25
var beat_sec: float = 0.5
var beat_pulse: bool = true
var key_labels: PackedStringArray = PackedStringArray(["S", "D", "J", "K"]):
	set(value):
		key_labels = value
		_key_widths_dirty = true
var lane_flash: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])

var _lane_boxes: Array[StyleBoxFlat] = []
var _lane_tints: Array[Color] = []
var _key_cap_box: StyleBoxFlat
var _key_widths: PackedFloat32Array = PackedFloat32Array()
var _key_widths_dirty: bool = true
var _unit_circle: PackedVector2Array = PackedVector2Array()
var _circle_fill: PackedVector2Array = PackedVector2Array()
var _circle_line: PackedVector2Array = PackedVector2Array()
var _quad_fill: PackedVector2Array = PackedVector2Array()
var _quad_line: PackedVector2Array = PackedVector2Array()
var _tri_fill: PackedVector2Array = PackedVector2Array()
var _tri_line: PackedVector2Array = PackedVector2Array()
var _lane_rects: Array[Rect2] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lane_rects.resize(LANES)
	_key_cap_box = UiSkin.button_box(UiTokens.CREAM_50, UiSkin.STATE_NORMAL, 10, 4, Vector2.ZERO)
	for lane: int in LANES:
		var tint := LANE_COLORS[lane].lerp(UiTokens.INK_900, 0.62)
		_lane_tints.append(tint)
		_lane_boxes.append(UiSkin.rounded(Color(tint, 0.5), LANE_RADIUS))
	_unit_circle.resize(16)
	for step: int in 16:
		var angle := TAU * float(step) / 16.0
		_unit_circle[step] = Vector2(cos(angle), sin(angle))
	_circle_fill.resize(16)
	_circle_line.resize(17)
	_quad_fill.resize(4)
	_quad_line.resize(5)
	_tri_fill.resize(3)
	_tri_line.resize(4)


func get_hit_line_y() -> float:
	return size.y - HIT_LINE_FROM_BOTTOM


func get_lane_rect(lane: int) -> Rect2:
	var width := (size.x - LANE_GAP * float(LANES - 1)) / float(LANES)
	return Rect2(float(lane) * (width + LANE_GAP), 0.0, width, size.y)


## Where note `index` is drawn right now, or -1 when it is not on screen.
func get_note_y(index: int) -> float:
	var time_to_hit := float(notes[index]["time"]) - song_time
	if time_to_hit > approach_sec:
		return -1.0
	return get_hit_line_y() - (time_to_hit / approach_sec) * get_hit_line_y()


func _draw() -> void:
	var hit_y := get_hit_line_y()
	var high_contrast := UiTokens.is_high_contrast()
	var outline_width := 5.0 if high_contrast else 3.0
	var border_color := UiTokens.CREAM_50 if high_contrast else Color(UiTokens.CREAM_50, 0.4)
	var border_w := 4 if high_contrast else 2
	var font := UiSkin.bold_font()
	if _key_widths_dirty:
		_key_widths.resize(key_labels.size())
		for i: int in key_labels.size():
			_key_widths[i] = font.get_string_size(key_labels[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x if key_labels[i] != "" else 0.0
		_key_widths_dirty = false

	var lane_w := (size.x - LANE_GAP * float(LANES - 1)) / float(LANES)
	var lane_rects := _lane_rects
	for lane: int in LANES:
		var rect := Rect2(float(lane) * (lane_w + LANE_GAP), 0.0, lane_w, size.y)
		lane_rects[lane] = rect
		# Reuse pre-allocated lane StyleBox to avoid per-frame allocations on mobile.
		var lane_box := _lane_boxes[lane]
		lane_box.bg_color = Color(_lane_tints[lane], 0.5 + 0.25 * lane_flash[lane])
		lane_box.border_color = border_color
		lane_box.set_border_width_all(border_w)
		draw_style_box(lane_box, rect)
		# Hit target: a soft receptor disc with the lane's shape outlined in it.
		var target := Vector2(rect.position.x + lane_w * 0.5, hit_y)
		var receptor := minf(lane_w * 0.44, NOTE_HEIGHT * 1.15)
		draw_circle(target, receptor, Color(LANE_COLORS[lane], 0.28 + 0.5 * lane_flash[lane]))
		draw_arc(target, receptor, 0.0, TAU, 24, Color(UiTokens.CREAM_50, 0.85), 3.0, true)
		_draw_shape(lane, target, lane_w * 0.34, Color(UiTokens.CREAM_50, 0.95), false, true, outline_width)
		if lane < key_labels.size():
			_draw_key_cap(Vector2(target.x, hit_y + 52.0), key_labels[lane], _key_widths[lane], font)
	# The hit line: a cream rail with a cocoa edge.
	draw_line(Vector2(6.0, hit_y), Vector2(size.x - 6.0, hit_y), UiTokens.INK_900, 7.0, true)
	draw_line(Vector2(6.0, hit_y), Vector2(size.x - 6.0, hit_y), UiTokens.CREAM_50, 3.0, true)

	# The beat pulse beside the hit line (GDD 189.9).
	if beat_pulse and beat_sec > 0.0:
		var phase := fposmod(song_time, beat_sec) / beat_sec
		var radius := lerpf(16.0, 9.0, phase)
		var centre := Vector2(size.x - 14.0, hit_y - 36.0)
		draw_circle(centre, radius + 2.5, Color(UiTokens.INK_900, 1.0 - phase * 0.6))
		draw_circle(centre, radius, Color(UiTokens.SUN_500, 1.0 - phase * 0.6))

	var inv_approach := 1.0 / maxf(approach_sec, 0.001)
	var half := lane_w * 0.34
	var shine := minf(half, NOTE_HEIGHT * 0.9)
	var fade_span := 1.0 / maxf(shine * 2.0, 0.001)
	var note_count := notes.size()
	var judgment_count := judgments.size()
	for index: int in note_count:
		var note_time := float(notes[index]["time"])
		var time_to_hit := note_time - song_time
		if time_to_hit > approach_sec:
			break
		var judgment: StringName = judgments[index] if index < judgment_count else &""
		var lane := int(notes[index]["lane"])
		var lane_cx := lane_rects[lane].position.x + lane_w * 0.5
		if judgment != &"":
			var since := -time_to_hit
			if judgment == DanceController.MISS or since > HIT_FADE_SEC or since < -0.3:
				continue
			_draw_shape(lane, Vector2(lane_cx, hit_y), lane_w * 0.4 * (1.0 + since * 2.0),
				Color(LANE_COLORS[lane], 1.0 - since / HIT_FADE_SEC), true, true, outline_width)
			continue
		var y := hit_y - (time_to_hit * inv_approach) * hit_y
		if y < 0.0 or y > size.y:
			continue
		var centre := Vector2(lane_cx, y)
		# Notes fade in at the top of the lane instead of popping in over its edge.
		var fade := clampf((y - shine) * fade_span, 0.0, 1.0)
		if fade <= 0.0:
			continue
		# A soft shadow under each note, then the note with a little shine.
		_draw_shape(lane, centre + Vector2(0.0, 4.0), half, Color(UiTokens.INK_900, 0.3 * fade), true, false, outline_width)
		_draw_shape(lane, centre, half, Color(LANE_COLORS[lane], fade), true, true, outline_width)
		draw_circle(centre + Vector2(-shine * 0.32, -shine * 0.32), shine * 0.16, Color(UiTokens.CREAM_50, 0.75 * fade))


## The key for a lane, on a small cream key cap with a lip.
func _draw_key_cap(centre: Vector2, text: String, text_width: float, font: Font) -> void:
	if text == "":
		return
	var cap_size := Vector2(maxf(KEY_CAP_SIZE.x, text_width + 16.0), KEY_CAP_SIZE.y)
	var cap := Rect2(centre - cap_size * 0.5, cap_size)
	draw_style_box(_key_cap_box, cap)
	draw_string(font, Vector2(cap.position.x, cap.position.y + 21.0), text, HORIZONTAL_ALIGNMENT_CENTER, cap.size.x, 18, UiTokens.INK_900)


## Lane 1 a circle, 2 a diamond, 3 a square, 4 a triangle.
func _draw_shape(lane: int, centre: Vector2, half: float, color: Color, filled: bool, outlined: bool = true, outline_width: float = 3.0) -> void:
	half = minf(half, NOTE_HEIGHT * 0.9)
	var fill_pts: PackedVector2Array
	var line_pts: PackedVector2Array
	match lane:
		0:
			fill_pts = _circle_fill
			line_pts = _circle_line
			for step: int in 16:
				var p := centre + _unit_circle[step] * half
				fill_pts[step] = p
				line_pts[step] = p
			line_pts[16] = fill_pts[0]
		1:
			fill_pts = _quad_fill
			line_pts = _quad_line
			fill_pts[0] = centre + Vector2(0.0, -half)
			fill_pts[1] = centre + Vector2(half, 0.0)
			fill_pts[2] = centre + Vector2(0.0, half)
			fill_pts[3] = centre + Vector2(-half, 0.0)
			for i: int in 4:
				line_pts[i] = fill_pts[i]
			line_pts[4] = fill_pts[0]
		2:
			fill_pts = _quad_fill
			line_pts = _quad_line
			var hy := half * 0.8
			fill_pts[0] = centre + Vector2(-half, -hy)
			fill_pts[1] = centre + Vector2(half, -hy)
			fill_pts[2] = centre + Vector2(half, hy)
			fill_pts[3] = centre + Vector2(-half, hy)
			for i: int in 4:
				line_pts[i] = fill_pts[i]
			line_pts[4] = fill_pts[0]
		_:
			fill_pts = _tri_fill
			line_pts = _tri_line
			var hy := half * 0.8
			fill_pts[0] = centre + Vector2(0.0, -half)
			fill_pts[1] = centre + Vector2(half, hy)
			fill_pts[2] = centre + Vector2(-half, hy)
			for i: int in 3:
				line_pts[i] = fill_pts[i]
			line_pts[3] = fill_pts[0]
	if filled:
		draw_colored_polygon(fill_pts, color)
	if not outlined:
		return
	draw_polyline(line_pts, Color(UiTokens.INK_900, color.a) if filled else color, outline_width, true)
