extends GdUnitTestSuite
## The end of a flight in the real airport with the real game loop next to it (like the lobby has), sped up:
## the game loop alone decides the flight is over (landed after flight_seconds, or crashed when Integrity hits 0),
## freezes the payout and calms the plane down, shows the results once the cinematic time is up, and goes back to
## LOBBY when the crew readies up, ready for the next round.

# Getting References for the helpers
const TestWorld := preload("res://test/helpers/test_world.gd") # current scene with the airport

# Declaring tracking variables
var _world # fresh airport for each test
var _loop: GameLoopManager # the game loop next to the airport
var _results # the flight results
var _was_started: bool # the autoload's started flag before each test, put back after


func before_test() -> void:
	_world = TestWorld.new()
	_results = _world.airport.get_node("FlightResults")
	_was_started = HighLevelNetworkHandler.is_started
	HighLevelNetworkHandler.is_started = true # so ready-up can send the crew home
	_world.add_player(1, Vector3.ZERO)

	_loop = GameLoopManager.new()
	_loop.name = "GameLoop"
	_loop.landing_seconds = 0.2
	_loop.game_over_seconds = 0.2
	_world.root.add_child(_loop)
	_loop._on_game_started()
	await _wait_for(func(): return _loop.phase == GameLoopManager.Phase.LOADING)


func after_test() -> void:
	HighLevelNetworkHandler.is_started = _was_started
	_world.close()
	await await_idle_frame()


func _wait_for(condition: Callable, ms: int = 3000) -> void:
	## This function waits until something is true, or gives up after a while
	# condition: what to wait for
	# ms: the longest to wait
	var waited = 0
	while not condition.call() and waited < ms:
		await await_millis(20)
		waited += 20


func _fly() -> void:
	## This function puts the round in the air, as if the takeoff just finished
	_loop._on_takeoff_phase_changed(2)
	assert_int(_loop.phase).is_equal(GameLoopManager.Phase.FLYING)


func test_binds_to_the_airport_and_starts_round_one() -> void:
	assert_int(_loop.phase).is_equal(GameLoopManager.Phase.LOADING)
	assert_int(_loop.round_number).is_equal(1)
	assert_object(_loop._results).is_same(_results)


func test_the_airport_can_find_it_by_group() -> void:
	assert_object(get_tree().get_first_node_in_group(GameLoopManager.GROUP)).is_same(_loop)


func test_a_crash_outside_flight_does_not_end_anything() -> void:
	# Integrity only reaches 0 in flight in a real round, but the game loop still checks
	_world.airport.get_node("Integrity").damage(1000.0)
	assert_int(_loop.phase).is_equal(GameLoopManager.Phase.LOADING)
	assert_bool(_results.final.is_empty()).is_true()


func test_a_flight_is_ten_minutes_by_default() -> void:
	var fresh = GameLoopManager.new()
	assert_float(fresh.flight_seconds).is_equal(600.0)
	fresh.free()


func test_the_flight_only_ends_while_flying() -> void:
	_loop.finish_flight(GameLoopManager.EndReason.LANDED)
	assert_int(_loop.phase).is_equal(GameLoopManager.Phase.LOADING)
	assert_bool(_results.final.is_empty()).is_true()


func test_a_crash_plays_out_then_shows_the_results() -> void:
	var director = _world.airport.get_node("ChallengeDirector")
	_fly()

	# Integrity hitting 0 tells the game loop, which freezes the numbers and stops the challenges
	_world.airport.get_node("Integrity").damage(1000.0)
	assert_int(_loop.phase).is_equal(GameLoopManager.Phase.GAME_OVER)
	assert_int(_loop.end_reason).is_equal(GameLoopManager.EndReason.INTEGRITY_FAILED)
	assert_bool(_results.final.landed).is_false()
	assert_bool(_results.results.is_empty()).is_true() # the cinematic first
	assert_bool(director.stopped).is_true()

	await _wait_for(func(): return _loop.phase == GameLoopManager.Phase.RESULTS)
	assert_int(_loop.phase).is_equal(GameLoopManager.Phase.RESULTS)
	assert_bool(_results.results.landed).is_false()
	assert_int(_results.results.payout).is_equal(0)


func test_landing_after_the_flight_time_shows_the_results() -> void:
	var integrity = _world.airport.get_node("Integrity")
	_loop.flight_seconds = 10.0
	_fly()
	_world.airport.get_node("FlightLoop").time_flying = 10.0
	await _wait_for(func(): return _loop.phase != GameLoopManager.Phase.FLYING)
	assert_int(_loop.phase).is_equal(GameLoopManager.Phase.LANDING)
	assert_bool(_results.final.landed).is_true()

	# challenges left going during the landing no longer hurt the plane
	var before = integrity.integrity
	integrity.damage(50.0)
	assert_float(integrity.integrity).is_equal(before)

	await _wait_for(func(): return _loop.phase == GameLoopManager.Phase.RESULTS)
	assert_bool(_results.results.landed).is_true()


func test_readying_up_goes_back_to_the_lobby_and_the_next_start_is_round_two() -> void:
	_fly()
	_loop.finish_flight(GameLoopManager.EndReason.LANDED)
	await _wait_for(func(): return _loop.phase == GameLoopManager.Phase.RESULTS)

	_results.ready_up()
	await _wait_for(func(): return _loop.phase == GameLoopManager.Phase.LOBBY)
	assert_int(_loop.phase).is_equal(GameLoopManager.Phase.LOBBY)
	assert_bool(HighLevelNetworkHandler.is_started).is_false()
	assert_object(_loop._airport).is_null()

	# the host starts again (here the same airport is still standing in for the new one)
	HighLevelNetworkHandler.is_started = true
	_loop._on_game_started()
	await _wait_for(func(): return _loop.phase == GameLoopManager.Phase.LOADING)
	assert_int(_loop.round_number).is_equal(2)
