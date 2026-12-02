class_name ReelHud
extends Control
## The tension minigame read-out (GDD 31-36, 168.4, 189.5).
##
## A vertical track with the moving green zone and the player's marker, a line
## stress gauge beside it and the landing progress underneath. Every piece of
## information has two channels: the zone is a bordered band as well as green,
## and stress is a gauge level, a pulse and a text warning.
##
## Stress shakes this HUD, never the camera. The shake follows the HUD SHAKE
## setting: ON, REDUCED (40%) or OFF.

const TRACK_WIDTH := 56.0
const GAUGE_WIDTH := 14.0
const GAP := 10.0
const LANDING_HEIGHT := 22.0
## Shake amplitude in pixels for stress bands 0-3 (crisp pull tremor that
## escalates cleanly as stress nears break without swinging wildly).
const SHAKE_PIXELS: Array[float] = [0.4, 0.9, 1.6, 2.5]
const REDUCED_SHAKE_FACTOR := 0.4

@onready var _track: Panel = $TensionBar
@onready var _zone: Panel = $GreenZone
@onready var _marker: Control = $PlayerMarker
@onready var _landing: ProgressBar = $LandingProgress
@onready var _warning: Label = $StressWarning

var _stress_gauge: ProgressBar
var _landing_label: Label
var _track_height: float = 320.0
var _marker_value: float = 0.4
var _held: bool = false
var _home: Vector2 = Vector2.ZERO
var _clock: float = 0.0
var _shake_phase: float = 0.0
var _marker_box: StyleBoxFlat
var _marker_arrow: PackedVector2Array = PackedVector2Array()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marker_box = UiSkin.rounded(UiTokens.CREAM_50, 7, UiTokens.hud_border(3))
	_marker_arrow.resize(3)
	var track := UiSkin.well(Color(UiTokens.CREAM_100, 0.94), 18, 0.0)
	track.set_border_width_all(UiTokens.hud_border(3))
	track.border_width_top = UiTokens.hud_border(5)
	track.border_color = UiTokens.EDGE_PAPER
	track.shadow_color = UiTokens.SHADOW
	track.shadow_size = 8
	track.shadow_offset = Vector2(0.0, 3.0)
	_track.add_theme_stylebox_override(&"panel", track)
	var zone := UiSkin.bar_fill(Color(UiTokens.GRASS_500, 0.96))
	zone.set_border_width_all(UiTokens.hud_border(2))
	zone.border_width_bottom = UiTokens.hud_border(4)
	zone.set_corner_radius_all(10)
	_zone.add_theme_stylebox_override(&"panel", zone)
	for node: Control in [_track, _zone, _marker]:
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marker.draw.connect(_draw_marker)

	_stress_gauge = ProgressBar.new()
	_stress_gauge.name = "StressGauge"
	_stress_gauge.fill_mode = ProgressBar.FILL_BOTTOM_TO_TOP
	_stress_gauge.show_percentage = false
	_stress_gauge.max_value = 1.0
	HudChip.style_bar(_stress_gauge, UiTokens.RED_500, 8)
	_stress_gauge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stress_gauge)

	_landing.max_value = 1.0
	_landing.show_percentage = false
	_landing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_landing_label = Label.new()
	_landing_label.name = "LandingLabel"
	_landing_label.text = TextDb.t(&"fishing.hud.landing")
	_landing_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_outlined(_landing_label, UiTokens.FONT_SMALL)
	add_child(_landing_label)

	_warning.text = TextDb.t(&"fishing.prompt.stress")
	_warning.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_outlined(_warning, UiTokens.FONT_BODY)
	_warning.add_theme_color_override(&"font_color", Color("ffd9c9"))
	_warning.visible = false
	set_track_height(_track_height)
	visible = false


## Lays the pieces out for a track of the given height.
func set_track_height(height: float) -> void:
	_track_height = height
	var track_x := GAUGE_WIDTH + GAP
	var width := track_x + TRACK_WIDTH
	custom_minimum_size = Vector2(width + 40.0, height + 92.0)
	_warning.position = Vector2(-60.0, 0.0)
	_warning.size = Vector2(width + 120.0, 28.0)
	var top := 34.0
	_stress_gauge.position = Vector2(0.0, top)
	_stress_gauge.size = Vector2(GAUGE_WIDTH, height)
	_track.position = Vector2(track_x, top)
	_track.size = Vector2(TRACK_WIDTH, height)
	_landing_label.position = Vector2(-40.0, top + height + 6.0)
	_landing_label.size = Vector2(width + 80.0, 24.0)
	_landing.position = Vector2(-20.0, top + height + 32.0)
	_landing.size = Vector2(width + 40.0, LANDING_HEIGHT)
	_marker.size = Vector2(TRACK_WIDTH + 28.0, 22.0)


