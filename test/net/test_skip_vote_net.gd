extends "res://test/helpers/net_suite.gd"
## Voting to skip the landing cinematic over the network: two bot players and a room. One vote shows 1/2 on both
## screens and skips nothing; the second vote skips it on both, and the room shows the results long before the
## (30 s) cinematic would have ended.

# Declaring Default/Const variables
const BOTS := ["a", "b"] # the crew
const LOADING := 1 # GameLoopManager.Phase
const FLYING := 3
const LANDING := 4
const RESULTS := 6
const TAKEOFF_WAIT := 45.0 # seconds for the takeoff (only the room's is sped up; the bots play the full ~19 s one)
const VOTE_WAIT := 1000 # ms to wait after the cinematic starts, past CinematicSkipVote.VOTE_DELAY
const SKIP_WAIT := 8.0 # seconds the skip gets to reach the results (the cinematic itself lasts 30 s)


func _everyone(check: Callable, what: String, timeout: float = STEP_WAIT) -> void:
	## This function waits until every bot passes a check, and fails the test naming whoever didn't
	# check: func(state) -> bool
	# what: what was expected, for the failure message
	# timeout: seconds to give up after
	for bot in BOTS:
		var s = await _wait_for(bot, check, timeout)
		assert_bool(not s.is_empty() and check.call(s)).override_failure_message("%s: %s (last state: phase %s, votes %s)" % [bot, what, s.get("phase"), s.get("skip_votes")]).is_true()


func _votes(s: Dictionary) -> Array:
	## This function gives a bot's [votes, total] as ints
	# s: a bot state
	var pair = s.get("skip_votes", [0, 0])
	return [int(pair[0]), int(pair[1])]


func test_the_landing_is_skipped_only_once_both_players_voted() -> void:
	await _start_test_room()
	for bot in BOTS:
		await _joined(bot)

	# a sped-up round up to the landing, with a long landing cinematic
	await _send("a", "start")
	await _everyone(func(s): return s.started and s.phase == LOADING, "never got to loading")
	await _wait_for("room", func(s): return s.started and s.phase == LOADING)
	await _send("room", "seat")
	await _send("room", "quick")
	await _send("room", "slowend")
	await _everyone(func(s): return s.phase == FLYING, "never took off", TAKEOFF_WAIT)
	await _send("room", "land")
	await _everyone(func(s): return s.phase == LANDING and _votes(s) == [0, 2], "never saw the landing vote open at 0/2")
	await await_millis(VOTE_WAIT)

	# one vote: both screens show 1/2, and the landing goes on
	await _send("a", "skip")
	await _everyone(func(s): return _votes(s) == [1, 2], "never saw 1/2")
	await await_millis(2000)
	for bot in BOTS:
		var s = await _send(bot, "state")
		assert_int(int(s.phase)).override_failure_message("%s left the landing on one vote" % bot).is_equal(LANDING)
		assert_bool(s.skipped).override_failure_message("%s skipped on one vote" % bot).is_false()

	# a vote again from the same player changes nothing
	await _send("a", "skip")
	await await_millis(500)
	var again = await _send("b", "state")
	assert_array(_votes(again)).is_equal([1, 2])

	# the second player votes: both skip, and the results come long before the 30 s are up
	await _send("b", "skip")
	await _everyone(func(s): return s.skipped, "never skipped on two votes") # (the count resets once the results are up)
	await _everyone(func(s): return s.phase == RESULTS and not s.results.is_empty(), "never saw the results after the skip", SKIP_WAIT)
	var room = await _wait_for("room", func(s): return s.phase == RESULTS, SKIP_WAIT)
	assert_int(int(room.get("phase", -1))).is_equal(RESULTS)
	for bot in BOTS:
		var s = await _send(bot, "state")
		assert_bool(s.results.landed).override_failure_message("%s got the wrong result" % bot).is_true()
