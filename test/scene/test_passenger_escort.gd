extends GdUnitTestSuite
## Passenger escort in the real airport without a network: who gets up, the "!" warning, wandering the aisle,
## Integrity draining only while nobody carries them, picking them up (hold left click), full hands, being lifted
## and held in the carrier's arms, the big red marker over their seat, letting go at their seat to put them back,
## letting go anywhere else to set them down, the director's side of it, and passengers knocked out by turbulence
## (they land in the aisle, stay put and lower the rating instead).
## Offline we are the server, so escort.interact(id) / escort.release(id) are what the server runs when player <id>
## presses or lets go of the left mouse button.

# Getting References for the helpers
const TestWorld := preload("res://test/helpers/test_world.gd") # current scene with the airport
const EscortScript := preload("res://scripts/gameplay/challenges/passenger_escort.gd") # the constants and the static rules

# Declaring Default/Const variables
const UP_TIME := 800 # milliseconds for a passenger to finish getting up (SIT_TIME is 0.6 s)
const LIFT_WAIT := 600 # milliseconds for a passenger to finish being lifted or set down (LIFT_TIME is 0.35 s)
const BESIDE := 0.8 # metres along the aisle from a passenger to stand when picking them up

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
	## This function adds our player in the aisle just in front of a passenger, looking at them (a click uses what we look at)
	# p: the passenger
	var spot = Vector3(_boarding.aisle_x, _boarding.floor_y + 0.05, p.position.z + BESIDE)
	var me = _world.add_player(1, _plane.to_global(spot))
	var level = Vector3(p.global_position.x, me.global_position.y, p.global_position.z)
	if not level.is_equal_approx(me.global_position):
		me.look_at(level, Vector3.UP, true) # the rig faces +Z
	return me


func _walk_to(me: Node3D, z: float) -> void:
	## This function moves our player to a spot along the aisle, keeping which way they face
	# me: our player
	# z: how far along the aisle, in plane space
	var facing = me.global_basis
	_world.place(me, _plane.to_global(Vector3(_boarding.aisle_x, _boarding.floor_y + 0.05, z)))
	me.global_basis = facing


func _held_pose(me: Node3D) -> Transform3D:
	## This function gives where a passenger carried by a player should be held, in the passengers' space
	# me: the carrier
	return EscortScript.carry_pose(_boarding.global_transform.affine_inverse() * me.global_transform)


func _away_from_row(p: Passenger) -> float:
	## This function gives a spot along the aisle well away from a passenger's row, inside the cabin
	# p: the passenger
	var ends = _escort._aisle_ends()
	var row = p.row_spot().z
	return row - 3.0 if row - 3.0 > ends.x else row + 3.0


# ---------------- getting up ----------------

func test_the_escort_is_a_held_click_under_the_plane() -> void:
	assert_bool(_escort.hold_to_use).is_true()
	assert_str(_escort.use_action).is_equal(Interactable.CLICK) # the left mouse button, not E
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


# ---------------- picking them up ----------------

func test_hold_left_click_to_pick_them_up() -> void:
	var p = await _up()
	var me = _beside(p)
	await await_idle_frame()
	assert_str(_escort.get_prompt(me)).is_equal("Hold left click to pick them up")
	assert_bool(_escort.can_interact(me)).is_true()

	_escort.interact(1)
	await await_idle_frame()
	assert_int(_escort.out[p.seat.name].carrier).is_equal(1)
	assert_str(me.carry.item).is_equal(EscortScript.HELD_ITEM)
	assert_bool(me.carry.can_sprint).is_false() # no sprinting with someone in your arms
	assert_bool(p.is_carried()).is_true()
	assert_bool(p.warning.visible).is_false()


func test_they_are_lifted_into_the_carriers_arms() -> void:
	var p = await _up()
	var me = _beside(p)
	var on_floor = p.position.y
	_escort.interact(1)

	# halfway through the lift they are on their way up, not there yet
	await await_millis(100)
	assert_bool(p.is_lifted()).is_false()

	# held in front of the carrier, off the floor, across their arms: head to the carrier's left, face up
	await await_millis(LIFT_WAIT)
	assert_bool(p.is_lifted()).is_true()
	var held = _held_pose(me)
	assert_float(p.position.distance_to(held.origin)).is_less(0.01)
	assert_float(p.position.y - on_floor).is_greater(0.5)
	var head = p.global_basis.y.normalized()
	var face = p.global_basis.z.normalized()
	assert_float(head.dot(me.global_basis.x.normalized())).is_greater(0.5) # the rig faces +Z, so +X is the carrier's left
	assert_float(face.dot(Vector3.UP)).is_greater(0.5)
	var ahead = me.global_basis.z.normalized()
	assert_float((p.global_position - me.global_position).dot(ahead)).is_greater(0.5) # in front of them


