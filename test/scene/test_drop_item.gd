extends GdUnitTestSuite
## Dropping a held item with G in the real airport without a network: the Interactor's drop request hands a crate,
## food, water or the toolkit back to the system it came from, does nothing with empty hands, and the server ignores
## a request that didn't come from the holder. The "Press G" hint line shows only for items without their own key.
## Offline we are the server, so _request_drop() (sender 0) is what the server runs when our player presses G, and
## drop_for(id) is the same request as if peer <id> had sent it.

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
	Input.action_release("drop")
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


func _at_counter(item: String) -> CharacterBody3D:
	## This function adds our player at a galley counter and takes its item
	# item: "food" or "water"
	var counter = _service.get_node("FoodCounter" if item == "food" else "WaterCounter")
	var me = _world.add_player(1, counter.global_transform * Vector3(0, 0.05, 0.6))
	_service.take(1, ServiceMenu.main().of_kind(item)[0].id) # what choosing in the picker asks the server
	assert_str(me.carry.item).is_equal(item)
	return me


func _interactor(player: Node) -> Interactor:
	## This function gives a player's Interactor
	# player: the player
	return player.get_node("Interactor") as Interactor


# ---------------- crates ----------------

func test_g_puts_a_light_crate_down_in_front_of_the_player() -> void:
	var me = _by_crate("Crate1")
	_cargo.interact(1)
	assert_str(me.carry.item).is_equal(ManagerScript.ITEM)

	_interactor(me)._request_drop()
	var crate = _world.crate("Crate1")
	assert_int(crate.holder_id).is_equal(0)
	assert_bool(me.carry.is_empty()).is_true()
	assert_bool(me.carry.can_sprint).is_true()

	# facing +x, so it lands ahead of the player along x, on the floor
	assert_float(crate.global_position.x - me.global_position.x).is_greater(0.5)
	assert_float(absf(crate.global_position.y - me.global_position.y)).is_less(0.5)


func test_g_drops_a_lifted_heavy_crate_for_both_carriers() -> void:
	var me = _by_crate("HeavyCrate1")
	var two = _by_crate("HeavyCrate1", 2, 1.0)
	_cargo.interact(1)
	_cargo.interact(2)
	assert_bool(_world.crate("HeavyCrate1").is_lifted()).is_true()

	_interactor(me)._request_drop()
	var crate = _world.crate("HeavyCrate1")
	assert_int(crate.holder_id).is_equal(0)
	assert_int(crate.helper_id).is_equal(0)
	assert_bool(me.carry.is_empty()).is_true()
	assert_bool(two.carry.is_empty()).is_true()
	assert_float(two.carry.speed_mul).is_equal(1.0)


func test_g_lets_go_of_one_side_of_a_heavy_crate() -> void:
	var me = _by_crate("HeavyCrate1")
	_cargo.interact(1)
	_interactor(me)._request_drop()
	assert_int(_world.crate("HeavyCrate1").holder_id).is_equal(0)
	assert_bool(me.carry.is_empty()).is_true()


# ---------------- food, water and the toolkit ----------------

func test_g_sends_food_and_water_back_to_the_galley() -> void:
	for item in ["food", "water"]:
		var me = _at_counter(item)
		_interactor(me)._request_drop()
		assert_bool(_service.held.has(1)).is_false()
		assert_bool(me.carry.is_empty()).is_true()
		me.free()


func test_g_puts_the_toolkit_back_on_its_spot() -> void:
	var me = _world.add_player(1, _plane.to_global(AT_KIT))
	_kit.interact(1)
	assert_str(me.carry.item).is_equal("toolkit")
	_interactor(me)._request_drop()
	assert_int(_kit.holder_id).is_equal(0)
	assert_bool(me.carry.is_empty()).is_true()


func test_pressing_g_drops_what_we_hold() -> void:
	var me = _at_counter("food")
	await await_idle_frame()
	var press = InputEventAction.new()
	press.action = &"drop"
	press.pressed = true
	Input.parse_input_event(press)
	Input.flush_buffered_events()
	await await_millis(50)
	assert_bool(me.carry.is_empty()).is_true()
	assert_bool(_service.held.has(1)).is_false()


# ---------------- nothing to drop, or not theirs to drop ----------------

func test_g_with_empty_hands_does_nothing() -> void:
	var me = _by_crate("Crate1")
	var crate = _world.crate("Crate1")
	var before = crate.global_transform
	var changes = []
	me.carry.changed.connect(func(item): changes.append(item))

	_interactor(me)._request_drop()
	assert_bool(me.carry.is_empty()).is_true()
	assert_array(changes).is_empty()
	assert_int(crate.holder_id).is_equal(0)
	assert_bool(crate.global_transform.is_equal_approx(before)).is_true()
	assert_int(_kit.holder_id).is_equal(0)


func test_the_server_ignores_a_drop_request_from_someone_else() -> void:
	var me = _at_counter("food")
	var two = _world.add_player(2, me.global_position + Vector3(1.0, 0, 0))

	# peer 2 asking to drop for our player, and peer 2 asking for itself with empty hands
	_interactor(me).drop_for(2)
	_interactor(two).drop_for(2)
	assert_str(me.carry.item).is_equal("food")
	assert_str(_service.held.get(1, "")).is_equal("red_chips")
	assert_bool(two.carry.is_empty()).is_true()

	# our own request still works
	_interactor(me).drop_for(1)
	assert_bool(me.carry.is_empty()).is_true()


# ---------------- the hint ----------------

func test_the_hint_shows_g_for_food_and_the_toolkit_but_not_crates() -> void:
	var me = _at_counter("food")
	assert_str(_interactor(me).drop_prompt()).is_equal("Press G to drop the snack")
	await await_millis(50)
	assert_str(_interactor(me).prompt).contains("Press G to drop the snack")
	me.carry.drop()
	assert_str(_interactor(me).drop_prompt()).is_empty()
	me.free()

	me = _by_crate("Crate1")
	_cargo.interact(1)
	assert_str(_interactor(me).drop_prompt()).is_empty()
