extends GdUnitTestSuite
## Loose luggage in the real airport without a network: rough air bursting the bins open, bags sliding but staying
## in the aisle, sliding much harder in rough air, shoving a player they hit, annoying the passengers, being stowed
## with E, the alert line, and a late joiner getting the bags.

# Getting References for the helpers
const TestWorld := preload("res://test/helpers/test_world.gd") # current scene with the airport

# Declaring tracking variables
var _world # fresh airport for each test
var _plane # its plane
var _bags # the loose luggage
var _rough # the turbulence
var _rating # the passenger rating


func before_test() -> void:
	_world = TestWorld.new()
	_plane = _world.airport.get_node("Plane")
	_bags = _plane.get_node("LooseLuggage")
	_rough = _plane.get_node("Turbulence")
	_rating = _world.airport.get_node("PassengerRating")
	await await_idle_frame()


func after_test() -> void:
	_world.close()
	await await_idle_frame()


func _spot(i: int) -> Vector3:
	## This function gives where a bag is, in the plane's space
	return _plane.to_local(_bags.bags[i].global_position)


func _first_loose() -> int:
	## This function finds the first loose bag
	return _bags.loose.find(true)


func test_every_bag_starts_stowed_and_hidden() -> void:
	assert_int(_bags.bags.size()).is_equal(_bags.bag_count)
	assert_int(_bags.loose_count()).is_equal(0)
	for bag in _bags.bags:
		assert_bool(bag.visible).is_false()
	assert_array(_bags.alert()).is_empty()


func test_rough_air_spills_bags_into_the_aisle() -> void:
	_rough.start()
	assert_int(_bags.loose_count()).is_equal(_rough.knock_count() + _rough.bags_extra)
	var i = _first_loose()
	assert_bool(_bags.bags[i].visible).is_true()
	var at = _spot(i)
	assert_float(at.y).is_less(0.0) # down on the cabin floor
	assert_float(at.x).is_between(_bags.AISLE_MIN.x, _bags.AISLE_MAX.x)
	assert_int(_bags.active_count()).is_equal(1)


func test_the_director_only_counts_the_bags() -> void:
	var director = _world.airport.get_node("ChallengeDirector")
	assert_bool(director.challenges.has(_bags)).is_true()
	assert_bool(_bags.can_start()).is_false()
	assert_bool(_bags.start()).is_false()


func test_never_spills_more_bags_than_the_bins_hold() -> void:
	assert_int(_bags.spill(100)).is_equal(_bags.bag_count)
	assert_int(_bags.spill(1)).is_equal(0)


func test_bags_slide_hard_in_rough_air_but_stay_in_the_aisle() -> void:
	_bags.kick_every = Vector2(0.05, 0.1)
	_rough.start()
	_bags.spill(_bags.bag_count)
	var start = []
	for i in _bags.bag_count:
		start.append(_spot(i))
	await await_millis(1500)
	var moved = 0.0
	for i in _bags.bag_count:
		var at = _spot(i)
		moved = maxf(moved, at.distance_to(start[i]))
		assert_float(at.x).is_between(_bags.AISLE_MIN.x - 0.01, _bags.AISLE_MAX.x + 0.01)
		assert_float(at.z).is_between(_bags.AISLE_MIN.y - 0.01, _bags.AISLE_MAX.y + 0.01)
	assert_float(moved).is_greater(0.5)


func test_bags_barely_drift_in_calm_air() -> void:
	_bags.spill(1)
	var i = _first_loose()
	_bags._vel[i] = Vector2.ZERO
	var start = _spot(i)
	await await_millis(600)
	assert_float(_spot(i).distance_to(start)).is_less(0.3)


func test_a_fast_bag_shoves_the_player_it_hits() -> void:
	_bags.spill(1)
	var i = _first_loose()
	var at = _spot(i)
	var me = _world.add_player(1, _plane.to_global(Vector3(at.x, -0.55, at.z)))
	_bags._vel[i] = Vector2(0, 3.0)
	_bags._shove_local_player()
	assert_float(me.push.length()).is_greater(1.0)


func test_a_slow_bag_doesnt_shove_anyone() -> void:
	_bags.spill(1)
	var i = _first_loose()
	var at = _spot(i)
	var me = _world.add_player(1, _plane.to_global(Vector3(at.x, -0.55, at.z)))
	_bags._vel[i] = Vector2(0, 0.3)
	_bags._shove_local_player()
	assert_float(me.push.length()).is_equal(0.0)


func test_loose_bags_annoy_the_passengers() -> void:
	_bags.annoy_every = 0.1
	_bags.spill(3)
	await await_millis(400)
	assert_float(_rating.rating).is_less(5.0)


func test_e_stows_a_loose_bag() -> void:
	_bags.spill(1)
	var i = _first_loose()
	var at = _spot(i)
	var me = _world.add_player(1, _plane.to_global(Vector3(at.x, -0.55, at.z + 0.6)))
	var bag = _bags.bags[i]
	assert_str(bag.get_prompt(me)).is_equal("Press E to stow the bag")
	assert_bool(bag.can_interact(me)).is_true()
	bag.interact(1)
	assert_bool(_bags.loose[i]).is_false()
	assert_bool(bag.visible).is_false()
	assert_str(bag.get_prompt(me)).is_equal("")
	assert_int(_bags.active_count()).is_equal(0)


func test_the_alert_list_shows_loose_bags() -> void:
	_bags.spill(2)
	var line = _bags.alert()
	assert_bool(line[0]).is_false() # a passenger problem, not a crash threat
	assert_str(line[1]).is_equal("LOOSE LUGGAGE")
	assert_str(line[2]).contains("2 bags")
	var hud = _world.airport.get_node("AlertHud")
	assert_bool(hud.hazards.has(_bags)).is_true()
	var text = "\n".join(hud.alerts())
	assert_str(text).contains("LOOSE LUGGAGE")


func test_a_late_joiner_gets_the_bags() -> void:
	var which = [false, true, false, false, false, false]
	var data = PackedFloat32Array()
	for i in _bags.bag_count:
		data.append_array([-1.0, float(i), 0.5, 0.0, 0.0])
	_bags._apply_state(which, data)
	assert_int(_bags.loose_count()).is_equal(1)
	assert_bool(_bags.bags[1].visible).is_true()
	assert_float(_bags.bags[1].position.z).is_equal_approx(1.0, 0.001)
