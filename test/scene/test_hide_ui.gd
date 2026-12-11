extends GdUnitTestSuite
## Hide UI (H) and the controls list: hiding switches off the HUD canvas layer but keeps the 3D view and the fades,
## shows the "press H to unhide" hint, and our player's controls list shows every key and collapses on F1.
## Also checks the airport is drawn double-sided (its windows vanished from inside).

# Getting References for the helpers
const TestWorld := preload("res://test/helpers/test_world.gd") # current scene with the airport
const AIRPORT_MATERIAL := preload("res://assets/airport/airport_material.tres") # shared by every airport piece

# Declaring tracking variables
var _world # fresh world for each test


func before_test() -> void:
	_world = TestWorld.new(false)
	await await_idle_frame()


func after_test() -> void:
	HideUi.set_ui_hidden(false)
	_world.close()
	await await_idle_frame()


func _hud_bit_on() -> bool:
	## This function says if the root window draws the HUD canvas layer
	return get_tree().root.get_canvas_cull_mask_bit(UiHider.HUD_LAYER - 1)


func test_hiding_turns_the_hud_layer_off_and_back_on() -> void:
	HideUi.set_ui_hidden(true)
	assert_bool(_hud_bit_on()).is_false()
	assert_bool(get_tree().root.get_canvas_cull_mask_bit(UiHider.KEEP_LAYER - 1)).is_true()
	HideUi.set_ui_hidden(false)
	assert_bool(_hud_bit_on()).is_true()


func test_the_unhide_hint_shows_while_hidden() -> void:
	var hint: Control = HideUi.find_child("Hint", true, false)
	HideUi.set_ui_hidden(true)
	assert_bool(hint.visible).is_true()
	assert_str((hint.get_child(0) as Label).text).contains("Press H")
	HideUi.set_ui_hidden(false)
	assert_bool(hint.visible).is_false()


func test_the_3d_view_and_transition_stay_while_hidden() -> void:
	var keep_mask := 1 << (UiHider.KEEP_LAYER - 1)
	var kept: Array = UiStyles.view.find_children("*", "CanvasItem", true, false)
	kept.append_array(SceneTransition.find_children("*", "CanvasItem", true, false))
	assert_array(kept).is_not_empty()
	for item in kept:
		assert_int(item.visibility_layer).override_failure_message("%s would vanish with the UI" % item.get_path()) \
				.is_equal(keep_mask)


func test_our_controls_list_shows_every_key() -> void:
	var player = _world.add_player(1, Vector3.ZERO)
	await await_idle_frame()
	var hud = player.get_node("ControlsHud")
	var list: GridContainer = hud.find_child("List", true, false)
	assert_int(list.get_child_count()).is_equal(hud.shown_rows().size() * 2)
	assert_str((list.get_child(0) as Label).text).is_equal("WASD")


func test_the_controls_list_names_the_debug_key_when_the_panel_is_on() -> void:
	var player = _world.add_player(1, Vector3.ZERO)
	await await_idle_frame()
	var list: GridContainer = player.get_node("ControlsHud").find_child("List", true, false)
	var keys := []
	for i in range(0, list.get_child_count(), 2):
		keys.append((list.get_child(i) as Label).text)
	assert_bool(DebugPanel.is_enabled()).is_true() # tests run on the editor binary
	assert_array(keys).contains(["F9"])


func test_f1_collapses_the_controls_list() -> void:
	var player = _world.add_player(1, Vector3.ZERO)
	await await_idle_frame()
	var hud = player.get_node("ControlsHud")
	var list: GridContainer = hud.find_child("List", true, false)
	hud.set_collapsed(true)
	assert_bool(list.visible).is_false()
	hud.set_collapsed(false)
	assert_bool(list.visible).is_true()


func test_the_airport_is_drawn_double_sided() -> void:
	assert_int(AIRPORT_MATERIAL.cull_mode).is_equal(BaseMaterial3D.CULL_DISABLED)


func test_rows_added_later_to_a_kept_menu_stay_too() -> void:
	var menu := Control.new()
	auto_free(menu)
	_world.root.add_child(menu)
	UiHider.keep(menu)
	var row := Label.new()
	menu.add_child(row) # like the results screen's crew rows, built when the flight ends
	assert_int(row.visibility_layer).is_equal(1 << (UiHider.KEEP_LAYER - 1))


func test_the_title_screen_shows_the_ui_again_and_is_never_hidden() -> void:
	HideUi.set_ui_hidden(true) # quitting to the title with the UI hidden
	var title = auto_free(load("res://scenes/ui/title_screen.tscn").instantiate())
	_world.root.add_child(title)
	await await_idle_frame()
	assert_bool(HideUi.ui_hidden).is_false()
	assert_bool(_hud_bit_on()).is_true()
	var kept := 1 << (UiHider.KEEP_LAYER - 1) # the visibility layer Hide UI leaves on
	assert_int(title.visibility_layer).is_equal(kept)
	for item in title.find_children("*", "CanvasItem", true, false):
		assert_int(item.visibility_layer).is_equal(kept)


func test_h_does_nothing_on_the_title_screen() -> void:
	var title = auto_free(load("res://scenes/ui/title_screen.tscn").instantiate())
	_world.root.add_child(title)
	await await_idle_frame()
	assert_bool(HideUi.is_blocked()).is_true()
	var h = InputEventAction.new()
	h.action = UiHider.ACTION
	h.pressed = true
	HideUi._unhandled_input(h)
	assert_bool(HideUi.ui_hidden).is_false()
	assert_bool(HideUi.find_child("Hint", true, false).visible).is_false()
	title.free()
	assert_bool(HideUi.is_blocked()).is_false()


func test_the_menu_stays_and_notes_the_hidden_ui() -> void:
	var hud = auto_free(load("res://scenes/ui/lobby_hud.tscn").instantiate())
	_world.root.add_child(hud)
	await await_idle_frame()
	var menu: Control = hud.find_child("Menu", true, false)
	var note: Label = hud.find_child("HiddenNote", true, false)
	assert_int(menu.visibility_layer).is_equal(1 << (UiHider.KEEP_LAYER - 1))
	assert_bool(note.visible).is_false()
	HideUi.set_ui_hidden(true)
	assert_bool(note.visible).is_true()
	assert_str(note.text).contains("Press H")
	HideUi.set_ui_hidden(false)
	assert_bool(note.visible).is_false()
