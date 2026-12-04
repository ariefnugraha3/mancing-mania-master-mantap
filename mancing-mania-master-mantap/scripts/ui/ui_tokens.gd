class_name UiTokens
extends RefCounted
## Design tokens for the "Warm Sunday Afternoon" UI (GDD 167).
## The generated Theme and every UI script read colors, spacing and type sizes
## from here, so the look can only be changed in one place.
##
## Revision 6.1 ("cozy warung card" UI): the colours follow the diorama
## palette of VISUAL_STYLE_GUIDE.md (vanilla, flour, crust, caramel, cocoa,
## pastel teal), shapes are rounder and every pressable thing has a soft
## darker lip under it, like a wooden price tag or a toy button.

# Colors (Pop-Comic Sticker UI — clean ivory paper, deep espresso ink, lively comic accents)
const CREAM_50 := Color("fffdf8")        # crisp warm milk-white surface
const CREAM_100 := Color("fff7e6")       # bright sunlit cream card
const PAPER_200 := Color("f5e6cc")       # soft warm oat well / inactive surface
const INK_900 := Color("261812")         # crisp espresso comic ink (text & outlines)
const INK_700 := Color("6b5447")         # soft cocoa secondary text
const LAKE_500 := Color("27a89a")        # fresh tropical teal accent
const GRASS_500 := Color("58b957")       # lively leaf-pop success accent
const SUN_500 := Color("ffca3a")         # bright comic mango yellow highlight
const TERRACOTTA_500 := Color("ff6b42")  # juicy coral-orange primary CTA
const RED_500 := Color("ef4d4d")         # punchy comic cherry danger
const BLUE_400 := Color("4ea5e6")        # cheerful sky-splash info

# Edges and depth: crisp espresso comic ink outlines & snappy hard shadows.
const EDGE_CREAM := Color("261812")      # uniform comic ink rim on buttons, chips and cards
const EDGE_PAPER := Color("b6936e")      # soft warm rim for quiet inner wells and tracks
const SHADOW := Color(0.149, 0.094, 0.071, 0.24)
const BACKDROP := Color(0.11, 0.07, 0.05, 0.56)
const FOCUS_RING := SUN_500

# Spacing (GDD 167.4): the allowed steps on an 8 px base.
const SPACE_4 := 4
const SPACE_8 := 8
const SPACE_12 := 12
const SPACE_16 := 16
const SPACE_24 := 24
const SPACE_32 := 32
const SPACE_48 := 48

const RADIUS_PANEL := 26
const RADIUS_BUTTON := 22
const RADIUS_CHIP := 26
const BORDER_WIDTH := 3
## The chunky ink lip under every pressable surface (px); a pressed button
## sinks cleanly by LIP - LIP_PRESSED.
const LIP := 7
const LIP_PRESSED := 2

# Typefaces (GDD 167.3, revision 6.3): two licensed font files shipped with
# their licences (LICENSES.md). Fredoka, round and warm, carries all running
# text; Chewy, a bouncy cartoon face, is the comic voice of big titles and
# painted-sign text.
const FONT_BODY_FILE := "res://assets/fonts/Fredoka-Variable.ttf"
const FONT_DISPLAY_FILE := "res://assets/fonts/Chewy-Regular.ttf"
## The licence that travels with each font file; both are packed into every
## build and shown on the in-game LICENSES page.
const FONT_BODY_LICENSE_FILE := "res://assets/fonts/Fredoka-OFL.txt"
const FONT_DISPLAY_LICENSE_FILE := "res://assets/fonts/Chewy-LICENSE.txt"
## Fredoka is a variable font (weight axis 300-700) whose default instance is
## Light, so every cut names its weight.
const FONT_WEIGHT_REGULAR := 500
const FONT_WEIGHT_BOLD := 600

# Type scale at the reference resolution (GDD 167.3): desktop / portrait.
const FONT_HERO := 44
const FONT_HERO_PORTRAIT := 36
const FONT_SCREEN_TITLE := 32
const FONT_SCREEN_TITLE_PORTRAIT := 28
const FONT_HEADER := 24
const FONT_HEADER_PORTRAIT := 22
const FONT_BODY := 18
const FONT_SMALL := 16
const FONT_BUTTON := 20

# Touch targets (GDD 92, 167.8)
const TOUCH_TARGET_MIN := 48
const TOUCH_TARGET_PREFERRED := 56

# Motion (snappy cartoon squash & bounce)
const PRESS_SCALE := 0.95
const PRESS_SEC := 0.06
const RELEASE_OVERSHOOT := 1.045
const RELEASE_SEC := 0.12
const TRANSITION_SEC := 0.18
const MODAL_SEC := 0.22

