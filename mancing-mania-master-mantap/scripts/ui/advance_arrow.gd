class_name AdvanceArrow
extends Control
## The small bouncing triangle at the corner of a dialogue card: "tap for the
## next line". It holds still with Reduced Motion on.

@export var tint: Color = UiTokens.TERRACOTTA_500

var _clock: float = 0.0
var _pts: PackedVector2Array = PackedVector2Array()
var _rim: PackedVector2Array = PackedVector2Array()


func _ready() -> void:
	custom_minimum_size = Vector2(18.0, 16.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pts.resize(3)
	_rim.resize(4)


func _process(delta: float) -> void:
	if not is_visible_in_tree() or bool(GameState.get_setting(&"reduced_motion")):
		return
	_clock += delta
	queue_redraw()


func _draw() -> void:
	var bounce := 0.0 if bool(GameState.get_setting(&"reduced_motion")) else absf(sin(_clock * 4.0)) * 4.0
	var top := (size.y - 12.0) * 0.5 - 2.0 + bounce
	var centre := size.x * 0.5
	_pts[0] = Vector2(centre - 8.0, top)
	_pts[1] = Vector2(centre + 8.0, top)
	_pts[2] = Vector2(centre, top + 11.0)
	draw_colored_polygon(_pts, tint)
	_rim[0] = _pts[0]
	_rim[1] = _pts[1]
	_rim[2] = _pts[2]
	_rim[3] = _pts[0]
	draw_polyline(_rim, UiSkin.edge_of(tint), 2.0, true)
