extends GdUnitTestSuite
## The crew-flown landing in the real airport without a network: the approach starting (holding new challenges
## and clearing the clouds), the gear lever in the cockpit, pilots steering from the pilot seats against the wind,
## and the three ways a touchdown goes (clean landing, belly landing, go-around).

# Getting References for the helpers
const TestWorld := preload("res://test/helpers/test_world.gd") # current scene with the airport

# Declaring Default/Const variables
const AT_LEVER := Vector3(-1.0, -0.55, 12.2) # plane space: standing in the cockpit by the gear lever

# Declaring tracking variables
var _world # fresh airport for each test
var _plane # its plane
var _landing # the landing
var _lever # the gear lever
var _integrity # the integrity
var _director # the challenge director


class FakeLoop extends Node:
	## Stands in for the game loop: records how the flight ended
	var finished: Variant = null # null until finish_flight() is called, then true or false

	func finish_flight(success: bool) -> void:
		if finished == null:
			finished = success


func before_test() -> void:
	_world = TestWorld.new()
	_plane = _world.airport.get_node("Plane")
	_landing = _plane.get_node("Landing")
	_lever = _landing.get_node("GearLever")
	_integrity = _world.airport.get_node("Integrity")
	_director = _world.airport.get_node("ChallengeDirector")
	await await_idle_frame()


func after_test() -> void:
	_world.close()
	await await_idle_frame()


func _start_calm() -> void:
	## This function starts the approach with the gear up and no wind, so only the test moves the plane
	_plane.landing_gear._apply_state(false)
	_landing.wind_max = 0.0
	_landing.begin_approach()
	_landing.wind = 0.0


func _loop() -> FakeLoop:
	## This function puts a fake game loop next to the airport, like the lobby's real one
	var loop = FakeLoop.new()
	_world.root.add_child(loop)
	return loop


func _seat(seat_name: String, id: int) -> CharacterBody3D:
	## This function sits a player in one of the plane's seats
	var player = _world.add_player(id, _plane.to_global(AT_LEVER))
	_plane.get_node("Seats/" + seat_name).interact(id)
	return player


# ---------------- before the approach ----------------

func test_cruising_until_the_game_loop_starts_the_approach() -> void:
	assert_int(_landing.state).is_equal(_landing.State.CRUISE)
	assert_bool(_landing.is_flying_approach()).is_false()
	assert_bool(_landing._panel.visible).is_false()
	assert_bool(_landing._runway.visible).is_false()


func test_the_gear_lever_does_nothing_in_cruise() -> void:
	var me = _world.add_player(1, _plane.to_global(AT_LEVER))
	_plane.landing_gear._apply_state(false)
	assert_str(_lever.get_prompt(me)).is_equal("")
	_lever.interact(1)
	assert_bool(_plane.landing_gear.is_down).is_false()


func test_the_gear_lever_is_on_the_cockpit_console_by_the_pilot_seats() -> void:
	var spot = _plane.to_local(_lever.global_position)
	var pilot = _plane.to_local(_plane.get_node("Seats/PilotL").global_position)
	assert_float(spot.y).is_greater(0.0) # up on the console
	assert_float(spot.distance_to(pilot)).is_less(_lever.interact_range) # reachable from the pilot seat


# ---------------- the approach ----------------

func test_starting_the_approach_holds_challenges_and_clears_the_clouds() -> void:
	var loop = _world.airport.get_node("FlightLoop")
	loop.time_flying = 400.0
	assert_float(loop.cloud_cover()).is_equal(1.0)
	_start_calm()
	assert_bool(_landing.is_flying_approach()).is_true()
	assert_bool(_director.held).is_true()
	assert_float(absf(_landing.offset)).is_equal(_landing.start_offset)
	assert_float(_landing.time_left).is_equal(_landing.approach_time)

	loop.time_flying += loop.cloud_fade_time
	assert_float(loop.cloud_cover()).is_equal(0.0)


func test_a_held_director_starts_nothing() -> void:
	_director.hold(true)
	_director.time_flying = 100.0
	_director._next_in = 0.0
	_director.takeoff.phase = _director.takeoff.Phase.FLYING
	await await_millis(100)
	assert_int(_director.active_count()).is_equal(0)
	assert_float(_director.time_flying).is_equal(100.0)


func test_the_approach_shows_the_runway_and_the_panel() -> void:
	_start_calm()
	await await_idle_frame()
	assert_bool(_landing._runway.visible).is_true()
	assert_bool(_landing._panel.visible).is_true()
	assert_str(_landing.panel_text()).contains("FINAL APPROACH")
	assert_str(_landing.panel_text()).contains("Gear UP")


func test_the_runway_comes_closer_and_lower_as_time_runs_out() -> void:
	_start_calm()
	await await_idle_frame()
	var far = _landing._runway.position
	_landing.time_left = 10.0
	await await_idle_frame()
	var near = _landing._runway.position
	assert_float(near.z).is_less(far.z)
	assert_float(near.y).is_greater(far.y)


