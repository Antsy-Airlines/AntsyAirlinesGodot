extends GdUnitTestSuite
## Challenge director in the real airport without a network: only starting challenges while flying, the first one
## after a delay, coming more often and more at once as the flight goes on, picking by weight among those that can
## start, trying again soon when none could, and stopping once the plane crashed. Also its debug panel buttons:
## one "Start ..." per challenge, only for the host while flying.
## Most tests swap the real challenges for fakes, so what is picked is easy to see.

# Getting References for the helpers
const TestWorld := preload("res://test/helpers/test_world.gd") # current scene with the airport


class FakeChallenge extends Challenge:
	## Stands in for a challenge: can be going cap times at once, and counts how often it was started
	var cap: int = 1 # most at once
	var going: int = 0 # going right now
	var starts: int = 0 # times started

	func can_start() -> bool:
		return going < cap

	func start() -> bool:
		if going >= cap:
			return false
		going += 1
		starts += 1
		return true

	func active_count() -> int:
		return going


# Declaring tracking variables
var _world # fresh airport for each test
var _director # the challenge director
var _takeoff # the takeoff
var _integrity # the integrity
var _host_id: int = 0 # the network handler's host before the test, put back after


func before_test() -> void:
	_world = TestWorld.new()
	_director = _world.airport.get_node("ChallengeDirector")
	_takeoff = _world.airport.get_node("Takeoff")
	_integrity = _world.airport.get_node("Integrity")
	_host_id = HighLevelNetworkHandler.host_id
	await await_idle_frame()


func after_test() -> void:
	HighLevelNetworkHandler.host_id = _host_id
	_world.close()
	await await_idle_frame()


func _fakes(count: int, weights: Array[float] = []) -> Array:
	## This function swaps the director's challenges for fresh fakes
	# count: how many
	# weights: their weights (empty = all 1)
	var fakes = []
	var nodes: Array[Challenge] = []
	for i in count:
		var f = FakeChallenge.new()
		_world.root.add_child(f)
		fakes.append(f)
		nodes.append(f)
	_director.challenges = nodes
	_director.weights = weights
	return fakes


# ---------------- the real wiring ----------------

func test_runs_every_challenge_in_the_airport() -> void:
	var names = _director.challenges.map(func(c): return str(c.name))
	assert_array(names).contains_exactly(["FoodService", "EmergencyDoor", "ElectricalBox", "Turbulence", "PassengerEscort"])
	for c in _director.challenges:
		assert_bool(c.has_method("can_start") and c.has_method("start") and c.has_method("active_count")).is_true()


func test_starts_a_real_challenge_in_flight() -> void:
	_world.airport.get_node("Plane/Passengers").seat_everyone()
	_director._next_in = 0.0
	_takeoff.phase = _takeoff.Phase.FLYING
	await await_millis(100)
	# at least one: turbulence also throws passengers out of their seats, which starts the escort too
	assert_int(_director.active_count()).is_greater_equal(1)


# ---------------- when ----------------

func test_nothing_while_parked() -> void:
	var fakes = _fakes(1)
	_director._next_in = 0.0
	await await_millis(100)
	assert_int(fakes[0].starts).is_equal(0)


func test_first_challenge_after_the_first_delay() -> void:
	var fakes = _fakes(1)
	assert_float(_director._next_in).is_equal(_director.first_delay)
	_director._next_in = 0.05
	_takeoff.phase = _takeoff.Phase.FLYING
	await await_millis(200)
	assert_int(fakes[0].starts).is_equal(1)
	assert_float(_director._next_in).is_greater(1.0) # waiting a whole gap for the next one


func test_nothing_once_the_plane_crashed() -> void:
	var fakes = _fakes(1)
	_integrity.damage(200.0)
	_director._next_in = 0.0
	_takeoff.phase = _takeoff.Phase.FLYING
	await await_millis(100)
	assert_int(fakes[0].starts).is_equal(0)


func test_tries_again_soon_when_nothing_could_start() -> void:
	var fakes = _fakes(1)
	fakes[0].going = 1 # already going, so it can't start again
	_director._next_in = 0.0
	_takeoff.phase = _takeoff.Phase.FLYING
	await await_millis(100)
	assert_float(_director._next_in).is_less_equal(_director.MIN_GAP)


# ---------------- getting harder ----------------

