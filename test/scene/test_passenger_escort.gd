extends GdUnitTestSuite
## Passenger escort in the real airport without a network: who gets up, the "!" warning, wandering the aisle,
## Integrity draining only while nobody leads them, taking them by the hand (hold E), full hands,
## following the leader, sitting back down at their row, letting go, the director's side of it, and passengers
## knocked out by turbulence (they land in the aisle, stay put and lower the rating instead).
## Offline we are the server, so escort.interact(id) / escort.release(id) are what the server runs when player <id>
## presses or lets go of E.

# Getting References for the helpers
const TestWorld := preload("res://test/helpers/test_world.gd") # current scene with the airport
const EscortScript := preload("res://scripts/gameplay/challenges/passenger_escort.gd") # the constants and lead_spot

# Declaring Default/Const variables
const UP_TIME := 800 # milliseconds for a passenger to finish getting up (SIT_TIME is 0.6 s)
const BESIDE := 0.8 # metres along the aisle from a passenger to stand when taking their hand

# Declaring tracking variables
var _world # fresh airport for each test
var _plane # its plane
var _escort # the passenger escort
var _boarding # the passengers
var _service # the food service
var _integrity # the integrity
var _rating # the passenger rating
var _fixed: Array # every fixed the escort sent, as [ids, seconds]


func before_test() -> void:
	_world = TestWorld.new()
	_plane = _world.airport.get_node("Plane")
	_escort = _plane.get_node("PassengerEscort")
	_boarding = _plane.get_node("Passengers")
	_service = _plane.get_node("FoodService")
	_integrity = _world.airport.get_node("Integrity")
	_rating = _world.airport.get_node("PassengerRating")
	_fixed = []
	_escort.fixed.connect(func(ids, seconds): _fixed.append([ids, seconds]))
	await await_millis(50)
	_boarding.seat_everyone()


func after_test() -> void:
	_world.close()
	await await_idle_frame()


func _passenger(seat_name: String) -> Passenger:
	## This function gives the passenger of a seat
	# seat_name: the seat
	for p in _boarding.passengers:
		if p.seat.name == seat_name:
			return p
	return null


func _up(seat_name: String = "") -> Passenger:
	## This function sends a passenger out of their seat, waits until they stand, and puts them in the aisle
	## a few rows from their own, where they stay (no wandering off on their own, so the test knows where they are)
	# seat_name: whose seat, or "" for anyone
	var sent = _escort.send_out(seat_name)
	assert_str(sent).is_not_empty()
	_escort._walk_in[sent] = 999.0
	await await_millis(UP_TIME)
	var p = _passenger(sent)
	_in_aisle(p, _away_from_row(p))
	return p


func _in_aisle(p: Passenger, z: float) -> void:
	## This function puts a passenger out of their seat at a spot in the aisle
	# p: the passenger
	# z: how far along the aisle, in plane space
	p.stand_at(Vector3(_boarding.aisle_x, _boarding.floor_y, z))


func _beside(p: Passenger) -> CharacterBody3D:
	## This function adds our player in the aisle just in front of a passenger, looking at them (E uses what we look at)
	# p: the passenger
	var spot = Vector3(_boarding.aisle_x, _boarding.floor_y + 0.05, p.position.z + BESIDE)
	var me = _world.add_player(1, _plane.to_global(spot))
	var level = Vector3(p.global_position.x, me.global_position.y, p.global_position.z)
	if not level.is_equal_approx(me.global_position):
		me.look_at(level, Vector3.UP, true) # the rig faces +Z
	return me


func _away_from_row(p: Passenger) -> float:
	## This function gives a spot along the aisle well away from a passenger's row, inside the cabin
	# p: the passenger
	var ends = _escort._aisle_ends()
	var row = p.row_spot().z
	return row - 3.0 if row - 3.0 > ends.x else row + 3.0


# ---------------- getting up ----------------

func test_the_escort_is_a_drag_thing_under_the_plane() -> void:
	assert_bool(_escort.hold_to_use).is_true()
	assert_float(_escort.interact_range).is_equal(EscortScript.GRAB_RANGE)
	assert_vector(_escort.position).is_equal(Vector3.ZERO) # no offset, so spots are plane space


