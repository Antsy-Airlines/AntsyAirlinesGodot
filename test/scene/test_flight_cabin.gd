extends GdUnitTestSuite
## The flight cabin in the real airport without a network: the engines are heard on the runway,
## and once the plane is flying the engine sound is paused so the cabin is quiet.

# Getting References for the helpers
const TestWorld := preload("res://test/helpers/test_world.gd") # current scene with the airport
const FLIGHT_CABIN_SCENE := preload("res://scenes/flight/flight_cabin.tscn") # added to the airport like lobby.gd does

# Declaring tracking variables
var _world # fresh airport for each test
var _takeoff # its takeoff
var _plane # its plane


func before_test() -> void:
	_world = TestWorld.new()
	_takeoff = _world.airport.get_node("Takeoff")
	_plane = _world.airport.get_node("Plane")
	_world.airport.add_child(FLIGHT_CABIN_SCENE.instantiate())
	await await_millis(50)


func after_test() -> void:
	_world.close()
	await await_idle_frame()


func test_the_cabin_goes_quiet_once_flying() -> void:
	_plane.shift_handle.interact(1)
	await await_millis(50)

	# taking off: the engines are still heard
	for sound in _plane.propellers.audio_players:
		assert_bool(sound.stream_paused).is_false()

	# flying: the engine sound is paused
	_takeoff.time_in = _takeoff.roll_time + _takeoff.climb_time - 0.01
	await await_millis(100)
	assert_int(_takeoff.phase).is_equal(_takeoff.Phase.FLYING)
	for sound in _plane.propellers.audio_players:
		assert_bool(sound.stream_paused).is_true()
