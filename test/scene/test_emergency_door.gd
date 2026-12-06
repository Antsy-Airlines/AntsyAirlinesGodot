extends GdUnitTestSuite
## Emergency door in the real airport without a network: bursting open the wing door in flight, needing two
## players pushing to shut it, letting go with E or by walking off, draining Integrity while open, the big hit
## each time the countdown runs out, and the director starting it.

# Getting References for the helpers
const TestWorld := preload("res://test/helpers/test_world.gd") # current scene with the airport

# Declaring Default/Const variables
const AT_DOOR := Vector3(0.3, -0.55, -1.88) # plane space: standing inside by the left wing door
const FAR_AWAY := Vector3(-1.315, -0.55, 6.0) # plane space: up the aisle, nowhere near it

# Declaring tracking variables
var _world # fresh airport for each test
var _plane # its plane
var _door # the emergency door
var _integrity # the integrity


func before_test() -> void:
	_world = TestWorld.new()
	_plane = _world.airport.get_node("Plane")
	_door = _plane.get_node("EmergencyDoor")
	_integrity = _world.airport.get_node("Integrity")
	await await_idle_frame()


func after_test() -> void:
	_world.close()
	await await_idle_frame()


func _player_at_door(id: int) -> Node3D:
	## This function adds a player standing inside by the door
	# id: peer id
	return _world.add_player(id, _plane.to_global(AT_DOOR + Vector3(0, 0, 0.4 * (id - 1))))


# ---------------- opening ----------------

func test_shut_at_the_start_with_nothing_to_do() -> void:
	var me = _player_at_door(1)
	assert_bool(_door.active).is_false()
	assert_str(_door.get_prompt(me)).is_equal("")
	assert_bool(_door._warning.visible).is_false()


func test_bursting_open_swings_the_wing_door_and_shows_the_countdown() -> void:
	var me = _player_at_door(1)
	_door.burst_open()
	await await_idle_frame()
	assert_bool(_door.active).is_true()
	assert_bool(_plane.get_node("Doors/WingDoorL").is_open).is_true()
	assert_bool(_door._warning.visible).is_true()
	assert_str(_door._warning.text).starts_with("DOOR OPEN!")
	assert_str(_door.get_prompt(me)).is_equal("Press E to push the door shut (needs 2 players)")
	assert_bool(_door.can_interact(me)).is_true()


# ---------------- pushing ----------------

func test_one_player_cannot_shut_it() -> void:
	var me = _player_at_door(1)
	_door.burst_open()
	_door.interact(1)
	assert_bool(_door.active).is_true()
	assert_array(_door.pushers).contains_exactly([1])
	assert_str(_door.get_prompt(me)).is_equal("Pushing, need one more (E to let go)")


func test_two_players_shut_it() -> void:
	_player_at_door(1)
	var other = _player_at_door(2)
	_door.burst_open()
	_door.interact(1)
	assert_str(_door.get_prompt(other)).is_equal("Press E to help push the door shut")
	_door.interact(2)
	assert_bool(_door.active).is_false()
	assert_array(_door.pushers).is_empty()
	assert_bool(_plane.get_node("Doors/WingDoorL").is_open).is_false()


func test_e_pushes_the_door_not_a_crate_loaded_beside_it() -> void:
	# a heavy crate loaded in the middle of the cabin, right by the wing door
	var crate_spot = _plane.to_global(AT_DOOR + Vector3(-0.9, 0.0, 0.6))
	_world.cargo()._set_placed("HeavyCrate1", Transform3D(Basis(), crate_spot), true)
	var me = _player_at_door(1)
	await await_millis(100)
	var hands = me.get_node("Interactor")
	assert_object(hands.target).is_not_same(_door) # shut: the crate is what E would use

	# waiting for the full swing: the handle ends up outside, but the doorway is still in reach
	_door.burst_open()
	await await_millis(1300)
	assert_object(hands.target).is_same(_door)
	assert_str(hands.prompt).is_equal("Press E to push the door shut (needs 2 players)")


func test_e_again_lets_go() -> void:
	_player_at_door(1)
	_door.burst_open()
	_door.interact(1)
	_door.interact(1)
	assert_array(_door.pushers).is_empty()
	assert_bool(_door.active).is_true()


func test_walking_off_stops_pushing() -> void:
	var me = _player_at_door(1)
	_door.burst_open()
	_door.interact(1)
	_world.place(me, _plane.to_global(FAR_AWAY))
	await await_millis(50)
	assert_array(_door.pushers).is_empty()


# ---------------- damage ----------------

func test_drains_integrity_while_open() -> void:
	_door.drain_per_sec = 20.0
	_door.burst_open()
	await await_millis(300)
	assert_float(_integrity.integrity).is_less(100.0)
	assert_float(_integrity.integrity).is_greater(85.0)


func test_countdown_running_out_is_a_big_hit_and_starts_over() -> void:
	_door.drain_per_sec = 0.0
	_door.burst_open()
	_door.time_left = 0.05
	await await_millis(200)
	assert_float(_integrity.integrity).is_equal(75.0)
	assert_bool(_door.active).is_true()
	assert_float(_door.time_left).is_greater(14.0)


# ---------------- for the director ----------------

func test_the_director_can_burst_it_open_once_at_a_time() -> void:
	assert_bool(_door.can_start()).is_true()
	assert_int(_door.active_count()).is_equal(0)
	assert_bool(_door.start()).is_true()
	assert_bool(_door.active).is_true()
	assert_int(_door.active_count()).is_equal(1)
	assert_bool(_door.can_start()).is_false()
	assert_bool(_door.start()).is_false()


func test_a_late_joiner_gets_the_door() -> void:
	_door._apply_state(true, 9.0, [3])
	assert_bool(_door.active).is_true()
	assert_float(_door.time_left).is_equal(9.0)
	assert_array(_door.pushers).contains_exactly([3])