func test_getting_up_says_a_line_and_shows_the_warning() -> void:
	var seat_name = _escort.send_out()
	var p = _passenger(seat_name)
	assert_bool(p.is_out()).is_true()
	assert_int(p.state).is_equal(Passenger.State.OUT)
	assert_array(DialogueBank.lines("escort_up", p.mood)).contains([p.line])
	assert_bool(_escort.out.has(seat_name)).is_true()

	await await_millis(UP_TIME)
	assert_bool(p.warning.visible).is_true()
	assert_bool(p.is_wandering()).is_true()
	assert_float(p.position.distance_to(p.standing_pose().origin)).is_less(0.05) # standing in their row


func test_only_seated_passengers_without_a_request_get_up() -> void:
	# one passenger asks for food, so only the others are free
	var asking = _service.open_request(_boarding.passengers[0].seat.name, "food")
	await await_millis(50)
	assert_array(_escort._free_seats()).not_contains([asking])
	assert_int(_escort._free_seats().size()).is_equal(_boarding.passengers.size() - 1)

	# nobody boarded yet means nobody to send out
	for p in _boarding.passengers:
		p.state = Passenger.State.WALKING
	assert_bool(_escort.can_start()).is_false()
	assert_str(_escort.send_out()).is_empty()


func test_food_and_water_skip_passengers_out_of_their_seat() -> void:
	var p = await _up()
	assert_array(_service._free_seats()).not_contains([p.seat.name])


func test_never_more_than_max_out() -> void:
	for i in _escort.max_out:
		assert_bool(_escort.can_start()).is_true()
		assert_bool(_escort.start()).is_true()
	assert_int(_escort.active_count()).is_equal(_escort.max_out)
	assert_bool(_escort.can_start()).is_false()


func test_the_same_passenger_never_gets_up_twice() -> void:
	var p = await _up()
	assert_str(_escort.send_out(p.seat.name)).is_empty()
	assert_int(_escort.active_count()).is_equal(1)


# ---------------- wandering ----------------

func test_steps_into_the_aisle_then_wanders_along_it() -> void:
	var p = await _up()
	var ends = _escort._aisle_ends()

	# the first walk is out of the row; after that only along the aisle, inside the cabin
	for i in 4:
		_escort._walk_in[p.seat.name] = 0.0
		await await_millis(100)
		_escort._walk_in[p.seat.name] = 999.0
		var target = _escort.out[p.seat.name].target
		assert_float(target.x).is_equal_approx(_boarding.aisle_x, 0.01)
		assert_float(target.z).is_between(ends.x, ends.y)
		# finishing the walk before the next one
		p.stand_at(target)
	assert_float(p.position.x).is_equal_approx(_boarding.aisle_x, 0.01)


func test_walks_at_the_boarding_pace() -> void:
	var p = await _up()
	var z = p.row_spot().z
	_in_aisle(p, z)
	_escort._walk_to(p.seat.name, p.position, Vector3(_boarding.aisle_x, _boarding.floor_y, z - 3.0))
	await await_millis(500)
	var walked = absf(p.position.z - z)
	assert_float(walked).is_between(Passenger.WALK_SPEED * 0.3, Passenger.WALK_SPEED * 0.7)


func test_integrity_drains_while_they_wander() -> void:
	await _up()
	var before = _integrity._exact
	await await_millis(1000)
	var lost = before - _integrity._exact
	assert_float(lost).is_between(_escort.drain_per_sec * 0.7, _escort.drain_per_sec * 1.5)


# ---------------- taking them by the hand ----------------

func test_hold_left_click_to_lead_them_back() -> void:
	var p = await _up()
	_in_aisle(p, _away_from_row(p))
	var me = _beside(p)
	await await_idle_frame()
	assert_str(_escort.get_prompt(me)).is_equal("Hold E to lead them back")
	assert_bool(_escort.can_interact(me)).is_true()

	_escort.interact(1)
	await await_idle_frame()
	assert_int(_escort.out[p.seat.name].leader).is_equal(1)
	assert_str(me.carry.item).is_equal(EscortScript.HELD_ITEM)
	assert_str(_escort.get_prompt(me)).is_equal("Leading them back to their seat")
	assert_bool(p.is_led()).is_true()
	assert_bool(p.warning.visible).is_false()


