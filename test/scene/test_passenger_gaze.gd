extends GdUnitTestSuite
## Passengers looking at players in the real airport without a network: who they pick (the nearest player in
## front of them and in range, kept while they stay near), the head turning toward them, a led passenger looking
## at their leader, and the stare line once a player looks long enough.
## Offline we are the server, so the gaze picks targets itself. Players are light stand-ins (TestWorld.add_marker).

# Getting References for the helpers
const TestWorld := preload("res://test/helpers/test_world.gd") # current scene with the airport

# Declaring tracking variables
var _world # fresh airport for each test
var _boarding # the passengers' boarding manager
var _gaze # who looks at whom
var _p: Passenger # the passenger under test (the first to board, seated)


func before_test() -> void:
	_world = TestWorld.new()
	_boarding = _world.airport.get_node("Plane/Passengers")
	_gaze = _boarding.gaze
	await await_millis(50)
	_boarding.seat_everyone()
	_p = _boarding.passengers[0]


func after_test() -> void:
	_world.close()
	await await_idle_frame()


func _spot(forward: float, left: float = 0.0) -> Vector3:
	## This function gives a spot on the passenger's floor, relative to how they face
	# forward: metres in front of them (negative = behind)
	# left: metres to their left (the rig faces +Z, so left is +X)
	var basis = _p.global_basis
	return _p.global_position + basis.z * forward + basis.x * left


func _player_at(id: int, spot: Vector3) -> Node3D:
	## This function adds a stand-in player at a spot
	# id: their peer id
	# spot: where they stand
	return _world.add_marker(id, spot)


# ---------------- who they look at ----------------

func test_the_gaze_hangs_under_the_boarding_manager() -> void:
	assert_object(_gaze).is_not_null()
	assert_str(String(_gaze.name)).is_equal("Gaze")
	assert_object(_gaze.get_parent()).is_same(_boarding)


func test_a_close_player_in_front_is_looked_at() -> void:
	_player_at(2, _spot(1.5))
	assert_int(_gaze.pick_target(_p, 0)).is_equal(2)

	# the server tells everyone, and the passenger gets them as their look target
	_gaze._pick_targets()
	assert_int(_gaze.targets.get(0, 0)).is_equal(2)
	await await_millis(50)
	assert_str(String(_p.look_target.name)).is_equal("2")


func test_nobody_far_or_behind_is_looked_at() -> void:
	_player_at(2, _spot(PassengerGaze.LOOK_RANGE + 0.5))
	_player_at(3, _spot(-1.0))
	assert_int(_gaze.pick_target(_p, 0)).is_equal(0)


func test_the_nearest_player_wins() -> void:
	_player_at(2, _spot(2.0))
	_player_at(3, _spot(1.0, 0.3))
	assert_int(_gaze.pick_target(_p, 0)).is_equal(3)


func test_they_keep_looking_while_the_player_backs_off_a_little() -> void:
	var player = _player_at(2, _spot(1.5))
	assert_int(_gaze.pick_target(_p, 0)).is_equal(2)

	# out of range for a new look, but still in range to keep one
	_world.place(player, _spot((PassengerGaze.LOOK_RANGE + PassengerGaze.KEEP_RANGE) / 2.0))
	assert_int(_gaze.pick_target(_p, 0)).is_equal(0)
	assert_int(_gaze.pick_target(_p, 2)).is_equal(2)

	# and well away, they look away
	_world.place(player, _spot(PassengerGaze.KEEP_RANGE + 0.5))
	assert_int(_gaze.pick_target(_p, 2)).is_equal(0)


func test_a_hidden_player_is_not_looked_at() -> void:
	var player = _player_at(2, _spot(1.5))
	player.visible = false
	assert_int(_gaze.pick_target(_p, 0)).is_equal(0)


func test_a_late_joiner_gets_who_looks_at_whom() -> void:
	_player_at(2, _spot(1.5))
	_gaze._apply_state({0: 2})
	await await_millis(50)
	assert_str(String(_p.look_target.name)).is_equal("2")


# ---------------- turning the head ----------------

