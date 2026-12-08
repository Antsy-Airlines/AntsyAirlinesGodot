extends GdUnitTestSuite
## Carry (what a player holds) in the real airport without a network: one item at a time, only the system that
## handed an item over can take it back, how crates change movement, drop() handing each item back to its system,
## the server refusing a second item even without the prompt, and the local reset when the airport unloads.
## Offline we are the server, so interact(id) is what the server runs when player <id> presses E or Q.

# Getting References for the helpers
const TestWorld := preload("res://test/helpers/test_world.gd") # current scene with the airport
const ManagerScript := preload("res://scripts/gameplay/cargo_manager.gd") # the cargo constants

# Declaring Default/Const variables
const AT_KIT := Vector3(0.0, -0.55, 7.2) # plane space: standing by the toolkit

# Declaring tracking variables
var _world # fresh airport for each test
var _plane # its plane
var _cargo # the cargo manager
var _kit # the toolkit
var _service # the food service


func before_test() -> void:
	_world = TestWorld.new()
	_plane = _world.airport.get_node("Plane")
	_cargo = _world.cargo()
	_kit = _plane.get_node("Toolkit")
	_service = _plane.get_node("FoodService")
	await await_idle_frame()


func after_test() -> void:
	_world.close()
	await await_idle_frame()


func _by_crate(crate_name: String, id: int = 1, side: float = -1.0) -> CharacterBody3D:
	## This function adds a player beside a crate, facing +x
	# crate_name: which crate
	# id: peer id
	# side: -1 for the crate's -x side, 1 for its +x side
	var crate = _world.crate(crate_name)
	var gap = 1.5 if crate.heavy else 1.0
	return _world.add_player(id, crate.global_position + Vector3(gap * side, 0.03, 0), 90.0)


func _food_counter() -> Node3D:
	## This function gives the galley counter that hands out food
	return _service.get_node("FoodCounter")


# ---------------- the hands themselves ----------------

func test_hands_start_empty() -> void:
	var me = _world.add_player(1, Vector3.ZERO)
	assert_bool(me.carry.is_empty()).is_true()
	assert_bool(me.carry.can_pick_up()).is_true()
	assert_float(me.carry.speed_mul).is_equal(1.0)
	assert_bool(me.carry.can_sprint).is_true()


func test_one_item_at_a_time_and_only_its_source_takes_it_back() -> void:
	var me = _world.add_player(1, Vector3.ZERO)
	var changes = []
	me.carry.changed.connect(func(item): changes.append(item))

	assert_bool(me.carry.pick_up("food", _service)).is_true()
	assert_bool(me.carry.holds("food")).is_true()
	assert_bool(me.carry.can_pick_up()).is_false()

	# another system can't put something in full hands, or empty them
	assert_bool(me.carry.pick_up("toolkit", _kit)).is_false()
	me.carry.release(_kit)
	assert_str(me.carry.item).is_equal("food")

	me.carry.release(_service)
	assert_bool(me.carry.is_empty()).is_true()
	assert_array(changes).is_equal(["food", ""])


func test_reset_empties_the_hands_locally() -> void:
	var me = _world.add_player(1, Vector3.ZERO)
	me.carry.pick_up("crate", _cargo, 0.5, false)
	me.carry.reset()
	assert_bool(me.carry.is_empty()).is_true()
	assert_float(me.carry.speed_mul).is_equal(1.0)
	assert_bool(me.carry.can_sprint).is_true()


# ---------------- crates ----------------

func test_a_crate_fills_the_hands_and_blocks_sprinting() -> void:
	var me = _by_crate("Crate1")
	_cargo.interact(1)
	assert_str(me.carry.item).is_equal(ManagerScript.ITEM)
	assert_bool(me.carry.can_sprint).is_false()
	assert_float(me.carry.speed_mul).is_equal(1.0)

	# putting it down frees the hands
	_cargo.interact(1)
	assert_bool(me.carry.is_empty()).is_true()
	assert_bool(me.carry.can_sprint).is_true()


func test_a_lifted_heavy_crate_slows_both_carriers() -> void:
	var me = _by_crate("HeavyCrate1")
	var two = _by_crate("HeavyCrate1", 2, 1.0)
	_cargo.interact(1)
	assert_float(me.carry.speed_mul).is_equal(1.0) # one side only: not lifted yet
	_cargo.interact(2)
	assert_float(me.carry.speed_mul).is_equal(ManagerScript.HEAVY_SPEED)
	assert_float(two.carry.speed_mul).is_equal(ManagerScript.HEAVY_SPEED)


func test_drop_puts_a_crate_down_where_it_is() -> void:
	var me = _by_crate("Crate1")
	_cargo.interact(1)
	me.carry.drop()
	assert_int(_world.crate("Crate1").holder_id).is_equal(0)
	assert_bool(me.carry.is_empty()).is_true()


func test_drop_lets_go_of_one_side_of_a_heavy_crate() -> void:
	var me = _by_crate("HeavyCrate1")
	_cargo.interact(1)
	me.carry.drop()
	assert_int(_world.crate("HeavyCrate1").holder_id).is_equal(0)
	assert_bool(me.carry.is_empty()).is_true()


func test_the_server_refuses_a_crate_with_full_hands() -> void:
	var me = _by_crate("Crate1")
	me.carry.pick_up("toolkit", _kit)
	_cargo.interact(1) # no prompt, but the server is asked anyway
	assert_int(_world.crate("Crate1").holder_id).is_equal(0)
	assert_str(me.carry.item).is_equal("toolkit")


# ---------------- food, water and the toolkit ----------------

func test_drop_sends_food_back_to_the_galley() -> void:
	var me = _world.add_player(1, _food_counter().global_transform * Vector3(0, 0.05, 0.6))
	assert_bool(_service.take(1, "red_chips")).is_true() # what choosing in the picker asks the server
	assert_str(me.carry.item).is_equal("food")
	me.carry.drop()
	assert_bool(_service.held.has(1)).is_false()
	assert_bool(me.carry.is_empty()).is_true()


func test_the_server_refuses_food_with_a_crate_in_hand() -> void:
	var me = _by_crate("Crate1")
	_cargo.interact(1)
	_service.use_counter(1, "food") # no prompt, but the server is asked anyway
	assert_bool(_service.held.has(1)).is_false()
	assert_str(me.carry.item).is_equal(ManagerScript.ITEM)


func test_drop_puts_the_toolkit_back() -> void:
	var me = _world.add_player(1, _plane.to_global(AT_KIT))
	_kit.interact(1)
	assert_str(me.carry.item).is_equal("toolkit")
	me.carry.drop()
	assert_int(_kit.holder_id).is_equal(0)
	assert_bool(me.carry.is_empty()).is_true()


func test_the_server_refuses_the_toolkit_with_food_in_hand() -> void:
	var me = _world.add_player(1, _plane.to_global(AT_KIT))
	me.carry.pick_up("food", _service)
	_kit.interact(1)
	assert_int(_kit.holder_id).is_equal(0)
	assert_str(me.carry.item).is_equal("food")
