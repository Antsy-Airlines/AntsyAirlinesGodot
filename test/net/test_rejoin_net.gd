extends "res://test/helpers/net_suite.gd"
## Rejoining and late joining over the network. A browser tab that was hidden rejoins its lobby to catch up (the
## game was paused meanwhile), so joining must work in every phase of the round, and a rejoining player keeps their
## name, slot, money and death. The server drops players it stops hearing from (a hidden tab never closes its socket).

# Declaring Default/Const variables
const LOBBY := 0 # GameLoopManager.Phase
const LOADING := 1
const TAKEOFF := 2
const FLYING := 3
const LANDING := 4
const GAME_OVER := 5
const RESULTS := 6
const DESK_WAIT := 25.0 # seconds for the front desk to start a room and send us there
const TAKEOFF_WAIT := 45.0 # seconds for the takeoff (only the room's is sped up; the bots play the full ~19 s one)
const SETTLE_MS := 3000 # ms a late joiner gets to fall, if it was put in the wrong place
const ABOARD_Y := -10.0 # metres: a player above this is still aboard (the plane's floor is about 3, the sea 80 below)


func _in_flight_and_alive(bot: String) -> void:
	## This function checks a bot that joined during the flight stands in the plane and is alive a few seconds later
	# bot: which bot
	var s = await _wait_for(bot, func(st): return st.phase == FLYING and st.has("pos"), TAKEOFF_WAIT)
	assert_int(int(s.get("phase", -1))).override_failure_message("%s never got to flying" % bot).is_equal(FLYING)
	await await_millis(SETTLE_MS)
	s = await _send(bot, "state")
	assert_bool(s.has("pos")).override_failure_message("%s lost its player" % bot).is_true()
	assert_float(float(s.get("pos", [0, -999, 0])[1])).override_failure_message("%s fell out of the plane: %s" % [bot, s.pos]).is_greater(ABOARD_Y)
	assert_bool(s.get("dead", true)).override_failure_message("%s died after joining" % bot).is_false()


func _back_in(bot: String, old_id: int, timeout: float = STEP_WAIT) -> Dictionary:
	## This function waits until a bot is in the lobby scene again under a new peer id, with its own player
	# bot: which bot
	# old_id: its peer id before leaving
	# timeout: seconds to give up after
	var s = await _wait_for(bot, func(st): return st.scene == "lobby" and int(st.id) != old_id and st.has("money"), timeout)
	assert_bool(s.has("money")).override_failure_message("%s did not come back (scene %s, refused '%s')" % [bot, s.get("scene"), s.get("refused")]).is_true()
	return s


func test_a_rejoin_through_the_front_desk_keeps_name_slot_and_money() -> void:
	await _start_desk()
	await _start_bot("a")
	await _send("a", "create")
	var a = await _wait_for("a", func(s): return s.found != "" and s.host != 0, DESK_WAIT)
	await _start_bot("b")
	await _send("b", "join " + a.found)
	var b = await _wait_for("b", func(s): return s.count == 2 and s.has("money"), DESK_WAIT)
	var old_id := int(b.id)
	var old_slot := int(b.slot)
	await _send("b", "gift")
	b = await _wait_for("b", func(s): return s.get("money", 0) == 500)
	assert_int(int(b.money)).is_equal(500)

	# like a browser tab coming back: to the title screen, which joins the same lobby again by itself
	await _send("b", "rejoin")
	b = await _back_in("b", old_id, DESK_WAIT)
	b = await _wait_for("b", func(s): return s.count == 2 and s.get("money", 0) == 500)
	assert_str(b.code).is_equal(a.found)
	assert_int(int(b.count)).is_equal(2)
	assert_int(int(b.slot)).is_equal(old_slot)
	assert_int(int(b.money)).is_equal(500)
	assert_str(b.players[str(int(b.id))].name).is_equal("b") # not "b 2"

	# the others see the same player once, under the new id
	a = await _wait_for("a", func(s): return s.players.size() == 2 and s.players.has(str(int(b.id))))
	assert_bool(a.players.has(str(old_id))).is_false()
	assert_int(int(a.host)).is_equal(int(a.id))


func test_a_player_the_server_stops_hearing_from_is_dropped() -> void:
	await _start_room(ROOM_PORT, ["--silent-drop=3"])
	await _joined("a")
	await _joined("b")
	await _send("b", "mute")

	var a = await _wait_for("a", func(s): return s.count == 1 and s.players.size() == 1, 15.0)
	assert_int(int(a.count)).override_failure_message("the silent player was never dropped").is_equal(1)

	# the one still talking stays
	await await_millis(4000)
	a = await _send("a", "state")
	assert_str(a.scene).is_equal("lobby")
	assert_int(int(a.count)).is_equal(1)


