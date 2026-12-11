extends GdUnitTestSuite
## The item picker on its own, as any feature would use it (a shop, not only the galley): entries with a detail line
## and a disabled one, choosing by click and by E, and greyed-out entries that can't be chosen.

# Getting References for the helpers
const TestWorld := preload("res://test/helpers/test_world.gd") # current scene with a player
const PickerScene := preload("res://scenes/ui/item_picker.tscn") # the reusable picker

# Declaring tracking variables
var _world # fresh world for each test
var _picker: ItemPicker # the picker under test
var _chosen: Array # every id the picker sent through `chosen`


func before_test() -> void:
	_world = TestWorld.new(false)
	_world.add_player(1, Vector3.ZERO)
	_picker = PickerScene.instantiate()
	_world.root.add_child(_picker)
	_chosen = []
	_picker.chosen.connect(func(id): _chosen.append(id))


func after_test() -> void:
	_picker.close()
	_world.close()
	await await_idle_frame()


func _box() -> Node3D:
	## This function builds a plain model for an entry (anything that returns a Node3D works)
	var mesh = MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	return mesh


func _shop() -> Array[PickerEntry]:
	## This function gives a shop-like list: two upgrades with prices, the second too expensive
	var entries: Array[PickerEntry] = []
	entries.append(PickerEntry.make("wings", "Wings", _box, "$100"))
	entries.append(PickerEntry.make("engine", "Engine", _box, "$900", false))
	return entries


func test_cells_show_the_name_the_detail_and_grey_out_disabled_ones() -> void:
	_picker.open("Upgrades", _shop(), "Click to buy")
	var cells = _picker.cells()
	assert_int(cells.size()).is_equal(2)
	assert_str(cells[0].get_node("%Name").text).is_equal("Wings")
	assert_str(cells[0].get_node("%Detail").text).is_equal("$100")
	assert_bool(cells[0].get_node("%Detail").visible).is_true()
	assert_bool(cells[0].disabled).is_false()
	assert_bool(cells[1].disabled).is_true()
	assert_str(_picker.get_node("%Hint").text).is_equal(ItemPicker.with_close_hint("Click to buy"))


func test_clicking_an_entry_sends_its_id_and_closes() -> void:
	_picker.open("Upgrades", _shop())
	_picker.cells()[0].pressed.emit()
	assert_array(_chosen).is_equal(["wings"])
	assert_bool(_picker.is_open()).is_false()


func test_it_is_mouse_only_e_chooses_nothing() -> void:
	_picker.open("Upgrades", _shop())
	await await_millis(50)
	for cell in _picker.cells():
		assert_int(cell.focus_mode).is_equal(Control.FOCUS_NONE)
	assert_object(get_viewport().gui_get_focus_owner()).is_null()
	_press("interact")
	_press("move_right")
	await await_millis(50)
	assert_array(_chosen).is_empty()
	assert_bool(_picker.is_open()).is_true()


func test_cells_have_the_picker_look_and_good_ones_are_green() -> void:
	var entries = _shop()
	entries[1].good = true
	_picker.open("Upgrades", entries)
	assert_str(_picker.cells()[0].theme_type_variation).is_equal("PickerCell")
	assert_str(_picker.cells()[1].theme_type_variation).is_equal("PickerCellGood")


func test_keep_open_stays_open_and_answers_on_the_cell() -> void:
	_picker.open("Upgrades", _shop(), "Click to buy", true)
	var cell = _picker.cells()[0]
	cell.pressed.emit()
	assert_array(_chosen).is_equal(["wings"])
	assert_bool(_picker.is_open()).is_true()

	# refused: red for a moment, then back
	_picker.flash("wings", false)
	assert_str(cell.theme_type_variation).is_equal("PickerCellBad")
	await await_millis(int(ItemCell.FLASH_TIME * 1000) + 150)
	assert_str(cell.theme_type_variation).is_equal("PickerCell")

	# went through: green for good, and refresh updates the same cell
	_picker.flash("wings", true)
	assert_str(cell.theme_type_variation).is_equal("PickerCellGood")
	var bought: Array[PickerEntry] = [PickerEntry.make("wings", "Wings", _box, "OWNED", false)]
	bought[0].good = true
	_picker.refresh("Upgrades  $0", bought, "Bought Wings!")
	assert_object(_picker.cells()[0]).is_same(cell)
	assert_str(cell.get_node("%Detail").text).is_equal("OWNED")
	assert_bool(cell.disabled).is_true()
	assert_str(_picker.get_node("%Title").text).is_equal("Upgrades  $0")
	assert_str(_picker.get_node("%Hint").text).is_equal(ItemPicker.with_close_hint("Bought Wings!"))


