extends GdUnitTestSuite
## The pixelated 3D view (PixelView, made by UiStyles): the pixel look draws the 3D as big pixels whose size follows
## the window, the classic look keeps it sharp, dithering is off by default, and the layer sits under every HUD so
## the UI stays sharp.

# Declaring Default/Const variables
const SCENE_DIRS := ["res://scenes"] # where the HUD layers live

# Declaring tracking variables
var _developer_style: UiStyle # the look this computer started in (put back after the suite)


func before() -> void:
	_developer_style = UiStyles.current


func after() -> void:
	UiStyles.apply(_developer_style)


func test_block_size_follows_the_window_height() -> void:
	assert_int(PixelView.block_for(1080, 360)).is_equal(3)
	assert_int(PixelView.block_for(720, 360)).is_equal(2)
	assert_int(PixelView.block_for(2160, 360)).is_equal(6)
	assert_int(PixelView.block_for(1000, 360)).is_equal(3) # rounded to whole screen pixels
	assert_int(PixelView.block_for(200, 360)).is_equal(1) # never below one
	assert_int(PixelView.block_for(1080, 0)).is_equal(1) # no rows: sharp


func test_the_pixel_look_pixelates_the_3d() -> void:
	UiStyles.apply_named(&"pixel")
	var view: PixelView = UiStyles.view
	assert_object(view).is_not_null()
	assert_bool(view.is_on()).is_true()
	assert_int(view.lines).is_equal(UiStyles.current.view_lines)
	var material: ShaderMaterial = view.get_node("Picture").material
	assert_float(material.get_shader_parameter("block")).is_equal(float(view.block()))
	assert_float(material.get_shader_parameter("color_levels")).is_equal(0.0) # dithering off by default
	# its own copy: changing the block size leaves the style's material alone
	assert_object(material).is_not_same(UiStyles.current.view_material)


func test_the_classic_look_keeps_the_3d_sharp() -> void:
	UiStyles.apply_named(&"classic")
	assert_bool(UiStyles.view.is_on()).is_false()
	UiStyles.apply_named(&"pixel")
	assert_bool(UiStyles.view.is_on()).is_true()


func test_the_debug_button_cycles_the_rows() -> void:
	UiStyles.apply_named(&"pixel")
	var view: PixelView = UiStyles.view
	view.cycle_lines()
	assert_int(view.lines).is_equal(PixelView.LINE_CHOICES[1])
	UiStyles.apply_named(&"pixel") # applying the look again goes back to its rows
	assert_int(view.lines).is_equal(UiStyles.current.view_lines)


func test_it_sits_under_every_hud() -> void:
	# every CanvasLayer in a scene must draw over the pixel layer, or its UI would get pixelated
	var todo: Array = SCENE_DIRS.duplicate()
	while not todo.is_empty():
		var dir: String = todo.pop_back()
		for sub in DirAccess.get_directories_at(dir):
			todo.append(dir.path_join(sub))
		for file in DirAccess.get_files_at(dir):
			if file.get_extension() != "tscn":
				continue
			var text = FileAccess.get_file_as_string(dir.path_join(file))
			for found in RegEx.create_from_string("(?m)^layer = (-?\\d+)").search_all(text):
				assert_int(found.get_string(1).to_int()).override_failure_message(
						"%s has a CanvasLayer at %s, under the pixel layer" % [file, found.get_string(1)]) \
						.is_greater(PixelView.LAYER)
	assert_int(UiStyles.view.layer).is_equal(PixelView.LAYER)


# ---------------- sharp world text ----------------

func test_text_to_read_goes_on_the_sharp_layer() -> void:
	var plain := WorldLabel.new()
	var marker := WorldMarker.new()
	var sharp := WorldLabel.new()
	sharp.sharp = true
	assert_int(plain.layers).is_equal(PixelView.WORLD_LAYER) # signs and fixed labels pixelate with the world
	assert_int(marker.layers).is_equal(PixelView.SHARP_LAYER)
	assert_int(sharp.layers).is_equal(PixelView.SHARP_LAYER)
	sharp.sharp = false
	assert_int(sharp.layers).is_equal(PixelView.WORLD_LAYER)
	for node in [plain, marker, sharp]:
		node.free()


func test_the_overlay_camera_draws_the_sharp_text_while_pixelated() -> void:
	var camera := Camera3D.new()
	add_child(camera)
	camera.global_position = Vector3(1, 2, 3)
	camera.fov = 70.0
	camera.make_current()
	var view: PixelView = UiStyles.view

	# pixelated: the game camera skips the sharp layer and the overlay camera copies it
	UiStyles.apply_named(&"pixel")
	view._follow_camera()
	assert_bool(camera.get_cull_mask_value(PixelView.SHARP_LAYER_NUMBER)).is_false()
	assert_int(view.text_camera().cull_mask).is_equal(PixelView.SHARP_LAYER)
	assert_vector(view.text_camera().global_position).is_equal_approx(Vector3(1, 2, 3), Vector3.ONE * 0.001)
	assert_float(view.text_camera().fov).is_equal(70.0)
	assert_bool(view.get_node("SharpText").visible).is_true()

	# sharp look: the game camera draws the text itself
	UiStyles.apply_named(&"classic")
	assert_bool(camera.get_cull_mask_value(PixelView.SHARP_LAYER_NUMBER)).is_true()
	assert_bool(view.get_node("SharpText").visible).is_false()
	camera.free()


func test_see_through_labels_keep_their_colour() -> void:
	# an alpha cut drew a see-through label's dark outline over its letters (black crate markers)
	UiStyles.apply_named(&"pixel")
	var marker := WorldMarker.new()
	marker.see_through = true
	add_child(marker)
	assert_int(marker.alpha_cut).is_equal(Label3D.ALPHA_CUT_DISABLED)
	marker.free()
