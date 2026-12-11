extends "res://test/helpers/net_suite.gd"
## Passenger escort over the network: the room sends a passenger out of their seat (only the server can, see
## net_room.gd), bot players pick them up by holding the left mouse button and let go at their seat, and every
## computer must agree on who is out, where they stand, who carries them and when they are back in their seat.
## (Their rules are tested offline in test_passenger_escort.gd.)

# Declaring Default/Const variables
const DRAG_TRIES := 5 # times to grab before giving up
const DRAG_WAIT := 1.5 # seconds to wait for a grab to show up before trying again
const SAME_SPOT := 0.15 # metres two computers may disagree on where a standing passenger is
const LATE_SPOT := 0.5 # metres a late joiner may disagree on a carried passenger (the server still decides when they sit)

# Declaring tracking variables
var _a_id: int = 0 # peer id of bot a
var _seat: String = "" # seat of the passenger out of their seat
var _last_pos: Dictionary = {} # bot name -> the passenger's last position it reported, to tell when they stop


func _start_game() -> void:
	## This function starts a test room with bots a and b, starts the game and sits every passenger down everywhere
	_last_pos = {}
	await _start_test_room()
	_a_id = int((await _joined("a")).id)
	await _joined("b")
	await _send("a", "start")
	for bot in ["a", "b"]:
		var s = await _wait_for(bot, func(st): return st.started and st.has("out") and st.players.size() == 2)
		assert_bool(s.get("started", false)).override_failure_message("%s did not get into the airport" % bot).is_true()
	await _wait_for("room", func(st): return st.started)
	for who in ["room", "a", "b"]:
		await _send(who, "seat")


func _send_out() -> void:
	## This function has the room send a passenger out of their seat and walk them a few rows along the aisle,
	## then waits until both bots see them standing there
	var room = await _send("room", "sendout")
	_seat = room.get("sent", "")
	assert_str(_seat).override_failure_message("the room sent nobody out").is_not_empty()
	await await_millis(1000)
	await _send("room", "away")
	for bot in ["a", "b"]:
		var s = await _wait_for(bot, func(st): return _out(st).get("wandering", false) and _standing(bot, st))
		assert_bool(_out(s).get("wandering", false)).override_failure_message("%s never saw them wandering" % bot).is_true()


func _standing(bot: String, s: Dictionary) -> bool:
	## This function says if a bot sees the passenger at the same spot as last time it was asked (they stopped walking)
	# bot: which bot
	# s: its state
	var pos = _out(s).get("pos", [0, 0, 0])
	var same = _last_pos.get(bot, []) == pos
	_last_pos[bot] = pos
	return same


func _out(s: Dictionary) -> Dictionary:
	## This function gives what a bot knows about the passenger out of their seat ({} if they aren't out there)
	# s: a bot state
	return s.get("out", {}).get(_seat, {})


func _carry() -> Dictionary:
	## This function has bot a stand beside the passenger and hold the left mouse button until b sees a carrying
	## them, and returns b's last state
	var s = {}
	for attempt in DRAG_TRIES:
		await _send("a", "nearout")
		await _wait_for("a", func(st): return st.prompt.contains("Hold left click to pick them up"), 3.0)
		await _send("a", "drag")
		s = await _wait_for("b", func(st): return _out(st).get("carrier", 0) == _a_id, DRAG_WAIT)
		if _out(s).get("carrier", 0) == _a_id:
			return s
		await _send("a", "release")
	return s


func _put_back() -> void:
	## This function has bot a carry their passenger to the row and let go there, once a sees it is at the row
	await _send("a", "torow")
	await _wait_for("a", func(st): return st.prompt.contains("Let go to put them back in their seat"), 3.0)
	await _send("a", "release")


func _distance(a: Array, b: Array) -> float:
	## This function measures between two positions from bot states
	# a: one position
	# b: the other
	return Vector3(a[0], a[1], a[2]).distance_to(Vector3(b[0], b[1], b[2]))


