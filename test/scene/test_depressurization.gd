extends GdUnitTestSuite
## Depressurization in the real airport without a network: a window blowing on a cabin wall, the masks dropping,
## the air dragging standing players and loose bags toward the hole, draining Integrity and the rating, patching it
## with the left mouse button, and the alert line.

# Getting References for the helpers
const TestWorld := preload("res://test/helpers/test_world.gd") # current scene with the airport

# Declaring tracking variables
var _world # fresh airport for each test
var _plane # its plane
var _breach # the depressurization (the hole)
var _bags # the loose luggage
var _integrity # the integrity
var _rating # the passenger rating


func before_test() -> void:
	_world = TestWorld.new()
	_plane = _world.airport.get_node("Plane")
	_breach = _plane.get_node("Depressurization")
	_bags = _plane.get_node("LooseLuggage")
	_integrity = _world.airport.get_node("Integrity")
	_rating = _world.airport.get_node("PassengerRating")
	await await_idle_frame()


func after_test() -> void:
	_world.close()
	await await_idle_frame()


func _blow(which: int = 0) -> void:
	## This function blows a chosen window (start() picks one at random)
	_breach.start()
	_breach._set_active(true, which)


func _at_hole(id: int = 1) -> Node3D:
	## This function adds a player standing in the aisle level with the hole
	var spot = _breach.global_position + _breach.global_basis.z * 1.2
	spot.y = _plane.to_global(Vector3(0, -0.55, 0)).y
	return _world.add_player(id, spot)


func test_sealed_at_the_start() -> void:
	assert_bool(_breach.active).is_false()
	assert_bool(_breach._hole.visible).is_false()
	assert_array(_breach.alert()).is_empty()
	assert_vector(_breach.pull_at(Vector3(-1.3, -0.5, 0))).is_equal(Vector3.ZERO)


func test_every_window_is_on_a_cabin_wall_facing_the_aisle() -> void:
	for i in _breach.WINDOWS.size():
		_breach._place(i)
		var spot = _plane.to_local(_breach.global_position)
		assert_bool(spot.x > 0.9 or spot.x < -3.5).is_true()
		var to_aisle = _plane.to_global(Vector3(-1.315, spot.y, spot.z)) - _breach.global_position
		assert_float(to_aisle.dot(_breach.global_basis.z)).is_greater(0.0)


func test_the_director_can_blow_a_window_once_at_a_time() -> void:
	var director = _world.airport.get_node("ChallengeDirector")
	assert_bool(director.challenges.has(_breach)).is_true()
	assert_bool(_breach.can_start()).is_true()
	assert_bool(_breach.start()).is_true()
	assert_int(_breach.active_count()).is_equal(1)
	assert_bool(_breach.can_start()).is_false()
	assert_bool(_breach.start()).is_false()


func test_blowing_drops_the_masks_and_rips_bags_out() -> void:
	_blow()
	await await_idle_frame()
	assert_bool(_breach._hole.visible).is_true()
	assert_bool(_breach._masks[0].visible).is_true()
	assert_int(_bags.loose_count()).is_equal(_breach.bags_ripped)
	assert_str(_breach._warning.text).starts_with("DEPRESSURIZATION!")


func test_the_air_drags_standing_players_harder_near_the_hole() -> void:
	_blow(0) # left wall, between rows 1 and 2
	var near = _breach.pull_at(Vector3(-0.5, -0.55, 4.5))
	var far = _breach.pull_at(Vector3(-1.3, -0.55, -10.0))
	assert_float(near.length()).is_greater(far.length())
	assert_float(near.x).is_greater(0.0) # toward the left wall (+x)
	assert_float(far.z).is_greater(0.0) # up the cabin toward the hole


func test_our_player_is_pushed_toward_the_hole() -> void:
	var me = _world.add_player(1, _plane.to_global(Vector3(-1.3, -0.55, 0.0)))
	_blow(0)
	await await_millis(300)
	var local_push = _plane.global_basis.inverse() * me.push
	assert_float(local_push.length()).is_greater(0.5)
	assert_float(local_push.z).is_greater(0.0)


func test_loose_bags_slide_to_the_hole() -> void:
	_bags.sway_accel = 0.0
	_blow(4) # right wall, between rows 1 and 2 (z 4.5)
	var i = _bags.loose.find(true)
	_bags.bags[i].position = Vector3(-1.3, _bags.bags[i].position.y, -8.0)
	_bags._vel[i] = Vector2.ZERO
	await await_millis(1500)
	assert_float(_bags.bags[i].position.z).is_greater(-7.0)


func test_drains_integrity_and_panics_the_passengers() -> void:
	_breach.drain_per_sec = 20.0
	_breach.panic_every = 0.1
	_blow()
	await await_millis(400)
	assert_float(_integrity.integrity).is_less(100.0)
	assert_float(_rating.rating).is_less(5.0)


func test_holding_at_the_hole_patches_it() -> void:
	var me = _at_hole()
	var fixes = []
	_breach.fixed.connect(func(ids, _s): fixes.append(ids))
	_breach.patch_time = 0.3
	_blow()
	assert_bool(_breach.can_interact(me)).is_true()
	assert_str(_breach.get_prompt(me)).is_equal("Hold left click to patch the blown window")
	assert_str(String(_breach.use_action)).is_equal("drag")
	_breach.interact(1)
	await await_millis(600)
	assert_bool(_breach.active).is_false()
	assert_array(fixes).is_equal([[1]])
	assert_bool(_breach._masks[0].visible).is_false()


func test_letting_go_pauses_the_patch_and_keeps_progress() -> void:
	_at_hole()
	_blow()
	_breach.interact(1)
	await await_millis(300)
	_breach.release(1)
	var done = _breach.progress
	assert_float(done).is_greater(0.0)
	await await_millis(200)
	assert_float(_breach.progress).is_equal(done)
	assert_bool(_breach.active).is_true()


func test_the_alert_says_which_wall_and_row() -> void:
	_blow(5) # right wall, z 1.8: nearest row 2 (z 3.155)... or row 3 (z 0.495)
	var line = _breach.alert()
	assert_bool(line[0]).is_true()
	assert_str(line[1]).is_equal("DEPRESSURIZATION")
	assert_str(line[2]).starts_with("Right wall, row ")
	var hud = _world.airport.get_node("AlertHud")
	assert_str("\n".join(hud.alerts())).contains("DEPRESSURIZATION")


func test_the_flight_results_count_the_patch() -> void:
	var results = _world.airport.get_node("FlightResults")
	assert_bool(results.fixables.has(_breach)).is_true()


func test_a_late_joiner_gets_the_hole() -> void:
	_breach._apply_state(true, 6, 1.5, 3)
	assert_bool(_breach.active).is_true()
	assert_int(_breach.window).is_equal(6)
	assert_float(_breach.progress).is_equal(1.5)
	assert_int(_breach.patcher_id).is_equal(3)
	assert_float(_plane.to_local(_breach.global_position).z).is_equal_approx(-6.0, 0.01)
