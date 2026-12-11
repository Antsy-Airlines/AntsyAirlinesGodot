extends GdUnitTestSuite
## Food and water requests in the real airport without a network: the galley counters and their picker (choosing a
## variety), carrying an item, opening requests for one variety, giving the right variety, the wrong one (pushed back,
## a complaint naming both), running out of time, and the request line (variety named in its kind's colour) with its
## countdown over the passenger.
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
var _wrong: Array # every player wrong_item_given named


func before_test() -> void:
	_world = TestWorld.new()
	_plane = _world.airport.get_node("Plane")
	_service = _plane.get_node("FoodService")
	_boarding = _plane.get_node("Passengers")
	_takeoff = _world.airport.get_node("Takeoff")
	_closed = []
	_service.request_closed.connect(func(served, left, _limit): _closed.append([served, left]))
	_wrong = []
	_service.wrong_item_given.connect(func(id): _wrong.append(id))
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


func _take(item: String, id: String = "") -> String:
	## This function takes a variety from a galley counter like a player does: E opens the picker, then a click on
	## a cell (the first one unless told)
	# item: "food" or "water", the counter
	# id: the variety to click, or "" for the first
	# returns: the variety clicked
	_counter(item).interact(1)
	var cell = _cell(id)
	cell.pressed.emit()
	return cell.item_id


func _cell(id: String = ""):
	## This function finds a cell of the open picker (the first unless told)
	# id: the variety, or "" for the first
	for cell in _service.picker.cells():
		if id == "" or cell.item_id == id:
			return cell
	return null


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
		assert_str(c.get_node("Sign").text).is_equal("SNACKS" if item == "food" else "DRINKS")


func test_every_variety_stands_on_its_counter() -> void:
	for item in ["food", "water"]:
		var shown = _counter(item).get_node("Display").get_children()
		var varieties = ServiceMenu.main().of_kind(item)
		assert_int(shown.size()).is_equal(varieties.size())
		for i in varieties.size():
			assert_str(shown[i].prop_name).is_equal(varieties[i].id)


func test_the_menu_has_five_chips_and_four_drinks_with_models() -> void:
	var menu = ServiceMenu.main()
	assert_array(menu.of_kind("food").map(func(i): return i.id)).is_equal(
		["red_chips", "blue_chips", "green_chips", "orange_chips", "purple_chips"])
	assert_array(menu.of_kind("water").map(func(i): return i.id)).is_equal(["water", "milk", "orange_juice", "apple_juice"])
	for item in menu.items:
		var made = GalleyCounter.make_item(item.id)
		add_child(made)
		assert_bool(made.has_model()).override_failure_message("no model for %s" % item.id).is_true()
		made.free()


func test_take_and_put_back_food() -> void:
	var me = _at_counter("food")
	var counter = _counter("food")
	assert_str(counter.get_prompt(me)).is_equal("Press E to choose a snack")

	# E opens the picker with every snack without stopping us; the hands stay empty until we choose
	counter.interact(1)
	assert_bool(_service.picker.is_open()).is_true()
	assert_int(_service.picker.cells().size()).is_equal(5)
	assert_bool(PlayerLock.is_player_locked(me)).is_false()
	assert_bool(_service.held.has(1)).is_false()

	_cell("blue_chips").pressed.emit()
	assert_bool(_service.picker.is_open()).is_false()
	assert_bool(PlayerLock.is_player_locked(me)).is_false()
	assert_str(_service.held.get(1, "")).is_equal("blue_chips")
	assert_str(me.carry.item).is_equal("food")
	assert_str(counter.get_prompt(me)).is_equal("Press E to put the Blue Chips back")

	# the item shows in front of the player
	await await_millis(50)
	var shown = _service._shown[1]
	assert_bool(shown.visible).is_true()
	var centre = shown.global_transform * shown.shown_bounds().get_center() # the item's middle, held below the eyes to the right
	assert_float(centre.distance_to(me.global_transform * _service.HOLD_POINT)).is_less(0.05)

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
		assert_str(hands.prompt).is_equal("Press E to choose a %s" % ("snack" if item == "food" else "drink"))

		_face(me, door.door.to_global(door._reach_point))
		await await_millis(100)
		assert_object(hands.target).is_same(door)
		me.free()


