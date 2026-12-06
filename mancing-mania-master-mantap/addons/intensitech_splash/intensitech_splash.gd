class_name IntensitechSplash
extends CanvasLayer
## Kartu studio "Intensitech Games". Logo di tengah, titik biru berkilau sekali dengan chime,
## lalu kartu memudar. Ketuk / klik / tekan tombol apa pun untuk melewati.
##
## Dua cara pakai (lihat README.md):
## 1. Main scene: jadikan intensitech_splash.tscn main scene dan isi next_scene.
##    Scene berikutnya dimuat di background selama splash tampil.
## 2. Overlay: add_child(IntensitechSplash.new()) di scene pertama, lalu await finished.
##
## Posisi dan skala logo sama dengan gambar boot splash di art/ (stretch Keep), jadi peralihan
## dari boot splash Godot ke kartu ini tidak terlihat.

signal finished

enum Style { LIGHT, DARK }

## LIGHT: logo navy di atas krem #FFF8EF. DARK: logo terang di atas navy #031130.
@export var style := Style.LIGHT
## Scene yang dibuka setelah splash (mode main scene). Kosongkan untuk mode overlay.
@export_file("*.tscn", "*.scn") var next_scene := ""
## Lama kartu tampil sebelum mulai memudar (detik). Kilau selesai di 1,0 s.
@export_range(1.0, 5.0, 0.05) var hold := 1.0
@export_range(0.0, 2.0, 0.05) var fade := 0.35
@export var skippable := true
@export var play_chime := true
@export_range(-40.0, 6.0, 0.5) var chime_volume_db := -3.0
## Bus audio untuk chime. Jika bus tidak ada, dipakai Master.
@export var audio_bus := &"Master"

const LOGO_LIGHT := preload("art/intensitech_games_light.png")
const LOGO_DARK := preload("art/intensitech_games_dark.png")
const CHIME := preload("audio/studio_chime.wav")
const BG_LIGHT := Color("FFF8EF")
const BG_DARK := Color("031130")

## Kanvas boot splash (px logis; file PNG-nya @2x). Logo di tengah kanvas.
const CANVAS_PORTRAIT := Vector2(720, 1280)
const CANVAS_LANDSCAPE := Vector2(1280, 720)
## Sudut kiri-atas logo relatif ke tengah kanvas, dan ukuran logo (px logis).
const LOGO_OFFSET := Vector2(-200, -131.5)
const LOGO_SIZE := Vector2(396.5, 265)
## Titik biru di atas monogram, relatif ke sudut kiri-atas logo.
const DOT := Vector2(248.5, 11.4)
const DOT_R := 11.0
const DOT_COLOR := Color("50A8FF")
const STAR_COLOR := Color("BFE0FF")
const SPARK_AT := 0.25
const SPARK_TIME := 0.75

var _t := 0.0
var _closing := false
var _fading := false
var _done := false
var _card: ColorRect
var _logo: TextureRect
var _fx: Control
var _chime: AudioStreamPlayer
var _scale := 1.0


func _init() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_card = ColorRect.new()
	_card.color = BG_DARK if style == Style.DARK else BG_LIGHT
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_card.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(_card)
	_card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_logo = TextureRect.new()
	_logo.texture = LOGO_DARK if style == Style.DARK else LOGO_LIGHT
	_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_logo.stretch_mode = TextureRect.STRETCH_SCALE
	_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(_logo)

	_fx = Control.new()
	_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(_fx)
	_fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fx.draw.connect(_draw_spark)

	if play_chime:
		_chime = AudioStreamPlayer.new()
		_chime.stream = CHIME
		_chime.volume_db = chime_volume_db
		_chime.bus = audio_bus if AudioServer.get_bus_index(audio_bus) != -1 else &"Master"
		add_child(_chime)

	if not next_scene.is_empty():
		ResourceLoader.load_threaded_request(next_scene)

	_card.resized.connect(_layout)
	_layout()


