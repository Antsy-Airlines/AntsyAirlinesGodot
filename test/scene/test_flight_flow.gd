extends GdUnitTestSuite
## A whole round in the real airport without a network, sped up: the loading countdown runs out and starts the
## takeoff by itself, the plane flies, the director starts challenges, and once Integrity hits 0 the plane crashes,
## the game loop hears about it, and no more challenges come.

# Getting References for the helpers
const TestWorld := preload("res://test/helpers/test_world.gd") # current scene with the airport


class FakeGameLoop extends Node:
	## Stands in for the game loop next to the airport: remembers how the flight finished
	var finished: Variant = null # null until finish_flight() is called, then true or false

	func finish_flight(success: bool) -> void:
		finished = success


# Declaring tracking variables
var _world # fresh airport for each test


func before_test() -> void:
	_world = TestWorld.new()
	await await_millis(50)
	_world.airport.get_node("Plane/Passengers").seat_everyone()


func after_test() -> void:
	_world.close()
	await await_idle_frame()


func test_a_whole_round_from_loading_to_crash() -> void:
	var airport = _world.airport
	var timer = airport.get_node("LoadingTimer")
	var takeoff = airport.get_node("Takeoff")
	var director = airport.get_node("ChallengeDirector")
	var integrity = airport.get_node("Integrity")
	var plane = airport.get_node("Plane")
	var loop = FakeGameLoop.new()
	_world.root.add_child(loop)

	# a short takeoff, and the first challenge right after it
	takeoff.roll_time = 0.3
	takeoff.climb_time = 0.3
	director.first_delay = 0.1
	director._next_in = 0.1

	# loading: time runs out, the engines start themselves and the plane takes off
	_world.cargo()._set_placed("Crate1", Transform3D(Basis(), plane.get_node("InsideZone").global_position), true)
	timer.time_left = 0.05
	timer._delay_left = 0.0
	await await_millis(200)
	assert_int(takeoff.phase).is_equal(takeoff.Phase.TAKEOFF)
	assert_bool(plane.get_door("WingDoorL").locked).is_true() # nobody opens doors in flight by hand

	# flying: the director starts a challenge
	await await_millis(1200)
	assert_int(takeoff.phase).is_equal(takeoff.Phase.FLYING)
	assert_int(director.active_count()).is_greater_equal(1)
	assert_int(_world.cargo().loaded_value()).is_equal(100) # the loaded crate came along

	# crashing: the game loop hears it and no more challenges start
	integrity.damage(1000.0)
	assert_bool(integrity.has_crashed).is_true()
	assert_bool(loop.finished).is_false()
	var going = director.active_count()
	director._next_in = 0.0
	await await_millis(200)
	assert_int(director.active_count()).is_less_equal(going)
