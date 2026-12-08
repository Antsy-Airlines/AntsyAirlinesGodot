class_name SpeechBubble
extends Sprite3D
## A speech bubble out in the world that can colour and bold single words (BBCode), which a Label3D can't.
## It draws a RichTextLabel into its own small SubViewport and shows that picture facing the camera, in the current
## UI style like a WorldLabel (font, dark outline, crisp pixels in the pixel look). The text sits on the bottom edge,
## centred, so the node's position is where the bubble's last line rests; long lines wrap at WIDTH.
## Type text out with visible_characters (it counts letters, not BBCode tags). The picture is only redrawn while
## the bubble is shown, and only the rows the text fills are shown (fit), so the sprite is as tall as its text.
## (A billboard's get_aabb is grown to cover every turn, so ask text_height() for how tall the text really is.)

# Declaring Default/Const variables
const WIDTH := 640 # px: widest line before it wraps
const HEIGHT := 320 # px: room for the wrapped lines, growing up from the bottom
const WORLD_PIXEL := 0.005 # metres per px, the same as a Label3D's default so the text keeps its size
const BOLD_EMBOLDEN := 0.6 # how much thicker bold is drawn for a style without its own bold font
const PAD := 8 # px kept clear around the text, so its outline is never cut off

@export var font_size: int = 32 # px of the text (the pixel look snaps it to the font's grid)
@export_multiline var text: String = "": set = set_text # BBCode

# Declaring tracking variables
static var _tags: RegEx = null # finds BBCode tags (see plain_text)
var visible_characters: int = -1: set = set_visible_characters # letters shown (-1 = all)
var _viewport: SubViewport # where the text is drawn
var _label: RichTextLabel # the text itself
var _used: int = 0 # px: rows of the picture shown (the text and its padding)


# Called when the bubble is made, before the scene's values are applied.
func _init() -> void:
	billboard = BaseMaterial3D.BILLBOARD_ENABLED
	pixel_size = WORLD_PIXEL
	region_enabled = true # only the rows the text fills (see fit)
	layers = PixelView.SHARP_LAYER # drawn crisp over the pixelated view, so the letters stay whole

	_viewport = SubViewport.new()
	_viewport.name = "Viewport"
	_viewport.size = Vector2i(WIDTH, HEIGHT)
	_viewport.transparent_bg = true
	_viewport.disable_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_viewport, false, Node.INTERNAL_MODE_FRONT)

	_label = RichTextLabel.new()
	_label.name = "Text"
	_label.bbcode_enabled = true
	_label.scroll_active = false
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_label.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING # words don't jump lines while typing
	_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in [SIDE_LEFT, SIDE_TOP]:
		_label.set_offset(side, PAD)
	for side in [SIDE_RIGHT, SIDE_BOTTOM]:
		_label.set_offset(side, -PAD)
	_viewport.add_child(_label)
	fit()


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	texture = _viewport.get_texture()
	apply_style()
	_label.text = text
	_label.visible_characters = visible_characters
	visibility_changed.connect(_on_visibility_changed)
	_on_visibility_changed()
	var styles: Node = get_node_or_null("/root/UiStyles")
	if styles != null:
		styles.style_changed.connect(_on_style_changed)


func set_text(value: String) -> void:
	## This function changes the bubble's text (BBCode), all of it shown unless visible_characters is set after
	# value: the new text
	text = value
	if _label != null:
		_label.text = value
		fit()


func set_visible_characters(count: int) -> void:
	## This function shows only the first letters of the text (tags don't count), for typing it out
	# count: letters to show (-1 = all)
	visible_characters = count
	if _label != null:
		_label.visible_characters = count


func shown_text() -> String:
	## This function gives the letters on show right now, without tags
	var plain = plain_text(text)
	return plain if visible_characters < 0 else plain.left(visible_characters)


static func plain_text(bbcode: String) -> String:
	## This function takes the BBCode tags out of a text, leaving the letters a reader sees (and that get typed out)
	# bbcode: the text with tags, like "[b]hi[/b]"
	# made once and shared: any [tag], [tag=value] or [/tag]
	if _tags == null:
		_tags = RegEx.create_from_string("\\[/?[a-z_]+(=[^\\]]*)?\\]")
	return _tags.sub(bbcode, "", true)


func fit() -> void:
	## This function shows only the bottom rows of the picture that the text fills, with the text's last line resting on
	## the node, so the bubble is as tall as its text (what Interactable.marker_over floats the E marker over)
	var used = clampi(ceili(_label.get_content_height()) + 2 * PAD, 2 * PAD, HEIGHT)
	_used = used
	region_rect = Rect2(0, HEIGHT - used, WIDTH, used)
	offset = Vector2(0, used / 2.0 - PAD)


func text_height() -> float:
	## This function gives how far the text reaches above the node, in metres
	return (_used - PAD) * pixel_size


func apply_style() -> void:
	## This function gives the text the current style's font (and a bold one), size, outline and filtering
	var style: UiStyle = _current_style()
	var font: Font = style.world_font if style != null and style.world_font != null else UiPalette.FONT
	var pixel: bool = style == null or style.pixel_snap
	var size: int = UiPalette.snap_size(font_size) if pixel else font_size

	_label.add_theme_font_override(&"normal_font", font)
	_label.add_theme_font_override(&"bold_font", bold_for(font))
	for kind in [&"normal_font_size", &"bold_font_size"]:
		_label.add_theme_font_size_override(kind, size)
	_label.add_theme_color_override(&"default_color", UiPalette.TEXT)
	_label.add_theme_color_override(&"font_outline_color", UiPalette.INK)
	_label.add_theme_constant_override(&"outline_size", UiPalette.outline_for(size))

	_viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST if pixel \
			else Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR
	texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST if pixel else BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED # keeps the fade smooth (a cut would pop the text off half way)
	fit()


static func bold_for(font: Font) -> Font:
	## This function gives the bold version of a font: the game font's own bold, or a thickened copy of any other
	# font: the normal font
	if font == UiPalette.FONT:
		return UiPalette.FONT_BOLD
	var bold := FontVariation.new()
	bold.base_font = font
	bold.variation_embolden = BOLD_EMBOLDEN
	return bold


func _current_style() -> UiStyle:
	## This function gives the style in use (null if UiStyles isn't loaded, e.g. in a bare test)
	var styles: Node = get_node_or_null("/root/UiStyles")
	return styles.current if styles != null else null


func _on_visibility_changed() -> void:
	## This function redraws the text every frame only while the bubble is shown
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if is_visible_in_tree() \
			else SubViewport.UPDATE_DISABLED


func _on_style_changed(_style: UiStyle) -> void:
	## This function restyles the bubble when a developer switches the UI style
	# _style: the new style (read again through UiStyles)
	apply_style()
