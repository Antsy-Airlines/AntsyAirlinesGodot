extends "res://test/helpers/net_suite.gd"
## NPC passengers over the network: a real room and bot players in a started game. The server picks the seats,
## keeps the boarding clock and decides who talks; every computer must show the same passengers, in the same
## seats, at the same point of boarding, saying the same things, and must keep their seats from players.

# Declaring Default/Const variables
const BOARD_WAIT := 30.0 # seconds to give boarding (the first passenger sits down roughly 10 s in)
const TALK_WAIT := 20.0 # seconds to wait for someone to talk (the first line comes within about 10 s)
const CLOCK_SLACK := 1.0 # seconds two computers' boarding clocks may differ (reads are a moment apart, and messages take time)


func _start_game(bots: Array) -> void:
	## This function starts a room with these bots, starts the game and waits until each sees the passengers
	# bots: bot names, the first one is the host
	await _start_room()
	for bot in bots:
		await _joined(bot)
	await _send(bots[0], "start")
	for bot in bots:
		var s = await _wait_for(bot, _has_passengers)
		assert_bool(_has_passengers(s)).override_failure_message("%s never saw the passengers" % bot).is_true()


func _has_passengers(s: Dictionary) -> bool:
	## This function says if a bot state shows the airport with its passengers
	# s: a bot state
	return s.get("started", false) and not s.get("order", []).is_empty() and s.has("can_sit")


func _same_place(a: Array, b: Array, tolerance: float) -> bool:
	## This function says if two positions from bot states are the same spot
	# a, b: [x, y, z]
	# tolerance: metres they may differ
	return Vector3(a[0], a[1], a[2]).distance_to(Vector3(b[0], b[1], b[2])) <= tolerance


func _check_seats(s: Dictionary, bot: String) -> void:
	## This function checks that a bot's screen offers no passenger's seat, and offers every other seat
	# s: the bot's state
	# bot: its name, for the failure message
	for seat_name in s.can_sit:
		var expected = not s.passengers.has(seat_name)
		assert_bool(s.can_sit[seat_name]).override_failure_message("%s: seat %s should %s" % [bot, seat_name, "be free" if expected else "belong to a passenger"]).is_equal(expected)


func test_every_computer_gets_the_same_passengers() -> void:
	await _start_game(["a", "b"])
	var a = await _send("a", "state")
	var b = await _send("b", "state")

	# the same seats, boarding in the same order, and never the pilots'
	assert_array(b.order).is_equal(a.order)
	assert_int(a.order.size()).is_equal(8)
	for seat_name in a.order:
		assert_bool(seat_name.begins_with("Pilot")).override_failure_message("a passenger got %s" % seat_name).is_false()

	# both at the same point of boarding
	assert_float(absf(a.boarding_time - b.boarding_time)).is_less(CLOCK_SLACK)

	# and neither screen offers a passenger's seat to its player
	_check_seats(a, "a")
	_check_seats(b, "b")


func test_passengers_sit_in_the_same_place_everywhere() -> void:
	await _start_game(["a", "b"])
	var first = (await _send("a", "state")).order[0]
	var seated = func(s): return int(s.passengers[first].state) == Passenger.State.SEATED

	var a = await _wait_for("a", seated, BOARD_WAIT)
	var b = await _wait_for("b", seated, 5.0)
	assert_bool(seated.call(a)).override_failure_message("a never saw %s's passenger sit down" % first).is_true()
	assert_bool(seated.call(b)).override_failure_message("b never saw %s's passenger sit down" % first).is_true()
	assert_bool(_same_place(a.passengers[first].pos, b.passengers[first].pos, 0.05)) \
			.override_failure_message("a sees them at %s, b at %s" % [a.passengers[first].pos, b.passengers[first].pos]).is_true()


func test_what_a_passenger_says_shows_on_every_computer() -> void:
	await _start_game(["a", "b"])

	# waiting for someone to talk on a's screen
	var talking = func(s): return s.passengers.values().any(func(p): return p.talking)
	var a = await _wait_for("a", talking, TALK_WAIT)
	assert_bool(talking.call(a)).override_failure_message("nobody talked within %d s" % TALK_WAIT).is_true()
	var speaker = a.passengers.keys().filter(func(k): return a.passengers[k].talking)[0]
	var line = a.passengers[speaker].text
	assert_str(line).is_not_empty()

	# b shows the same line over the same passenger
	var b = await _wait_for("b", func(s): return s.passengers[speaker].text == line, 3.0)
	assert_str(b.passengers[speaker].text).override_failure_message("b's %s passenger said \"%s\", a's said \"%s\"" % [speaker, b.passengers[speaker].text, line]).is_equal(line)


func test_a_late_joiner_catches_up_with_boarding() -> void:
	await _start_game(["a"])

	# joining once boarding is under way
	var walking = func(s): return int(s.passengers[s.order[0]].state) != Passenger.State.WAITING
	await _wait_for("a", walking, BOARD_WAIT)
	await _joined("c")
	var c = await _wait_for("c", _has_passengers)
	assert_bool(_has_passengers(c)).override_failure_message("c never saw the passengers").is_true()
	var a = await _send("a", "state")

	assert_array(c.order).is_equal(a.order)
	assert_float(absf(a.boarding_time - c.boarding_time)).is_less(CLOCK_SLACK)
	assert_int(int(c.passengers[c.order[0]].state)).is_not_equal(Passenger.State.WAITING)
	_check_seats(c, "c")
	# the late joiner gets every passenger's mood too
	for seat_name in a.order:
		assert_str(c.passengers[seat_name].mood).is_equal(a.passengers[seat_name].mood)


func test_passengers_look_at_the_same_player_everywhere() -> void:
	await _start_game(["a", "b"])
	var first = (await _send("a", "state")).order[0]
	var seated = func(s): return int(s.passengers[first].state) == Passenger.State.SEATED
	var a = await _wait_for("a", seated, BOARD_WAIT)
	assert_bool(seated.call(a)).override_failure_message("a never saw %s's passenger sit down" % first).is_true()

	# every computer knows the same moods
	var b = await _send("b", "state")
	for seat_name in a.order:
		assert_str(b.passengers[seat_name].mood).is_equal(a.passengers[seat_name].mood)

	# a walks up in front of them: both screens show them looking at a
	var spot: Array = a.passengers[first].front
	await _send("a", "tp %f %f %f 180" % [spot[0], spot[1], spot[2]])
	var looking = func(s): return int(s.passengers[first].look) == int(a.id)
	a = await _wait_for("a", looking, 5.0)
	b = await _wait_for("b", looking, 5.0)
	assert_bool(looking.call(a)).override_failure_message("a's passenger looks at %s, not a" % a.passengers[first].look).is_true()
	assert_bool(looking.call(b)).override_failure_message("b's passenger looks at %s, not a" % b.passengers[first].look).is_true()
