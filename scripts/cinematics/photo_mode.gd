extends Node
## Photo mode (autoload): press P to leave your ant where it stands and fly a free camera around it.
##   mouse: look   WASD: move   Q/E: down/up   Shift: faster   wheel: zoom (field of view)   Z/X: roll
##   1-4: filter (none, golden, noir, vivid)   F: depth of field on what's in the middle   H: hide the help
##   Enter or F12: save a picture to the screenshots folder   P or Esc: back to the game
## Only this computer changes: the room keeps playing (a shared game can't pause for one player), so photo mode
## locks your own ant in place like a cutscene does and hides your HUD. The camera stays within REACH metres of
## where you entered, so it can't be used to scout. It won't open during a cutscene or with no ant to leave.

signal photo_mode_changed(active: bool)
signal photo_saved(path: String)

# Declaring Default/Const variables
const REACH := 30.0 # metres the camera may fly from where photo mode began
const SPEED := 4.0 # metres per second
const FAST := 3.0 # x speed with Shift
const LOOK := 0.0025 # radians per pixel of mouse movement
const FOV_MIN := 15.0
const FOV_MAX := 100.0
const FILTERS := ["NONE", "GOLDEN", "NOIR", "VIVID"]
const SHOTS_DIR := "user://screenshots"
const FILTER_SHADER := """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform int mode = 0;
void fragment() {
	vec3 c = texture(screen_tex, SCREEN_UV).rgb;
	float grey = dot(c, vec3(0.299, 0.587, 0.114));
	if (mode == 1) { c = mix(c, c * vec3(1.12, 1.0, 0.82), 0.9); c = pow(c, vec3(0.95)); }
	else if (mode == 2) { c = vec3(smoothstep(0.05, 0.95, grey)); }
	else if (mode == 3) { c = clamp(mix(vec3(grey), c, 1.45), 0.0, 1.0); c = smoothstep(vec3(0.0), vec3(1.0), c); }
	float edge = smoothstep(0.45, 1.0, length(SCREEN_UV - vec2(0.5)) * 1.35);
	c *= 1.0 - edge * (mode == 0 ? 0.0 : 0.35);
	COLOR = vec4(c, 1.0);
}
"""

# Declaring tracking variables
var allow_headless_preview := false
var active: bool = false
var camera: Camera3D # the free camera (only while active)
var filter: int = 0 # index into FILTERS
var depth_of_field: bool = false
var _anchor: Vector3 # where photo mode began: the camera stays within REACH of it
var _yaw: float = 0.0
var _pitch: float = 0.0
var _roll: float = 0.0
var _previous_camera: Camera3D
var _previous_mouse: Input.MouseMode
var _player: Node3D
var _locked: Dictionary = {} # node -> {"physics": bool, "input": bool, "process": bool} to put back
var _hidden_layers: Dictionary = {} # CanvasLayer -> was visible
var _ui: CanvasLayer # filter + help, ours
var _filter_rect: ColorRect
var _help: Label
var _flash: ColorRect


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# A headless preview can exercise camera and UI logic, but cannot capture images.
	if DisplayServer.get_name() == "headless" and not allow_headless_preview:
		set_process(false)
		set_process_unhandled_input(false)
		return
	_build_ui()
	set_process(false)


# ---------------- in and out ----------------

func can_enter() -> bool:
	## This function says if photo mode may open now: our ant is here, a 3D view shows, and no cutscene plays
	if active or _ui == null:
		return false
	var view = get_viewport().get_camera_3d()
	if view == null or view.name == "CinematicCamera":
		return false
	return _my_player() != null


func enter() -> void:
	if not can_enter():
		return
	_player = _my_player()
	_previous_camera = get_viewport().get_camera_3d()
	_previous_mouse = Input.mouse_mode
	_lock(_player)
	_hide_hud()

	camera = Camera3D.new()
	camera.name = "PhotoCamera"
	camera.fov = _previous_camera.fov
	camera.near = 0.05
	camera.attributes = CameraAttributesPractical.new()
	get_tree().root.add_child(camera)
	camera.global_transform = _previous_camera.global_transform
	var euler = _previous_camera.global_basis.get_euler()
	_pitch = euler.x
	_yaw = euler.y
	_roll = 0.0
	_anchor = camera.global_position
	camera.make_current()

	active = true
	_ui.visible = true
	_help.visible = true
	set_filter(0)
	set_depth_of_field(false)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	set_process(true)
	photo_mode_changed.emit(true)


