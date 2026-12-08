extends GdUnitTestSuite
## Food and water requests in the real airport without a network: the galley counters, carrying an item,
## opening requests, giving the right item, the wrong item, running out of time,
## and the request line (item named in its colour) with its countdown over the passenger.
## Offline we are the server, so service.interact(id) is what the server runs when player <id> presses E.

# Getting References for the helpers
const TestWorld := preload("res://test/helpers/test_world.gd") # current scene with the airport
const PassengerScript := preload("res://scripts/npc/passenger.gd") # the countdown colours

# Declaring Default/Const variables
const AISLE_X := -1.315 # plane space: the middle of the aisle
const FLOOR_Y := -0.55 # plane space: just above the cabin floor

# Declaring tracking variables
var _world # fresh airport for each test
var _plane # its plane
var _service # the food service
var _boarding # the passengers
var _takeoff # the takeoff
var _closed: Array # every request_closed the service sent, as [served, time_left]


func before_test() -> void:
	_world = TestWorld.new()
	_plane = _world.airport.get_node("Plane")
	_service = _plane.get_node("FoodService")
	_boarding = _plane.get_node("Passengers")
	_takeoff = _world.airport.get_node("Takeoff")
	_closed = []
	_service.request_closed.connect(func(served, left, _limit): _closed.append([served, left]))
	await await_millis(50)
	_boarding.seat_everyone()


func after_test() -> void:
	_world.close()
	await await_idle_frame()


func _counter(item: String) -> Node3D:
	## This function gives the galley counter for food or water
	# item: "food" or "water"
	return _service.get_node("%sCounter" % item.capitalize())


func _at_counter(item: String) -> CharacterBody3D:
	## This function adds our player in front of a galley counter
	# item: "food" or "water"
	return _world.add_player(1, _counter(item).global_transform * Vector3(0, 0.05, 0.6))


func _beside(seat_name: String) -> Vector3:
	## This function gives the aisle spot beside a seat, where a player hands things over
	# seat_name: the seat
	var seat = _boarding.seats.get_node(seat_name)
	return _plane.to_global(Vector3(AISLE_X, FLOOR_Y, seat.position.z))


func _first_seat() -> String:
	## This function gives the seat of the first passenger
	return _boarding.passengers[0].seat.name


func _passenger(seat_name: String):
	## This function gives the passenger in a seat
	# seat_name: the seat
	for p in _boarding.passengers:
		if p.seat.name == seat_name:
			return p
	return null


# ---------------- the galley ----------------

func test_galley_counters_are_by_the_cockpit_facing_the_cabin() -> void:
	for item in ["food", "water"]:
		var c = _counter(item)
		var spot = _plane.to_local(c.global_position)
		var face = _plane.global_basis.inverse() * c.global_basis.z
		# in front of the first row, turned to face down the cabin, and clear of the cockpit doorway
		assert_float(spot.z).is_greater(_boarding.seats.get_node("Row1L").position.z + 2.0)
		assert_float(face.z).is_less(-0.9)
		assert_float(absf(spot.x - AISLE_X)).is_greater(1.6)
		assert_str(c.get_node("Sign").text).is_equal(item.to_upper())
		assert_int(c.get_node("Display").get_child_count()).is_equal(3)


func test_take_and_put_back_food() -> void:
	var me = _at_counter("food")
	var counter = _counter("food")
	assert_str(counter.get_prompt(me)).is_equal("Press E to take food")

	counter.interact(1)
	assert_str(_service.held.get(1, "")).is_equal("food")
	assert_str(me.carry.item).is_equal("food")
	assert_str(counter.get_prompt(me)).is_equal("Press E to put the food back")

	# the item shows in front of the player
	await await_millis(50)
	var shown = _service._shown[1]
	assert_bool(shown.visible).is_true()
	assert_float(shown.global_position.distance_to(me.global_transform * _service.HAND_OFF)).is_less(0.05)

	counter.interact(1)
	assert_bool(_service.held.has(1)).is_false()
	assert_str(me.carry.item).is_equal("")
	assert_bool(_service._shown.has(1)).is_false()


func test_by_the_front_door_e_uses_what_we_look_at() -> void:
	for item in ["food", "water"]:
		var me = _at_counter(item)
		var hands = me.get_node("Interactor")
		var door = _plane.get_node("Doors/FrontDoor%s" % ("L" if item == "food" else "R"))

		_face(me, _counter(item).global_position)
		await await_millis(100)
		assert_object(hands.target).is_same(_counter(item))
		assert_str(hands.prompt).is_equal("Press E to take %s" % item)

		_face(me, door.door.to_global(door._reach_point))
		await await_millis(100)
		assert_object(hands.target).is_same(door)
		me.free()