# Theme type variations produced by the UI generator.
const TYPE_TITLE := &"TitleLabel"
const TYPE_SCREEN_TITLE := &"ScreenTitleLabel"
const TYPE_HEADER := &"HeaderLabel"
const TYPE_SMALL := &"SmallLabel"
const TYPE_CTA_BUTTON := &"CtaButton"
const TYPE_DANGER_BUTTON := &"DangerButton"
## Revision 6.1 variations.
const TYPE_ACCENT_BUTTON := &"AccentButton"
const TYPE_ROUND_BUTTON := &"RoundButton"
const TYPE_RIBBON_PANEL := &"RibbonPanel"
const TYPE_RIBBON_LABEL := &"RibbonLabel"
const TYPE_NAME_TAG := &"NameTagLabel"
const TYPE_SECTION := &"SectionLabel"
const TYPE_CARD_PANEL := &"CardPanel"
const TYPE_WELL_PANEL := &"WellPanel"


## A duel banner's headline box: two lines of the headline, text at its foot.
const BANNER_TITLE_HEIGHT := 104.0


## Places a duel banner: the headline may wrap to two lines on a phone, so it
## sits at the bottom of a two-line box and the body line starts under it.
## A headline that needs more room grows upward, never over the body.
static func place_banner(title: Label, body: Label, top: float, width: float) -> void:
	fit_banner_title(title, width)
	title.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	title.grow_vertical = Control.GROW_DIRECTION_BEGIN
	place_at(title, Rect2(0.0, top, width, BANNER_TITLE_HEIGHT))
	body.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	place_at(body, Rect2(0.0, top + BANNER_TITLE_HEIGHT + 4.0, width, 72.0))


## Shrinks a banner headline so its longest word fits inside `width` and it
## never overflows horizontally or past two lines on a narrow phone.
static func fit_banner_title(title: Label, width: float) -> void:
	if width <= 0.0 or title.text == "" or not title.has_meta(&"_base_font_size"):
		return
	UiSkin.fit_wrapped(title, maxf(width - float(SPACE_24), 1.0), int(title.get_meta(&"_base_font_size")), 18, 2)


## Puts `control` at `rect` of its parent (revision 6.12). The rect goes into
## the anchors and offsets, never into `size`: a wrapping label whose text is
## set before the first layout (width 0) measures one letter per line, and a
## size written while it is that tall stays that tall for good. That dropped
## each duel's fish name to the bottom of the screen. Written as offsets, the
## box takes its own size back as soon as the text has a width to wrap in.
static func place_at(control: Control, rect: Rect2) -> void:
	control.set_anchors_preset(Control.PRESET_TOP_LEFT)
	control.offset_left = rect.position.x
	control.offset_top = rect.position.y
	control.offset_right = rect.end.x
	control.offset_bottom = rect.end.y


## Anchors a control to a layout preset at its full minimum size.
## Godot's own "minimum size" preset mode ignores custom_minimum_size, which
## leaves a larger control hanging off its anchor; sizing first and keeping
## that size puts it exactly where the preset says.
static func anchor_at(control: Control, preset: Control.LayoutPreset) -> void:
	control.reset_size()
	control.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_KEEP_SIZE)


## High Contrast HUD (GDD 189.4): stronger panels, outlines and borders.
## World art never changes.
static func is_high_contrast() -> bool:
	return bool(GameState.get_setting(&"high_contrast_hud"))


## MOBILE HANDEDNESS (GDD 189.12): left-handed layouts swap the side clusters.
static func is_left_handed() -> bool:
	return str(GameState.get_setting(&"mobile_handedness")) == "left"


## Border width of a HUD element, thicker in High Contrast.
static func hud_border(base: int) -> int:
	return base + 2 if is_high_contrast() else base


## Light text with a cocoa outline for labels drawn over the 3D scene, in the
## bold cut with a soft drop shadow (GDD 167.4).
static func outline_text(label: Label, font_size: int, color: Color = CREAM_50, outline: int = 9) -> void:
	label.set_meta(&"_base_font_size", font_size)
	label.add_theme_font_override(&"font", UiSkin.bold_font())
	label.add_theme_font_size_override(&"font_size", DisplaySettings.text_size(font_size))
	if is_high_contrast():
		outline += 4
	label.add_theme_color_override(&"font_color", color)
	label.add_theme_color_override(&"font_outline_color", INK_900)
	label.add_theme_constant_override(&"outline_size", outline)
	label.add_theme_color_override(&"font_shadow_color", Color(INK_900, 0.85))
	label.add_theme_constant_override(&"shadow_offset_x", 1)
	label.add_theme_constant_override(&"shadow_offset_y", maxi(2, font_size / 11))
	label.add_theme_constant_override(&"shadow_outline_size", outline)