func leave() -> void:
	if not active:
		return
	active = false
	set_process(false)
	_ui.visible = false
	if is_instance_valid(_previous_camera) and _previous_camera.is_inside_tree():
		_previous_camera.make_current()
	if is_instance_valid(camera):
		camera.queue_free()
	camera = null
	_unlock()
	_show_hud()
	Input.mouse_mode = _previous_mouse
	photo_mode_changed.emit(false)


func _my_player() -> Node3D:
	var scene = get_tree().current_scene
	if scene == null or multiplayer.multiplayer_peer == null:
		return null
	return scene.get_node_or_null(str(multiplayer.get_unique_id())) as Node3D


func _lock(player: Node) -> void:
	# our ant stands still and ignores the keys, like during a cutscene
	_locked.clear()
	for node in [player, player.get_node_or_null("CameraPivot"), player.get_node_or_null("Interactor")]:
		if node == null:
			continue
		_locked[node] = {"physics": node.is_physics_processing(), "input": node.is_processing_unhandled_input(), "process": node.is_processing()}
		node.set_physics_process(false)
		node.set_process_unhandled_input(false)
		if node != player:
			node.set_process(node.name == "CameraPivot" and node.is_processing()) # the seated view keeps following
	if _locked.has(player):
		player.set_process(_locked[player]["process"])


func _unlock() -> void:
	for node in _locked:
		if is_instance_valid(node) and node.is_inside_tree():
			node.set_physics_process(_locked[node]["physics"])
			node.set_process_unhandled_input(_locked[node]["input"])
			node.set_process(_locked[node]["process"])
	_locked.clear()
	_player = null


func _hide_hud() -> void:
	_hidden_layers.clear()
	for layer in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if layer == _ui or not layer.visible:
			continue
		_hidden_layers[layer] = true
		layer.visible = false


func _show_hud() -> void:
	for layer in _hidden_layers:
		if is_instance_valid(layer):
			layer.visible = true
	_hidden_layers.clear()


# ---------------- flying the camera ----------------

func _process(delta: float) -> void:
	# the scene changed under us (the round ended, we left the lobby): back out cleanly
	if not is_instance_valid(camera) or not is_instance_valid(_player) or not _player.is_inside_tree():
		leave()
		return
	var real_delta := delta / maxf(Engine.time_scale, 0.01) # slow motion doesn't slow the camera
	var move := Vector3(
		float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A)),
		float(Input.is_key_pressed(KEY_E)) - float(Input.is_key_pressed(KEY_Q)),
		float(Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_W)))
	var speed := SPEED * (FAST if Input.is_key_pressed(KEY_SHIFT) else 1.0)
	_roll += (float(Input.is_key_pressed(KEY_Z)) - float(Input.is_key_pressed(KEY_X))) * real_delta * 0.8
	var look := Basis.from_euler(Vector3(_pitch, _yaw, 0.0))
	var spot := camera.global_position + look * move * speed * real_delta
	camera.global_transform = Transform3D(look * Basis(Vector3.FORWARD, _roll), clamp_to_reach(spot, _anchor))
	if depth_of_field:
		_focus()


static func clamp_to_reach(spot: Vector3, anchor: Vector3) -> Vector3:
	## This function keeps a point within REACH metres of where photo mode began
	var away := spot - anchor
	return anchor + away.limit_length(REACH)


func _focus() -> void:
	# focus on whatever sits in the middle of the picture
	var from := camera.global_position
	var to := from - camera.global_basis.z * 200.0
	var hit := camera.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to))
	var distance := 200.0 if hit.is_empty() else from.distance_to(hit.position)
	var attrs := camera.attributes as CameraAttributesPractical
	attrs.dof_blur_far_distance = distance + maxf(distance * 0.6, 2.0)
	attrs.dof_blur_far_transition = maxf(distance * 0.8, 2.0)
	attrs.dof_blur_near_distance = maxf(distance * 0.4, 0.1)
	attrs.dof_blur_near_transition = maxf(distance * 0.3, 0.1)