func test_pressing_e_at_the_counter_takes_food_and_at_the_door_opens_it() -> void:
	var me = _at_counter("food")
	var door = _plane.get_node("Doors/FrontDoorL")
	_face(me, _counter("food").global_position)
	await await_millis(100)

	_press("interact")
	await await_millis(50)
	assert_str(_service.held.get(1, "")).is_equal("food")
	assert_bool(door.is_open).is_false()

	_face(me, door.door.to_global(door._reach_point))
	await await_millis(100)
	_press("interact")
	await await_millis(50)
	assert_bool(door.is_open).is_true()
	assert_str(_service.held.get(1, "")).is_equal("food")


func _face(me: Node3D, spot: Vector3) -> void:
	## This function turns our player to look at a spot, level (the rig faces +Z, the camera looks along it)
	# me: our player
	# spot: what to look at (global)
	var level = Vector3(spot.x, me.global_position.y, spot.z)
	me.look_at(level, Vector3.UP, true)


func _press(action: String) -> void:
	## This function presses and lets go of a key through the normal input path
	# action: "interact" for E
	for down in [true, false]:
		var ev = InputEventAction.new()
		ev.action = action
		ev.pressed = down
		Input.parse_input_event(ev)


func test_one_item_at_a_time() -> void:
	var me = _at_counter("food")
	_counter("food").interact(1)
	# with food in hand the water counter offers nothing
	_world.place(me, _counter("water").global_transform * Vector3(0, 0.05, 0.6))
	assert_str(_counter("water").get_prompt(me)).is_equal("")


func test_no_crates_with_food_in_hand() -> void:
	var me = _at_counter("food")
	_counter("food").interact(1)
	var crate = _world.crate("Crate1")
	_world.place(me, crate.global_position + Vector3(-1.0, 0.03, 0), 90.0)
	assert_str(_world.cargo().get_prompt(me)).is_equal("")


func test_no_food_with_a_crate_in_hand() -> void:
	var crate = _world.crate("Crate1")
	var me = _world.add_player(1, crate.global_position + Vector3(-1.0, 0.03, 0), 90.0)
	await await_millis(50)
	_world.cargo().interact(1)
	assert_bool(_world.cargo().holds_crate(1)).is_true()
	_world.place(me, _counter("food").global_transform * Vector3(0, 0.05, 0.6))
	assert_str(_counter("food").get_prompt(me)).is_equal("")


func test_leaving_empties_the_hands() -> void:
	_at_counter("water")
	_counter("water").interact(1)
	_service._on_player_left(1)
	assert_bool(_service.held.has(1)).is_false()


# ---------------- when requests come (the director decides when; see test_challenge_director.gd) ----------------

func test_start_opens_a_request_with_a_line_and_countdown() -> void:
	assert_bool(_service.can_start()).is_true()
	assert_bool(_service.start()).is_true()
	assert_int(_service.requests.size()).is_equal(1)
	assert_int(_service.active_count()).is_equal(1)

	# the passenger who asked says so, naming the item in its colour, with the time left under it
	await await_millis(100)
	var seat_name = _service.requests.keys()[0]
	var item = _service.requests[seat_name].item
	var p = _passenger(seat_name)
	assert_bool(p.has_request()).is_true()
	assert_str(p.line).is_equal(_service.requests[seat_name].line)
	assert_str(p.line).contains(DialogueBank.item_tag(item))
	assert_str(p._time_label.text).is_equal("35s")


func test_the_request_line_fits_their_mood_and_stays_up() -> void:
	var p: Passenger = _boarding.passengers[0]
	p.mood = "aggressive"
	var seat_name = _service.open_request(p.seat.name, "water")
	var asked = DialogueBank.lines("request", "aggressive").map(func(l): return DialogueBank.item_line(l, "water"))
	assert_array(asked).contains([p.line])
	assert_bool(p.bubble.no_depth_test).override_failure_message("a request should show through the seats").is_true()

	# it stays up well past an ordinary line's time, until the request closes
	await await_millis(int((Passenger.type_time(SpeechBubble.plain_text(p.line)) + Passenger.BUBBLE_TIME) * 1000) + 300)
	assert_bool(p.is_talking()).is_true()
	assert_str(p.line).is_equal(_service.requests[seat_name].line)

	# nobody else's chatter talks over it
	_boarding._someone_talks()
	assert_str(p.line).is_equal(_service.requests[seat_name].line)


