extends GdUnitTestSuite
## Electrical box and toolkit in the real airport without a network: taking and putting back the toolkit with Q
## (not with full hands), the box failing in flight and draining Integrity, needing the toolkit to repair it,
## the repair pausing when the repairer walks off, and the director starting it.

# Getting References for the helpers
const TestWorld := preload("res://test/helpers/test_world.gd") # current scene with the airport

# Declaring Default/Const variables
const AT_KIT := Vector3(0.0, -0.55, 7.2) # plane space: standing by the toolkit
const AT_BOX := Vector3(0.2, -0.55, -11.6) # plane space: standing at the electrical box
const FAR_AWAY := Vector3(-1.315, -0.55, 3.0) # plane space: up the aisle, nowhere near the box

# Declaring tracking variables
var _world # fresh airport for each test
var _plane # its plane
var _box # the electrical box
var _kit # the toolkit
var _integrity # the integrity


func before_test() -> void:
	_world = TestWorld.new()
	_plane = _world.airport.get_node("Plane")
	_box = _plane.get_node("ElectricalBox")
	_kit = _plane.get_node("Toolkit")
	_integrity = _world.airport.get_node("Integrity")
	await await_idle_frame()


func after_test() -> void:
	_world.close()
	await await_idle_frame()


func _player_with_kit(id: int = 1) -> Node3D:
	## This function adds a player by the toolkit who takes it
	# id: peer id
	var me = _world.add_player(id, _plane.to_global(AT_KIT))
	_kit.interact(id)
	return me


# ---------------- the toolkit ----------------

func test_q_takes_and_puts_back_the_toolkit() -> void:
	var me = _world.add_player(1, _plane.to_global(AT_KIT))
	await await_idle_frame()
	assert_str(_kit.get_prompt(me)).is_equal("Press E to take the toolkit")
	assert_bool(_kit.can_interact(me)).is_true()

	_kit.interact(1)
	await await_idle_frame()
	assert_bool(_kit.holds(1)).is_true()
	assert_str(me.carry.item).is_equal("toolkit")
	assert_str(_kit.get_prompt(me)).is_equal("Press E to put the toolkit back")

	_kit.interact(1)
	assert_bool(_kit.holds(1)).is_false()
	assert_str(me.carry.item).is_equal("")


func test_the_toolkit_has_a_sign_that_hides_while_held() -> void:
	await await_idle_frame()
	assert_str(_kit._sign.text).is_equal("TOOLKIT")
	assert_bool(_kit._sign.visible).is_true()

	_player_with_kit()
	await await_idle_frame()
	assert_bool(_kit._sign.visible).is_false()

	_kit.interact(1)
	await await_idle_frame()
	assert_bool(_kit._sign.visible).is_true()


func test_only_one_player_holds_the_toolkit() -> void:
	_player_with_kit(1)
	var other = _world.add_player(2, _plane.to_global(AT_KIT))
	assert_str(_kit.get_prompt(other)).is_equal("")


func test_cannot_take_the_toolkit_with_food_in_hand() -> void:
	var me = _world.add_player(1, _plane.to_global(AT_KIT))
	_plane.get_node("FoodService")._hand(1, "red_chips") # snacks in hand (handed over directly, no counter here)
	await await_idle_frame()
	assert_str(_kit.get_prompt(me)).is_equal("")


func test_galley_gives_nothing_while_holding_the_toolkit() -> void:
	var me = _player_with_kit(1)
	await await_idle_frame()
	assert_str(_plane.get_node("FoodService").counter_prompt(me, "food")).is_equal("")


func test_the_toolkit_goes_back_when_its_holder_leaves() -> void:
	_player_with_kit(1)
	_kit._on_player_left(1)
	assert_int(_kit.holder_id).is_equal(0)


# ---------------- failing ----------------

func test_working_at_the_start_with_nothing_to_do() -> void:
	var me = _world.add_player(1, _plane.to_global(AT_BOX))
	assert_bool(_box.broken).is_false()
	assert_str(_box.get_prompt(me)).is_equal("")
	assert_bool(_box._warning.visible).is_false()


func test_failing_turns_the_light_red_and_drains_integrity() -> void:
	_box.drain_per_sec = 20.0
	_box.fail()
	await await_millis(300)
	assert_bool(_box.broken).is_true()
	assert_bool(_box._warning.visible).is_true()
	assert_bool(_box._light_mat.albedo_color.is_equal_approx(_box.BROKEN_LIGHT)).is_true()
	assert_float(_integrity.integrity).is_less(100.0)


# ---------------- repairing ----------------