func test_pressing_e_at_the_counter_takes_food_and_at_the_door_opens_it() -> void:
	var me = _at_counter("food")
	var door = _plane.get_node("Doors/FrontDoorL")
	_face(me, _counter("food").global_position)
	await await_millis(100)

	# E opens the picker, a click takes a cell (the first); E again does nothing while it is open
	_press("interact")
	await await_millis(50)
	assert_bool(_service.picker.is_open()).is_true()
	_press("interact")
	await await_millis(50)
	assert_bool(_service.picker.is_open()).is_true()
	_service.picker.cells()[0].pressed.emit()
	await await_millis(50)
	assert_bool(_service.picker.is_open()).is_false()
	assert_str(_service.held.get(1, "")).is_equal("red_chips")
	assert_bool(door.is_open).is_false()

	_face(me, door.door.to_global(door._reach_point))
	await await_millis(100)
	_press("interact")
	await await_millis(50)
	assert_bool(door.is_open).is_true()
	assert_str(_service.held.get(1, "")).is_equal("red_chips")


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


func test_clicking_a_cell_takes_that_one() -> void:
	var me = _at_counter("water")
	_face(me, _counter("water").global_position)
	await await_millis(100)
	_press("interact")
	await await_millis(50)
	var juice = _service.picker.cells().filter(func(cell): return cell.item_id == "orange_juice")
	juice[0].pressed.emit()
	await await_millis(50)
	assert_str(_service.held.get(1, "")).is_equal("orange_juice")
	assert_str(me.carry.item).is_equal("water")


func test_tab_closes_the_picker_without_taking_anything() -> void:
	var me = _at_counter("water")
	_counter("water").interact(1)
	await await_millis(50)
	_press("toggle_menu")
	await await_millis(50)
	assert_bool(_service.picker.is_open()).is_false()
	assert_bool(_service.held.has(1)).is_false()
	assert_bool(PlayerLock.is_player_locked(me)).is_false()


func test_a_cutscene_closes_the_picker_and_keeps_its_own_lock() -> void:
	var me = _at_counter("food")
	_counter("food").interact(1)
	var cutscene_lock = PlayerLock.new()
	cutscene_lock.lock(me) # what the cutscene director does when a cutscene starts
	_service.picker.close() # what the picker does on its next frame
	assert_bool(PlayerLock.is_player_locked(me)).is_true()
	assert_bool(me.is_physics_processing()).is_false()
	cutscene_lock.unlock()
	assert_bool(me.is_physics_processing()).is_true()


func test_we_can_walk_with_the_picker_open_and_walking_away_closes_it() -> void:
	var me = _at_counter("food")
	_counter("food").interact(1)
	await await_millis(50)
	assert_bool(me.is_physics_processing()).is_true()
	_world.place(me, me.global_position + Vector3(0, 0, 1.0)) # a step back: still open
	await await_millis(50)
	assert_bool(_service.picker.is_open()).is_true()
	_world.place(me, me.global_position + Vector3(0, 0, ItemPicker.WALK_AWAY_DISTANCE + 1.0))
	await await_millis(50)
	assert_bool(_service.picker.is_open()).is_false()


func test_the_grid_scrolls_past_two_rows() -> void:
	_at_counter("food")
	var many: Array[PickerEntry] = []
	for i in 15: # 4 rows of 4
		many.append(PickerEntry.make("bag_%d" % i, "Bag %d" % i, GalleyCounter.make_item.bind("red_chips")))
	_service.picker.open("Choose a snack", many)
	await await_millis(50)
	var grid: GridContainer = _service.picker.get_node("%Grid")
	var scroll: ScrollContainer = _service.picker.get_node("%Scroll")
	assert_int(grid.columns).is_equal(4)
	assert_float(scroll.size.y).is_less(grid.size.y / 1.5) # two rows of four shown
	assert_bool(scroll.get_v_scroll_bar().visible).is_true()
	_service.picker.close()


func test_the_server_refuses_a_variety_from_afar_or_unknown() -> void:
	var me = _at_counter("food")
	assert_bool(_service.take(1, "no_such_snack")).is_false()
	assert_bool(_service.take(1, "milk")).is_false() # the drinks counter is not in reach from here
	_world.place(me, _beside(_first_seat()))
	assert_bool(_service.take(1, "red_chips")).is_false()
	assert_bool(_service.held.has(1)).is_false()


func test_one_item_at_a_time() -> void:
	var me = _at_counter("food")
	_take("food")
	# with food in hand the water counter offers nothing
	_world.place(me, _counter("water").global_transform * Vector3(0, 0.05, 0.6))
	assert_str(_counter("water").get_prompt(me)).is_equal("")


func test_no_crates_with_food_in_hand() -> void:
	var me = _at_counter("food")
	_take("food")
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
	_take("water")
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
	var req = _service.requests[seat_name]
	assert_str(ServiceMenu.main().kind_of(req.variety)).is_equal(req.item) # one variety on the menu, of its kind
	var p = _passenger(seat_name)
	assert_bool(p.has_request()).is_true()
	assert_str(p.line).is_equal(req.line)
	assert_str(p.line).contains(DialogueBank.item_tag(req.variety))
	assert_str(p._time_label.text).is_equal("35s")


