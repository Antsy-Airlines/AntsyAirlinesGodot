extends "res://test/helpers/net_suite.gd"
## Player death over the network: bot a falls out of the world. In flight the server makes a dead for everyone
## (hidden body, spectating b), and a bot joining afterwards sees a dead too. While loading the same fall only puts
## a back at their airport spawn, alive.

# Declaring Default/Const variables
const LOADING := 1 # GameLoopManager.Phase
const FLYING := 3
const FALL := "tp 0 -60 0 0" # far below Life's kill_height
const TAKEOFF_WAIT := 45.0 # seconds for the takeoff (only the room's is sped up; the bots play the full ~19 s one)

# Declaring tracking variables
var _a_id: int = 0 # peer id of bot a


func _start_game() -> void:
	## This function starts a test room with bots a and b, and starts the game (LOADING)
	await _start_test_room()
	_a_id = int((await _joined("a")).id)
	await _joined("b")
	await _send("a", "start")
	for bot in ["a", "b"]:
		var s = await _wait_for(bot, func(st): return st.started and st.phase == LOADING and st.players.size() == 2)
		assert_int(int(s.get("phase", -1))).override_failure_message("%s did not get to loading" % bot).is_equal(LOADING)
	await _wait_for("room", func(s): return s.started and s.phase == LOADING)


func _fly() -> void:
	## This function speeds the takeoff up and waits until everyone flies
	await _send("room", "seat")
	await _send("room", "quick")
	for bot in ["a", "b"]:
		var s = await _wait_for(bot, func(st): return st.phase == FLYING, TAKEOFF_WAIT)
		assert_int(int(s.get("phase", -1))).override_failure_message("%s never took off" % bot).is_equal(FLYING)


func _is_dead(s: Dictionary, id: int) -> bool:
	## This function says if a bot's state shows a player dead and hidden
	# s: a bot state
	# id: the player's peer id
	var p = s.get("players", {}).get(str(id), {})
	return p.get("dead", false) and p.get("hidden", false)


func test_falling_in_flight_kills_for_everyone_and_a_late_joiner_sees_it() -> void:
	await _start_game()
	await _fly()

	await _send("a", FALL)
	var b = await _wait_for("b", func(s): return _is_dead(s, _a_id))
	assert_bool(_is_dead(b, _a_id)).override_failure_message("b never saw a die").is_true()
	var a = await _wait_for("a", func(s): return _is_dead(s, _a_id) and s.spectating == "b")
	assert_bool(_is_dead(a, _a_id)).override_failure_message("a never saw themselves die").is_true()
	assert_str(a.spectating).is_equal("b")

	# c joins mid-flight and must see a dead too
	await _joined("c")
	var c = await _wait_for("c", func(s): return _is_dead(s, _a_id))
	assert_bool(_is_dead(c, _a_id)).override_failure_message("the late joiner doesn't see a dead").is_true()


func test_falling_while_loading_respawns_at_the_airport() -> void:
	await _start_game()

	await _send("a", FALL)
	var a = await _wait_for("a", func(s): return s.players[str(_a_id)].pos[1] > -5.0)
	assert_float(a.players[str(_a_id)].pos[1]).is_greater(-5.0)
	assert_bool(_is_dead(a, _a_id)).is_false()
	var b = await _send("b", "state")
	assert_bool(_is_dead(b, _a_id)).is_false()
