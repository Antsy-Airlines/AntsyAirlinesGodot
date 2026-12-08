extends GdUnitTestSuite
## NPC passengers in the real airport without a network: who boards and in what order, the walk from the door
## to the seat (inside the cabin the whole way, facing where they walk), sitting down, keeping their seat from
## players, sitting everyone down at takeoff, speech bubbles, and a late joiner catching up.
## Offline we are the server, so the boarding manager picks the seats itself.

# Getting References for the helpers
const TestWorld := preload("res://test/helpers/test_world.gd") # current scene with the airport

# Declaring tracking variables
var _world # fresh airport for each test
var _plane # its plane
var _boarding # the passengers' boarding manager


func before_test() -> void:
	_world = TestWorld.new()
	_plane = _world.airport.get_node("Plane")
	_boarding = _plane.get_node("Passengers")
	await await_millis(50)


func after_test() -> void:
	_world.close()
	await await_idle_frame()


func _at(time: float) -> void:
	## This function sets the boarding clock and poses everyone for it
	# time: boarding-clock seconds
	_boarding.time = time
	for p in _boarding.passengers:
		p.update(time)


func _plane_space(p: Passenger) -> Vector3:
	## This function gives where a passenger stands in the plane's own space
	# p: the passenger
	return _plane.to_local(p.global_position)


# ---------------- who boards ----------------

func test_passengers_get_cabin_seats_only() -> void:
	var passengers = _boarding.passengers
	assert_int(passengers.size()).is_equal(_boarding.passenger_count)

	var taken = {}
	for p in passengers:
		assert_bool(p.seat.name.begins_with("Pilot")).override_failure_message("%s got a pilot seat" % p.name).is_false()
		assert_object(p.seat.passenger).is_same(p)
		assert_bool(taken.has(p.seat)).is_false()
		taken[p.seat] = true


func test_back_rows_board_first() -> void:
	var passengers = _boarding.passengers
	for i in range(1, passengers.size()):
		assert_float(passengers[i].seat.position.z).is_greater_equal(passengers[i - 1].seat.position.z)
		assert_float(passengers[i].board_at).is_greater(passengers[i - 1].board_at)


func test_seats_taken_by_players_are_skipped() -> void:
	var cabin = _boarding.cabin_seats()
	for s in cabin.slice(0, 6):
		s.occupant = 99
	var picked = _boarding.pick_seats()
	assert_int(picked.size()).is_equal(cabin.size() - 6)
	for s in cabin.slice(0, 6):
		assert_bool(s.name in picked).is_false()
	for s in cabin.slice(0, 6):
		s.occupant = 0


# ---------------- the walk ----------------

func test_nobody_shows_before_their_turn() -> void:
	_at(0.0)
	for p in _boarding.passengers:
		assert_bool(p.visible).is_false()
		assert_int(p.state).is_equal(Passenger.State.WAITING)


func test_a_passenger_appears_at_the_door_walking() -> void:
	var p: Passenger = _boarding.passengers[0]
	_at(p.board_at + 0.01)
	assert_bool(p.visible).is_true()
	assert_int(p.state).is_equal(Passenger.State.WALKING)
	assert_vector(p.position).is_equal_approx(_boarding.door_spot, Vector3.ONE * 0.05)
	assert_str(p._anim.current_animation).is_equal("Walk")


func test_the_whole_walk_stays_inside_the_cabin_on_the_floor() -> void:
	var cargo = _world.cargo()
	for p in _boarding.passengers:
		var t = p.board_at
		while t < p.board_at + p.walk_time():
			_at(t)
			assert_bool(cargo.is_in_plane(p.global_position)).override_failure_message("%s left the cabin at %.1f s" % [p.name, t]).is_true()
			assert_float(_plane_space(p).y).is_equal_approx(_boarding.floor_y, 0.01)
			t += 0.25


func test_walkers_face_where_they_walk() -> void:
	var p: Passenger = _boarding.passengers[0]
	# down the aisle, toward the back (-z): partway along the long leg, after the corner turn
	var to_aisle = _boarding.door_spot.distance_to(Vector3(_boarding.aisle_x, _boarding.floor_y, _boarding.door_spot.z))
	_at(p.board_at + to_aisle / Passenger.WALK_SPEED + 1.0)
	var before = p.global_position
	_at(p.board_at + to_aisle / Passenger.WALK_SPEED + 1.1)
	var moved = (p.global_position - before).normalized()
	assert_float(p.global_basis.z.normalized().dot(moved)).is_greater(0.99) # the rig faces +z


func test_passengers_end_up_sitting_like_players() -> void:
	for p in _boarding.passengers:
		_at(p.done_at() + 0.01)
		assert_int(p.state).is_equal(Passenger.State.SEATED)
		assert_vector(p.global_position).is_equal_approx(p.seat.sit_transform().origin, Vector3.ONE * 0.01)
		assert_vector(p.global_basis.z).is_equal_approx(p.seat.global_basis.z, Vector3.ONE * 0.01)
		assert_str(p._anim.current_animation).is_equal("sit")