func test_tab_closes_it_and_esc_does_not() -> void:
	_picker.open("Upgrades", _shop())
	await await_millis(50)
	_press("ui_cancel")
	await await_millis(50)
	assert_bool(_picker.is_open()).is_true()
	_press(String(ItemPicker.CLOSE_ACTION))
	await await_millis(50)
	assert_bool(_picker.is_open()).is_false()
	assert_array(_chosen).is_empty()


func test_the_x_button_closes_it_without_choosing() -> void:
	var closed := [false]
	_picker.closed.connect(func(): closed[0] = true)
	_picker.open("Upgrades", _shop())
	var x: Button = _picker.get_node("%CloseButton")
	assert_bool(x.is_visible_in_tree()).is_true()
	assert_str(x.text).is_equal("X")
	x.pressed.emit()
	assert_bool(_picker.is_open()).is_false()
	assert_bool(closed[0]).is_true()
	assert_array(_chosen).is_empty()


func test_the_hint_names_the_close_key() -> void:
	_picker.open("Upgrades", _shop())
	assert_str(_picker.get_node("%Hint").text).is_equal("Click to take   TAB to close")


func test_it_and_its_cells_stay_while_the_ui_is_hidden() -> void:
	var kept := 1 << (UiHider.KEEP_LAYER - 1) # the visibility layer Hide UI leaves on
	_picker.open("Upgrades", _shop())
	assert_int(_picker.get_node("%Hint").visibility_layer).is_equal(kept)
	assert_int(_picker.get_node("%CloseButton").visibility_layer).is_equal(kept)
	for cell in _picker.cells():
		assert_int(cell.visibility_layer).is_equal(kept)


func test_a_long_hint_wraps_instead_of_widening_the_card() -> void:
	_picker.open("Upgrades", _shop(), "Click to buy", true)
	await await_idle_frame()
	var card: Control = _picker.get_node("Center/Card")
	var width := card.size.x
	_picker.refresh("Upgrades", _shop(), "Not enough money for a very long upgrade name that would not fit on one line")
	await await_idle_frame()
	assert_float(card.size.x).is_equal_approx(width, 0.5)


func _press(action: String) -> void:
	## This function presses and lets go of a key through the normal input path
	# action: like "interact" for E
	for down in [true, false]:
		var ev = InputEventAction.new()
		ev.action = action
		ev.pressed = down
		Input.parse_input_event(ev)


func test_an_empty_list_does_not_open() -> void:
	var none: Array[PickerEntry] = []
	_picker.open("Nothing", none)
	assert_bool(_picker.is_open()).is_false()


func test_cells_keep_their_size_and_grow_only_for_a_detail_line() -> void:
	var plain: Array[PickerEntry] = [PickerEntry.make("a", "Orange Juice", _box)]
	_picker.open("Plain", plain)
	var size_plain: Vector2 = _picker.cells()[0].get_combined_minimum_size()
	assert_vector(size_plain).is_equal(Vector2(176, 216)) # as the scene sets it: picture and a wrapped name
	_picker.open("Shop", _shop())
	var size_shop: Vector2 = _picker.cells()[0].get_combined_minimum_size()
	assert_float(size_shop.x).is_equal(176.0)
	assert_float(size_shop.y).is_between(216.0, 260.0) # one line taller


func test_pointing_at_a_cell_shows_its_description() -> void:
	var entries: Array[PickerEntry] = []
	entries.append(PickerEntry.make("wings", "Wings", _box, "$100", true, "Fly higher."))
	entries.append(PickerEntry.make("engine", "Engine", _box, "$900", true, "Fly faster."))
	_picker.open("Upgrades", entries)
	var description: Label = _picker.get_node("%Description")
	assert_bool(description.visible).is_true()

	_picker.cells()[1].mouse_entered.emit()
	assert_str(description.text).is_equal("Fly faster.")
	_picker.cells()[0].mouse_entered.emit()
	assert_str(description.text).is_equal("Fly higher.")


func test_no_description_line_without_descriptions() -> void:
	_picker.open("Upgrades", _shop())
	assert_bool(_picker.get_node("%Description").visible).is_false()
