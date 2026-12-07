extends "res://test/helpers/net_suite.gd"
## The cabin fire over the network: the room lights a spot (only the server can, see net_room.gd), every computer
## must agree on what burns and how it spreads, a bot takes the extinguisher with Q and sprays the fire out by
## holding the left mouse button, and every computer sees it go out.
## (Its rules are tested offline in test_cabin_fire.gd.)

# Declaring Default/Const variables
const TRIES := 5 # times to press before giving up
const WAIT := 1.5 # seconds to wait for a press to show up before pressing again

# Declaring tracking variables
var _a_id: int = 0 # peer id of bot a


func _start_game() -> void:
	## This function starts a test room with bots a and b and starts the game
	await _start_test_room()
	_a_id = int((await _joined("a")).id)
	await _joined("b")
	await _send("a", "start")
	for bot in ["a", "b"]:
		var s = await _wait_for(bot, func(st): return st.started and not st.get("fire", {}).is_empty() and st.players.size() == 2)
		assert_bool(s.get("started", false)).override_failure_message("%s did not get into the airport" % bot).is_true()
	await _wait_for("room", func(st): return st.started)


func _burning(s: Dictionary) -> Array:
	## This function gives which spots a computer sees burning
	return s.get("fire", {}).get("burning", [])


func _count(s: Dictionary) -> int:
	## This function counts the spots a computer sees burning
	return _burning(s).count(true)


func test_the_fire_spreads_the_same_everywhere() -> void:
	await _start_game()
	await _send("room", "fire 12 spread")
	await await_millis(9000) # two chances to spread (every 4 s)
	var room = await _send("room", "state")
	assert_int(_count(room)).is_greater(0)
	for bot in ["a", "b"]:
		var s = await _wait_for(bot, func(st): return _burning(st) == _burning(room), 3.0)
		assert_array(_burning(s)).override_failure_message("%s sees other spots burning" % bot).is_equal(_burning(room))


func test_spraying_puts_the_fire_out_everywhere() -> void:
	await _start_game()
	await _send("room", "fire 20")
	await _wait_for("a", func(st): return _count(st) == 1)
	await _wait_for("b", func(st): return _count(st) == 1)

	# a takes the extinguisher
	var b = {}
	for attempt in TRIES:
		await _send("a", "extinguisher")
		await _wait_for("a", func(st): return st.prompt.contains("take the extinguisher"), 3.0)
		await _send("a", "pressq")
		b = await _wait_for("b", func(st): return int(st.fire.holder) == _a_id, WAIT)
		if int(b.get("fire", {}).get("holder", 0)) == _a_id:
			break
	assert_int(int(b.fire.holder)).is_equal(_a_id)

	# and sprays until it is out
	for attempt in TRIES:
		await _send("a", "firespot")
		await _wait_for("a", func(st): return st.prompt.contains("spray the fire"), 3.0)
		await _send("a", "drag")
		b = await _wait_for("b", func(st): return _count(st) == 0, 4.0)
		await _send("a", "release")
		if _count(b) == 0:
			break
	assert_int(_count(b)).is_equal(0)
	var room = await _send("room", "state")
	assert_int(_count(room)).is_equal(0)


func test_a_late_joiner_sees_the_fire() -> void:
	await _start_test_room()
	await _joined("a")
	await _send("a", "start")
	await _wait_for("a", func(st): return st.started and not st.get("fire", {}).is_empty())
	await _wait_for("room", func(st): return st.started)
	await _send("room", "fire 5")

	await _joined("b")
	var b = await _wait_for("b", func(st): return _count(st) == 1)
	assert_bool(_burning(b)[5]).is_true()
