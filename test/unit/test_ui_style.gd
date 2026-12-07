extends GdUnitTestSuite
## The pixel UI style: the project theme is the one UiTheme builds from UiPalette, scenes only use looks the
## theme has, nothing sets its own colours or sizes, PixelMeter lights the right segments in the right colour,
## and in-world text is a WorldLabel.

# Declaring Default/Const variables
const SCENE_DIRS := ["res://scenes"] # where UI and in-world labels live
const SCRIPT_DIRS := ["res://scripts"] # where labels get made in code

# Declaring tracking variables
var _theme: Theme # the theme the project uses
var _node: Node # the node made for the current test
var _developer_style: UiStyle # the look this computer started in (a developer may have saved the classic one)


func before() -> void:
	_theme = load(ProjectSettings.get_setting("gui/theme/custom"))
	_developer_style = UiStyles.current
	UiStyles.apply(UiStyles.STYLES[0]) # these tests check the pixel look


func after() -> void:
	UiStyles.apply(_developer_style)


func after_test() -> void:
	if _node != null:
		_node.free()
		_node = null


func _files(dirs: Array, extension: String) -> PackedStringArray:
	## This function lists every file with an extension under some folders
	# dirs: res:// folders to look in
	# extension: e.g. "tscn"
	var found := PackedStringArray()
	var todo: Array = dirs.duplicate()
	while not todo.is_empty():
		var dir: String = todo.pop_back()
		for sub in DirAccess.get_directories_at(dir):
			todo.append(dir.path_join(sub))
		for file in DirAccess.get_files_at(dir):
			if file.get_extension() == extension:
				found.append(dir.path_join(file))
	return found


# ---------------- the theme ----------------

func test_the_project_uses_the_built_theme() -> void:
	assert_str(ProjectSettings.get_setting("gui/theme/custom")).is_equal(UiTheme.THEME_PATH)
	assert_object(_theme.default_font).is_same(UiPalette.FONT)
	assert_int(_theme.default_font_size).is_equal(UiPalette.SIZE_TEXT)
	assert_that(_theme.get_color("font_color", "Label")).is_equal(UiPalette.TEXT)


func test_the_saved_theme_matches_the_palette() -> void:
	# if this fails, UiPalette or UiTheme changed: rerun tools/build_ui_theme.gd
	var built = UiTheme.build()
	for type in built.get_type_list():
		assert_str(_theme.get_type_variation_base(type)).is_equal(built.get_type_variation_base(type))
		for item in built.get_color_list(type):
			assert_that(_theme.get_color(item, type)).override_failure_message("%s/%s" % [type, item]).is_equal(built.get_color(item, type))
		for item in built.get_font_size_list(type):
			assert_int(_theme.get_font_size(item, type)).override_failure_message("%s/%s" % [type, item]).is_equal(built.get_font_size(item, type))
		for item in built.get_constant_list(type):
			assert_int(_theme.get_constant(item, type)).is_equal(built.get_constant(item, type))
		for item in built.get_stylebox_list(type):
			assert_bool(_theme.has_stylebox(item, type)).override_failure_message("%s/%s" % [type, item]).is_true()


func test_every_font_size_is_crisp() -> void:
	for type in _theme.get_font_size_type_list():
		for item in _theme.get_font_size_list(type):
			assert_int(_theme.get_font_size(item, type) % UiPalette.FONT_PIXEL).override_failure_message("%s/%s" % [type, item]).is_zero()


func test_the_panels_are_square() -> void:
	for type in ["PanelContainer", "Card", "Tile"]:
		var style: StyleBoxFlat = _theme.get_stylebox("panel", type)
		assert_int(style.corner_radius_top_left).is_zero()
		assert_bool(style.anti_aliasing).is_false()
		assert_int(style.border_width_bottom).is_equal(UiPalette.BORDER)


# ---------------- scenes ----------------

func test_scenes_only_use_looks_the_theme_has() -> void:
	var variation = RegEx.create_from_string('theme_type_variation = &"(\\w+)"')
	for path in _files(SCENE_DIRS, "tscn"):
		for found in variation.search_all(FileAccess.get_file_as_string(path)):
			var look = found.get_string(1)
			assert_str(_theme.get_type_variation_base(look)).override_failure_message("%s uses %s" % [path, look]).is_not_empty()


func test_no_scene_sets_its_own_colours_fonts_or_boxes() -> void:
	var override = RegEx.create_from_string("theme_override_(colors|fonts|font_sizes|styles)/")
	for path in _files(SCENE_DIRS, "tscn"):
		assert_object(override.search(FileAccess.get_file_as_string(path))).override_failure_message(path).is_null()


func test_every_label3d_in_a_scene_is_a_world_label() -> void:
	for path in _files(SCENE_DIRS, "tscn"):
		var text = FileAccess.get_file_as_string(path)
		for block in text.split("\n[node "):
			if not block.contains('type="Label3D"'):
				continue
			assert_bool(text.contains("res://scripts/ui/world_label.gd") and block.contains("script = ExtResource")) \
				.override_failure_message("%s: %s" % [path, block.get_slice("\n", 0)]).is_true()