func test_the_gear_lever_lowers_the_gear_during_the_approach() -> void:
	var me = _seat("PilotL", 1)
	_start_calm()
	assert_bool(_lever.can_interact(me)).is_true()
	assert_str(_lever.get_prompt(me)).is_equal("Press E to lower the landing gear")
	assert_float(_lever.pick_bonus()).is_greater(0.0)
	_lever.interact(1)
	assert_bool(_plane.landing_gear.is_down).is_true()
	assert_str(_lever.get_prompt(me)).is_equal("")
	assert_str(_landing.panel_text()).contains("Gear DOWN")


# ---------------- steering ----------------

func test_only_a_seated_pilot_can_steer() -> void:
	_start_calm()
	_world.add_player(2, _plane.to_global(AT_LEVER))
	_landing.set_steer(2, 1.0)
	assert_float(_landing.steer()).is_equal(0.0)

	_seat("PilotL", 3)
	_landing.set_steer(3, 1.0)
	assert_float(_landing.steer()).is_equal(1.0)
	assert_int(_landing.pilot_count()).is_equal(1)


func test_two_pilots_steer_twice_as_hard() -> void:
	_start_calm()
	_seat("PilotL", 2)
	_seat("PilotR", 3)
	_landing.set_steer(2, -1.0)
	_landing.set_steer(3, -1.0)
	assert_float(_landing.steer()).is_equal(-2.0)


func test_steering_moves_the_plane_toward_the_centreline() -> void:
	_start_calm()
	_seat("PilotL", 2)
	_landing.offset = 20.0
	_landing.set_steer(2, -1.0)
	await await_millis(500)
	assert_float(_landing.offset).is_less(20.0)


func test_a_pilot_who_gets_up_stops_steering() -> void:
	_start_calm()
	_seat("PilotL", 2)
	_landing.set_steer(2, 1.0)
	_plane.get_node("Seats/PilotL").stand_up()
	assert_float(_landing.steer()).is_equal(0.0)


func test_the_wind_pushes_the_plane_off_the_centreline() -> void:
	_plane.landing_gear._apply_state(false)
	_landing.begin_approach()
	_landing.offset = 0.0
	_landing.wind = 5.0
	_landing._wind_goal = 5.0
	await await_millis(400)
	assert_float(_landing.offset).is_greater(0.5)


# ---------------- touchdown ----------------

func test_gear_down_and_lined_up_lands_the_plane() -> void:
	var loop = _loop()
	_start_calm()
	_landing.lower_gear()
	_landing.offset = 2.0
	_landing.touch_down()
	assert_bool(loop.finished).is_true()
	assert_int(_landing.state).is_equal(_landing.State.DONE)
	assert_float(_integrity.integrity).is_equal(100.0)


func test_time_running_out_touches_down() -> void:
	var loop = _loop()
	_start_calm()
	_landing.lower_gear()
	_landing.offset = 0.0
	_landing.time_left = 0.05
	await await_millis(200)
	assert_bool(loop.finished).is_true()


func test_gear_up_is_a_belly_landing_that_hurts() -> void:
	var loop = _loop()
	_start_calm()
	_landing.offset = 0.0
	_landing.touch_down()
	assert_float(_integrity.integrity).is_equal(100.0 - _landing.belly_cost)
	assert_bool(loop.finished).is_true()


func test_a_belly_landing_on_a_broken_plane_is_a_crash() -> void:
	var loop = _loop()
	_start_calm()
	_integrity.damage(60.0)
	_landing.offset = 0.0
	_landing.touch_down()
	assert_bool(_integrity.has_crashed).is_true()
	assert_bool(loop.finished).is_false()


func test_missing_the_runway_goes_around_and_tries_again() -> void:
	var loop = _loop()
	_start_calm()
	_landing.lower_gear()
	_landing.offset = 30.0
	_landing.touch_down()
	assert_object(loop.finished).is_null()
	assert_bool(_landing.is_flying_approach()).is_true()
	assert_int(_landing.attempts).is_equal(2)
	assert_float(_landing.time_left).is_equal(_landing.go_around_time)
	assert_float(_integrity.integrity).is_equal(100.0 - _landing.go_around_cost)
	assert_str(_landing.panel_text()).contains("GO-AROUND")


func test_a_fatal_go_around_ends_the_approach() -> void:
	var loop = _loop()
	_start_calm()
	_integrity.damage(90.0)
	_landing.offset = 30.0
	_landing.touch_down()
	assert_bool(loop.finished).is_false()
	assert_bool(_landing.is_flying_approach()).is_false()
	assert_float(_landing.time_left).is_equal(0.0)
	assert_int(_landing.attempts).is_equal(1)


func test_a_cabin_emergency_can_end_the_approach() -> void:
	var loop = _loop()
	_start_calm()
	_integrity.damage(100.0)
	assert_bool(loop.finished).is_false()
	assert_bool(_landing.is_flying_approach()).is_false()
	assert_float(_landing.time_left).is_equal(0.0)
