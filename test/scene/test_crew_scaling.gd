extends GdUnitTestSuite
## Difficulty scaled to the crew: a small crew gets longer gaps between challenges, never more challenges at once
## than players, a door one player can shut, and gentler landing gusts for a crew of one. Offline counts as a full crew.

# Getting References for the helpers
const TestWorld := preload("res://test/helpers/test_world.gd") # current scene with the airport

# Declaring tracking variables
var _world # fresh airport for each test
var _director # the challenge director
var _door # the emergency door


func before_test() -> void:
	_world = TestWorld.new()
	_director = _world.airport.get_node("ChallengeDirector")
	_door = _world.airport.get_node("Plane/EmergencyDoor")
	await await_idle_frame()


func after_test() -> void:
	Crew.override = 0
	_world.close()
	await await_idle_frame()


func test_offline_counts_as_a_full_crew() -> void:
	assert_int(Crew.size(_director)).is_equal(Crew.FULL)
	assert_int(_door.pushers_needed()).is_equal(2)


func test_a_small_crew_gets_longer_gaps() -> void:
	var full = _director.gap_at(0.0)
	Crew.override = 2
	assert_float(_director.gap_at(0.0)).is_greater(full)
	Crew.override = 1
	assert_float(_director.gap_at(0.0)).is_greater(full * 1.5)


func test_never_more_challenges_at_once_than_players() -> void:
	var late = _director.ramp_time
	assert_int(_director.busy_at(late)).is_equal(_director.busy_end)
	Crew.override = 2
	assert_int(_director.busy_at(late)).is_equal(2)
	Crew.override = 1
	assert_int(_director.busy_at(late)).is_equal(1)


func test_a_crew_of_two_shuts_the_door_alone() -> void:
	Crew.override = 2
	var me = _world.add_player(1, _door.to_global(_door.doorway))
	_door.burst_open()
	assert_str(_door.get_prompt(me)).is_equal("Press E to push the door shut")
	_door.interact(1)
	assert_bool(_door.active).is_false()


func test_a_crew_of_three_still_needs_two_pushers() -> void:
	Crew.override = 3
	_world.add_player(1, _door.to_global(_door.doorway))
	_door.burst_open()
	_door.interact(1)
	assert_bool(_door.active).is_true()


func test_the_alert_matches_the_pushers_needed() -> void:
	var hud = _world.airport.get_node("AlertHud")
	_door.burst_open()
	assert_str("\n".join(hud.alerts())).contains("(0/2)")
	Crew.override = 2
	assert_str("\n".join(hud.alerts())).not_contains("/2)")


func test_a_crew_of_one_gets_gentler_landing_gusts() -> void:
	var landing = _world.airport.get_node("Plane/Landing")
	assert_float(landing.wind_scale()).is_equal(1.0)
	Crew.override = 1
	assert_float(landing.wind_scale()).is_less(1.0)
