class_name WorldLabel
extends Label3D
## Text out in the world (name tags, speech bubbles, signs, warnings) in the current UI style (UiStyles): its
## font, and in the pixel look sharp pixels (nearest filtering, sizes on the font's grid); always a dark outline
## and a colour from UiPalette for its kind. It restyles itself when a developer switches the style.
## Use it in place of Label3D, in a scene (attach this script) or in code (WorldLabel.new(), set kind before
## adding it). Scripts can still change modulate afterwards, e.g. to recolour a countdown.
## Text players must read (markers, name tags, warnings) sets `sharp`: it goes on the sharp text render layer, which
## PixelView draws over the pixelated 3D view so thin letters stay whole (but walls no longer hide it there). Signs
## and labels fixed to things stay in the world, pixelated with it.

# Declaring Default/Const variables
enum Kind { LABEL, SIGN, WARNING, DANGER } # plain text, amber sign, yellow warning, red alarm

@export var kind: Kind = Kind.LABEL # picks the colour
@export var sharp: bool = false: set = set_sharp # true: drawn crisp over the pixelated 3D view (PixelView)

# Declaring tracking variables
var _asked_size: int = 0 # px: the font size set before styling (the pixel look snaps it; others keep it)


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	_asked_size = font_size
	apply_style()
	modulate = color_for(kind)
	var styles: Node = get_node_or_null("/root/UiStyles")
	if styles != null:
		styles.style_changed.connect(_on_style_changed)


func apply_style() -> void:
	## This function gives the label the current style's font, size, outline and filtering (not its colour)
	var style: UiStyle = _current_style()
	font = style.world_font if style != null else UiPalette.FONT
	var pixel: bool = style == null or style.pixel_snap
	font_size = UiPalette.snap_size(_asked_size) if pixel else _asked_size
	outline_size = UiPalette.outline_for(font_size)
	outline_modulate = UiPalette.INK
	texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST if pixel else BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	# no alpha cut: the pixel font is already hard-edged, and a cut draws the outline and the text in the opaque pass,
	# where a see-through label (no_depth_test, e.g. the crate marker) can get its dark outline drawn over its letters
	alpha_cut = Label3D.ALPHA_CUT_DISABLED


func set_sharp(on: bool) -> void:
	## This function puts the label on the sharp text layer (drawn crisp over the pixelated view) or in the world
	# on: true for the sharp text layer
	sharp = on
	layers = PixelView.SHARP_LAYER if on else PixelView.WORLD_LAYER


func set_size(size: int) -> void:
	## This function changes the font size after the label is in the scene (the style still snaps it)
	# size: the size wanted, in px
	_asked_size = size
	apply_style()


static func color_for(label_kind: Kind) -> Color:
	## This function gives the text colour for a kind of label
	# label_kind: which kind
	match label_kind:
		Kind.SIGN:
			return UiPalette.ACCENT
		Kind.WARNING:
			return UiPalette.WARN
		Kind.DANGER:
			return UiPalette.BAD
	return UiPalette.TEXT


func _current_style() -> UiStyle:
	## This function gives the style in use (null if UiStyles isn't loaded, e.g. in a bare test)
	var styles: Node = get_node_or_null("/root/UiStyles")
	return styles.current if styles != null else null


func _on_style_changed(_style: UiStyle) -> void:
	## This function restyles the label when a developer switches the UI style
	# _style: the new style (read again through UiStyles)
	apply_style()
