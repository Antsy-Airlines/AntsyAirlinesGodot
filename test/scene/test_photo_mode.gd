extends GdUnitTestSuite
## Photo mode (the PhotoMode autoload) in the real airport without a network: P opens a free camera where the view
## was, our ant stands still and the HUD hides; the camera stays within reach; filters, depth of field and saving
## a picture; and leaving puts everything back. It never opens during a cutscene or without our ant.

# Getting References for the helpers
const TestWorld := preload("res://test/helpers/test_world.gd") # current scene with the airport
const PhotoScript := preload("res://scripts/cinematics/photo_mode.gd")

# Declaring tracking variables
var _world # fresh airport for each test
var _photo # the autoload
var _player # our ant


func before_test() -> void:
	_world = TestWorld.new()
	_photo = PhotoScript.new()
	_photo.allow_headless_preview = true
	_world.root.add_child(_photo)
	_player = _world.add_player(1, Vector3(0, 1, 0))
	await await_idle_frame()
	var view := Camera3D.new()
	_world.root.add_child(view)
	view.make_current()


func after_test() -> void:
	_photo.leave()
	_world.close()
	await await_idle_frame()


func test_p_opens_a_free_camera_where_the_view_was() -> void:
	var view: Camera3D = get_viewport().get_camera_3d()
	assert_bool(_photo.can_enter()).is_true()
	var press := InputEventAction.new()
	press.action = "photo_mode"
	press.pressed = true
	_photo._unhandled_input(press)
	assert_bool(_photo.active).is_true()
	assert_object(get_viewport().get_camera_3d()).is_same(_photo.camera)
	assert_vector(_photo.camera.global_position).is_equal_approx(view.global_position, Vector3.ONE * 0.01)


func test_our_ant_stands_still_and_the_hud_hides() -> void:
	var hud := CanvasLayer.new()
	_world.root.add_child(hud)
	_photo.enter()
	assert_bool(_player.is_physics_processing()).is_false()
	assert_bool(hud.visible).is_false()
	_photo.leave()
	assert_bool(_player.is_physics_processing()).is_true()
	assert_bool(hud.visible).is_true()
	assert_bool(get_viewport().get_camera_3d() != null and get_viewport().get_camera_3d().name != "PhotoCamera").is_true()


func test_the_camera_stays_within_reach() -> void:
	var anchor := Vector3(1, 2, 3)
	assert_vector(PhotoScript.clamp_to_reach(anchor + Vector3(5, 0, 0), anchor)).is_equal(anchor + Vector3(5, 0, 0))
	var far: Vector3 = PhotoScript.clamp_to_reach(anchor + Vector3(0, 0, 100), anchor)
	assert_float(far.distance_to(anchor)).is_equal_approx(PhotoScript.REACH, 0.001)


func test_not_during_a_cutscene() -> void:
	var cinematic := Camera3D.new()
	cinematic.name = "CinematicCamera"
	_world.root.add_child(cinematic)
	cinematic.make_current()
	assert_bool(_photo.can_enter()).is_false()
	_photo.enter()
	assert_bool(_photo.active).is_false()


func test_not_without_our_ant() -> void:
	_player.free()
	assert_bool(_photo.can_enter()).is_false()


func test_filters_and_depth_of_field() -> void:
	_photo.enter()
	_photo.set_filter(2)
	assert_str(PhotoScript.FILTERS[_photo.filter]).is_equal("NOIR")
	assert_bool(_photo._filter_rect.visible).is_true()
	_photo.set_filter(4) # wraps around
	assert_int(_photo.filter).is_equal(0)
	assert_bool(_photo._filter_rect.visible).is_false()
	_photo.set_depth_of_field(true)
	assert_bool((_photo.camera.attributes as CameraAttributesPractical).dof_blur_far_enabled).is_true()


func test_saves_a_picture() -> void:
	_photo.enter()
	assert_bool(_photo.active).is_true()
	var path: String = await _photo.take_photo()
	if DisplayServer.get_name() == "headless":
		assert_str(path).is_empty()
		return
	assert_str(path).starts_with("user://screenshots/antsy_")
	assert_bool(FileAccess.file_exists(path)).is_true()
	assert_bool(_photo._help.text.contains("Saved")).is_true()
	DirAccess.remove_absolute(path)


func test_leaves_by_itself_when_our_ant_goes_away() -> void:
	_photo.enter()
	_player.queue_free()
	await await_idle_frame()
	await await_idle_frame()
	assert_bool(_photo.active).is_false()
