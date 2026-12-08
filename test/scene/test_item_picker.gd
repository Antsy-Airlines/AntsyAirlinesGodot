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
	assert_str(_picker.get_node("%Hint").text).is_equal("Click to buy")


func test_clicking_an_entry_sends_its_id_and_closes() -> void:
	_picker.open("Upgrades", _shop())
	_picker.cells()[0].pressed.emit()
	assert_array(_chosen).is_equal(["wings"])
	assert_bool(_picker.is_open()).is_false()


func test_e_on_a_disabled_entry_does_nothing() -> void:
	_picker.open("Upgrades", _shop())
	await await_millis(50)
	_picker.cells()[1].grab_focus()
	var ev = InputEventAction.new()
	ev.action = "interact"
	ev.pressed = true
	Input.parse_input_event(ev)
	await await_millis(50)
	assert_array(_chosen).is_empty()
	assert_bool(_picker.is_open()).is_true()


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