func test_no_script_makes_a_plain_label3d() -> void:
	for path in _files(SCRIPT_DIRS, "gd"):
		assert_bool(FileAccess.get_file_as_string(path).contains("Label3D.new()")).override_failure_message(path).is_false()


# ---------------- PixelMeter ----------------

func test_the_meter_lights_a_segment_per_share() -> void:
	var meter = PixelMeter.new()
	_node = meter
	meter.segments = 10
	meter.max_value = 100.0
	meter.value = 0.0
	assert_int(meter.lit_segments()).is_equal(0)
	meter.value = 1.0
	assert_int(meter.lit_segments()).is_equal(1) # anything above empty still shows
	meter.value = 50.0
	assert_int(meter.lit_segments()).is_equal(5)
	meter.value = 100.0
	assert_int(meter.lit_segments()).is_equal(10)
	meter.value = 250.0
	assert_float(meter.value).is_equal(100.0) # held to the top


func test_the_meter_steps_green_yellow_red() -> void:
	var meter = PixelMeter.new()
	_node = meter
	meter.max_value = 5.0
	meter.value = 5.0
	assert_that(meter.current_color()).is_equal(UiPalette.GOOD)
	meter.value = 2.5
	assert_that(meter.current_color()).is_equal(UiPalette.WARN)
	meter.value = 1.0
	assert_that(meter.current_color()).is_equal(UiPalette.BAD)
	meter.auto_color = false
	meter.fill_color = UiPalette.ACCENT
	assert_that(meter.current_color()).is_equal(UiPalette.ACCENT)


# ---------------- WorldLabel ----------------

func test_a_world_label_gets_the_pixel_look() -> void:
	var label = WorldLabel.new()
	label.kind = WorldLabel.Kind.DANGER
	label.font_size = 36
	_node = label
	get_tree().root.add_child(label)
	assert_object(label.font).is_same(UiPalette.FONT)
	assert_int(label.font_size).is_equal(40) # snapped to the font's grid
	assert_int(label.outline_size).is_equal(10) # two font pixels
	assert_int(label.texture_filter).is_equal(BaseMaterial3D.TEXTURE_FILTER_NEAREST)
	assert_that(label.modulate).is_equal(UiPalette.BAD)


func test_each_kind_has_its_colour() -> void:
	assert_that(WorldLabel.color_for(WorldLabel.Kind.LABEL)).is_equal(UiPalette.TEXT)
	assert_that(WorldLabel.color_for(WorldLabel.Kind.SIGN)).is_equal(UiPalette.ACCENT)
	assert_that(WorldLabel.color_for(WorldLabel.Kind.WARNING)).is_equal(UiPalette.WARN)
	assert_that(WorldLabel.color_for(WorldLabel.Kind.DANGER)).is_equal(UiPalette.BAD)


# ---------------- swappable styles (UiStyles) ----------------

func test_the_classic_theme_matches_the_palette() -> void:
	# if this fails, UiPalette or UiTheme changed: rerun tools/build_ui_theme.gd
	var saved: Theme = load(UiTheme.CLASSIC_PATH)
	var built: Theme = UiTheme.build(false)
	for type in built.get_type_list():
		assert_str(saved.get_type_variation_base(type)).is_equal(built.get_type_variation_base(type))
		for item in built.get_color_list(type):
			assert_that(saved.get_color(item, type)).override_failure_message("%s/%s" % [type, item]).is_equal(built.get_color(item, type))


func test_both_styles_have_the_same_looks() -> void:
	# a scene's theme_type_variation must work in every style
	var pixel: Theme = UiStyles.STYLES[0].theme
	for style in UiStyles.STYLES:
		for type in pixel.get_type_variation_list("Label") + pixel.get_type_variation_list("Button") + pixel.get_type_variation_list("PanelContainer"):
			assert_str(style.theme.get_type_variation_base(type)).override_failure_message("%s lacks %s" % [style.style_name, type]).is_not_empty()


func test_the_default_style_is_the_pixel_one() -> void:
	assert_str(String(UiStyles.STYLES[0].style_name)).is_equal("pixel")
	assert_object(UiStyles.STYLES[0].theme).is_same(_theme)


func test_switching_styles_sets_the_root_theme_and_restyles_world_labels() -> void:
	var before: UiStyle = UiStyles.current
	var label := WorldLabel.new()
	label.font_size = 36
	_node = label
	get_tree().root.add_child(label)

	assert_bool(UiStyles.apply_named(&"classic")).is_true()
	assert_object(get_tree().root.theme).is_same(UiStyles.current.theme)
	assert_int(label.font_size).is_equal(36) # not snapped in the classic look
	assert_int(label.texture_filter).is_not_equal(BaseMaterial3D.TEXTURE_FILTER_NEAREST)

	assert_bool(UiStyles.apply_named(&"pixel")).is_true()
	assert_int(label.font_size).is_equal(40)
	assert_object(label.font).is_same(UiPalette.FONT)
	assert_bool(UiStyles.apply_named(&"nope")).is_false()
	UiStyles.apply(before)
