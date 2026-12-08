extends GdUnitTestSuite
## The flight cabin in the real airport without a network: the cabin white noise stays off on the runway
## and loops on the plane once it is flying.

# Getting References for the helpers
const TestWorld := preload("res://test/helpers/test_world.gd") # current scene with the airport

# Declaring tracking variables
var _world # fresh airport for each test
var _takeoff # its takeoff
var _plane # its plane
var _cabin # its flight cabin


func before_test() -> void:
	_world = TestWorld.new()
	_takeoff = _world.airport.get_node("Takeoff")
	_plane = _world.airport.get_node("Plane")
	_cabin = _world.airport.get_node("FlightCabin")
	await await_millis(50)


func after_test() -> void:
	_world.close()
	await await_idle_frame()


func test_the_cabin_noise_plays_once_flying() -> void:
	_plane.shift_handle.interact(1)
	await await_millis(50)

	# taking off: no cabin noise yet
	assert_object(_cabin._noise).is_null()

	# flying: the cabin noise loops on the plane
	_takeoff.time_in = _takeoff.roll_time + _takeoff.climb_time - 0.01
	await await_millis(100)
	assert_int(_takeoff.phase).is_equal(_takeoff.Phase.FLYING)
	assert_object(_cabin._noise).is_not_null()
	assert_object(_cabin._noise.get_parent()).is_same(_plane)
	assert_bool(_cabin._noise.playing).is_true()