func test_the_request_line_fits_their_mood_and_stays_up() -> void:
	var p: Passenger = _boarding.passengers[0]
	p.mood = "aggressive"
	var seat_name = _service.open_request(p.seat.name, "", "milk")
	var asked = DialogueBank.lines("request", "aggressive").map(func(l): return DialogueBank.item_line(l, "milk"))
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

func test_a_request_of_a_kind_picks_one_of_its_varieties() -> void:
	var seat_name = _service.open_request(_first_seat(), "food")
	var variety = _service.requests[seat_name].variety
	assert_array(ServiceMenu.main().of_kind("food").map(func(i): return i.id)).contains([variety])
	assert_str(_service.requests[seat_name].item).is_equal("food")


func test_giving_the_right_item_serves_them() -> void:
	var seat_name = _service.open_request(_first_seat(), "", "milk")
	var me = _at_counter("water")
	_take("water", "milk")
	_world.place(me, _beside(seat_name))
	await await_millis(50)
	assert_str(_service.get_prompt(me)).is_equal("Press E to give the Milk")

	_service.interact(1)
	assert_bool(_service.requests.has(seat_name)).is_false()
	assert_bool(_service.held.has(1)).is_false()
	assert_array(_closed).has_size(1)
	assert_bool(_closed[0][0]).is_true()
	assert_array(_wrong).is_empty()

	# the countdown goes away and they say thanks
	var p = _passenger(seat_name)
	assert_bool(p.has_request()).is_false()
	assert_bool(p.is_talking()).is_true()
	assert_array(DialogueBank.lines("request_thanks", p.mood)).contains([p.line])


func test_the_wrong_variety_is_pushed_back() -> void:
	var seat_name = _service.open_request(_first_seat(), "", "milk")
	var me = _at_counter("water")
	_take("water", "water")
	_world.place(me, _beside(seat_name))
	await await_millis(50)
	assert_str(_service.get_prompt(me)).is_equal("Press E to give the Water")

	# they hand it back, complain naming what they want and what they got, and keep waiting
	_service.interact(1)
	assert_bool(_service.requests.has(seat_name)).is_true()
	assert_bool(_service.held.has(1)).is_false()
	assert_str(me.carry.item).is_equal("")
	assert_array(_wrong).is_equal([1])
	assert_array(_closed).is_empty()
	var p = _passenger(seat_name)
	var complaints = DialogueBank.lines("request_wrong", p.mood).map(
			func(l): return DialogueBank.item_line(l, "milk", "water"))
	assert_array(complaints).contains([p.line])
	assert_str(_service.requests[seat_name].line).is_equal(p.line)
	assert_bool(p.has_request()).is_true()

	# the right one still serves them
	_world.place(me, _counter("water").global_transform * Vector3(0, 0.05, 0.6))
	_take("water", "milk")
	_world.place(me, _beside(seat_name))
	await await_millis(50)
	_service.interact(1)
	assert_bool(_service.requests.has(seat_name)).is_false()
	assert_array(_wrong).has_size(1)


func test_the_wrong_kind_is_pushed_back_too() -> void:
	var seat_name = _service.open_request(_first_seat(), "", "milk")
	var me = _at_counter("food")
	_take("food", "red_chips")
	_world.place(me, _beside(seat_name))
	await await_millis(50)
	_service.interact(1)
	assert_bool(_service.requests.has(seat_name)).is_true()
	assert_bool(_service.held.has(1)).is_false()
	assert_array(_wrong).is_equal([1])


func test_empty_hands_do_nothing() -> void:
	var seat_name = _service.open_request(_first_seat(), "", "milk")
	_world.add_player(1, _beside(seat_name))
	await await_millis(50)
	_service.interact(1)
	assert_bool(_service.requests.has(seat_name)).is_true()
	assert_array(_wrong).is_empty()


func test_empty_hands_say_what_they_want() -> void:
	var seat_name = _service.open_request(_first_seat(), "", "red_chips")
	var me = _world.add_player(1, _beside(seat_name))
	await await_millis(50)
	assert_str(_service.get_prompt(me)).is_equal("They want Red Chips")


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
	_service._apply_state([[seat_name, "blue_chips", 20.0, line]], [])
	assert_str(_service.requests[seat_name].variety).is_equal("blue_chips")
	assert_str(_service.requests[seat_name].item).is_equal("food")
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
