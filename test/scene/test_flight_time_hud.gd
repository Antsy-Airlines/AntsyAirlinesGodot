extends GdUnitTestSuite
## The flight time panel ("LANDING IN 3:12" and a bar that fills up) in the real airport, with a game loop next
## to it standing in for the lobby's: it shows only while the round is flying and counts down to flight_seconds.

# Getting References for the helpers
const TestWorld := preload("res://test/helpers/test_world.gd") # current scene with the airport

# Declaring tracking variables
var _world # fresh airport for each test
var _hud # the flight time HUD
var _flight_loop: FlightLoop # the airport's flight clock
var _loop: GameLoopManager # a game loop that is never started: the tests set its phase themselves


func before_test() -> void:
	_world = TestWorld.new()
	_hud = _world.airport.get_node("FlightTimeHud")
	_flight_loop = _world.airport.get_node("FlightLoop")
	_loop = GameLoopManager.new()
	_loop.name = "GameLoop"
	_loop.flight_seconds = 300.0
	_world.root.add_child(_loop)
	await await_idle_frame()


func after_test() -> void:
	_world.close()
	await await_idle_frame()


func _panel() -> Control:
	## This function gives the flight time panel
	return _hud.get_node("FlightTimePanel")


func test_hidden_while_parked() -> void:
	_loop.phase = GameLoopManager.Phase.LOADING
	await await_idle_frame()
	assert_bool(_panel().visible).is_false()


func test_shows_the_time_left_while_flying() -> void:
	_loop.phase = GameLoopManager.Phase.FLYING
	_flight_loop.time_flying = 108.0
	await await_idle_frame()
	assert_bool(_panel().visible).is_true()
	assert_float(_hud.time_left()).is_equal(192.0)
	assert_str(_hud.get_node("%FlightTimeLabel").text).is_equal("LANDING IN 3:12")


func test_the_bar_fills_up_as_the_flight_goes() -> void:
	_loop.phase = GameLoopManager.Phase.FLYING
	_flight_loop.time_flying = 150.0
	await await_idle_frame()
	var bar: PixelMeter = _hud.get_node("%FlightTimeBar")
	assert_float(bar.max_value).is_equal(300.0)
	assert_float(bar.value).is_equal(150.0)


func test_never_counts_below_zero() -> void:
	_loop.phase = GameLoopManager.Phase.FLYING
	_flight_loop.time_flying = 400.0
	await await_idle_frame()
	assert_float(_hud.time_left()).is_equal(0.0)
	assert_str(_hud.get_node("%FlightTimeLabel").text).is_equal("LANDING IN 0:00")


func test_hidden_once_the_flight_ends() -> void:
	_loop.phase = GameLoopManager.Phase.FLYING
	await await_idle_frame()
	_loop.phase = GameLoopManager.Phase.LANDING
	await await_idle_frame()
	assert_bool(_panel().visible).is_false()


func test_hidden_without_a_game_loop() -> void:
	_loop.phase = GameLoopManager.Phase.FLYING
	await await_idle_frame()
	assert_bool(_panel().visible).is_true()
	_loop.free()
	await await_idle_frame()
	assert_bool(_panel().visible).is_false()
