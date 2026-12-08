extends GdUnitTestSuite
## Settings: mouse sensitivity, volumes and fullscreen are applied, saved and loaded again; the settings window
## changes them; and it opens from the title screen and from the in-game Esc menu.

# Declaring Default/Const variables
const TEST_PATH := "user://settings_test.cfg"
const TitleScene := preload("res://scenes/ui/title_screen.tscn")
const HudScene := preload("res://scenes/ui/lobby_hud.tscn")

# Declaring tracking variables
var _old: Dictionary # the autoload's settings before each test
var _node: Node # a screen made for the test


func before_test() -> void:
	_old = {"path": GameSettings.save_path, "sensitivity": GameSettings.sensitivity, "master": GameSettings.master_volume,
		"music": GameSettings.music_volume, "sfx": GameSettings.sfx_volume, "full": GameSettings.fullscreen}
	GameSettings.save_path = TEST_PATH
	_node = null


func after_test() -> void:
	GameSettings.save_path = _old.path
	GameSettings.sensitivity = _old.sensitivity
	GameSettings.master_volume = _old.master
	GameSettings.music_volume = _old.music
	GameSettings.sfx_volume = _old.sfx
	GameSettings.fullscreen = _old.full
	GameSettings.apply()
	if FileAccess.file_exists(TEST_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))
	if _node != null:
		_node.queue_free()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await await_idle_frame()


func test_volumes_turn_the_buses_down_and_zero_mutes() -> void:
	GameSettings.set_value("music_volume", 0.5)
	var music = AudioServer.get_bus_index("Music")
	assert_float(AudioServer.get_bus_volume_db(music)).is_equal_approx(linear_to_db(0.5), 0.01)
	GameSettings.set_value("sfx_volume", 0.0)
	assert_bool(AudioServer.is_bus_mute(AudioServer.get_bus_index("SFX"))).is_true()
	GameSettings.set_value("sfx_volume", 1.0)
	assert_bool(AudioServer.is_bus_mute(AudioServer.get_bus_index("SFX"))).is_false()


func test_settings_are_saved_and_loaded_again() -> void:
	GameSettings.set_value("sensitivity", 2.0)
	GameSettings.set_value("master_volume", 0.3)
	GameSettings.set_value("fullscreen", true)
	GameSettings.sensitivity = 1.0
	GameSettings.master_volume = 1.0
	GameSettings.fullscreen = false
	GameSettings.load_settings()
	assert_float(GameSettings.sensitivity).is_equal(2.0)
	assert_float(GameSettings.master_volume).is_equal_approx(0.3, 0.001)
	assert_bool(GameSettings.fullscreen).is_true()


func test_values_are_kept_in_range() -> void:
	GameSettings.set_value("sensitivity", 50.0)
	assert_float(GameSettings.sensitivity).is_equal(GameSettings.MAX_SENSITIVITY)
	GameSettings.set_value("music_volume", -3.0)
	assert_float(GameSettings.music_volume).is_equal(0.0)


func test_sensitivity_scales_the_camera() -> void:
	var pivot = load("res://scripts/player/camera_controller.gd").new()
	var base = pivot._sensitivity()
	GameSettings.set_value("sensitivity", 2.0)
	assert_float(pivot._sensitivity()).is_equal_approx(base * 2.0, 0.000001)
	pivot.free()


func test_the_window_changes_settings_and_closes() -> void:
	var panel = GameSettings.make_panel()
	get_tree().root.add_child(panel)
	_node = panel
	var slider: HSlider = panel.find_child("music_volume", true, false)
	slider.value = 0.25
	assert_float(GameSettings.music_volume).is_equal_approx(0.25, 0.001)
	var full: CheckButton = panel.find_child("Fullscreen", true, false)
	full.button_pressed = true
	assert_bool(GameSettings.fullscreen).is_true()
	(panel.find_child("Done", true, false) as Button).pressed.emit()
	await await_idle_frame()
	assert_bool(is_instance_valid(panel)).is_false()
	_node = null


func test_the_title_screen_opens_settings() -> void:
	_node = TitleScene.instantiate()
	get_tree().root.add_child(_node)
	(_node.get_node("%SettingsButton") as Button).pressed.emit()
	assert_object(_node.get_node_or_null("SettingsPanel")).is_not_null()


func test_the_esc_menu_opens_settings_and_esc_closes_them_first() -> void:
	_node = HudScene.instantiate()
	get_tree().root.add_child(_node)
	var esc = InputEventAction.new()
	esc.action = "ui_cancel"
	esc.pressed = true
	_node._unhandled_input(esc)
	(_node.get_node("%SettingsButton") as Button).pressed.emit()
	assert_object(_node.get_node_or_null("SettingsPanel")).is_not_null()
	_node._unhandled_input(esc)
	await await_idle_frame()
	assert_object(_node.get_node_or_null("SettingsPanel")).is_null()
	assert_bool(_node.get_node("%Menu").visible).is_true() # the menu stays until the next Esc
