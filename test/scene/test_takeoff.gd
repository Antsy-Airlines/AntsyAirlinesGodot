extends GdUnitTestSuite
## The takeoff in the real airport without a network: starting the engines moves players into the cockpit,
## lines the plane up on the runway, slides the airport past, locks the engines and doors, and ends in the flight loop.
## Offline we are the server and peer 1, so pressing E is calling interact(1) on the thing.

# Getting References for the helpers
const TestWorld := preload("res://test/helpers/test_world.gd") # current scene with the airport

# Declaring tracking variables
var _world # fresh airport for each test
var _plane # its plane
var _takeoff # its takeoff
var _phases: Array # every phase the takeoff announced


func before_test() -> void:
	_world = TestWorld.new()
	_plane = _world.airport.get_node("Plane")
	_takeoff = _world.airport.get_node("Takeoff")
	_phases = []
	_takeoff.phase_changed.connect(func(p): _phases.append(p))
	await await_millis(50)


func after_test() -> void:
	_world.close()
	await await_idle_frame()


func _start_engines() -> void:
	## This function pushes the shift handle forward, like a player pressing E on it
	_plane.shift_handle.interact(1)


func _spot(index: int) -> Vector3:
	## This function gives one cockpit standing spot
	# index: 0 for the first player slot
	return _plane.get_node("CockpitSpots").get_child(index).global_position


func _total() -> float:
	## This function gives how long the whole takeoff takes
	return _takeoff.roll_time + _takeoff.climb_time


# ---------------- the path ----------------

func test_path_rolls_lifts_off_and_levels() -> void:
	var start = _takeoff.path_at(0.0)
	assert_vector(start.origin).is_equal(Vector3.ZERO)

	# rolling: on the ground, getting faster
	var lift = _takeoff.path_at(_takeoff.roll_time)
	assert_float(lift.origin.y).is_equal(0.0)
	assert_float(lift.origin.z).is_equal_approx(0.5 * _takeoff.lift_speed * _takeoff.roll_time, 0.01)
	var early = _takeoff.path_at(_takeoff.roll_time / 2.0).origin.z
	assert_float(early).is_less(lift.origin.z / 2.0)

	# climbing: up, nose pointing up
	var mid = _takeoff.path_at(_takeoff.roll_time + _takeoff.climb_time / 2.0)
	assert_float(mid.origin.y).is_greater(0.0)
	assert_float(mid.basis.z.y).is_greater(0.1)

	# levelled off at the top, and staying there
	var top = _takeoff.path_at(_total())
	assert_float(top.origin.y).is_equal_approx(_takeoff.end_height(), 0.01)
	assert_float(top.basis.z.y).is_equal_approx(0.0, 0.001)
	assert_float(_takeoff.end_height()).is_greater(50.0)
	assert_vector(_takeoff.path_at(_total() + 5.0).origin).is_equal_approx(top.origin, Vector3.ONE * 0.01)


# ---------------- starting ----------------

func test_starting_the_engines_starts_the_takeoff() -> void:
	_world.add_player(1, Vector3(-97, 0.45, -18), 90.0)
	_start_engines()

	assert_int(_takeoff.phase).is_equal(_takeoff.Phase.TAKEOFF)
	assert_array(_phases).contains([_takeoff.Phase.TAKEOFF])
	assert_bool(_plane.propellers.is_spinning).is_true()
	assert_vector(_plane.global_position).is_equal_approx(_world.airport.get_node("RunwayStart").global_position, Vector3.ONE * 0.01)


func test_our_player_goes_to_the_cockpit() -> void:
	var me = _world.add_player(1, Vector3(-97, 0.45, -18), 90.0)
	var two = _world.add_player(2, Vector3(-97, 0.45, -20), 90.0)
	_start_engines()

	# only our own player moves (the other computer moves theirs), to our slot, facing the nose
	assert_vector(me.global_position).is_equal_approx(_spot(0), Vector3.ONE * 0.01)
	assert_float(me.global_basis.z.dot(_plane.global_basis.z)).is_greater(0.99)
	assert_vector(two.global_position).is_equal_approx(Vector3(-97, 0.45, -20), Vector3.ONE * 0.01)

	# standing on the cockpit floor, not falling through it
	await await_millis(300)
	assert_float(me.global_position.y).is_equal_approx(_spot(0).y, 0.15)
	assert_float(me.global_position.distance_to(_spot(0))).is_less(0.5)


func test_a_seated_player_gets_up_first() -> void:
	var me = _world.add_player(1, Vector3(-97, 0.45, -18), 90.0)
	var seat = _plane.get_node("Seats/Row3L")
	seat.interact(1)
	assert_object(me.seat).is_same(seat)

	_start_engines()
	assert_object(me.seat).is_null()
	assert_int(seat.occupant).is_equal(0)
	assert_vector(me.global_position).is_equal_approx(_spot(0), Vector3.ONE * 0.01)