func test_the_carried_passenger_moves_with_the_carrier() -> void:
	var p = await _up()
	var me = _beside(p)
	_escort.interact(1)
	await await_millis(LIFT_WAIT)
	var before = p.transform

	# walking somewhere else and turning: they stay right where the carrier holds them
	var spot = _plane.to_global(Vector3(_boarding.aisle_x, _boarding.floor_y + 0.05, _away_from_row(p) + 0.5))
	_world.place(me, spot, rad_to_deg(me.global_rotation.y) + 90.0)
	await await_millis(200)
	var held = _held_pose(me)
	assert_float(p.position.distance_to(held.origin)).is_less(0.02)
	assert_float(p.transform.basis.y.normalized().dot(held.basis.y.normalized())).is_greater(0.99)
	assert_float(p.transform.basis.x.normalized().dot(before.basis.x.normalized())).is_less(0.1) # turned with them (their side faces the carrier's front)


func test_the_carrier_sees_a_big_red_marker_over_the_seat() -> void:
	var p = await _up()
	var me = _beside(p)
	await await_idle_frame()
	var marker: WorldMarker = _escort.seat_marker
	assert_bool(marker.visible).is_false()

	# carrying them: a red marker, seen through the seats, bigger than the others, over their own seat with its name
	_escort.interact(1)
	await await_idle_frame()
	assert_bool(marker.visible).is_true()
	assert_int(marker.kind).is_equal(WorldLabel.Kind.DANGER)
	assert_bool(marker.see_through).is_true()
	assert_int(marker.font_size).is_greater(WorldMarker.SIZE)
	assert_str(marker.text).contains(EscortScript.seat_label(p.seat.name))
	var gap = marker.global_position - p.seat.global_position
	assert_float(Vector2(gap.x, gap.z).length()).is_less(0.01)
	assert_float(gap.y).is_greater(0.5)

	# letting go hides it
	_escort.release(1)
	await await_idle_frame()
	assert_bool(marker.visible).is_false()
	assert_object(me).is_not_null()


func test_only_the_carrier_sees_the_seat_marker() -> void:
	var p = await _up()
	_world.add_marker(2, _plane.to_global(Vector3(_boarding.aisle_x, _boarding.floor_y, p.position.z + BESIDE)))

	# someone else carries them: nothing on our screen
	_escort._set_carrier(p.seat.name, 2, p.position)
	await await_idle_frame()
	assert_bool(_escort.seat_marker.visible).is_false()


func test_seat_labels_read_like_seats() -> void:
	assert_str(EscortScript.seat_label("Row3L")).is_equal("SEAT 3L")
	assert_str(EscortScript.seat_label("Row12R")).is_equal("SEAT 12R")


func test_nobody_to_pick_up_while_they_are_still_getting_up() -> void:
	var seat_name = _escort.send_out()
	var me = _beside(_passenger(seat_name))
	assert_str(_escort.get_prompt(me)).is_equal("")
	_escort.interact(1)
	assert_int(_escort.out[seat_name].carrier).is_equal(0)


func test_out_of_reach_means_no_prompt() -> void:
	var p = await _up()
	var spot = Vector3(_boarding.aisle_x, _boarding.floor_y + 0.05, p.position.z + EscortScript.GRAB_RANGE + 1.0)
	var me = _world.add_player(1, _plane.to_global(spot))
	assert_str(_escort.get_prompt(me)).is_equal("")
	_escort.interact(1)
	assert_int(_escort.out[p.seat.name].carrier).is_equal(0)


func test_full_hands_cannot_pick_them_up() -> void:
	var p = await _up()
	var me = _beside(p)
	for item in ["food", "water", "toolkit"]:
		me.carry.reset()
		me.carry.pick_up(item, null)
		assert_str(_escort.get_prompt(me)).is_equal("")
		_escort.interact(1)
		assert_int(_escort.out[p.seat.name].carrier).is_equal(0)


func test_carrying_fills_the_hands() -> void:
	var p = await _up()
	var me = _beside(p)
	_escort.interact(1)

	# the galley and the toolkit see full hands
	assert_str(_service.counter_prompt(me, "food")).is_equal("")
	assert_str(_plane.get_node("Toolkit").get_prompt(me)).is_equal("")