func set_filter(index: int) -> void:
	filter = posmod(index, FILTERS.size())
	(_filter_rect.material as ShaderMaterial).set_shader_parameter("mode", filter)
	_filter_rect.visible = filter != 0
	_update_help()


func set_depth_of_field(on: bool) -> void:
	depth_of_field = on
	if is_instance_valid(camera):
		var attrs := camera.attributes as CameraAttributesPractical
		attrs.dof_blur_far_enabled = on
		attrs.dof_blur_near_enabled = on
		attrs.dof_blur_amount = 0.12
	_update_help()


# ---------------- keys ----------------

func _unhandled_input(event: InputEvent) -> void:
	if not active and event.is_action_pressed("photo_mode") and can_enter():
		get_viewport().set_input_as_handled()
		enter()


func _input(event: InputEvent) -> void:
	# while active, every key and the mouse are ours (nothing reaches the HUD menus or the ant)
	if not active:
		return
	get_viewport().set_input_as_handled()
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_yaw -= event.relative.x * LOOK
		_pitch = clampf(_pitch - event.relative.y * LOOK, -1.5, 1.5)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			camera.fov = clampf(camera.fov - 3.0, FOV_MIN, FOV_MAX)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			camera.fov = clampf(camera.fov + 3.0, FOV_MIN, FOV_MAX)
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_P, KEY_ESCAPE:
				leave()
			KEY_1, KEY_2, KEY_3, KEY_4:
				set_filter(event.keycode - KEY_1)
			KEY_F:
				set_depth_of_field(not depth_of_field)
			KEY_H:
				_help.visible = not _help.visible
			KEY_R:
				_roll = 0.0
				camera.fov = _previous_camera.fov if is_instance_valid(_previous_camera) else 70.0
			KEY_ENTER, KEY_KP_ENTER, KEY_F12:
				take_photo()


# ---------------- saving a picture ----------------

func take_photo() -> String:
	## This function saves what the camera sees (with the filter, without the help) and flashes; returns the path
	if DisplayServer.get_name() == "headless":
		return "" # No rendered frame is available for capture.
	var help_was := _help.visible
	_help.visible = false
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	_help.visible = help_was
	DirAccess.make_dir_recursive_absolute(SHOTS_DIR)
	var stamp := Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
	var path := "%s/antsy_%s_%03d.png" % [SHOTS_DIR, stamp, Time.get_ticks_msec() % 1000]
	if image == null or image.save_png(path) != OK:
		push_warning("Photo mode: could not save " + path)
		return ""
	_flash.modulate.a = 0.8
	create_tween().tween_property(_flash, "modulate:a", 0.0, 0.35)
	_help.text = _help_text() + "\nSaved " + ProjectSettings.globalize_path(path)
	photo_saved.emit(path)
	return path


# ---------------- the overlay ----------------

func _build_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.name = "PhotoModeLayer"
	_ui.layer = 120
	add_child(_ui)
	_filter_rect = ColorRect.new()
	_filter_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = FILTER_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = shader
	_filter_rect.material = mat
	_ui.add_child(_filter_rect)
	_filter_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash = ColorRect.new()
	_flash.color = Color.WHITE
	_flash.modulate.a = 0.0
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_flash)
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_help = Label.new()
	_help.add_theme_font_size_override("font_size", 15)
	_help.add_theme_color_override("font_color", Color(0.92, 0.94, 0.98))
	_help.add_theme_color_override("font_shadow_color", Color.BLACK)
	_help.add_theme_constant_override("shadow_offset_x", 1)
	_help.add_theme_constant_override("shadow_offset_y", 1)
	_help.position = Vector2(28, 24)
	_ui.add_child(_help)
	_ui.visible = false
	_update_help()


func _help_text() -> String:
	return "PHOTO MODE  (the game keeps running)\n" + \
		"Mouse look  ·  WASD move  ·  Q/E down/up  ·  Shift faster  ·  Wheel zoom  ·  Z/X roll  ·  R reset\n" + \
		"1-4 filter: %s  ·  F depth of field: %s  ·  H hide this\n" % [FILTERS[filter], "ON" if depth_of_field else "OFF"] + \
		"Enter / F12 save picture  ·  P / Esc back to the game"


func _update_help() -> void:
	if _help != null:
		_help.text = _help_text()
