extends "res://test/helpers/net_suite.gd"
## Loose luggage over the network: the room bursts the bins open (only the server can, see net_room.gd), and every
## computer must agree on which bags are loose and roughly where they slide; a bot stows one with E and every
## computer sees it go back up.
## (The sliding rules are tested offline in test_loose_luggage.gd.)

# Declaring Default/Const variables
const SAME_SPOT := 0.6 # metres two computers may disagree on a sliding bag (updates come 15 times a second)
const PRESS_TRIES := 5 # times to press E before giving up
const PRESS_WAIT := 1.5 # seconds to wait for a press to show up before pressing again


func _start_game() -> void:
	## This function starts a test room with bots a and b and starts the game
	await _start_test_room()
	await _joined("a")
	await _joined("b")
	await _send("a", "start")
	for bot in ["a", "b"]:
		var s = await _wait_for(bot, func(st): return st.started and not st.get("bags", {}).is_empty() and st.players.size() == 2)
		assert_bool(s.get("started", false)).override_failure_message("%s did not get into the airport" % bot).is_true()
	await _wait_for("room", func(st): return st.started)


func _loose(s: Dictionary) -> int:
	## This function counts the loose bags a computer sees
	return s.get("bags", {}).get("loose", []).count(true)


func test_spilled_bags_show_and_slide_alike_everywhere() -> void:
	await _start_game()
	var room = await _send("room", "spill 3")
	assert_int(_loose(room)).is_equal(3)

	var a = await _wait_for("a", func(st): return _loose(st) == 3)
	var b = await _wait_for("b", func(st): return _loose(st) == 3)
	assert_array(a.bags.loose).is_equal(room.bags.loose)
	assert_array(b.bags.loose).is_equal(room.bags.loose)

	# a moment later both see each loose bag about where the other sees it
	await await_millis(1000)
	a = await _send("a", "state")
	b = await _send("b", "state")
	for i in a.bags.loose.size():
		if not a.bags.loose[i]:
			continue
		var pa = Vector2(a.bags.pos[i][0], a.bags.pos[i][1])
		var pb = Vector2(b.bags.pos[i][0], b.bags.pos[i][1])
		assert_float(pa.distance_to(pb)).override_failure_message("bag %d: a sees %s, b sees %s" % [i, pa, pb]).is_less(SAME_SPOT)


func test_stowing_a_bag_shows_on_every_computer() -> void:
	await _start_game()
	await _send("room", "spill 1")
	await _wait_for("a", func(st): return _loose(st) == 1)
	await _wait_for("b", func(st): return _loose(st) == 1)

	var b = {}
	for attempt in PRESS_TRIES:
		await _send("a", "bag")
		await _wait_for("a", func(st): return st.prompt.contains("stow the bag"), 3.0)
		await _send("a", "press")
		b = await _wait_for("b", func(st): return _loose(st) == 0, PRESS_WAIT)
		if _loose(b) == 0:
			break
	assert_int(_loose(b)).is_equal(0)
	var room = await _send("room", "state")
	assert_int(_loose(room)).is_equal(0)


func test_a_late_joiner_sees_the_loose_bags() -> void:
	await _start_test_room()
	await _joined("a")
	await _send("a", "start")
	await _wait_for("a", func(st): return st.started and not st.get("bags", {}).is_empty())
	await _wait_for("room", func(st): return st.started)
	await _send("room", "spill 2")

	await _joined("b")
	var b = await _wait_for("b", func(st): return _loose(st) == 2)
	assert_int(_loose(b)).is_equal(2)
