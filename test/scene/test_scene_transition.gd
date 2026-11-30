extends GdUnitTestSuite
## The scene transition autoload: it starts clear, fades to black (with the drifting clouds) and back,
## and stays out of the way of mouse clicks.


func after_test() -> void:
	await SceneTransition._fade_to(0.0)
	SceneTransition.fade_rect.visible = false


func test_starts_clear_and_hidden() -> void:
	assert_bool(SceneTransition.playing).is_false()
	assert_bool(SceneTransition.fade_rect.visible).is_false()
	assert_float(SceneTransition.fade_rect.material.get_shader_parameter("fade")).is_equal(0.0)
	assert_int(SceneTransition.fade_rect.mouse_filter).is_equal(Control.MOUSE_FILTER_IGNORE)


func test_fades_to_black_and_back() -> void:
	SceneTransition.fade_rect.visible = true
	await SceneTransition._fade_to(1.0)
	assert_float(SceneTransition.fade_rect.material.get_shader_parameter("fade")).is_equal(1.0)
	await SceneTransition._fade_to(0.0)
	assert_float(SceneTransition.fade_rect.material.get_shader_parameter("fade")).is_equal(0.0)