func test_one_passenger_per_carrier() -> void:
	var first = await _up()
	var second = await _up()
	_in_aisle(second, first.position.z + 0.3)
	_beside(first)
	_escort.interact(1)
	await await_idle_frame()
	_escort.interact(1)
	assert_int(_escort.out[first.seat.name].carrier + _escort.out[second.seat.name].carrier).is_equal(1)


func test_two_players_cannot_carry_the_same_passenger() -> void:
	var p = await _up()
	_beside(p)
	var spot = Vector3(_boarding.aisle_x, _boarding.floor_y + 0.05, p.position.z - BESIDE)
	var other = _world.add_player(2, _plane.to_global(spot))
	_escort.interact(1)
	await await_idle_frame()
	assert_str(_escort.get_prompt(other)).is_equal("")
	_escort.interact(2)
	assert_int(_escort.out[p.seat.name].carrier).is_equal(1)


func test_no_drain_while_carried() -> void:
	var p = await _up()
	_beside(p)
	_escort.interact(1)
	await await_idle_frame()
	var before = _integrity._exact
	await await_millis(500)
	assert_float(_integrity._exact).is_equal(before)


# ---------------- putting them back ----------------

func test_the_prompt_says_where_to_take_them_and_when_to_let_go() -> void:
	var p = await _up()
	var me = _beside(p)
	_escort.interact(1)
	await await_idle_frame()
	assert_str(_escort.get_prompt(me)).is_equal("Carry them to %s, then let go" % EscortScript.seat_label(p.seat.name))

	_walk_to(me, p.row_spot().z)
	await await_idle_frame()
	assert_str(_escort.get_prompt(me)).is_equal("Let go to put them back in their seat")


func test_reaching_their_row_is_not_enough_without_letting_go() -> void:
	var p = await _up()
	var me = _beside(p)
	_escort.interact(1)

	# standing at the row still holding them: nothing happens until the button comes up
	_walk_to(me, p.row_spot().z)
	await await_millis(1000)
	assert_bool(_escort.out.has(p.seat.name)).is_true()
	assert_bool(p.is_carried()).is_true()
	assert_int(_fixed.size()).is_equal(0)


func test_letting_go_at_their_row_puts_them_back_in_their_seat() -> void:
	var p = await _up()
	var me = _beside(p)
	_escort.interact(1)
	await await_millis(LIFT_WAIT)

	# carrying them to the row and letting go
	_walk_to(me, p.row_spot().z)
	await await_idle_frame()
	_escort.release(1)
	await await_idle_frame()
	assert_bool(_escort.out.has(p.seat.name)).is_false()
	assert_str(me.carry.item).is_equal("")
	assert_array(DialogueBank.lines("escort_thanks", p.mood)).contains([p.line])
	assert_int(_fixed.size()).is_equal(1)
	assert_array(_fixed[0][0]).contains_exactly([1])
	assert_float(_fixed[0][1]).is_greater(0.5)
	assert_bool(p.is_carried()).is_false()

	# set down by the row, then into the row and easing into the seat, then the clock poses them again
	await await_millis(3500)
	assert_bool(p.is_out()).is_false()
	assert_int(p.state).is_equal(Passenger.State.SEATED)
	assert_bool(p.warning.visible).is_false()
	var sit = _boarding.to_local_transform(p.seat.sit_transform())
	assert_float(p.position.distance_to(sit.origin)).is_less(0.01)

	# the hands are free again for the next thing
	assert_str(_service.counter_prompt(me, "food")).is_equal("Press E to choose a snack")


func test_they_are_set_down_beside_the_row_before_walking_in() -> void:
	var p = await _up()
	var me = _beside(p)
	_escort.interact(1)
	await await_millis(LIFT_WAIT)
	_walk_to(me, p.row_spot().z)
	await await_idle_frame()
	_escort.release(1)

	# once set down they stand upright on the floor (no floating into the seat from the carrier's arms)
	await await_millis(LIFT_WAIT)
	assert_float(p.position.y).is_equal_approx(p.row_spot().y, 0.01)
	assert_float(p.transform.basis.y.normalized().y).is_greater(0.99)


func test_letting_go_just_short_of_the_row_does_not_count() -> void:
	var p = await _up()
	var start = p.position.z
	var me = _beside(p)
	_escort.interact(1)
	var row = p.row_spot().z
	var toward = signf(row - start)
	_walk_to(me, row - toward * (EscortScript.ROW_REACH + 0.3))
	await await_idle_frame()
	_escort.release(1)
	await await_idle_frame()
	assert_bool(_escort.out.has(p.seat.name)).is_true()
	assert_int(_fixed.size()).is_equal(0)