func test_the_leader_sees_a_red_marker_over_the_seat() -> void:
	var p = await _up()
	var me = _beside(p)
	await await_idle_frame()
	var marker: WorldMarker = _escort.seat_marker
	assert_bool(marker.visible).is_false()

	# leading them: a red marker, seen through the seats, over their own seat with its name
	_escort.interact(1)
	await await_idle_frame()
	assert_bool(marker.visible).is_true()
	assert_int(marker.kind).is_equal(WorldLabel.Kind.DANGER)
	assert_bool(marker.see_through).is_true()
	assert_str(marker.text).contains(EscortScript.seat_label(p.seat.name))
	var gap = marker.global_position - p.seat.global_position
	assert_float(Vector2(gap.x, gap.z).length()).is_less(0.01)
	assert_float(gap.y).is_greater(0.5)

	# letting go hides it
	_escort.release(1)
	await await_idle_frame()
	assert_bool(marker.visible).is_false()
	assert_object(me).is_not_null()


func test_only_the_leader_sees_the_seat_marker() -> void:
	var p = await _up()
	_world.add_marker(2, _plane.to_global(Vector3(_boarding.aisle_x, _boarding.floor_y, p.position.z + BESIDE)))

	# someone else leads them: nothing on our screen
	_escort._set_leader(p.seat.name, 2, p.position)
	await await_idle_frame()
	assert_bool(_escort.seat_marker.visible).is_false()


func test_seat_labels_read_like_seats() -> void:
	assert_str(EscortScript.seat_label("Row3L")).is_equal("SEAT 3L")
	assert_str(EscortScript.seat_label("Row12R")).is_equal("SEAT 12R")


func test_nobody_to_lead_while_they_are_still_getting_up() -> void:
	var seat_name = _escort.send_out()
	var me = _beside(_passenger(seat_name))
	assert_str(_escort.get_prompt(me)).is_equal("")
	_escort.interact(1)
	assert_int(_escort.out[seat_name].leader).is_equal(0)


func test_out_of_reach_means_no_prompt() -> void:
	var p = await _up()
	var spot = Vector3(_boarding.aisle_x, _boarding.floor_y + 0.05, p.position.z + EscortScript.GRAB_RANGE + 1.0)
	var me = _world.add_player(1, _plane.to_global(spot))
	assert_str(_escort.get_prompt(me)).is_equal("")
	_escort.interact(1)
	assert_int(_escort.out[p.seat.name].leader).is_equal(0)


func test_full_hands_cannot_lead() -> void:
	var p = await _up()
	var me = _beside(p)
	for item in ["food", "water", "toolkit"]:
		me.carry.reset()
		me.carry.pick_up(item, null)
		assert_str(_escort.get_prompt(me)).is_equal("")
		_escort.interact(1)
		assert_int(_escort.out[p.seat.name].leader).is_equal(0)


func test_leading_fills_the_hands() -> void:
	var p = await _up()
	var me = _beside(p)
	_escort.interact(1)

	# the galley and the toolkit see full hands
	assert_str(_service.counter_prompt(me, "food")).is_equal("")
	assert_str(_plane.get_node("Toolkit").get_prompt(me)).is_equal("")


func test_one_passenger_per_leader() -> void:
	var first = await _up()
	var second = await _up()
	_in_aisle(second, first.position.z + 0.3)
	var me = _beside(first)
	_escort.interact(1)
	await await_idle_frame()
	_escort.interact(1)
	assert_int(_escort.out[first.seat.name].leader + _escort.out[second.seat.name].leader).is_equal(1)


func test_two_players_cannot_lead_the_same_passenger() -> void:
	var p = await _up()
	_beside(p)
	var spot = Vector3(_boarding.aisle_x, _boarding.floor_y + 0.05, p.position.z - BESIDE)
	var other = _world.add_player(2, _plane.to_global(spot))
	_escort.interact(1)
	await await_idle_frame()
	assert_str(_escort.get_prompt(other)).is_equal("")
	_escort.interact(2)
	assert_int(_escort.out[p.seat.name].leader).is_equal(1)


func test_no_drain_while_led() -> void:
	var p = await _up()
	_in_aisle(p, _away_from_row(p))
	_beside(p)
	_escort.interact(1)
	await await_idle_frame()
	var before = _integrity._exact
	await await_millis(500)
	assert_float(_integrity._exact).is_equal(before)


# ---------------- following and sitting back ----------------

