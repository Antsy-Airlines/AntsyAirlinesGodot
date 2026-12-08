extends RefCounted
## The HUD's look in one place, styled like airline signage: navy panels with an amber boarding-pass stripe,
## departure-board amber for titles, seatbelt-sign icons, and two fonts (Lilita One for titles and numbers,
## Nunito for reading). Everything here is static, so a HUD script just preloads this file.

# Declaring Default/Const variables
const DISPLAY_FONT := preload("res://assets/fonts/LilitaOne-Regular.ttf") # chunky titles, signs and numbers
const BODY_FONT := preload("res://assets/fonts/body.tres") # readable text (Nunito semi-bold)
const BOLD_FONT := preload("res://assets/fonts/body_bold.tres") # readable text that needs to stand out
const PANEL_STYLE := preload("res://scenes/ui/hud_panel_style.tres") # the shared panel

const NAVY := Color(0.05, 0.08, 0.16, 0.9) # panel background
const BOARD := Color(0.03, 0.04, 0.07, 0.94) # departure-board background, darker than a panel
const AMBER := Color(0.98, 0.7, 0.2) # departure-board amber: titles and the panel stripe
const TEXT := Color(0.96, 0.95, 0.9) # main text
const MUTED := Color(0.68, 0.73, 0.82) # notes and labels
const DANGER := Color(1.0, 0.36, 0.3) # crash threats
const WARN := Color(0.98, 0.7, 0.2) # passenger problems (the same amber)
const INFO := Color(0.42, 0.78, 1.0) # radio calls and other heads-ups
const GOOD := Color(0.38, 0.86, 0.45) # all good


static func icon(icon_name: String) -> Texture2D:
	## This function gives one of the HUD icons in assets/ui/icons (white, so it can be tinted with modulate)
	# icon_name: the file name without .svg, e.g. "door" or "seatbelt"
	return load("res://assets/ui/icons/%s.svg" % icon_name) as Texture2D


static func panel(accent: Color = AMBER, background: Color = NAVY) -> StyleBoxFlat:
	## This function makes a panel like the shared one, with its own stripe colour
	# accent: the boarding-pass stripe on the left
	# background: the panel colour
	var style: StyleBoxFlat = PANEL_STYLE.duplicate()
	style.border_color = accent
	style.bg_color = background
	return style


static func board_panel() -> StyleBoxFlat:
	## This function makes a departure-board panel: near black, square-ish, with a thin amber rule along the bottom
	var style = StyleBoxFlat.new()
	style.bg_color = BOARD
	style.set_corner_radius_all(6)
	style.border_width_bottom = 2
	style.border_color = Color(AMBER, 0.6)
	style.content_margin_left = 14.0
	style.content_margin_right = 14.0
	style.content_margin_top = 6.0
	style.content_margin_bottom = 6.0
	style.shadow_color = Color(0, 0, 0, 0.3)
	style.shadow_size = 6
	style.shadow_offset = Vector2(0, 2)
	return style


static func label(text: String, size: int, color: Color = TEXT, display: bool = false) -> Label:
	## This function makes a HUD label that ignores the mouse
	# text: what it says
	# size: font size
	# color: text colour
	# display: true for the chunky display font, false for the body font
	var l = Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", DISPLAY_FONT if display else BODY_FONT)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


static func icon_rect(icon_name: String, size: float, color: Color = TEXT) -> TextureRect:
	## This function makes a tinted icon that keeps its shape at any size
	# icon_name: see icon()
	# size: width and height in pixels
	# color: the tint
	var r = TextureRect.new()
	r.texture = icon(icon_name)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = Vector2(size, size)
	r.modulate = color
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r
