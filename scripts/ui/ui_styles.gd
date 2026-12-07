extends Node
## Autoload (UiStyles): the UI look in use. It sets the root window's theme and pixel settings from a UiStyle and
## tells in-world labels (WorldLabel) when the look changes. Developer-only: in debug builds F8 cycles the looks
## and the choice is remembered on this computer; release builds always use the first one (the pixel look).

signal style_changed(style: UiStyle) # the look just changed (WorldLabel restyles itself)

# Declaring Default/Const variables
const STYLES: Array[UiStyle] = [
	preload("res://assets/ui/styles/pixel.tres"),
	preload("res://assets/ui/styles/classic.tres"),
] # every look, the default first
const SWITCH_KEY := KEY_F8 # cycles the looks (debug builds only)
const SAVE_PATH := "user://dev_ui_style.cfg" # the developer's last choice

# Declaring tracking variables
var current: UiStyle = STYLES[0] # the look in use


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	var saved: StringName = _load_choice() if OS.is_debug_build() else &""
	apply(_find(saved) if _find(saved) != null else STYLES[0])


# Called for input nothing else used.
func _unhandled_key_input(event: InputEvent) -> void:
	# Guard case for release builds and other keys: the switch is for developers only
	if not OS.is_debug_build() or not event.is_pressed() or event.is_echo() or (event as InputEventKey).keycode != SWITCH_KEY:
		return
	var next: UiStyle = STYLES[(STYLES.find(current) + 1) % STYLES.size()]
	apply(next)
	_save_choice(next.style_name)
	print("UI style: ", next.style_name)
	get_viewport().set_input_as_handled()


func apply(style: UiStyle) -> void:
	## This function makes a look the one in use: the root theme, the pixel settings, then tells the labels
	# style: the look to use
	current = style
	var root: Window = get_tree().root
	root.theme = style.theme
	root.snap_2d_transforms_to_pixel = style.pixel_snap
	root.snap_2d_vertices_to_pixel = style.pixel_snap
	root.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST if style.pixel_snap \
		else Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR
	style_changed.emit(style)


func apply_named(style_name: StringName) -> bool:
	## This function switches to a look by its name, and says if there is one by that name
	# style_name: like &"pixel" or &"classic"
	var style: UiStyle = _find(style_name)
	# Guard case for an unknown name
	if style == null:
		return false
	apply(style)
	return true


func fade(rect: CanvasItem) -> void:
	## This function gives a full-screen fade the current look's material (dithered steps in the pixel look)
	# rect: the fade, usually a ColorRect whose alpha gets tweened
	rect.material = current.fade_material


func _find(style_name: StringName) -> UiStyle:
	## This function finds a look by its name (null if there is none)
	# style_name: the look's style_name
	for style in STYLES:
		if style.style_name == style_name:
			return style
	return null


func _load_choice() -> StringName:
	## This function reads the developer's last choice on this computer (empty if none)
	var config := ConfigFile.new()
	# Guard case for no saved choice yet
	if config.load(SAVE_PATH) != OK:
		return &""
	return StringName(config.get_value("ui", "style", ""))


func _save_choice(style_name: StringName) -> void:
	## This function remembers the developer's choice on this computer
	# style_name: the look now in use
	var config := ConfigFile.new()
	config.set_value("ui", "style", String(style_name))
	config.save(SAVE_PATH)