func _layout() -> void:
	var size := _card.size
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var canvas := CANVAS_LANDSCAPE if size.x > size.y else CANVAS_PORTRAIT
	_scale = minf(size.x / canvas.x, size.y / canvas.y)
	_logo.position = _logo_origin()
	_logo.size = LOGO_SIZE * _scale


func _logo_origin() -> Vector2:
	return _card.size * 0.5 + LOGO_OFFSET * _scale


func _process(delta: float) -> void:
	var before := _t
	_t += delta
	if before < SPARK_AT and _t >= SPARK_AT and _chime != null and not _closing:
		_chime.play()
	if _t >= hold:
		close()
	if _closing and not _fading and _next_ready():
		_begin_fade()
	_fx.queue_redraw()


func _draw_spark() -> void:
	var k := (_t - SPARK_AT) / SPARK_TIME
	if k <= 0.0 or k >= 1.0:
		return
	var c := _logo_origin() + DOT * _scale
	var r := DOT_R * _scale
	var grow := sin(PI * k)
	# halo lembut, bintang kilau empat sudut yang berputar pelan, titiknya membesar sesaat
	for i in 3:
		_fx.draw_circle(c, r * (1.6 + i * 0.7) * (0.6 + 0.4 * grow), Color(DOT_COLOR, 0.10 * grow), true, -1.0, true)
	var star := PackedVector2Array()
	var tip := r * (1.2 + 2.3 * grow)
	for i in 8:
		var angle := i * PI * 0.25 + k * 0.5
		star.append(c + Vector2.from_angle(angle) * (tip if i % 2 == 0 else tip * 0.28))
	_fx.draw_colored_polygon(star, Color(STAR_COLOR, 0.9 * grow))
	_fx.draw_circle(c, r * (1.0 + 0.25 * sin(PI * minf(1.0, k * 2.0))), DOT_COLOR, true, -1.0, true)


func _input(event: InputEvent) -> void:
	if _done:
		return
	# Kartu menutupi layar: semua input berhenti di sini selama splash tampil.
	get_viewport().set_input_as_handled()
	if not skippable or event.is_echo():
		return
	if (event is InputEventMouseButton or event is InputEventScreenTouch or event is InputEventKey \
			or event is InputEventJoypadButton) and event.is_pressed():
		close()


## Mulai menutup splash. Jika next_scene belum selesai dimuat, kartu tetap tampil sampai siap.
func close() -> void:
	_closing = true


func _next_ready() -> bool:
	if next_scene.is_empty():
		return true
	var status := ResourceLoader.load_threaded_get_status(next_scene)
	return status != ResourceLoader.THREAD_LOAD_IN_PROGRESS


func _begin_fade() -> void:
	_fading = true
	if not next_scene.is_empty():
		_open_next()
	var tw := create_tween()
	tw.tween_property(_card, "modulate:a", 0.0, fade).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(_finish)


func _finish() -> void:
	_done = true
	set_process(false)
	_card.hide()
	finished.emit()
	# chime (1,9 s) dibiarkan selesai, baru node dibebaskan
	if _chime != null and _chime.playing:
		var left := SPARK_AT + CHIME.get_length() - _t
		if left > 0.0:
			await get_tree().create_timer(left + 0.05).timeout
	queue_free()


func _open_next() -> void:
	var packed := ResourceLoader.load_threaded_get(next_scene) as PackedScene
	if packed == null:
		push_error("IntensitechSplash: gagal memuat next_scene '%s'" % next_scene)
		return
	var tree := get_tree()
	if tree.current_scene == self:
		# splash sebagai main scene: jangan ikut dihapus change_scene, dibebaskan sendiri setelah fade
		tree.current_scene = null
	elif get_parent() != tree.root:
		# mode overlay: scene lama diganti, splash pindah ke root supaya tetap memudar di atas
		reparent(tree.root)
	tree.change_scene_to_packed(packed)
