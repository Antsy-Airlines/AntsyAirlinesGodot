class_name UiPalette
extends RefCounted
## The UI's colours, fonts and sizes: one place for the pixel look (Silkscreen, flat panels, hard edges).
## The project theme (assets/ui/theme/antsy_theme.tres) is built from these by tools/build_ui_theme.gd, so
## change a value here and rerun the tool rather than editing the theme by hand.
## Scripts use these directly for colours that change at runtime (a bar going red, a crash header).

# Declaring Default/Const variables
const FONT: FontFile = preload("res://assets/ui/fonts/Silkscreen-Regular.ttf") # every piece of text
const FONT_BOLD: FontFile = preload("res://assets/ui/fonts/Silkscreen-Bold.ttf") # headings and titles
const FONT_PIXEL := 8 # px: Silkscreen's pixel grid; it is only crisp at multiples of this

const SIZE_TEXT := 16 # px: body text, HUD labels, buttons
const SIZE_LARGE := 24 # px: results lines, the main buttons
const SIZE_HEADING := 32 # px: menu titles, the lobby code, the payout
const SIZE_TITLE := 48 # px: the game title, LANDED / CRASHED
const BORDER := 2 # px: every panel, button and box edge
const SHADOW := 2 # px: the drop shadow under text, down and right

const INK := Color(0.05, 0.055, 0.07) # near black: text shadows, outlines, meter backs
const PANEL := Color(0.08, 0.085, 0.105, 0.9) # HUD panels over the world
const CARD := Color(0.08, 0.085, 0.105, 1.0) # menus and the results report
const TILE := Color(0.13, 0.14, 0.17, 1.0) # boxes inside a card
const EDGE := Color(0.86, 0.84, 0.77) # bright borders (cards, focus)
const EDGE_DIM := Color(0.27, 0.28, 0.33) # quiet borders (HUD panels, tiles, hairlines)
const BUTTON := Color(0.19, 0.2, 0.25) # plain buttons
const BUTTON_HOVER := Color(0.27, 0.29, 0.35) # plain buttons under the mouse
const BUTTON_DOWN := Color(0.13, 0.14, 0.17) # plain buttons held down, and disabled ones
const FIELD := Color(0.04, 0.045, 0.06) # text boxes

const TEXT := Color(0.94, 0.92, 0.85) # normal text: warm off-white
const MUTED := Color(0.56, 0.57, 0.62) # hints, captions, disabled text
const ACCENT := Color(1.0, 0.72, 0.2) # the game's amber: codes, money, primary buttons, signs
const ACCENT_HOVER := Color(1.0, 0.82, 0.42) # primary buttons under the mouse
const ACCENT_DOWN := Color(0.82, 0.55, 0.1) # primary buttons held down
const GOOD := Color(0.42, 0.86, 0.36) # healthy bars, LANDED, bonuses
const WARN := Color(1.0, 0.8, 0.2) # half-way bars, warnings that can wait a moment
const BAD := Color(0.95, 0.3, 0.25) # empty bars, CRASHED, errors, the open door
const CELL_HOVER := Color(1.0, 1.0, 1.0) # pure white: the border of the picker cell under the mouse
const STRUCK := Color(0.42, 0.43, 0.48) # values struck through after a crash
const ITEM_FOOD := Color(1.0, 0.86, 0.25) # food, named in a passenger's request (yellow)
const ITEM_DRINK := Color(0.35, 0.7, 1.0) # drinks, named in a passenger's request (blue)
const ITEM_COLORS := {"food": ITEM_FOOD, "water": ITEM_DRINK} # item -> its colour (new food and drinks join here)

const METER_GOOD := 0.6 # fraction full at or above which a meter is green
const METER_WARN := 0.3 # fraction full at or above which a meter is yellow (red below)


static func meter_color(amount: float) -> Color:
	## This function gives a meter's colour in three hard steps (no blending, to keep the flat look)
	# amount: how full it is, 0 to 1
	if amount >= METER_GOOD:
		return GOOD
	if amount >= METER_WARN:
		return WARN
	return BAD


static func item_color(item: String) -> Color:
	## This function gives the colour an item is named in (plain text colour for an item not listed)
	# item: like "food" or "water"
	return ITEM_COLORS.get(item, TEXT)


static func snap_size(size: int) -> int:
	## This function rounds a font size to the nearest crisp one (a multiple of the font's pixel grid)
	# size: the size asked for, in px
	return maxi(FONT_PIXEL, roundi(float(size) / FONT_PIXEL) * FONT_PIXEL)


static func outline_for(size: int) -> int:
	## This function gives the outline for in-world text of a size: two font pixels wide (thinner outlines of an
	## aliased font come out torn and offset from the letters)
	# size: the font size, in px
	return maxi(2, floori(2.0 * size / FONT_PIXEL))