func test_the_clock_runs_by_itself() -> void:
	var p: Passenger = _boarding.passengers[0]
	_boarding.time = p.board_at - 0.05
	await await_millis(300)
	assert_bool(p.visible).is_true()
	assert_int(p.state).is_equal(Passenger.State.WALKING)


# ---------------- seats ----------------

func test_players_cannot_take_a_passenger_seat() -> void:
	var p: Passenger = _boarding.passengers[0]
	var me = _world.add_player(1, p.seat.exit_transform().origin)
	await await_millis(50)
	assert_str(p.seat.get_prompt(me)).is_empty()

	# a cabin seat nobody boards into still works
	var free_seat = _boarding.cabin_seats().filter(func(s): return s.passenger == null)[0]
	assert_str(free_seat.get_prompt(me)).is_equal(free_seat.sit_prompt)


func test_pilot_seats_stay_free() -> void:
	var me = _world.add_player(1, Vector3.ZERO)
	await await_millis(50)
	for seat_name in ["PilotL", "PilotR"]:
		var seat = _plane.get_node("Seats/" + seat_name)
		assert_object(seat.passenger).is_null()
		assert_str(seat.get_prompt(me)).is_equal(seat.sit_prompt)


# ---------------- takeoff ----------------

func test_takeoff_sits_everyone_down_at_once() -> void:
	_at(0.0)
	_plane.shift_handle.interact(1)
	await await_millis(50)
	for p in _boarding.passengers:
		assert_int(p.state).is_equal(Passenger.State.SEATED)
		assert_vector(p.global_position).is_equal_approx(p.seat.sit_transform().origin, Vector3.ONE * 0.01)


func test_seated_passengers_go_along_with_the_plane() -> void:
	_boarding.seat_everyone()
	var p: Passenger = _boarding.passengers[0]
	_plane.global_position += Vector3(7, 2, -3)
	await await_millis(50)
	assert_vector(p.global_position).is_equal_approx(p.seat.sit_transform().origin, Vector3.ONE * 0.01)


# ---------------- talking ----------------

func test_saying_something_shows_a_bubble_that_fades() -> void:
	_boarding.seat_everyone()
	var p: Passenger = _boarding.passengers[0]
	p.say("I'm hungry.")
	assert_bool(p.bubble.visible).is_true()
	assert_str(p.line).is_equal("I'm hungry.")
	assert_bool(p.is_talking()).is_true()

	# the bubble's time counts from the last letter
	await await_millis(int((Passenger.type_time(p.line) + Passenger.BUBBLE_TIME) * 1000) + 300)
	assert_bool(p.bubble.visible).is_false()


func test_only_passengers_on_board_talk() -> void:
	_at(0.0)
	_boarding._someone_talks()
	for p in _boarding.passengers:
		assert_bool(p.is_talking()).is_false()

	var first: Passenger = _boarding.passengers[0]
	_at(first.board_at + 1.0)
	_boarding._someone_talks()
	assert_bool(first.is_talking()).is_true()
	assert_array(DialogueBank.lines("boarding", first.mood)).contains([first.line])


func test_lines_fit_what_they_are_doing_and_their_mood() -> void:
	_boarding.seat_everyone()
	var p: Passenger = _boarding.passengers[0]
	p.mood = "nervous"
	assert_array(DialogueBank.lines("seated", "nervous")).contains([_boarding.line_for(p)])
	_boarding.flying = true
	assert_array(DialogueBank.lines("flight", "nervous")).contains([_boarding.line_for(p)])


func test_every_passenger_gets_a_mood() -> void:
	var moods = DialogueBank.moods()
	for p in _boarding.passengers:
		assert_array(Array(moods)).contains([p.mood])


# ---------------- late joiners ----------------

func test_a_late_joiner_gets_the_same_passengers_and_clock() -> void:
	var names = PackedStringArray()
	for p in _boarding.passengers:
		names.append(p.seat.name)
	var last: Passenger = _boarding.passengers[-1]

	var moods = PackedStringArray()
	for p in _boarding.passengers:
		moods.append(p.mood)

	# what a client does with the server's answer
	_boarding._apply_state(names, last.board_at + 0.5, moods)
	assert_int(_boarding.passengers.size()).is_equal(names.size())
	for i in names.size():
		assert_str(String(_boarding.passengers[i].seat.name)).is_equal(names[i])
		assert_str(_boarding.passengers[i].mood).is_equal(moods[i])
	assert_int(_boarding.passengers[0].state).is_equal(Passenger.State.SEATED)
	assert_int(_boarding.passengers[-1].state).is_equal(Passenger.State.WALKING)

	# the rebuilt passengers still own their seats, and the old ones are gone
	await await_idle_frame()
	for p in _boarding.passengers:
		assert_object(p.seat.passenger).is_same(p)
	assert_int(_boarding.get_children().filter(func(c): return c is Passenger).size()).is_equal(names.size())