func test_follows_behind_the_leader_along_the_aisle() -> void:
	var p = await _up()
	var start = _away_from_row(p)
	_in_aisle(p, start)
	var me = _beside(p)
	_escort.interact(1)

	# the leader walks a little further from the row: the passenger keeps LEAD_GAP away, on the side away from the row
	var away = signf(start - p.row_spot().z)
	var leader_z = start + away * 2.0
	_world.place(me, _plane.to_global(Vector3(_boarding.aisle_x, _boarding.floor_y + 0.05, leader_z)))
	await await_millis(600)
	assert_float(p.position.x).is_equal_approx(_boarding.aisle_x, 0.01)
	var me_z = _plane.to_local(me.global_position).z
	assert_float(absf(me_z - p.position.z)).is_equal_approx(EscortScript.LEAD_GAP, 0.15)
	assert_float((p.position.z - me_z) * away).is_greater(0.0)
	assert_bool(_escort.out.has(p.seat.name)).is_true() # not at their row yet

	# walking toward the row: now the leader goes first and the passenger comes behind
	_world.place(me, _plane.to_global(Vector3(_boarding.aisle_x, _boarding.floor_y + 0.05, start - away * 1.0)))
	await await_millis(600)
	me_z = _plane.to_local(me.global_position).z
	assert_float(p.position.z - me_z).is_equal_approx(away * EscortScript.LEAD_GAP, 0.15)


func test_keeps_up_with_a_running_leader() -> void:
	var p = await _up()
	var start = _away_from_row(p)
	_in_aisle(p, start)
	var me = _beside(p)
	_escort.interact(1)
	var away = signf(start - p.row_spot().z)

	# moving the leader at full player speed (5 m/s) for a while: the gap stays small
	for i in 10:
		var z = start + BESIDE * away + away * 5.0 * 0.05 * (i + 1)
		_world.place(me, _plane.to_global(Vector3(_boarding.aisle_x, _boarding.floor_y + 0.05, z)))
		await await_millis(50)
	var gap = absf(_plane.to_local(me.global_position).z - p.position.z)
	assert_float(gap).is_less(EscortScript.LEAD_GAP + 1.0)


func test_reaching_their_row_sits_them_back_down() -> void:
	var p = await _up()
	var start = _away_from_row(p)
	_in_aisle(p, start)
	var me = _beside(p)
	_escort.interact(1)

	# almost there is not enough
	var row = p.row_spot().z
	var toward = signf(row - start)
	var close = row - toward * (EscortScript.ROW_REACH + 0.3)
	_world.place(me, _plane.to_global(Vector3(_boarding.aisle_x, _boarding.floor_y + 0.05, close)))
	await await_millis(300)
	assert_bool(_escort.out.has(p.seat.name)).is_true()

	# the leader walks to the row, with the passenger behind them
	_world.place(me, _plane.to_global(Vector3(_boarding.aisle_x, _boarding.floor_y + 0.05, row)))
	await await_millis(1500)
	assert_bool(_escort.out.has(p.seat.name)).is_false()
	assert_str(me.carry.item).is_equal("")
	assert_array(DialogueBank.lines("escort_thanks", p.mood)).contains([p.line])
	assert_int(_fixed.size()).is_equal(1)
	assert_array(_fixed[0][0]).contains_exactly([1])
	assert_float(_fixed[0][1]).is_greater(0.5)

	# walking into the row and easing into the seat, then the clock poses them again
	await await_millis(2500)
	assert_bool(p.is_out()).is_false()
	assert_int(p.state).is_equal(Passenger.State.SEATED)
	assert_bool(p.warning.visible).is_false()
	var sit = _boarding.to_local_transform(p.seat.sit_transform())
	assert_float(p.position.distance_to(sit.origin)).is_less(0.01)

	# the hands are free again for the next thing
	assert_str(_service.counter_prompt(me, "food")).is_equal("Press E to choose a snack")


func test_a_seated_passenger_can_get_up_again_later() -> void:
	var p = await _up()
	_escort._put_back(p.seat.name)
	await await_millis(4500)
	assert_int(p.state).is_equal(Passenger.State.SEATED)
	assert_array(_escort._free_seats()).contains([p.seat.name])


# ---------------- letting go ----------------