func test_look_angles() -> void:
	var head = Vector3(0, 1.0, 0)
	assert_vector(Passenger.look_angles(Vector3(0, 1.0, 2.0), head)).is_equal_approx(Vector2.ZERO, Vector2.ONE * 0.001)
	assert_float(Passenger.look_angles(Vector3(1.0, 1.0, 1.0), head).x).is_equal_approx(PI / 4.0, 0.001) # to their left
	assert_float(Passenger.look_angles(Vector3(-1.0, 1.0, 1.0), head).x).is_equal_approx(-PI / 4.0, 0.001) # to their right
	assert_float(Passenger.look_angles(Vector3(0, 2.0, 1.0), head).y).is_equal_approx(PI / 4.0, 0.001) # up
	assert_vector(Passenger.look_angles(Vector3(0, 1.0, -2.0), head)).is_equal(Vector2.ZERO) # behind: no turn


func test_the_head_turns_toward_who_they_look_at_and_back() -> void:
	var player = _player_at(2, _spot(1.2, 0.8))
	_p.look_target = player
	_gaze.targets[0] = 2
	await await_millis(1200)
	assert_float(_p.head_look.x).is_greater(0.3) # turned left, toward them

	# walking off behind them: they look away, and the head turns back
	_world.place(player, _spot(-3.0))
	await await_millis(1500)
	assert_int(_gaze.targets.get(0, 0)).is_equal(0)
	assert_float(absf(_p.head_look.x)).is_less(0.05)


func test_the_borrowed_head_turner_follows_the_passenger() -> void:
	assert_int(_p._head_bone).is_greater_equal(0)
	var head: HeadLook = _p._skeleton.get_node_or_null("HeadLook")
	assert_object(head).is_not_null()
	assert_object(head.owner).is_same(_p) # reads the passenger's head_look
	assert_bool(head.only_when_seated).is_false() # standing passengers turn their head too


func test_a_led_passenger_looks_at_their_leader() -> void:
	_p.get_up()
	var leader = Vector3(_boarding.aisle_x, _boarding.floor_y, _p.position.z + 1.0)
	_p.follow(_p.position, leader)
	assert_bool(_p.is_led()).is_true()
	assert_vector(_p.look_point()).is_equal_approx(_boarding.to_global(leader) + Vector3.UP * Passenger.EYE_HEIGHT, Vector3.ONE * 0.01)
	assert_int(_gaze.pick_target(_p, 0)).is_equal(0) # the gaze leaves them to it


# ---------------- staring ----------------

func test_a_long_stare_gets_a_line_in_their_mood() -> void:
	_p.mood = "romantic"
	_player_at(2, _spot(1.5))
	_gaze._set_target(0, 2)
	_gaze._count_stares(PassengerGaze.STARE_TIME - 0.5)
	assert_bool(_p.is_talking()).is_false()

	_gaze._count_stares(1.0)
	assert_bool(_p.is_talking()).is_true()
	assert_array(DialogueBank.lines("stare", "romantic")).contains([_p.line])

	# only once per stare
	var said = _p.line
	_p.say("")
	_gaze._count_stares(PassengerGaze.STARE_TIME + 1.0)
	assert_str(_p.line).is_equal("")
	assert_bool(said.is_empty()).is_false()


func test_no_stare_line_over_a_request() -> void:
	_player_at(2, _spot(1.5))
	_world.airport.get_node("Plane/FoodService").open_request(_p.seat.name, "food")
	var asked = _p.line
	_gaze._set_target(0, 2)
	_gaze._count_stares(PassengerGaze.STARE_TIME + 1.0)
	assert_str(_p.line).is_equal(asked)


func test_looking_away_starts_the_stare_over() -> void:
	_player_at(2, _spot(1.5))
	_gaze._set_target(0, 2)
	_gaze._count_stares(PassengerGaze.STARE_TIME - 0.5)
	_gaze._set_target(0, 0)
	_gaze._set_target(0, 2)
	_gaze._count_stares(1.0)
	assert_bool(_p.is_talking()).is_false()