func test_never_more_than_max_open() -> void:
	_service.max_open = 2
	assert_bool(_service.start()).is_true()
	assert_bool(_service.start()).is_true()
	assert_bool(_service.can_start()).is_false()
	assert_int(_service.requests.size()).is_equal(2)


func test_everyone_already_waiting_means_no_new_request() -> void:
	_service.max_open = 99
	for p in _boarding.passengers:
		_service.open_request(p.seat.name, "food")
	assert_str(_service.open_request()).is_equal("")
	assert_bool(_service.can_start()).is_false()


# ---------------- giving ----------------

func test_giving_the_right_item_serves_them() -> void:
	var seat_name = _service.open_request(_first_seat(), "water")
	var me = _at_counter("water")
	_counter("water").interact(1)
	_world.place(me, _beside(seat_name))
	await await_millis(50)
	assert_str(_service.get_prompt(me)).is_equal("Press E to give the water")

	_service.interact(1)
	assert_bool(_service.requests.has(seat_name)).is_false()
	assert_bool(_service.held.has(1)).is_false()
	assert_array(_closed).has_size(1)
	assert_bool(_closed[0][0]).is_true()

	# the countdown goes away and they say thanks
	var p = _passenger(seat_name)
	assert_bool(p.has_request()).is_false()
	assert_bool(p.is_talking()).is_true()
	assert_array(DialogueBank.lines("request_thanks", p.mood)).contains([p.line])


func test_the_wrong_item_does_nothing() -> void:
	var seat_name = _service.open_request(_first_seat(), "water")
	var me = _at_counter("food")
	_counter("food").interact(1)
	_world.place(me, _beside(seat_name))
	await await_millis(50)
	assert_str(_service.get_prompt(me)).is_equal("They want water, not food")

	_service.interact(1)
	assert_bool(_service.requests.has(seat_name)).is_true()
	assert_str(_service.held.get(1, "")).is_equal("food")
	assert_array(_closed).is_empty()


func test_empty_hands_say_what_they_want() -> void:
	var seat_name = _service.open_request(_first_seat(), "food")
	var me = _world.add_player(1, _beside(seat_name))
	await await_millis(50)
	assert_str(_service.get_prompt(me)).is_equal("They want food")


func test_running_out_of_time_closes_it_with_a_complaint() -> void:
	var seat_name = _service.open_request(_first_seat(), "food")
	_service.requests[seat_name].time_left = 0.05
	await await_millis(200)
	assert_bool(_service.requests.has(seat_name)).is_false()
	assert_array(_closed).has_size(1)
	assert_bool(_closed[0][0]).is_false()

	var p = _passenger(seat_name)
	assert_bool(p.has_request()).is_false()
	assert_array(DialogueBank.lines("request_missed", p.mood)).contains([p.line])


func test_a_late_joiner_hears_the_same_request() -> void:
	var seat_name = _service.open_request(_first_seat(), "food")
	var line = _service.requests[seat_name].line
	_service.requests.clear()
	_passenger(seat_name).clear_request()

	# what a client does with the server's answer
	_service._apply_state([[seat_name, "food", 20.0, line]], [])
	assert_str(_passenger(seat_name).line).is_equal(line)
	assert_bool(_passenger(seat_name).has_request()).is_true()


# ---------------- the countdown ----------------

func test_countdown_turns_orange_then_red() -> void:
	var p = _boarding.passengers[0]
	p.show_request(35.0, 35.0)
	assert_that(p._time_label.modulate).is_equal(PassengerScript.COUNTDOWN_CALM)
	p.show_request(17.5, 35.0)
	assert_that(p._time_label.modulate).is_equal(PassengerScript.COUNTDOWN_HURRY)
	p.show_request(0.0, 35.0)
	assert_that(p._time_label.modulate).is_equal(PassengerScript.COUNTDOWN_LATE)
	assert_str(p._time_label.text).is_equal("0s")


func test_waiting_passengers_do_not_chat() -> void:
	for p in _boarding.passengers:
		_service.open_request(p.seat.name, "water")
	await await_millis(50)
	_boarding._someone_talks()
	for p in _boarding.passengers:
		assert_str(p.line).override_failure_message("%s talked over their request" % p.name) 				.is_equal(_service.requests[p.seat.name].line)
