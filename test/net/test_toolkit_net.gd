extends "res://test/helpers/net_suite.gd"
## The toolkit over the network: a bot player takes it from its spot at the front of the cabin with Q, and puts
## it back. The server decides who holds it, and every computer must agree.
## (The electrical box only fails while flying, so its rules are tested offline in test_electrical_box.gd.)

# Declaring Default/Const variables
const PRESS_TRIES := 6 # times to press Q before giving up
const PRESS_WAIT := 1.5 # seconds to wait for a press to show up before pressing again

# Declaring tracking variables
var _a_id: int = 0 # peer id of bot a


func _start_game() -> void:
	## This function starts a room with bots a and b, starts the game and puts bot a by the toolkit
	await _start_room()
	_a_id = int((await _joined("a")).id)
	await _joined("b")
	await _send("a", "start")
	for bot in ["a", "b"]:
		var s = await _wait_for(bot, func(st): return st.started and st.has("toolkit") and st.players.size() == 2)
		assert_bool(s.get("started", false)).override_failure_message("%s did not get into the airport" % bot).is_true()

	# waiting until b sees a by the toolkit, so the server has the move too
	await _send("a", "toolkit")
	await _wait_for("b", func(s): return s.players[str(_a_id)].pos[1] > 2.0)


func _press(watcher: String, check: Callable) -> Dictionary:
	## This function has bot a press Q until the watcher sees what it should do, and returns its last state
	# watcher: which bot to watch for the result
	# check: func(state) -> bool, true once the press did its job
	var s = {}
	for attempt in PRESS_TRIES:
		await _wait_for("a", func(st): return st.prompt != "", 3.0)
		await _send("a", "pressq")
		s = await _wait_for(watcher, check, PRESS_WAIT)
		if not s.is_empty() and check.call(s):
			return s
	return s


func test_taking_the_toolkit_shows_on_every_computer() -> void:
	await _start_game()

	var b = await _press("b", func(s): return s.toolkit == _a_id)
	assert_int(int(b.toolkit)).is_equal(_a_id)
	var a = await _wait_for("a", func(s): return s.prompt.contains("Press Q to put the toolkit back"))
	assert_str(a.prompt).contains("Press Q to put the toolkit back")


func test_putting_it_back_shows_on_every_computer() -> void:
	await _start_game()
	await _press("b", func(s): return s.toolkit == _a_id)

	var b = await _press("b", func(s): return s.toolkit == 0)
	assert_int(int(b.toolkit)).is_equal(0)


func test_leaving_with_the_toolkit_puts_it_back() -> void:
	await _start_game()
	await _press("b", func(s): return s.toolkit == _a_id)

	await _send("a", "leave")
	var b = await _wait_for("b", func(s): return s.players.size() == 1 and s.toolkit == 0)
	assert_int(int(b.toolkit)).is_equal(0)
