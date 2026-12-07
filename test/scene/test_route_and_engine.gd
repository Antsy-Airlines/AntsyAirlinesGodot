extends GdUnitTestSuite
## The route change and the engine failure in the real airport without a network: where their controls are,
## starting them from the director, setting the new heading at the dial, missing the call, the failed engine
## winding down and draining Integrity, cranking it back to life, and the alert list showing both.

# Getting References for the helpers
const TestWorld := preload("res://test/helpers/test_world.gd") # current scene with the airport

# Declaring tracking variables
var _world # fresh airport for each test
var _plane # its plane
var _route # the route change (the heading dial)
var _engine # the engine failure (the engine panel)
var _integrity # the integrity
var _rating # the passenger rating


func before_test() -> void:
	_world = TestWorld.new()
	_plane = _world.airport.get_node("Plane")
	_route = _plane.get_node("RouteChange")
	_engine = _plane.get_node("EngineFailure")
	_integrity = _world.airport.get_node("Integrity")
	_rating = _world.airport.get_node("PassengerRating")
	await await_idle_frame()


func after_test() -> void:
	_world.close()
	await await_idle_frame()


func _at(node: Node3D, id: int = 1) -> Node3D:
	## This function adds a player standing right in front of a control
	var spot = node.global_position + node.global_basis.z * 0.6
	spot.y = _plane.to_global(Vector3(0, -0.55, 0)).y
	return _world.add_player(id, spot)


# ---------------- route change ----------------

func test_the_heading_dial_is_on_the_cockpit_console() -> void:
	var spot = _plane.to_local(_route.global_position)
	var pilot = _plane.to_local(_plane.get_node("Seats/PilotR").global_position)
	assert_float(spot.y).is_greater(0.0)
	assert_float(spot.distance_to(pilot)).is_less(_route.interact_range)


func test_the_director_can_call_a_route_change() -> void:
	var director = _world.airport.get_node("ChallengeDirector")
	assert_bool(director.challenges.has(_route)).is_true()
	assert_bool(_route.can_start()).is_true()
	assert_bool(_route.start()).is_true()
	assert_bool(_route.active).is_true()
	assert_int(_route.active_count()).is_equal(1)
	assert_bool(_route.can_start()).is_false()
	assert_int(_route.target).is_not_equal(_route.heading)
	assert_int((_route.target - _route.heading + 360) % 360).is_greater_equal(2 * _route.STEP)


func test_turning_the_dial_to_the_new_heading_finishes_the_call() -> void:
	var me = _at(_route)
	var fixes = []
	_route.fixed.connect(func(ids, _s): fixes.append(ids))
	_route.start()
	assert_str(_route.get_prompt(me)).starts_with("Press E to turn the heading dial")
	var presses = 0
	while _route.active and presses < 12:
		_route.interact(1)
		presses += 1
	assert_bool(_route.active).is_false()
	assert_int(_route.heading).is_equal(_route.target)
	assert_array(fixes).is_equal([[1]])
	assert_float(_integrity.integrity).is_equal(100.0)


func test_missing_the_call_costs_rating_and_integrity() -> void:
	_route.start()
	var before = _rating.rating
	_route.time_left = 0.05
	await await_millis(200)
	assert_bool(_route.active).is_false()
	assert_float(_integrity.integrity).is_equal(100.0 - _route.miss_cost)
	assert_float(_rating.rating).is_less(before)


func test_the_radio_call_shows_over_the_dial() -> void:
	_route.start()
	await await_idle_frame()
	assert_bool(_route._warning.visible).is_true()
	assert_str(_route._warning.text).starts_with("ROUTE CHANGE!")


# ---------------- engine failure ----------------

func test_the_engine_panel_is_on_the_right_wall_facing_the_aisle() -> void:
	var spot = _plane.to_local(_engine.global_position)
	assert_float(spot.x).is_less(-3.0) # the right side of the cabin
	var to_aisle = _plane.to_global(Vector3(-1.3, spot.y, spot.z)) - _engine.global_position
	assert_float(to_aisle.dot(_engine.global_basis.z)).is_greater(0.0)


func test_the_engine_only_fails_while_the_propellers_turn() -> void:
	assert_bool(_engine.can_start()).is_false()
	_plane.set_propellers_spinning(true)
	assert_bool(_engine.can_start()).is_true()
	assert_bool(_engine.start()).is_true()
	assert_bool(_engine.active).is_true()
	assert_int(_plane.propellers.stalled_blade).is_equal(_engine.failed_blade)


func test_a_failed_engine_winds_down_and_drains_integrity() -> void:
	_plane.set_propellers_spinning(true)
	await await_millis(2500) # up to speed
	_engine.start()
	await await_millis(2500)
	assert_float(_plane.propellers._stall_speed).is_equal(0.0)
	assert_float(_plane.propellers.speed).is_greater(0.0) # the other one still turns
	assert_float(_integrity.integrity).is_less(100.0)


func test_cranking_restarts_the_engine() -> void:
	var me = _at(_engine)
	_plane.set_propellers_spinning(true)
	_engine.crank_time = 0.3
	_engine.start()
	assert_str(_engine.get_prompt(me)).is_equal("Hold left click to crank the engine back to life")
	assert_str(String(_engine.use_action)).is_equal("drag")
	_engine.interact(1)
	assert_int(_engine.cranker_id).is_equal(1)
	await await_millis(600)
	assert_bool(_engine.active).is_false()
	assert_int(_plane.propellers.stalled_blade).is_equal(-1)


func test_letting_go_pauses_the_crank_and_keeps_progress() -> void:
	_at(_engine)
	_plane.set_propellers_spinning(true)
	_engine.start()
	_engine.interact(1)
	await await_millis(300)
	_engine.release(1)
	var done = _engine.progress
	assert_float(done).is_greater(0.0)
	await await_millis(200)
	assert_float(_engine.progress).is_equal(done)
	assert_bool(_engine.active).is_true()


func test_walking_away_pauses_the_crank() -> void:
	var me = _at(_engine)
	_plane.set_propellers_spinning(true)
	_engine.start()
	_engine.interact(1)
	me.global_position += Vector3(0, 0, 10)
	await await_millis(100)
	assert_int(_engine.cranker_id).is_equal(0)


# ---------------- the alert list ----------------

func test_both_show_in_the_alert_list() -> void:
	var hud = _world.airport.get_node("AlertHud")
	_plane.set_propellers_spinning(true)
	_route.start()
	_engine.start()
	var text = "\n".join(hud.alerts())
	assert_str(text).contains("ROUTE CHANGE")
	assert_str(text).contains("ENGINE FAILURE")
