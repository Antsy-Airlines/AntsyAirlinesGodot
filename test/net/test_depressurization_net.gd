extends "res://test/helpers/net_suite.gd"
## Depressurization over the network: the room blows a window (only the server can, see net_room.gd), every computer
## must agree which one, each bot's own player is dragged toward it (and the other bot sees it move), and a bot
## patches it by holding the left mouse button.
## (Its rules are tested offline in test_depressurization.gd.)

# Declaring Default/Const variables
const DRAG_TRIES := 5 # times to grab before giving up
const DRAG_WAIT := 1.5 # seconds to wait for a grab to show up before trying again

# Declaring tracking variables
var _a_id: int = 0 # peer id of bot a


func _start_game() -> void:
	## This function starts a test room with bots a and b and starts the game
	await _start_test_room()
	_a_id = int((await _joined("a")).id)
	await _joined("b")
	await _send("a", "start")
	for bot in ["a", "b"]:
		var s = await _wait_for(bot, func(st): return st.started and not st.get("breach", {}).is_empty() and st.players.size() == 2)
		assert_bool(s.get("started", false)).override_failure_message("%s did not get into the airport" % bot).is_true()
	await _wait_for("room", func(st): return st.started)


func _blown(s: Dictionary) -> bool:
	## This function says if a computer sees a window blown
	return s.get("breach", {}).get("active", false)


func test_every_computer_sees_the_same_window_blow() -> void:
	await _start_game()
	var room = await _send("room", "breach 6")
	assert_bool(_blown(room)).is_true()
	for bot in ["a", "b"]:
		var s = await _wait_for(bot, func(st): return _blown(st))
		assert_bool(_blown(s)).override_failure_message("%s never saw the window blow" % bot).is_true()
		assert_int(int(s.breach.window)).is_equal(6)


func test_the_air_drags_a_player_and_everyone_sees_it() -> void:
	await _start_game()
	# a stands in the aisle at the back of the cabin; the hole is on the right wall near the front
	await _send("a", "hole")
	await await_millis(300)
	var before = (await _send("b", "state")).players[str(_a_id)].pos
	await _send("room", "breach 4")
	await _wait_for("a", func(st): return _blown(st))
	await await_millis(1500)
	var after = (await _send("b", "state")).players[str(_a_id)].pos
	var moved = Vector3(after[0], after[1], after[2]).distance_to(Vector3(before[0], before[1], before[2]))
	assert_float(moved).override_failure_message("b saw a move %.2f m" % moved).is_greater(0.3)


func test_patching_seals_it_on_every_computer() -> void:
	await _start_game()
	await _send("room", "breach 0")
	await _wait_for("a", func(st): return _blown(st))
	await _wait_for("b", func(st): return _blown(st))

	var b = {}
	for attempt in DRAG_TRIES:
		await _send("a", "hole")
		await _wait_for("a", func(st): return st.prompt.contains("patch the blown window"), 3.0)
		await _send("a", "drag")
		b = await _wait_for("b", func(st): return int(st.breach.patcher) == _a_id, DRAG_WAIT)
		if int(b.get("breach", {}).get("patcher", 0)) == _a_id:
			break
		await _send("a", "release")
	assert_int(int(b.breach.patcher)).is_equal(_a_id)

	b = await _wait_for("b", func(st): return not _blown(st), 12.0)
	assert_bool(_blown(b)).is_false()
	await _send("a", "release")
	var room = await _send("room", "state")
	assert_bool(_blown(room)).is_false()


func test_a_late_joiner_sees_the_hole() -> void:
	await _start_test_room()
	await _joined("a")
	await _send("a", "start")
	await _wait_for("a", func(st): return st.started and not st.get("breach", {}).is_empty())
	await _wait_for("room", func(st): return st.started)
	await _send("room", "breach 3")

	await _joined("b")
	var b = await _wait_for("b", func(st): return _blown(st))
	assert_bool(_blown(b)).is_true()
	assert_int(int(b.breach.window)).is_equal(3)
