extends "res://test/helpers/net_suite.gd"
## Whole rounds over the network, sped up: three bot players and a room play a crash round and then a landing
## round, start to finish, with challenges going off every second. Nobody may be dropped along the way, and every
## computer must go through the same phases: loading, flying, the cinematic, the results, back to the lobby.

# Declaring Default/Const variables
const BOTS := ["a", "b", "c"] # the crew
const LOADING := 1 # GameLoopManager.Phase
const FLYING := 3
const LANDING := 4
const GAME_OVER := 5
const RESULTS := 6
const LOBBY := 0
const ROUND_WAIT := 20.0 # seconds to wait for a phase everyone has to reach
const TAKEOFF_WAIT := 45.0 # seconds for the takeoff (only the room's is sped up; the bots play the full ~19 s one)


func _everyone(check: Callable, what: String, timeout: float = ROUND_WAIT) -> void:
	## This function waits until every bot passes a check, and fails the test naming whoever didn't
	# check: func(state) -> bool
	# what: what was expected, for the failure message
	# timeout: seconds to give up after
	for bot in BOTS:
		var s = await _wait_for(bot, check, timeout)
		assert_bool(not s.is_empty() and check.call(s)).override_failure_message("%s: %s (last state: phase %s, scene %s, refused '%s')" % [bot, what, s.get("phase"), s.get("scene"), s.get("refused")]).is_true()


func _still_connected() -> void:
	## This function checks that no bot was sent back to the title screen and everyone still sees the whole crew
	for bot in BOTS:
		var s = await _send(bot, "state")
		assert_str(s.get("scene", "")).override_failure_message("%s was dropped: %s" % [bot, s.get("refused", "")]).is_equal("lobby")
		assert_int(int(s.get("count", 0))).override_failure_message("%s sees %d players" % [bot, int(s.get("count", 0))]).is_equal(BOTS.size())


func _play_round(ending: String) -> void:
	## This function plays one sped-up round: start, take off, fly with challenges, then land or crash, see the
	## results, ready up and get back to the lobby
	# ending: "land" or "crash"
	await _send("a", "start")
	await _everyone(func(s): return s.started and s.phase == LOADING, "never got to loading")
	await _wait_for("room", func(s): return s.started and s.phase == LOADING)
	await _send("room", "seat")
	await _send("room", "quick")
	await _everyone(func(s): return s.phase == FLYING, "never took off", TAKEOFF_WAIT)

	# a few seconds of challenges piling up
	await await_millis(5000)
	await _still_connected()

	await _send("room", ending)
	var cinematic = LANDING if ending == "land" else GAME_OVER
	await _everyone(func(s): return s.phase == cinematic or s.phase == RESULTS, "never saw the %s" % ending)
	await _everyone(func(s): return s.phase == RESULTS and not s.results.is_empty(), "never saw the results")
	var landed = ending == "land"
	for bot in BOTS:
		var s = await _send(bot, "state")
		assert_bool(s.results.landed).override_failure_message("%s got the wrong result" % bot).is_equal(landed)
	await _still_connected()

	for bot in BOTS:
		await _send(bot, "ready")
	await _everyone(func(s): return not s.started and s.phase == LOBBY, "never got back to the lobby")
	await _still_connected()


func test_a_crash_round_then_a_landing_round_with_nobody_dropped() -> void:
	await _start_test_room()
	for bot in BOTS:
		await _joined(bot)

	await _play_round("crash")
	await _play_round("land")
	await _everyone(func(s): return int(s.round) == 2, "didn't count two rounds")

	# the room never froze long enough for the front desk to think it was dead
	assert_str(_read_log("room")).not_contains("froze for")
