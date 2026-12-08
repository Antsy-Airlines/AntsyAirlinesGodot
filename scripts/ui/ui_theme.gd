class_name UiTheme
extends RefCounted
## Builds the UI themes from UiPalette. The pixel look: Silkscreen everywhere, square panels with hard 2 px
## borders, flat buttons that sink when pressed, and no anti-aliasing. The classic look: the same colours and
## variations with Godot's smooth default font and softly rounded boxes.
## tools/build_ui_theme.gd saves both (THEME_PATH, CLASSIC_PATH); UiStyles picks which one the game uses.
## Scenes pick a look with theme_type_variation (the names below) instead of overriding colours and sizes.

# Declaring Default/Const variables
const THEME_PATH := "res://assets/ui/theme/antsy_theme.tres" # where the pixel theme is saved (project.godot's theme)
const CLASSIC_PATH := "res://assets/ui/theme/antsy_theme_classic.tres" # where the classic theme is saved
const CLASSIC_RADIUS := 6 # px: corner rounding of the classic look's boxes

# Label looks: variation name -> [font size, colour, bold]
const LABELS := {
	"MutedLabel": [UiPalette.SIZE_TEXT, UiPalette.MUTED, false], # hints and captions
	"AccentLabel": [UiPalette.SIZE_TEXT, UiPalette.ACCENT, false], # amber info (cargo count, stats)
	"DangerLabel": [UiPalette.SIZE_TEXT, UiPalette.BAD, false], # errors, a countdown about to run out
	"LargeLabel": [UiPalette.SIZE_LARGE, UiPalette.TEXT, false], # results lines, status lines
	"LargeAccentLabel": [UiPalette.SIZE_LARGE, UiPalette.ACCENT, false], # the code in the lobby menu
	"HeadingLabel": [UiPalette.SIZE_HEADING, UiPalette.TEXT, true], # menu titles, the payout name
	"HeadingAccentLabel": [UiPalette.SIZE_HEADING, UiPalette.ACCENT, true], # the lobby code, the payout
	"HeadingDangerLabel": [UiPalette.SIZE_HEADING, UiPalette.BAD, true], # the payout after a crash
	"TitleLabel": [UiPalette.SIZE_TITLE, UiPalette.TEXT, true], # the game title
	"GoodTitleLabel": [UiPalette.SIZE_TITLE, UiPalette.GOOD, true], # LANDED
	"DangerTitleLabel": [UiPalette.SIZE_TITLE, UiPalette.BAD, true], # GAME OVER, CRASHED
}


# Declaring tracking variables
static var _pixel: bool = true # the look being built right now (build() sets it)
static var _classic_bold: FontVariation # the classic look's bold font, shared by every variation of one build


static func build(pixel: bool = true) -> Theme:
	## This function builds a whole theme from the palette
	# pixel: true for the pixel look, false for the classic one
	_pixel = pixel
	_classic_bold = null
	var theme := Theme.new()
	theme.default_font = UiPalette.FONT if pixel else null # null: Godot's default font
	theme.default_font_size = UiPalette.SIZE_TEXT

	_add_labels(theme)
	_add_panels(theme)
	_add_buttons(theme)
	_add_line_edits(theme)
	_add_rich_text(theme)
	_pixel = true
	return theme


static func bold_font() -> Font:
	## This function gives the bold font of the look being built
	if _pixel:
		return UiPalette.FONT_BOLD
	if _classic_bold == null:
		_classic_bold = FontVariation.new() # no base font: it emboldens Godot's default font
		_classic_bold.variation_embolden = 0.8
	return _classic_bold


static func box(bg: Color, edge: Color = Color.TRANSPARENT, margin_x: int = 0, margin_y: int = 0) -> StyleBoxFlat:
	## This function makes one box: square and hard-edged in the pixel look, softly rounded in the classic one
	# bg: the fill
	# edge: the border colour (transparent for none)
	# margin_x: px of room left and right of the content
	# margin_y: px of room above and below the content
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.anti_aliasing = not _pixel
	style.set_corner_radius_all(0 if _pixel else CLASSIC_RADIUS)
	if edge.a > 0.0:
		style.border_color = edge
		style.set_border_width_all(UiPalette.BORDER)
	style.content_margin_left = margin_x
	style.content_margin_right = margin_x
	style.content_margin_top = margin_y
	style.content_margin_bottom = margin_y
	return style