func test_letting_go_leaves_them_wandering() -> void:
	var p = await _up()
	_in_aisle(p, _away_from_row(p))
	var me = _beside(p)
	_escort.interact(1)
	await await_idle_frame()

	_escort.release(1)
	await await_idle_frame()
	assert_int(_escort.out[p.seat.name].leader).is_equal(0)
	assert_str(me.carry.item).is_equal("")
	assert_bool(p.is_wandering()).is_true()
	assert_bool(p.warning.visible).is_true()
	assert_str(_escort.get_prompt(me)).is_equal("Hold E to lead them back")


func test_dropping_with_g_lets_go_of_the_passenger() -> void:
	var p = await _up()
	var me = _beside(p)
	_escort.interact(1)
	await await_idle_frame()

	me.get_node("Interactor")._request_drop() # what the server runs when we press G
	await await_idle_frame()
	assert_int(_escort.out[p.seat.name].leader).is_equal(0)
	assert_bool(me.carry.is_empty()).is_true()
	assert_bool(p.is_wandering()).is_true()


func test_letting_go_without_leading_does_nothing() -> void:
	var p = await _up()
	_beside(p)
	_escort.release(1)
	assert_int(_escort.out[p.seat.name].leader).is_equal(0)


func test_a_leader_who_leaves_lets_go() -> void:
	var p = await _up()
	var me = _beside(p)
	_escort.interact(1)
	await await_idle_frame()
	me.free()
	await await_millis(100)
	assert_int(_escort.out[p.seat.name].leader).is_equal(0)
	assert_bool(p.is_wandering()).is_true()


# ---------------- knocked out by turbulence ----------------

func _knocked() -> Passenger:
	## This function knocks one passenger out of their seat and waits until they landed in the aisle
	var seats = _escort.knock_out(1)
	assert_int(seats.size()).is_equal(1)
	await await_millis(UP_TIME)
	# waiting until they have stopped walking (a slow machine takes longer than the walk itself)
	var p = _passenger(seats[0])
	var waited = 0
	while (not p.is_wandering() or not p._path.is_empty()) and waited < 5000:
		await await_millis(50)
		waited += 50
	return p


func test_knock_out_throws_passengers_out_with_a_line() -> void:
	var seats = _escort.knock_out(2)
	assert_int(seats.size()).is_equal(2)
	for seat_name in seats:
		var p = _passenger(seat_name)
		assert_bool(p.is_out()).is_true()
		assert_bool(_escort.out[seat_name].knocked).is_true()
		assert_array(DialogueBank.lines("escort_knocked", p.mood)).contains([p.line])
	assert_int(_escort.active_count()).is_equal(2)


func test_knock_out_takes_only_who_is_free() -> void:
	# one passenger waits for food: everyone else can be thrown out, never more
	var asking = _service.open_request(_boarding.passengers[0].seat.name, "water")
	await await_millis(50)
	var seats = _escort.knock_out(100)
	assert_int(seats.size()).is_equal(_boarding.passengers.size() - 1)
	assert_array(seats).not_contains([asking])
	assert_array(_escort.knock_out(1)).is_empty()


func test_knock_out_does_not_care_about_max_out() -> void:
	for i in _escort.max_out:
		_escort.start()
	assert_bool(_escort.can_start()).is_false()
	assert_int(_escort.knock_out(1).size()).is_equal(1)
	assert_int(_escort.active_count()).is_equal(_escort.max_out + 1)


func test_knocked_passengers_land_in_the_aisle_a_few_rows_away_and_stay() -> void:
	var p = await _knocked()
	var ends = _escort._aisle_ends()
	# they stop anywhere within ARRIVE_DIST of their spot, depending on how the frames fall
	var near = Passenger.ARRIVE_DIST + 0.001
	assert_float(p.position.x).is_equal_approx(_boarding.aisle_x, near)
	assert_float(p.position.z).is_between(ends.x - near, ends.y + near)
	var from_row = absf(p.position.z - p.row_spot().z)
	assert_float(from_row).is_between(EscortScript.THROW_MIN - near, EscortScript.THROW_MAX + near)
	assert_bool(p.warning.visible).is_true()

	# dazed: no more walking
	assert_bool(_escort._walk_in.has(p.seat.name)).is_false()
	var spot = p.position
	await await_millis(1500)
	assert_vector(p.position).is_equal(spot)


