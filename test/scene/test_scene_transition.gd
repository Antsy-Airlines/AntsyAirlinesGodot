extends GdUnitTestSuite
## The scene transition autoload: it starts clear, fades to black (with the drifting clouds) and back,
## and stays out of the way of mouse clicks.


var _old_textures: Array[Texture2D] = [] # the autoload's cloud pictures before each test


func before_test() -> void:
	_old_textures = SceneTransition.cloud_textures.duplicate()


func after_test() -> void:
	await SceneTransition._fade_to(0.0)
	SceneTransition._show(false)
	SceneTransition.playing = false
	SceneTransition.cloud_textures = _old_textures
	SceneTransition._build_clouds()


func test_starts_clear_and_hidden() -> void:
	assert_bool(SceneTransition.playing).is_false()
	assert_bool(SceneTransition.fade_rect.visible).is_false()
	assert_float(SceneTransition.fade_rect.material.get_shader_parameter("fade")).is_equal(0.0)
	assert_int(SceneTransition.fade_rect.mouse_filter).is_equal(Control.MOUSE_FILTER_IGNORE)


func test_cover_stays_black_until_reveal() -> void:
	SceneTransition.cover()
	await await_millis(int(SceneTransition.fade_seconds * 1000) + 200)
	assert_bool(SceneTransition.playing).is_true()
	assert_bool(SceneTransition.fade_rect.visible).is_true()
	assert_float(SceneTransition.fade_rect.material.get_shader_parameter("fade")).is_equal(1.0)

	await SceneTransition.reveal(0.1, 0.2)
	assert_bool(SceneTransition.playing).is_false()
	assert_bool(SceneTransition.fade_rect.visible).is_false()
	assert_float(SceneTransition.fade_rect.material.get_shader_parameter("fade")).is_equal(0.0)


func test_fades_to_black_and_back() -> void:
	SceneTransition.fade_rect.visible = true
	await SceneTransition._fade_to(1.0)
	assert_float(SceneTransition.fade_rect.material.get_shader_parameter("fade")).is_equal(1.0)
	await SceneTransition._fade_to(0.0)
	assert_float(SceneTransition.fade_rect.material.get_shader_parameter("fade")).is_equal(0.0)


func test_real_cloud_pictures_replace_the_shader_clouds() -> void:
	var image = Image.create(64, 32, false, Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	SceneTransition.cloud_textures = [ImageTexture.create_from_image(image)]
	SceneTransition._build_clouds()
	await await_idle_frame()
	assert_int(SceneTransition.cloud_layer.get_child_count()).is_equal(SceneTransition.cloud_count)
	assert_bool(SceneTransition.fade_rect.material.get_shader_parameter("show_clouds")).is_false()

	# they show and fade in with the black, then hide with it
	SceneTransition.cover(0.2)
	await await_millis(400)
	assert_bool(SceneTransition.cloud_layer.visible).is_true()
	var cloud: TextureRect = SceneTransition.cloud_layer.get_child(0)
	assert_float(cloud.modulate.a).is_greater(0.3) # the farthest cloud is the faintest (0.4 once covered)
	await SceneTransition.reveal(0.0, 0.2)
	assert_bool(SceneTransition.cloud_layer.visible).is_false()


func test_without_pictures_the_shader_draws_the_clouds() -> void:
	SceneTransition.cloud_textures = []
	SceneTransition._build_clouds()
	await await_idle_frame()
	assert_int(SceneTransition.cloud_layer.get_child_count()).is_equal(0)
	assert_bool(SceneTransition.fade_rect.material.get_shader_parameter("show_clouds")).is_true()