## Remembers the resting position that the stress shake moves around.
func set_home(home: Vector2) -> void:
	_home = home
	position = home


func show_reel() -> void:
	visible = true
	_warning.visible = false


func hide_reel() -> void:
	visible = false
	_shake_phase = 0.0
	position = _home
	rotation = 0.0
	_stress_gauge.modulate = Color.WHITE
	_warning.scale = Vector2.ONE


func update_reel(reel: ReelSimulation, held: bool, delta: float) -> void:
	_clock += delta
	var held_changed := held != _held
	_held = held
	_marker_value = reel.marker
	var track_x := _track.position.x
	var top := _track.position.y

	var zone_height := maxf(reel.zone_half_width * 2.0 * _track_height, 8.0)
	_zone.position = Vector2(track_x + 4.0, top + (1.0 - reel.zone_center - reel.zone_half_width) * _track_height)
	_zone.size = Vector2(TRACK_WIDTH - 8.0, zone_height)
	_marker.position = Vector2(track_x - 14.0, top + (1.0 - reel.marker) * _track_height - _marker.size.y * 0.5)
	if held_changed:
		_marker.queue_redraw()

	var stress_ratio := clampf(reel.get_stress_ratio(), 0.0, 1.0)
	_landing.value = reel.get_landing_ratio()
	_stress_gauge.value = stress_ratio

	var band := reel.get_stress_band()
	_warning.visible = band >= 2
	var reduced_motion := bool(GameState.get_setting(&"reduced_motion"))
	if _warning.visible:
		var pulse_speed := 22.0 if band >= 3 else 14.0
		var pulse := 0.5 + 0.5 * sin(_clock * pulse_speed)
		_warning.modulate.a = 0.6 + 0.4 * pulse
		_warning.pivot_offset = _warning.size * 0.5
		_warning.scale = Vector2.ONE if reduced_motion else Vector2.ONE * (1.0 + (0.14 if band >= 3 else 0.06) * pulse)
	_stress_gauge.modulate = Color.WHITE
	_apply_shake(band, stress_ratio, held, delta)


func _apply_shake(band: int, stress_ratio: float, held: bool, delta: float) -> void:
	_shake_phase += delta * lerpf(38.0, 58.0, stress_ratio)
	var amplitude := SHAKE_PIXELS[clampi(band, 0, 3)]
	if band == 0 and not held:
		amplitude *= 0.45
	elif stress_ratio >= 0.78:
		# Extra tight tremor as the stress bar approaches full.
		var surge := clampf((stress_ratio - 0.78) / 0.22, 0.0, 1.0)
		amplitude += surge * surge * 0.9
	var tilt_deg := ((0.09 if held else 0.03) + stress_ratio * 0.14 + pow(stress_ratio, 2.2) * 0.19)
	if bool(GameState.get_setting(&"reduced_motion")):
		amplitude = 0.0
		tilt_deg = 0.0
	match str(GameState.get_setting(&"hud_shake")):
		"off":
			amplitude = 0.0
			tilt_deg = 0.0
		"reduced":
			amplitude *= REDUCED_SHAKE_FACTOR
			tilt_deg *= REDUCED_SHAKE_FACTOR
	var jx := sin(_shake_phase) * 0.65 + sin(_shake_phase * 1.37 + 0.9) * 0.35
	var jy := cos(_shake_phase * 0.89 + 0.5) * 0.65 + sin(_shake_phase * 1.43 + 2.1) * 0.35
	position = _home + Vector2(jx, jy) * amplitude
	pivot_offset = custom_minimum_size * 0.5
	rotation = deg_to_rad(sin(_shake_phase * 0.74 + 0.4) * tilt_deg)


## A bar across the track with arrowheads on both sides: readable by position
## and shape, whatever the colours look like to the player.
func _draw_marker() -> void:
	var size := _marker.size
	var middle := size.y * 0.5
	var border := UiTokens.hud_border(3)
	_marker_box.bg_color = UiTokens.SUN_500 if _held else UiTokens.CREAM_50
	_marker_box.set_border_width_all(border)
	var bar := Rect2(12.0, middle - 5.0, size.x - 24.0, 10.0)
	_marker.draw_style_box(_marker_box, bar.grow(float(UiTokens.hud_border(2))))
	for side_idx: int in 2:
		var side := float(side_idx)
		var tip_x := lerpf(12.0, size.x - 12.0, side)
		var back_x := lerpf(0.0, size.x, side)
		_marker_arrow[0] = Vector2(tip_x, middle)
		_marker_arrow[1] = Vector2(back_x, middle - 9.0)
		_marker_arrow[2] = Vector2(back_x, middle + 9.0)
		_marker.draw_colored_polygon(_marker_arrow, UiTokens.INK_900)


func _style_outlined(label: Label, font_size: int) -> void:
	UiTokens.outline_text(label, font_size, UiTokens.CREAM_50, 7)