func test_knocked_out_lowers_the_rating_not_integrity() -> void:
	await _knocked()
	var integrity_before = _integrity._exact
	var rating_before = _rating.rating
	_escort._rating_owed = 0.0 # counting from here, so 2.2 s is two steps
	await await_millis(2200)
	assert_float(_integrity._exact).is_equal(integrity_before)
	assert_float(rating_before - _rating.rating).is_between(EscortScript.RATING_STEP - 0.001, 2.0 * EscortScript.RATING_STEP + 0.001)


func test_rating_stays_while_a_knocked_passenger_is_led() -> void:
	var p = await _knocked()
	_beside(p)
	_escort.interact(1)
	await await_idle_frame()
	assert_int(_escort.out[p.seat.name].leader).is_equal(1)
	var before = _rating.rating
	_escort._rating_owed = 0.0
	await await_millis(1500)
	assert_float(_rating.rating).is_equal(before)


func test_a_knocked_passenger_let_go_stays_put() -> void:
	var p = await _knocked()
	_beside(p)
	_escort.interact(1)
	await await_idle_frame()
	_escort.release(1)
	await await_idle_frame()
	assert_bool(_escort._walk_in.has(p.seat.name)).is_false()
	var spot = p.position
	await await_millis(1500)
	assert_vector(p.position).is_equal(spot)


func test_a_knocked_passenger_is_led_back_the_same_way() -> void:
	var p = await _knocked()
	var me = _beside(p)
	_escort.interact(1)
	_world.place(me, _plane.to_global(Vector3(_boarding.aisle_x, _boarding.floor_y + 0.05, p.row_spot().z)))
	await await_millis(1000)
	assert_bool(_escort.out.has(p.seat.name)).is_false()
	assert_int(_fixed.size()).is_equal(1)
	await await_millis(3500)
	assert_int(p.state).is_equal(Passenger.State.SEATED)


# ---------------- holding E, through the Interactor ----------------

func test_holding_and_letting_go_of_e() -> void:
	var p = await _up()
	_in_aisle(p, _away_from_row(p))
	var me = _beside(p)
	await await_millis(100)
	var hands = me.get_node("Interactor")
	assert_object(hands.target).is_same(_escort)
	assert_str(hands.prompt).contains("Hold E to lead them back")

	_click(true)
	await await_millis(50)
	assert_int(_escort.out[p.seat.name].leader).is_equal(1)
	assert_object(hands.dragging).is_same(_escort)

	_click(false)
	await await_millis(50)
	assert_int(_escort.out[p.seat.name].leader).is_equal(0)
	assert_object(hands.dragging).is_null()


func test_a_release_we_never_got_still_lets_go() -> void:
	var p = await _up()
	_in_aisle(p, _away_from_row(p))
	_beside(p)
	await await_millis(100)
	_click(true)
	await await_millis(50)
	assert_int(_escort.out[p.seat.name].leader).is_equal(1)

	# the button comes up without an event reaching the game (like the window losing focus)
	Input.action_release("interact")
	await await_millis(50)
	assert_int(_escort.out[p.seat.name].leader).is_equal(0)


func _click(down: bool) -> void:
	## This function presses or lets go of E (held) through the normal input path
	# down: true to press, false to let go
	var ev = InputEventAction.new()
	ev.action = "interact"
	ev.pressed = down
	Input.parse_input_event(ev)


# ---------------- the rules ----------------

func test_lead_spot_keeps_the_gap_on_the_side_away_from_the_row() -> void:
	var ends = Vector2(-10.0, 10.0)
	# the row ahead (+z): the passenger is LEAD_GAP behind the leader, in the aisle
	var spot = EscortScript.lead_spot(Vector3(0, 0, 5.0), Vector3(0, 0, 1.0), -1.3, -0.6, ends)
	assert_vector(spot).is_equal_approx(Vector3(-1.3, -0.6, 1.0 - EscortScript.LEAD_GAP), Vector3.ONE * 0.001)

	# the row the other way: the other side
	spot = EscortScript.lead_spot(Vector3(0, 0, -5.0), Vector3(0, 0, 1.0), -1.3, -0.6, ends)
	assert_float(spot.z).is_equal_approx(1.0 + EscortScript.LEAD_GAP, 0.001)

	# never past the ends of the aisle
	spot = EscortScript.lead_spot(Vector3(0, 0, 20.0), Vector3(0, 0, -9.5), -1.3, -0.6, ends)
	assert_float(spot.z).is_equal(-10.0)
