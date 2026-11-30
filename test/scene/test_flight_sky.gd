extends GdUnitTestSuite
## The flight sky in the real airport without a network: once the plane is flying the sky outside stays a proper sky,
## the clouds (fog) never cover it, and the airport's own sky is left as it was.

# Getting References for the helpers
const TestWorld := preload("res://test/helpers/test_world.gd") # current scene with the airport

# Declaring tracking variables
var _world # fresh airport for each test
var _takeoff # its takeoff
var _flight_sky # the airport's flight sky node


func before_test() -> void:
	_world = TestWorld.new()
	_takeoff = _world.airport.get_node("Takeoff")
	_flight_sky = _world.airport.get_node("FlightSky")
	await await_millis(50)


func after_test() -> void:
	_world.close()
	await await_idle_frame()


func test_flying_shows_the_flight_sky_without_fog_on_it() -> void:
	var world_env = _world.airport.get_node("WorldEnvironment")
	var old_env = world_env.environment
	var old_sky = old_env.sky
	_world.airport.get_node("Plane").shift_handle.interact(1)
	_takeoff.time_in = _takeoff.roll_time + _takeoff.climb_time - 0.01
	await await_millis(100)

	assert_int(_takeoff.phase).is_equal(_takeoff.Phase.FLYING)
	var env = world_env.environment
	assert_object(env.sky).is_same(_flight_sky.flight_sky)
	assert_float(env.fog_sky_affect).is_equal(0.0)
	assert_that(env.fog_light_color).is_equal(_flight_sky.fog_color)

	# the airport's own sky is untouched, so the next game starts clear
	assert_object(env).is_not_same(old_env)
	assert_object(old_env.sky).is_same(old_sky)