static func _add_labels(theme: Theme) -> void:
	## This function sets up plain labels (off-white with a hard drop shadow) and their variations
	# theme: the theme being built
	theme.set_color("font_color", "Label", UiPalette.TEXT)
	theme.set_color("font_shadow_color", "Label", UiPalette.INK)
	theme.set_constant("shadow_offset_x", "Label", UiPalette.SHADOW)
	theme.set_constant("shadow_offset_y", "Label", UiPalette.SHADOW)
	theme.set_constant("line_spacing", "Label", floori(UiPalette.FONT_PIXEL / 2.0))

	for variation in LABELS:
		var look: Array = LABELS[variation]
		theme.set_type_variation(variation, "Label")
		theme.set_font_size("font_size", variation, look[0])
		theme.set_color("font_color", variation, look[1])
		if look[2]:
			theme.set_font("font", variation, bold_font())


static func _add_panels(theme: Theme) -> void:
	## This function sets up the HUD panel (the default), menu cards, the tiles inside them and small badges
	# theme: the theme being built
	theme.set_stylebox("panel", "PanelContainer", box(UiPalette.PANEL, UiPalette.EDGE_DIM, 12, 8))

	theme.set_type_variation("Card", "PanelContainer")
	theme.set_stylebox("panel", "Card", box(UiPalette.CARD, UiPalette.EDGE, 32, 24))

	theme.set_type_variation("DangerCard", "PanelContainer")
	theme.set_stylebox("panel", "DangerCard", box(UiPalette.CARD, UiPalette.BAD, 32, 24)) # the results after a crash

	theme.set_type_variation("Tile", "PanelContainer")
	theme.set_stylebox("panel", "Tile", box(UiPalette.TILE, UiPalette.EDGE_DIM, 12, 8))

	theme.set_type_variation("Badge", "PanelContainer")
	theme.set_stylebox("panel", "Badge", box(UiPalette.TILE, UiPalette.ACCENT, 6, 0)) # the "?" on the admin button


static func _add_buttons(theme: Theme) -> void:
	## This function sets up plain buttons, the amber primary button and borderless text buttons
	# theme: the theme being built
	_button_look(theme, "Button", UiPalette.SIZE_TEXT, UiPalette.TEXT, UiPalette.BUTTON, UiPalette.BUTTON_HOVER, UiPalette.BUTTON_DOWN)

	theme.set_type_variation("PrimaryButton", "Button")
	_button_look(theme, "PrimaryButton", UiPalette.SIZE_LARGE, UiPalette.INK, UiPalette.ACCENT, UiPalette.ACCENT_HOVER, UiPalette.ACCENT_DOWN)

	# text-only buttons: Quit (muted) and Leave lobby (red), brightening under the mouse
	for variation in ["GhostButton", "DangerButton"]:
		var colour: Color = UiPalette.MUTED if variation == "GhostButton" else UiPalette.BAD
		theme.set_type_variation(variation, "Button")
		var empty = StyleBoxEmpty.new()
		empty.content_margin_top = 4
		empty.content_margin_bottom = 4
		for state in ["normal", "hover", "pressed", "focus", "disabled"]:
			theme.set_stylebox(state, variation, empty)
		theme.set_color("font_color", variation, colour)
		theme.set_color("font_hover_color", variation, colour.lightened(0.35))
		theme.set_color("font_pressed_color", variation, colour)
		theme.set_color("font_focus_color", variation, colour.lightened(0.35))

	_add_picker_cells(theme)


