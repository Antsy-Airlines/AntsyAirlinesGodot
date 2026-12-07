extends GdUnitTestSuite
## Cabin fire in the real airport without a network: the extinguisher at the front, a fire breaking out and
## spreading to the spots next to it, draining Integrity, making a player jump back out of the flames, spraying a spot
## out with the extinguisher, the fire counting as fixed once the last spot is out, and the alert line.

# Getting References for the helpers
const TestWorld := preload("res://test/helpers/test_world.gd") # current scene with the airport

# Declaring tracking variables
var _world # fresh airport for each test
var _plane # its plane
var _fire # the cabin fire
var _ext # the extinguisher
var _integrity # the integrity


func before_test() -> void:
	_world = TestWorld.new()
	_plane = _world.airport.get_node("Plane")
	_fire = _plane.get_node("CabinFire")
	_ext = _plane.get_node("Extinguisher")
	_integrity = _world.airport.get_node("Integrity")
	await await_idle_frame()


func after_test() -> void:
	_world.close()
	await await_idle_frame()


func _beside(i: int, id: int = 1) -> Node3D:
	## This function adds a player standing a metre from a spot (out of its flames)
	var at = _fire.spots[i].position + Vector3(0, 0.05, 1.0)
	return _world.add_player(id, _plane.to_global(at))


func test_nothing_burns_at_the_start() -> void:
	assert_int(_fire.burning_count()).is_equal(0)
	assert_array(_fire.alert()).is_empty()
	assert_bool(_fire.can_start()).is_true()


func test_the_extinguisher_is_at_the_front_of_the_cabin() -> void:
	var spot = _plane.to_local(_ext.global_position)
	assert_float(spot.z).is_greater(6.0)
	assert_float(spot.y).is_less(0.0) # on the floor
	var kit = _plane.to_local(_plane.get_node("Toolkit").global_position)
	assert_float(spot.distance_to(kit)).is_greater(2.0) # not on top of the toolkit


func test_q_takes_the_extinguisher_and_puts_it_back() -> void:
	var me = _world.add_player(1, _ext.global_position + _ext.global_basis.x * 0.6)
	assert_str(_ext.get_prompt(me)).is_equal("Press Q to take the extinguisher")
	_ext.interact(1)
	assert_bool(_ext.holds(1)).is_true()
	await await_idle_frame()
	assert_str(me.held_item).is_equal("extinguisher")
	assert_str(_ext.get_prompt(me)).is_equal("Press Q to put the extinguisher back")
	_ext.interact(1)
	assert_bool(_ext.holds(1)).is_false()
	assert_str(me.held_item).is_equal("")


func test_the_director_starts_one_fire_at_a_time() -> void:
	var director = _world.airport.get_node("ChallengeDirector")
	assert_bool(director.challenges.has(_fire)).is_true()
	assert_bool(_fire.start()).is_true()
	assert_int(_fire.burning_count()).is_equal(1)
	assert_int(_fire.active_count()).is_equal(1)
	assert_bool(_fire.can_start()).is_false()
	assert_bool(_fire.start()).is_false()


func test_spots_have_neighbours_across_the_aisle_and_along_it() -> void:
	assert_array(_fire.neighbours(0)).contains_exactly_in_any_order([2, 1])
	var last = _fire.spots.size() - 1
	assert_array(_fire.neighbours(last)).contains_exactly_in_any_order([last - 2, last - 1])
	assert_int(_fire.neighbours(6).size()).is_equal(3)


func test_the_fire_spreads_to_spots_next_to_it() -> void:
	_fire.spread_every = 0.1
	_fire.spread_chance = 1.0
	_fire.start()
	await await_millis(450)
	assert_int(_fire.burning_count()).is_greater(2)
	# every burning spot touches another one: it grew from one place, it didn't jump
	for i in _fire.spots.size():
		if _fire.burning[i]:
			assert_bool(_fire.neighbours(i).any(func(n): return _fire.burning[n])).is_true()


func test_burning_drains_integrity() -> void:
	_fire.drain_per_spot = 20.0
	_fire.ignite(4)
	await await_millis(300)
	assert_float(_integrity.integrity).is_less(100.0)


func test_walking_into_the_flames_makes_you_jump_back() -> void:
	_fire.ignite(10)
	var at = _fire.spots[10].position + Vector3(0, 0.05, 0.2)
	var me = _world.add_player(1, _plane.to_global(at))
	_fire._flinch_local_player()
	var local_push = _plane.global_basis.inverse() * me.push
	assert_float(local_push.length()).is_greater(2.0)
	assert_float(local_push.z).is_greater(0.0) # away from the flames


func test_spraying_needs_the_extinguisher() -> void:
	_fire.ignite(8)
	var me = _beside(8)
	assert_str(_fire.spots[8].get_prompt(me)).is_equal("")
	_fire.spray(1, 8)
	assert_bool(_fire.sprayers.is_empty()).is_true()


func test_spraying_puts_the_fire_out_and_counts_as_a_fix() -> void:
	var me = _beside(8)
	_ext.interact(1)
	var fixes = []
	_fire.fixed.connect(func(ids, _s): fixes.append(ids))
	_fire.spray_time = 0.3
	_fire.start()
	var i = _fire.burning.find(true)
	_world.place(me, _plane.to_global(_fire.spots[i].position + Vector3(0, 0.05, 1.0)))
	assert_str(_fire.spots[i].get_prompt(me)).is_equal("Hold left click to spray the fire")
	assert_bool(_fire.spots[i].can_interact(me)).is_true()
	_fire.spots[i].interact(1)
	assert_int(_fire.sprayers.get(1, -1)).is_equal(i)
	await await_millis(600)
	assert_int(_fire.burning_count()).is_equal(0)
	assert_array(fixes).is_equal([[1]])
	assert_bool(_fire.sprayers.is_empty()).is_true()


func test_letting_go_stops_the_spray_and_keeps_progress() -> void:
	_beside(8)
	_ext.interact(1)
	_fire.ignite(8)
	_fire.spray(1, 8)
	await await_millis(300)
	_fire.stop_spray(1)
	var left = _fire.heat[8]
	assert_float(left).is_less(_fire.spray_time)
	await await_millis(200)
	assert_float(_fire.heat[8]).is_equal(left)
	assert_bool(_fire.burning[8]).is_true()


func test_the_alert_and_results_know_the_fire() -> void:
	_fire.ignite(3)
	_fire.ignite(5)
	var line = _fire.alert()
	assert_bool(line[0]).is_true()
	assert_str(line[1]).is_equal("FIRE")
	assert_str(line[2]).starts_with("2 spots burning")
	assert_str("\n".join(_world.airport.get_node("AlertHud").alerts())).contains("FIRE")
	assert_bool(_world.airport.get_node("FlightResults").fixables.has(_fire)).is_true()


func test_a_late_joiner_gets_the_fire() -> void:
	var which = []
	var left = []
	for i in _fire.spots.size():
		which.append(i == 7)
		left.append(0.5 if i == 7 else 0.0)
	_fire._apply_state(which, left, {3: 7})
	assert_int(_fire.burning_count()).is_equal(1)
	assert_float(_fire.heat[7]).is_equal(0.5)
	assert_int(_fire.sprayers[3]).is_equal(7)