func test_gaps_get_shorter_and_more_go_at_once_as_the_flight_goes_on() -> void:
	var half = _director.ramp_time / 2.0
	assert_float(_director.gap_at(0.0)).is_equal(_director.gap_start)
	assert_float(_director.gap_at(half)).is_equal_approx((_director.gap_start + _director.gap_end) / 2.0, 0.01)
	assert_float(_director.gap_at(_director.ramp_time)).is_equal(_director.gap_end)
	assert_float(_director.gap_at(_director.ramp_time * 3.0)).is_equal(_director.gap_end)

	assert_int(_director.busy_at(0.0)).is_equal(_director.busy_start)
	assert_int(_director.busy_at(_director.ramp_time)).is_equal(_director.busy_end)
	assert_bool(_director.busy_at(half) > _director.busy_start).is_true()


func test_no_more_than_the_crew_can_handle_at_once() -> void:
	var fakes = _fakes(1)
	fakes[0].cap = 10
	_director.busy_start = 2
	_director.time_flying = 0.0
	assert_bool(_director.start_one()).is_true()
	assert_bool(_director.start_one()).is_true()
	assert_bool(_director.start_one()).is_false()
	assert_int(_director.active_count()).is_equal(2)

	# later in the flight more can go at once
	_director.time_flying = _director.ramp_time
	assert_bool(_director.start_one()).is_true()


# ---------------- which ----------------

func test_only_picks_challenges_that_can_start() -> void:
	var fakes = _fakes(2)
	_director.busy_start = 5
	fakes[0].going = 1 # can't start
	for i in 3:
		fakes[1].going = 0
		_director.start_one()
	assert_int(fakes[0].starts).is_equal(0)
	assert_int(fakes[1].starts).is_equal(3)


func test_weight_zero_is_never_picked() -> void:
	var fakes = _fakes(2, [0.0, 1.0])
	_director.busy_start = 50
	for f in fakes:
		f.cap = 50
	for i in 20:
		_director.start_one()
	assert_int(fakes[0].starts).is_equal(0)
	assert_int(fakes[1].starts).is_equal(20)


func test_heavier_weights_are_picked_more() -> void:
	var fakes = _fakes(2, [4.0, 1.0])
	_director.busy_start = 500
	for f in fakes:
		f.cap = 500
	for i in 400:
		_director.start_one()
	# about 320 and 80; far from even
	assert_int(fakes[0].starts).is_greater(fakes[1].starts * 2)


# ---------------- debug panel ----------------

func test_one_debug_start_button_per_challenge() -> void:
	var labels = Array(DebugPanel.action_labels())
	assert_array(labels).contains(["Start Food Service", "Start Emergency Door", "Start Electrical Box",
		"Start Turbulence", "Start Passenger Escort"])
	assert_int(labels.filter(func(l): return l.begins_with("Start ")).size()).is_equal(_director.challenges.size())


func test_debug_start_only_while_flying() -> void:
	var fakes = _fakes(5)
	HighLevelNetworkHandler.host_id = 1 # offline we are peer 1: the host
	assert_bool(DebugPanel.run_action("Start Emergency Door")).is_false()
	_takeoff.phase = _takeoff.Phase.FLYING
	assert_bool(_director._can_debug_start(1)).is_true()
	assert_bool(DebugPanel.run_action("Start Emergency Door")).is_true()
	await await_idle_frame()
	assert_int(fakes[1].starts).is_equal(1)
	assert_int(fakes[0].starts).is_equal(0)


func test_debug_start_ignores_the_busy_limit() -> void:
	var fakes = _fakes(2)
	fakes[0].going = 1 # the crew is already as busy as the director allows at the start
	HighLevelNetworkHandler.host_id = 1
	_takeoff.phase = _takeoff.Phase.FLYING
	assert_bool(DebugPanel.run_action("Start Emergency Door")).is_true()
	await await_idle_frame()
	assert_int(fakes[1].starts).is_equal(1)


func test_debug_start_not_for_a_crashed_plane() -> void:
	_fakes(5)
	HighLevelNetworkHandler.host_id = 1
	_takeoff.phase = _takeoff.Phase.FLYING
	_integrity.damage(200.0)
	assert_bool(DebugPanel.run_action("Start Turbulence")).is_false()


func test_debug_start_from_someone_other_than_the_host_is_ignored() -> void:
	var fakes = _fakes(5)
	HighLevelNetworkHandler.host_id = 2 # someone else is the host
	_takeoff.phase = _takeoff.Phase.FLYING
	assert_bool(DebugPanel.run_action("Start Turbulence")).is_false() # greyed out for us
	_director._request_debug_start.rpc_id(1, 3) # asking anyway
	await await_idle_frame()
	assert_int(fakes[3].starts).is_equal(0)