func test_getting_up_shows_on_every_computer_in_the_same_spot() -> void:
	await _start_game()
	await _send_out()
	var a = await _send("a", "state")
	var b = await _send("b", "state")
	assert_bool(a.seated.has(_seat)).is_false()
	assert_bool(b.seated.has(_seat)).is_false()
	assert_float(_distance(_out(a).pos, _out(b).pos)).is_less(SAME_SPOT)


func test_carrying_and_setting_down_shows_on_every_computer() -> void:
	await _start_game()
	await _send_out()

	var b = await _carry()
	assert_int(int(_out(b).get("carrier", 0))).is_equal(_a_id)
	var a = await _wait_for("a", func(s): return s.held_item == "passenger")
	assert_str(a.held_item).is_equal("passenger")
	assert_str(a.prompt).contains("then let go")

	# letting go away from their row: set down where a is, the same on both computers
	await _send("a", "release")
	b = await _wait_for("b", func(s): return _out(s).get("carrier", -1) == 0)
	assert_int(int(_out(b).get("carrier", -1))).is_equal(0)
	a = await _wait_for("a", func(s): return s.held_item == "")
	assert_str(a.held_item).is_equal("")
	for bot in ["a", "b"]:
		await _wait_for(bot, func(st): return _out(st).get("wandering", false) and _standing(bot, st))
	a = await _send("a", "state")
	b = await _send("b", "state")
	assert_float(_distance(_out(a).pos, _out(b).pos)).is_less(SAME_SPOT)


func test_letting_go_at_their_row_sits_them_down_on_every_computer() -> void:
	await _start_game()
	await _send_out()
	await _carry()

	await _put_back()
	for bot in ["a", "b"]:
		var s = await _wait_for(bot, func(st): return not st.out.has(_seat) and st.seated.has(_seat))
		assert_bool(s.out.has(_seat)).override_failure_message("%s still sees them out" % bot).is_false()
		assert_bool(s.seated.has(_seat)).override_failure_message("%s never saw them sit" % bot).is_true()
	var room = await _send("room", "state")
	assert_bool(room.out.has(_seat)).is_false()
	var a = await _send("a", "state")
	assert_str(a.held_item).is_equal("")


func test_a_carrier_who_leaves_sets_them_down_for_everyone() -> void:
	await _start_game()
	await _send_out()
	await _carry()

	await _send("a", "leave")
	var b = await _wait_for("b", func(s): return s.players.size() == 1 and _out(s).get("carrier", -1) == 0 and _out(s).get("wandering", false))
	assert_int(int(_out(b).get("carrier", -1))).is_equal(0)
	assert_bool(_out(b).get("wandering", false)).is_true()


func test_knocked_out_passengers_land_in_the_same_spot_on_every_computer() -> void:
	await _start_game()
	var room = await _send("room", "knock 1")
	_seat = room.get("sent", "")
	assert_str(_seat).override_failure_message("the room knocked nobody out").is_not_empty()

	# they land a few rows away and stay there, the same on both computers
	for bot in ["a", "b"]:
		var s = await _wait_for(bot, func(st): return _out(st).get("knocked", false) and _standing(bot, st))
		assert_bool(_out(s).get("knocked", false)).override_failure_message("%s never saw them knocked out" % bot).is_true()
	var a = await _send("a", "state")
	var b = await _send("b", "state")
	assert_float(_distance(_out(a).pos, _out(b).pos)).is_less(SAME_SPOT)

	# and are put back the same way
	await _carry()
	await _put_back()
	b = await _wait_for("b", func(s): return not s.out.has(_seat) and s.seated.has(_seat))
	assert_bool(b.seated.has(_seat)).is_true()


func test_a_late_joiner_sees_who_is_out_and_who_carries_them() -> void:
	await _start_game()
	await _send_out()
	await _carry()

	# a stands still, so once c caught up it shows the passenger held where b does
	await _joined("c")
	var c = await _wait_for("c", func(s): return _out(s).get("carrier", 0) == _a_id)
	assert_int(int(_out(c).get("carrier", 0))).is_equal(_a_id)
	await await_millis(1000)
	c = await _send("c", "state")
	var b = await _send("b", "state")
	assert_float(_distance(_out(c).pos, _out(b).pos)).is_less(LATE_SPOT)