static func _add_picker_cells(theme: Theme) -> void:
	## This function sets up the item picker's cells: a quiet border that turns white under the mouse, and the
	## green (bought, owned) and red (refused) borders a cell swaps to
	# theme: the theme being built
	var looks := { # variation -> [normal border, hover border]
		"PickerCell": [UiPalette.EDGE_DIM, UiPalette.CELL_HOVER],
		"PickerCellGood": [UiPalette.GOOD, UiPalette.GOOD],
		"PickerCellBad": [UiPalette.BAD, UiPalette.BAD],
	}
	for variation in looks:
		var edges: Array = looks[variation]
		theme.set_type_variation(variation, "Button")
		theme.set_stylebox("normal", variation, box(UiPalette.TILE, edges[0]))
		theme.set_stylebox("hover", variation, box(UiPalette.TILE, edges[1]))
		theme.set_stylebox("pressed", variation, box(UiPalette.BUTTON_DOWN, edges[1]))
		theme.set_stylebox("hover_pressed", variation, box(UiPalette.BUTTON_DOWN, edges[1]))
		theme.set_stylebox("disabled", variation, box(UiPalette.BUTTON_DOWN, edges[0]))
		theme.set_stylebox("focus", variation, StyleBoxEmpty.new()) # mouse only: no focus ring


static func _button_look(theme: Theme, type: String, size: int, text: Color, bg: Color, hover: Color, down: Color) -> void:
	## This function gives a button type its boxes and text colours; pressed ones sink by one border
	# theme: the theme being built
	# type: "Button" or a variation of it
	# size: font size in px
	# text: the label colour
	# bg: the normal fill
	# hover: the fill under the mouse
	# down: the fill while held (and when disabled)
	theme.set_font_size("font_size", type, size)
	theme.set_stylebox("normal", type, box(bg, UiPalette.INK, 16, 8))
	theme.set_stylebox("hover", type, box(hover, UiPalette.EDGE, 16, 8))
	theme.set_stylebox("focus", type, box(Color.TRANSPARENT, UiPalette.EDGE))

	var pressed = box(down, UiPalette.INK, 16, 8)
	pressed.content_margin_top += UiPalette.BORDER # the label drops a step, like a key going down
	pressed.content_margin_bottom -= UiPalette.BORDER
	theme.set_stylebox("pressed", type, pressed)
	theme.set_stylebox("disabled", type, box(UiPalette.BUTTON_DOWN, UiPalette.INK, 16, 8))

	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		theme.set_color(state, type, text)
	theme.set_color("font_disabled_color", type, UiPalette.MUTED)


static func _add_line_edits(theme: Theme) -> void:
	## This function sets up text boxes (dark, dim edge, amber edge while typing) and the amber code box
	# theme: the theme being built
	theme.set_stylebox("normal", "LineEdit", box(UiPalette.FIELD, UiPalette.EDGE_DIM, 12, 8))
	theme.set_stylebox("focus", "LineEdit", box(Color.TRANSPARENT, UiPalette.ACCENT))
	theme.set_stylebox("read_only", "LineEdit", box(UiPalette.FIELD, UiPalette.EDGE_DIM, 12, 8))
	theme.set_color("font_color", "LineEdit", UiPalette.TEXT)
	theme.set_color("font_uneditable_color", "LineEdit", UiPalette.MUTED)
	theme.set_color("font_placeholder_color", "LineEdit", UiPalette.MUTED)
	theme.set_color("caret_color", "LineEdit", UiPalette.ACCENT)
	theme.set_color("selection_color", "LineEdit", Color(UiPalette.ACCENT, 0.35))
	theme.set_constant("caret_width", "LineEdit", UiPalette.BORDER)

	theme.set_type_variation("AccentLineEdit", "LineEdit")
	theme.set_color("font_color", "AccentLineEdit", UiPalette.ACCENT)


static func _add_rich_text(theme: Theme) -> void:
	## This function sets up rich text (the results values) and its large variation
	# theme: the theme being built
	if _pixel:
		theme.set_font("normal_font", "RichTextLabel", UiPalette.FONT)
	theme.set_font("bold_font", "RichTextLabel", bold_font())
	theme.set_color("default_color", "RichTextLabel", UiPalette.TEXT)
	theme.set_color("font_shadow_color", "RichTextLabel", UiPalette.INK)
	theme.set_constant("shadow_offset_x", "RichTextLabel", UiPalette.SHADOW)
	theme.set_constant("shadow_offset_y", "RichTextLabel", UiPalette.SHADOW)

	theme.set_type_variation("LargeRichText", "RichTextLabel")
	theme.set_font_size("normal_font_size", "LargeRichText", UiPalette.SIZE_LARGE)
	theme.set_font_size("bold_font_size", "LargeRichText", UiPalette.SIZE_LARGE)