func test_late_joiners_catch_up_in_every_phase() -> void:
	await _start_test_room()
	await _joined("a")
	await _send("a", "start")
	await _wait_for("room", func(s): return s.started and s.phase == LOADING)
	await _send("room", "seat")
	await _send("room", "quick")
	await _send("room", "slowend")

	# during the takeoff: put in the cockpit, then flying with everyone
	await _wait_for("a", func(s): return s.phase == TAKEOFF, TAKEOFF_WAIT)
	await _joined("b")
	await _in_flight_and_alive("b")

	# during the flight
	await _joined("c")
	await _in_flight_and_alive("c")

	# during the landing cinematic: the dark transition, and a vote that counts them
	await _send("room", "land")
	await _wait_for("room", func(s): return s.phase == LANDING)
	await _joined("d")
	var d = await _wait_for("d", func(s): return s.phase == LANDING or s.phase == RESULTS)
	assert_int(int(d.phase)).is_in([LANDING, RESULTS])
	await await_millis(1000) # a vote only counts once the cinematic has been open a moment (CinematicSkipVote.VOTE_DELAY)
	for bot in ["a", "b", "c", "d"]:
		await _send(bot, "skip")
	for bot in ["a", "b", "c", "d"]:
		var s = await _wait_for(bot, func(st): return st.phase == RESULTS and not st.results.is_empty(), 15.0)
		assert_int(int(s.phase)).override_failure_message("%s never saw the results" % bot).is_equal(RESULTS)

	# during the results: they see them, and the round still ends for everyone
	await _send("b", "leave")
	await _wait_for("a", func(s): return s.count == 3)
	await _joined("e")
	var e = await _wait_for("e", func(s): return s.phase == RESULTS and not s.results.is_empty())
	assert_bool(e.results.is_empty()).is_false()
	for bot in ["a", "c", "d", "e"]:
		await _send(bot, "ready")
	for bot in ["a", "c", "d", "e"]:
		var s = await _wait_for(bot, func(st): return not st.started and st.phase == LOBBY, 20.0)
		assert_int(int(s.phase)).override_failure_message("%s never got back to the lobby" % bot).is_equal(LOBBY)
		assert_int(int(s.count)).is_equal(4)


func test_a_rejoin_mid_flight_keeps_death_and_money_and_the_plane_waits() -> void:
	await _start_test_room()
	await _joined("a")
	await _joined("b")
	await _send("a", "start")
	await _wait_for("room", func(s): return s.started and s.phase == LOADING)
	await _send("room", "seat")
	await _send("room", "quick")
	await _send("room", "grace 6")
	await _wait_for("a", func(s): return s.phase == FLYING, TAKEOFF_WAIT)
	var b = await _wait_for("b", func(s): return s.phase == FLYING, TAKEOFF_WAIT)

	# b gets money, dies, then drops out and comes back: still dead (no revive by reconnecting), money kept
	await _send("b", "gift")
	await _wait_for("b", func(s): return s.get("money", 0) == 500)
	await _send("b", "fall")
	b = await _wait_for("b", func(s): return s.get("dead", false))
	assert_bool(b.dead).is_true()
	var old_b := int(b.id)
	await _send("b", "drop")
	await _wait_for("b", func(s): return s.scene == "TitleScreen")
	await _send("b", "connect %d" % ROOM_PORT)
	b = await _back_in("b", old_b)
	b = await _wait_for("b", func(s): return s.phase == FLYING and s.get("dead", false) and s.get("money", 0) == 500)
	assert_bool(b.dead).override_failure_message("b came back alive").is_true()
	assert_int(int(b.money)).is_equal(500)

	# the last living player drops out and comes back within the grace: the plane keeps flying
	var a = await _send("a", "state")
	var old_a := int(a.id)
	await _send("a", "drop")
	await _wait_for("a", func(s): return s.scene == "TitleScreen")
	await _send("a", "connect %d" % ROOM_PORT)
	a = await _back_in("a", old_a)
	await _in_flight_and_alive("a")
	await await_millis(4000) # past the grace
	var room = await _send("room", "state")
	assert_int(int(room.phase)).override_failure_message("the plane crashed while the pilot rejoined").is_equal(FLYING)

	# leaving for good with nobody alive aboard crashes it once the grace is over
	await _send("a", "leave")
	room = await _wait_for("room", func(s): return s.phase == GAME_OVER or s.phase == RESULTS, 15.0)
	assert_int(int(room.phase)).is_in([GAME_OVER, RESULTS])