func test_a_carried_crate_is_put_down() -> void:
	var me = _world.add_player(1, _world.crate("Crate1").global_position + Vector3(-1, 0.03, 0), 90.0)
	_world.cargo().interact(1)
	assert_int(_world.crate("Crate1").holder_id).is_equal(1)

	_start_engines()
	assert_int(_world.crate("Crate1").holder_id).is_equal(0)
	assert_bool(me.global_position.distance_to(_spot(0)) < 0.1).is_true()


# ---------------- locks ----------------

func test_engines_and_doors_lock_until_landing() -> void:
	var cargo_door = _plane.get_door("CargoDoor")
	_plane.set_door_open("CargoDoor", true)
	var me = _world.add_player(1, Vector3(-97, 0.45, -18), 90.0)
	_start_engines()

	# every door shut, and E does nothing on the doors or the handle
	assert_bool(cargo_door.is_open).is_false()
	for door in _plane.doors_root.get_children():
		assert_bool(door.locked).override_failure_message("%s is not locked" % door.name).is_true()
		assert_str(door.get_prompt(me)).is_empty()
	assert_str(_plane.shift_handle.get_prompt(me)).is_empty()

	# pressing E on the handle again keeps the engines running
	_plane.shift_handle.interact(1)
	assert_bool(_plane.shift_handle.is_open).is_true()
	assert_bool(_plane.propellers.is_spinning).is_true()

	# still locked once flying
	_takeoff.time_in = _total() - 0.01
	await await_millis(100)
	assert_int(_takeoff.phase).is_equal(_takeoff.Phase.FLYING)
	assert_bool(_plane.shift_handle.locked).is_true()


func test_nothing_is_locked_while_parked() -> void:
	var me = _world.add_player(1, Vector3(-97, 0.45, -18), 90.0)
	assert_int(_takeoff.phase).is_equal(_takeoff.Phase.PARKED)
	assert_bool(_plane.shift_handle.locked).is_false()
	assert_str(_plane.shift_handle.get_prompt(me)).is_equal("Press E to start the engines")
	assert_str(_plane.get_door("CargoDoor").get_prompt(me)).is_equal("Press E to raise the cargo ramp") # it starts lowered for loading


# ---------------- rolling and climbing ----------------

func test_the_airport_slides_past_while_the_plane_holds_still() -> void:
	_start_engines()
	var plane_pose = _plane.global_transform
	var ground = _world.airport.get_node("Ground")
	var rest_height = plane_pose.origin.y # plane origin above the ground while on the runway

	_takeoff.time_in = _takeoff.roll_time + 3.0
	await await_millis(50)

	# the plane did not move, the ground below it dropped away
	assert_vector(_plane.global_position).is_equal_approx(plane_pose.origin, Vector3.ONE * 0.001)
	var from = plane_pose.origin + Vector3.DOWN * 4.0 # starting under the belly
	var query = PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 300.0)
	query.collide_with_areas = false
	var hit = _world.airport.get_world_3d().direct_space_state.intersect_ray(query)
	assert_dict(hit).is_not_empty()
	assert_object(hit.collider).is_same(ground)
	assert_float(plane_pose.origin.y - hit.position.y).is_greater(rest_height + 5.0)

	# seen from the ground, the plane is right where its path says
	var seen = _takeoff.airport_move().affine_inverse() * _plane.global_transform
	var want = _world.airport.get_node("RunwayStart").global_transform * _takeoff.path_at(_takeoff.time_in)
	assert_vector(seen.origin).is_equal_approx(want.origin, Vector3.ONE * 0.05)


func test_wheels_go_up_after_liftoff() -> void:
	_start_engines()
	await await_millis(50)
	assert_bool(_plane.landing_gear.is_down).is_true()

	_takeoff.time_in = _takeoff.roll_time + _takeoff.gear_delay + 0.1
	await await_millis(50)
	assert_bool(_plane.landing_gear.is_down).is_false()


func test_loaded_crates_go_along_and_others_stay() -> void:
	# loading Crate1 into the cabin
	var me = _world.add_player(1, _world.crate("Crate1").global_position + Vector3(-1, 0.03, 0), 90.0)
	_world.cargo().interact(1)
	var inside = _plane.get_node("InsideZone")
	_world.place(me, inside.global_position + Vector3(-1.5, 0.05, 0), 90.0)
	_world.cargo().interact(1)
	var loaded = _world.crate("Crate1")
	var left = _world.crate("Crate2")
	assert_bool(loaded.loaded).is_true()
	var in_plane = _plane.global_transform.affine_inverse() * loaded.global_transform
	var left_spot = left.global_position

	_start_engines()
	_takeoff.time_in = _takeoff.roll_time
	await await_millis(50)

	# the loaded crate sits in the same place in the plane, the other one slid away with the airport
	var now = _plane.global_transform.affine_inverse() * loaded.global_transform
	assert_vector(now.origin).is_equal_approx(in_plane.origin, Vector3.ONE * 0.05)
	assert_float(left.global_position.distance_to(left_spot)).is_greater(100.0)