func test_a_seated_passenger_can_get_up_again_later() -> void:
	var p = await _up()
	_escort._put_back(p.seat.name)
	await await_millis(4500)
	assert_int(p.state).is_equal(Passenger.State.SEATED)
	assert_array(_escort._free_seats()).contains([p.seat.name])


# ---------------- setting them down anywhere else ----------------

func test_letting_go_away_from_their_row_sets_them_down_there() -> void:
	var p = await _up()
	var me = _beside(p)
	_escort.interact(1)
	await await_millis(LIFT_WAIT)
	var carrier_z = _plane.to_local(me.global_position).z

	_escort.release(1)
	await await_idle_frame()
	assert_int(_escort.out[p.seat.name].carrier).is_equal(0)
	assert_str(me.carry.item).is_equal("")
	assert_bool(p.is_carried()).is_false()

	# eased down onto their feet in the aisle beside the carrier, then wandering on with the warning back
	await await_millis(LIFT_WAIT)
	assert_float(p.position.x).is_equal_approx(_boarding.aisle_x, 0.01)
	assert_float(p.position.y).is_equal_approx(_boarding.floor_y, 0.01)
	assert_float(p.position.z).is_equal_approx(carrier_z, 0.01)
	assert_float(p.transform.basis.y.normalized().y).is_greater(0.99)
	assert_bool(p.is_wandering()).is_true()
	assert_bool(p.warning.visible).is_true()
	assert_str(_escort.get_prompt(me)).is_equal("Hold left click to pick them up")


func test_dropping_with_g_sets_the_passenger_down() -> void:
	var p = await _up()
	var me = _beside(p)
	_escort.interact(1)
	await await_idle_frame()

	me.get_node("Interactor")._request_drop() # what the server runs when we press G
	await await_millis(LIFT_WAIT)
	assert_int(_escort.out[p.seat.name].carrier).is_equal(0)
	assert_bool(me.carry.is_empty()).is_true()
	assert_bool(p.is_wandering()).is_true()


func test_letting_go_without_carrying_does_nothing() -> void:
	var p = await _up()
	_beside(p)
	_escort.release(1)
	assert_int(_escort.out[p.seat.name].carrier).is_equal(0)


func test_a_carrier_who_leaves_sets_them_down() -> void:
	var p = await _up()
	var me = _beside(p)
	_escort.interact(1)
	await await_idle_frame()
	me.free()
	await await_millis(LIFT_WAIT)
	assert_int(_escort.out[p.seat.name].carrier).is_equal(0)
	assert_bool(p.is_wandering()).is_true()
	assert_float(p.position.y).is_equal_approx(_boarding.floor_y, 0.01)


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


func test_rating_stays_while_a_knocked_passenger_is_carried() -> void:
	var p = await _knocked()
	_beside(p)
	_escort.interact(1)
	await await_idle_frame()
	assert_int(_escort.out[p.seat.name].carrier).is_equal(1)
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
	await await_millis(LIFT_WAIT)
	assert_bool(_escort._walk_in.has(p.seat.name)).is_false()
	var spot = p.position
	await await_millis(1500)
	assert_vector(p.position).is_equal(spot)


func test_a_knocked_passenger_is_carried_back_the_same_way() -> void:
	var p = await _knocked()
	var me = _beside(p)
	_escort.interact(1)
	_walk_to(me, p.row_spot().z)
	await await_millis(LIFT_WAIT)
	_escort.release(1)
	await await_idle_frame()
	assert_bool(_escort.out.has(p.seat.name)).is_false()
	assert_int(_fixed.size()).is_equal(1)
	await await_millis(3500)
	assert_int(p.state).is_equal(Passenger.State.SEATED)


# ---------------- holding the left mouse button, through the Interactor ----------------

func test_the_click_picks_them_up_not_e() -> void:
	var p = await _up()
	var me = _beside(p)
	await await_millis(100)
	var hands = me.get_node("Interactor")
	assert_object(hands.click_target).is_same(_escort)
	assert_object(hands.target).is_not_same(_escort) # E never picks a passenger up
	assert_str(hands.prompt).contains("Hold left click to pick them up")


