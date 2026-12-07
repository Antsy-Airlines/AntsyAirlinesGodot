extends GdUnitTestSuite
## Catching up: a player joining mid-flight sees the same scenery and clouds as everyone else, and players in the
## waiting room each get their own spot.

# Getting References for the helpers
const TestWorld := preload("res://test/helpers/test_world.gd") # current scene with the airport
const LobbyScript := preload("res://scripts/levels/lobby.gd") # the waiting room spots

# Declaring tracking variables
var _world # fresh airport for each test


func before_test() -> void:
	_world = TestWorld.new()
	await await_millis(50)


func after_test() -> void:
	_world.close()
	await await_idle_frame()


func test_skipping_ahead_moves_the_clouds_and_islands() -> void:
	var loop = _world.airport.get_node("FlightLoop")
	var before = loop.island_spots()
	loop.skip_ahead(30.0)
	assert_float(loop.time_flying).is_equal(30.0)
	var after = loop.island_spots()
	assert_int(after.size()).is_equal(before.size())
	assert_float(after[0]).is_equal_approx(before[0] - loop.speed * 30.0, 0.01)


func test_skipping_far_ahead_drops_the_islands_already_passed() -> void:
	var loop = _world.airport.get_node("FlightLoop")
	var count = loop.island_spots().size()
	loop.skip_ahead((loop.first_island + loop.haze_end + 1.0) / loop.speed)
	assert_int(loop.island_spots().size()).is_equal(count - 1)


func test_waiting_room_spots_never_overlap() -> void:
	for a in 4:
		for b in range(a + 1, 4):
			var gap = LobbyScript.waiting_spot(a).origin.distance_to(LobbyScript.waiting_spot(b).origin)
			assert_float(gap).is_greater_equal(LobbyScript.WAITING_GAP)
