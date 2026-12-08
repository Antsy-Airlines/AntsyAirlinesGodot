extends "res://test/helpers/net_suite.gd"
## Food and water over the network: bot players take items from the galley counters by the cockpit (E opens the
## picker, a click on its first cell takes the first variety: red chips for snacks, water for drinks; E puts it back).
## The server decides who holds what, and every computer must show the same hands.
## (Requests only open while flying, so their rules are tested offline in test_food_service.gd.)

# Declaring Default/Const variables
const PRESS_TRIES := 6 # times to press E before giving up
const PRESS_WAIT := 1.5 # seconds to wait for a press to show up before pressing again

# Declaring tracking variables
var _a_id: int = 0 # peer id of bot a


func _start_game() -> void:
	## This function starts a room with bots a and b, and starts the game
	await _start_room()
	_a_id = int((await _joined("a")).id)
	await _joined("b")
	await _send("a", "start")
	for bot in ["a", "b"]:
		var s = await _wait_for(bot, func(st): return st.started and st.has("held") and st.players.size() == 2)
		assert_bool(s.get("started", false)).override_failure_message("%s did not get into the airport" % bot).is_true()


func _to_counter(item: String) -> void:
	## This function moves bot a to a galley counter and waits until b sees it there, so the server has the move
	# item: "food" or "water"
	await _send("a", "galley " + item)
	await _wait_for("b", func(s): return s.players[str(_a_id)].pos[1] > 2.0)


func _press(watcher: String, check: Callable) -> Dictionary:
	## This function has bot a press E (or click the picker's first cell, as the picker is mouse only) until the
	## watcher sees what it should do, and returns its last state
	# watcher: which bot to watch for the result
	# check: func(state) -> bool, true once the press did its job
	var s = {}
	for attempt in PRESS_TRIES:
		var a = await _wait_for("a", func(st): return st.prompt != "" or st.get("picker", false), 3.0)
		await _send("a", "pick" if a.get("picker", false) else "press")
		s = await _wait_for(watcher, check, PRESS_WAIT)
		if not s.is_empty() and check.call(s):
			return s
	return s


func _holds(s: Dictionary) -> String:
	## This function gives what bot a holds in a state ("" for empty hands)
	# s: a bot state
	return s.get("held", {}).get(str(_a_id), "")


func test_taking_food_shows_on_every_computer() -> void:
	await _start_game()
	await _to_counter("food")

	var b = await _press("b", func(s): return _holds(s) == "red_chips")
	assert_str(_holds(b)).is_equal("red_chips")
	var a = await _wait_for("a", func(s): return s.prompt.contains("Press E to put the Red Chips back"))
	assert_str(a.prompt).contains("Press E to put the Red Chips back")


func test_putting_it_back_shows_on_every_computer() -> void:
	await _start_game()
	await _to_counter("water")
	await _press("b", func(s): return _holds(s) == "water")

	var b = await _press("b", func(s): return _holds(s) == "")
	assert_str(_holds(b)).is_equal("")
	var a = await _wait_for("a", func(s): return _holds(s) == "")
	assert_str(_holds(a)).is_equal("")


func test_leaving_with_water_empties_the_hands_for_the_others() -> void:
	await _start_game()
	await _to_counter("water")
	await _press("b", func(s): return _holds(s) == "water")

	await _send("a", "leave")
	var b = await _wait_for("b", func(s): return s.players.size() == 1 and s.held.is_empty())
	assert_bool(b.held.is_empty()).is_true()


func test_a_late_joiner_sees_who_holds_what() -> void:
	await _start_game()
	await _to_counter("food")
	await _press("b", func(s): return _holds(s) == "red_chips")

	await _joined("c")
	var c = await _wait_for("c", func(s): return _holds(s) == "red_chips")
	assert_str(_holds(c)).is_equal("red_chips")
