class_name PixelView
extends CanvasLayer
## The PSX look for the whole 3D view: a full-screen rect on a layer under every HUD whose shader
## (assets/ui/shaders/pixel_view.gdshader) redraws the finished 3D picture as big hard-edged pixels. The UI above it
## stays sharp. The UiStyles autoload makes one (none on a dedicated server) and sets it from the current UiStyle:
## its view_material (null: the 3D stays sharp) and view_lines (how many rows of big pixels fill the window's height).
## The block size follows the window: window height / lines, rounded to whole screen pixels so every block is the
## same size. Debug runs get a button (F9) to try other line counts.
## Thin letters would break up into big pixels, so text players must read (WorldLabel.sharp, markers, speech
## bubbles) sits on its own render layer (SHARP_LAYER): while pixelated, the game camera skips that layer and a
## second camera, copying it every frame, draws only that layer at full resolution on an overlay just above the
## pixels. Walls don't hide that text then (the second camera sees nothing else). Sharp, the game camera draws it.

# Declaring Default/Const variables
const LAYER := -100 # under every HUD (they use 1 and up), still over the 3D
const SHARP_LAYER_NUMBER := 20 # render layer "Sharp text" (project settings): world text drawn crisp over the pixels
const SHARP_LAYER := 1 << (SHARP_LAYER_NUMBER - 1) # that layer as a mask
const WORLD_LAYER := 1 # render layer 1: everything else
const LINE_CHOICES: Array[int] = [360, 270, 540, 216] # rows the debug button cycles through, the usual first

# Declaring tracking variables
var lines: int = 360 # rows of big pixels the window's height is split into
var _rect: ColorRect = null # the full-screen rect the shader draws on
var _material: ShaderMaterial = null # our own copy of the style's material (its block size is ours to change)
var _text_layer: CanvasLayer = null # holds the sharp text picture, just over the pixels
var _text_view: SubViewport = null # draws the sharp text layer only, in the same world, see-through elsewhere
var _text_camera: Camera3D = null # follows the game camera, sees only the sharp text layer


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	layer = LAYER
	_rect = ColorRect.new()
	_rect.name = "Picture"
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_rect)
	_build_text_overlay()
	UiHider.keep(self) # the 3D picture itself, not UI: it stays while the UI is hidden (H)
	get_window().size_changed.connect(_update_block)
	RenderingServer.frame_pre_draw.connect(_follow_camera) # after every node moved its camera this frame
	DebugPanel.add_action(self, "Next 3D pixel size", cycle_lines, is_on)


func _exit_tree() -> void:
	if RenderingServer.frame_pre_draw.is_connected(_follow_camera):
		RenderingServer.frame_pre_draw.disconnect(_follow_camera)


func apply(style: UiStyle) -> void:
	## This function takes a look's 3D view settings: its material (null keeps the 3D sharp) and its line count
	# style: the look in use
	_material = style.view_material.duplicate() if style.view_material != null else null
	_rect.material = _material
	lines = style.view_lines
	visible = _material != null
	_update_block()
	_follow_camera()


func is_on() -> bool:
	## This function says if the 3D view is pixelated right now
	return visible


func block() -> int:
	## This function gives the size of one big pixel right now, in screen pixels
	return block_for(get_window().size.y, lines)


static func block_for(height: int, rows: int) -> int:
	## This function says how many screen pixels one big pixel takes, so `rows` of them fill a height (at least 1)
	# height: the window's height in screen pixels
	# rows: how many rows of big pixels
	# Guard case for no rows asked for: no pixelation
	if rows <= 0:
		return 1
	return maxi(1, roundi(float(height) / rows))


func cycle_lines() -> void:
	## This function tries the next line count (the debug panel's button)
	lines = LINE_CHOICES[(LINE_CHOICES.find(lines) + 1) % LINE_CHOICES.size()]
	_update_block()
	print("3D pixel rows: %d (block %d px)" % [lines, block()])


func text_camera() -> Camera3D:
	## This function gives the camera that draws the sharp text over the pixels (for tests)
	return _text_camera


func _update_block() -> void:
	## This function gives the shader the block size for the window's current height
	# Guard case for a sharp look (no material)
	if _material == null:
		return
	_material.set_shader_parameter("block", float(block()))


func _build_text_overlay() -> void:
	## This function makes the sharp text overlay: a see-through view of the same world that only draws SHARP_LAYER
	_text_layer = CanvasLayer.new()
	_text_layer.name = "SharpText"
	_text_layer.layer = LAYER + 1 # over the pixels, under every HUD
	add_child(_text_layer)

	_text_view = SubViewport.new()
	_text_view.name = "View"
	_text_view.transparent_bg = true
	_text_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_text_view.positional_shadow_atlas_size = 0 # text casts no shadows
	_text_layer.add_child(_text_view) # shares the game's world (own_world_3d stays off)

	_text_camera = Camera3D.new()
	_text_camera.name = "Camera"
	_text_camera.cull_mask = SHARP_LAYER
	_text_camera.environment = Environment.new() # a clear background (see-through), no sky, glow or fog
	_text_view.add_child(_text_camera)
	_text_camera.current = true

	var picture = TextureRect.new()
	picture.name = "Picture"
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.texture = _text_view.get_texture()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_SCALE
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_text_layer.add_child(picture)


func _follow_camera() -> void:
	## This function shows the sharp text layer the right way for the look: while pixelated, the game camera skips
	## it and the overlay camera takes the game camera's place; while sharp, the game camera draws it itself
	var game_camera: Camera3D = get_viewport().get_camera_3d() # the camera the player sees through right now
	var overlay: bool = visible and game_camera != null
	_text_layer.visible = overlay
	_text_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if overlay else SubViewport.UPDATE_DISABLED

	# Guard case for no camera (a menu scene)
	if game_camera == null:
		return
	game_camera.set_cull_mask_value(SHARP_LAYER_NUMBER, not overlay)

	# Guard case for the sharp look: the game camera draws the text itself
	if not overlay:
		return
	if _text_view.size != get_window().size:
		_text_view.size = get_window().size
	_text_camera.global_transform = game_camera.global_transform
	_text_camera.projection = game_camera.projection
	_text_camera.fov = game_camera.fov
	_text_camera.size = game_camera.size
	_text_camera.near = game_camera.near
	_text_camera.far = game_camera.far
	_text_camera.keep_aspect = game_camera.keep_aspect
	_text_camera.h_offset = game_camera.h_offset
	_text_camera.v_offset = game_camera.v_offset
	_text_camera.frustum_offset = game_camera.frustum_offset