# ---------------- flying ----------------

func test_flying_hides_the_airport_and_starts_the_loop() -> void:
	_start_engines()
	_takeoff.time_in = _total() - 0.01
	await await_millis(100)

	assert_int(_takeoff.phase).is_equal(_takeoff.Phase.FLYING)
	assert_array(_phases).contains([_takeoff.Phase.TAKEOFF, _takeoff.Phase.FLYING])
	for part in _takeoff.airport_parts:
		assert_bool(part.visible).override_failure_message("%s still shows" % part.name).is_false()
	assert_bool(_world.airport.get_node("Sun").visible).is_true()

	# the loop is under the plane and sliding
	var loop = _takeoff.flight_loop
	assert_bool(loop.visible).is_true()
	assert_bool(loop.running).is_true()
	assert_vector(loop.global_position).is_equal_approx(_plane.global_position, Vector3.ONE * 0.01)
	var before = loop.island_spots()
	await await_millis(100)
	assert_float(loop.island_spots()[0]).is_less(before[0])


func test_the_ocean_sits_close_enough_to_see_from_the_emergency_door() -> void:
	# the water is the same drop below the plane as the islands, so looking out the open wing
	# door you see unfogged ocean without aiming steeply down (haze starts at 700 m)
	var loop = _takeoff.flight_loop
	var water = loop.get_node("Water")
	assert_float(water.position.y).is_equal_approx(-loop.drop, 0.01)
	assert_float(loop.drop).is_equal(80.0) # unfogged once you look down about 7 degrees
	# it is an opaque plane, so it cannot draw through the cabin floor
	assert_object(water.material_override).is_not_null()


func test_loop_tiles_pass_once_and_do_not_come_back() -> void:
	var loop = _takeoff.flight_loop
	loop.speed = 20000.0 # fast, so every tile passes behind the plane
	loop.start(_plane.global_transform)
	await await_millis(500)

	# no islands keep coming: every tile went past once and was removed
	assert_array(loop.island_spots()).is_empty()


func test_islands_come_one_at_a_time_through_the_haze() -> void:
	var loop = _takeoff.flight_loop
	var islands = loop.get_children().filter(func(c): return c.name != "Water" and c.name != "ApproachRunway")
	assert_int(islands.size()).is_equal(loop.island_count)
	for island in islands:
		assert_float(absf(island.position.x)).is_equal(loop.island_side) # beside the plane, never in front

	# sliding them past 50 m at a time: never more than one island ahead of or beside the plane closer than the haze's end
	var radius = 290.0 # half an island at 10x scale
	var travelled = 0.0
	while travelled < loop.first_island + loop.island_count * loop.island_gap:
		var showing = 0
		for island in islands:
			var spot = island.position - Vector3(0, 0, travelled)
			if spot.z > -radius and spot.length() - radius < loop.haze_end:
				showing += 1
		assert_int(showing).is_less_equal(1)
		travelled += 50.0


func test_clouds_close_in_and_the_engines_go_quiet() -> void:
	var loop = _takeoff.flight_loop
	var sky = _world.airport.get_node("WorldEnvironment")
	var old_env = sky.environment
	loop.cloud_delay = 0.2
	loop.cloud_fade_time = 0.2
	_start_engines()
	var engine = _plane.propellers.audio_players[0]
	var loud = engine.volume_db
	_takeoff.time_in = _total() - 0.01
	await await_millis(100)

	# only haze toward the horizon at first, with our own copy of the sky so the next game starts clear
	assert_float(loop.cloud_cover()).is_equal(0.0)
	assert_object(sky.environment).is_not_same(old_env)
	assert_int(sky.environment.fog_mode).is_equal(Environment.FOG_MODE_DEPTH)
	assert_float(sky.environment.fog_depth_begin).is_equal(loop.haze_begin)
	assert_float(sky.environment.fog_depth_end).is_equal(loop.haze_end)
	assert_float(old_env.fog_depth_end).is_not_equal(loop.haze_end)
	assert_float(engine.volume_db).is_equal_approx(loud, 0.01)

	# after the delay and the fade: only clouds outside, and the engines barely heard
	await await_millis(600)
	assert_float(loop.cloud_cover()).is_equal(1.0)
	assert_bool(sky.environment.fog_enabled).is_true()
	assert_float(sky.environment.fog_depth_begin).is_equal(0.0)
	assert_float(sky.environment.fog_depth_end).is_equal_approx(loop.cloud_end, 0.0001)
	for player in _plane.propellers.audio_players:
		assert_float(player.volume_db).is_equal_approx(loud + loop.quiet_db, 0.01)