func test_needs_the_toolkit() -> void:
	var me = _world.add_player(1, _plane.to_global(AT_BOX))
	_box.fail()
	assert_str(_box.get_prompt(me)).is_equal("Needs the toolkit (at the front of the cabin)")
	_box.interact(1)
	assert_int(_box.repairer_id).is_equal(0)


func test_repairing_with_the_toolkit_fixes_it() -> void:
	var me = _player_with_kit(1)
	_world.place(me, _plane.to_global(AT_BOX))
	_box.repair_time = 0.3
	_box.fail()
	await await_idle_frame()
	assert_str(_box.get_prompt(me)).is_equal("Press E to repair the electrical box")
	assert_bool(_box.can_interact(me)).is_true()

	_box.interact(1)
	assert_int(_box.repairer_id).is_equal(1)
	await await_millis(600)
	assert_bool(_box.broken).is_false()
	assert_int(_box.repairer_id).is_equal(0)
	assert_bool(_box._light_mat.albedo_color.is_equal_approx(_box.OK_LIGHT)).is_true()


func test_the_repair_sound_loops_only_while_repairing() -> void:
	var me = _player_with_kit(1)
	_world.place(me, _plane.to_global(AT_BOX))
	_box.fail()
	await await_idle_frame()
	assert_object(_box.get_node_or_null("Loop_electrical_repair")).is_null()

	_box.interact(1) # starts repairing
	await await_idle_frame()
	var noise = _box.get_node_or_null("Loop_electrical_repair")
	assert_object(noise).is_not_null()

	_box.interact(1) # stops: the loop goes
	await await_idle_frame()
	await await_idle_frame()
	assert_bool(is_instance_valid(noise)).is_false()

	# starting again, then the box being fixed, stops it too
	_box.interact(1)
	await await_idle_frame()
	noise = _box.get_node_or_null("Loop_electrical_repair")
	assert_object(noise).is_not_null()
	_box._set_broken(false)
	await await_idle_frame()
	await await_idle_frame()
	assert_bool(is_instance_valid(noise)).is_false()

func test_e_repairs_the_box_not_a_crate_loaded_beside_it() -> void:
	var crate_spot = _plane.to_global(AT_BOX + Vector3(-0.9, 0.0, 0.0))
	_world.cargo()._set_placed("HeavyCrate1", Transform3D(Basis(), crate_spot), true)
	var me = _player_with_kit(1)
	_world.place(me, _plane.to_global(AT_BOX))
	_box.fail()
	await await_millis(100)
	var hands = me.get_node("Interactor")
	assert_object(hands.target).is_same(_box)


func test_e_again_stops_repairing() -> void:
	var me = _player_with_kit(1)
	_world.place(me, _plane.to_global(AT_BOX))
	_box.fail()
	_box.interact(1)
	_box.interact(1)
	assert_int(_box.repairer_id).is_equal(0)
	assert_bool(_box.broken).is_true()


func test_walking_off_pauses_the_repair_and_keeps_the_progress() -> void:
	var me = _player_with_kit(1)
	_world.place(me, _plane.to_global(AT_BOX))
	_box.fail()
	_box.interact(1)
	await await_millis(300)
	_world.place(me, _plane.to_global(FAR_AWAY))
	await await_millis(100)
	assert_int(_box.repairer_id).is_equal(0)
	assert_bool(_box.broken).is_true()
	assert_float(_box.progress).is_greater(0.1)


func test_putting_the_toolkit_down_pauses_the_repair() -> void:
	var me = _player_with_kit(1)
	_world.place(me, _plane.to_global(AT_BOX))
	_box.fail()
	_box.interact(1)
	_kit.interact(1) # Q: puts it back (the server allows it; the prompt range is only checked by the Interactor)
	await await_millis(50)
	assert_int(_box.repairer_id).is_equal(0)


# ---------------- for the director ----------------

func test_the_director_can_break_it_once_at_a_time() -> void:
	assert_bool(_box.can_start()).is_true()
	assert_int(_box.active_count()).is_equal(0)
	assert_bool(_box.start()).is_true()
	assert_bool(_box.broken).is_true()
	assert_int(_box.active_count()).is_equal(1)
	assert_bool(_box.can_start()).is_false()
	assert_bool(_box.start()).is_false()


func test_a_late_joiner_gets_the_box() -> void:
	_box._apply_state(true, 2.5, 4, 1.0)
	assert_bool(_box.broken).is_true()
	assert_float(_box.progress).is_equal(2.5)
	assert_int(_box.repairer_id).is_equal(4)