func test_holding_and_letting_go_of_the_click() -> void:
	var p = await _up()
	var me = _beside(p)
	await await_millis(100)
	var hands = me.get_node("Interactor")

	_click(true)
	await await_millis(50)
	assert_int(_escort.out[p.seat.name].carrier).is_equal(1)
	assert_object(hands.dragging).is_same(_escort)
	assert_str(hands.prompt).contains("then let go")

	_click(false)
	await await_millis(50)
	assert_int(_escort.out[p.seat.name].carrier).is_equal(0)
	assert_object(hands.dragging).is_null()


func test_letting_go_of_the_click_at_their_row_puts_them_back() -> void:
	var p = await _up()
	var me = _beside(p)
	await await_millis(100)
	_click(true)
	await await_millis(50)
	_walk_to(me, p.row_spot().z)
	await await_millis(50)
	_click(false)
	await await_millis(50)
	assert_bool(_escort.out.has(p.seat.name)).is_false()
	assert_int(_fixed.size()).is_equal(1)


func test_a_release_we_never_got_still_lets_go() -> void:
	var p = await _up()
	_beside(p)
	await await_millis(100)
	_click(true)
	await await_millis(50)
	assert_int(_escort.out[p.seat.name].carrier).is_equal(1)

	# the button comes up without an event reaching the game (like the window losing focus)
	Input.action_release(Interactable.CLICK)
	await await_millis(50)
	assert_int(_escort.out[p.seat.name].carrier).is_equal(0)


func _click(down: bool) -> void:
	## This function presses or lets go of the left mouse button (held) through the normal input path
	# down: true to press, false to let go
	var ev = InputEventAction.new()
	ev.action = Interactable.CLICK
	ev.pressed = down
	Input.parse_input_event(ev)


# ---------------- the rules ----------------

func test_carry_pose_holds_them_across_the_arms_in_front() -> void:
	# a carrier at the origin facing +Z (the rig's front), so +X is their left
	var pose = EscortScript.carry_pose(Transform3D())
	assert_vector(pose.origin).is_equal_approx(
		Vector3(EscortScript.CARRY_SIDE, EscortScript.CARRY_HEIGHT, EscortScript.CARRY_AHEAD), Vector3.ONE * 0.001)
	var tilt = deg_to_rad(EscortScript.CARRY_TILT)
	assert_vector(pose.basis.y).is_equal_approx(Vector3(cos(tilt), sin(tilt), 0), Vector3.ONE * 0.001) # head left and up
	assert_vector(pose.basis.z).is_equal_approx(Vector3(-sin(tilt), cos(tilt), 0), Vector3.ONE * 0.001) # face up
	assert_vector(pose.basis.x).is_equal_approx(Vector3(0, 0, 1), Vector3.ONE * 0.001) # their side to the carrier's front
	assert_float(pose.basis.determinant()).is_equal_approx(1.0, 0.001) # a real rotation, no mirroring


func test_carry_pose_turns_and_moves_with_the_carrier() -> void:
	var carrier = Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(2.0, -0.6, 5.0))
	var pose = EscortScript.carry_pose(carrier)
	var still = EscortScript.carry_pose(Transform3D())
	assert_vector(pose.origin).is_equal_approx(carrier * still.origin, Vector3.ONE * 0.001)
	assert_vector(pose.basis.y).is_equal_approx(carrier.basis * still.basis.y, Vector3.ONE * 0.001)


func test_at_row_only_counts_along_the_aisle() -> void:
	var row = Vector3(-1.3, -0.6, 4.0)
	assert_bool(EscortScript.at_row(row, Vector3(-1.3, -0.6, 4.0))).is_true()
	assert_bool(EscortScript.at_row(row, Vector3(0.5, -0.6, 4.0 + EscortScript.ROW_REACH))).is_true() # in the row itself
	assert_bool(EscortScript.at_row(row, Vector3(-1.3, -0.6, 4.0 - EscortScript.ROW_REACH - 0.01))).is_false()


func test_set_down_spot_is_in_the_aisle_inside_the_cabin() -> void:
	var ends = _escort._aisle_ends()
	var spot = _escort.set_down_spot(Vector3(0.4, 0.3, (ends.x + ends.y) / 2.0))
	assert_float(spot.x).is_equal_approx(_boarding.aisle_x, 0.001)
	assert_float(spot.y).is_equal_approx(_boarding.floor_y, 0.001)
	assert_float(spot.z).is_equal_approx((ends.x + ends.y) / 2.0, 0.001)
	assert_float(_escort.set_down_spot(Vector3(0, 0, ends.y + 5.0)).z).is_equal_approx(ends.y, 0.001)
	assert_float(_escort.set_down_spot(Vector3(0, 0, ends.x - 5.0)).z).is_equal_approx(ends.x, 0.001)
