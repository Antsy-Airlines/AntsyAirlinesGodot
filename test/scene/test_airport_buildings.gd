extends GdUnitTestSuite
## The rebuilt terminal: its floor carries the spawn area, its glass front is solid, and the sliding door's
## opening is left free for the door.

# Getting References for the helpers
const TestWorld := preload("res://test/helpers/test_world.gd") # current scene with the airport
const Terminal := preload("res://scripts/airport/terminal_building.gd") # the terminal's layout constants

# Declaring tracking variables
var _world # one airport for the whole suite


func before() -> void:
	_world = TestWorld.new()
	await await_millis(50)


func after() -> void:
	_world.close()
	await await_idle_frame()


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	## This function finds the first solid thing between two points
	var query = PhysicsRayQueryParameters3D.create(from, to)
	return _world.airport.get_world_3d().direct_space_state.intersect_ray(query)


func _terminal() -> Node3D:
	return _world.airport.get_node("Buildings/Terminal")


func test_the_old_kit_buildings_are_gone() -> void:
	var buildings = _world.airport.get_node("Buildings")
	for old in ["Terminal1", "Terminal2", "ControlTower"]:
		assert_object(buildings.get_node_or_null(old)).override_failure_message("%s is still there" % old).is_null()


func test_hall_floor_is_at_spawn_height() -> void:
	for spot in [Vector3(-91, 3, -30), Vector3(-88, 3, -58), Vector3(-86, 3, 0), Vector3(-95, 3, 30)]:
		var hit = _ray(spot, spot + Vector3.DOWN * 5.0)
		assert_dict(hit).is_not_empty()
		assert_float(hit.position.y).is_equal_approx(Terminal.FLOOR_Y, 0.01)


func test_glass_front_is_solid() -> void:
	var z = -46.0
	var hit = _ray(Vector3(Terminal.HALL_EAST - 3.0, 1.5, z), Vector3(Terminal.HALL_EAST + 3.0, 1.5, z))
	assert_dict(hit).is_not_empty()
	assert_float(hit.position.x).is_equal_approx(Terminal.HALL_EAST - 0.15, 0.05)


func test_the_doorway_is_left_for_the_sliding_door() -> void:
	# through the middle of the door: only the sliding door's own panels may be in the way
	var hit = _ray(Vector3(Terminal.HALL_EAST - 3.0, 1.5, Terminal.DOOR_Z), Vector3(Terminal.HALL_EAST + 3.0, 1.5, Terminal.DOOR_Z))
	if not hit.is_empty():
		assert_str(str(_world.airport.get_path_to(hit.collider))).contains("SlidingDoor")


func test_roof_rises_over_the_middle_of_the_hall() -> void:
	assert_float(Terminal.roof_y(-92.0)).is_greater(Terminal.roof_y(Terminal.HALL_EAST))
	assert_float(Terminal.roof_y(Terminal.HALL_EAST)).is_greater(Terminal.DOOR_TOP + 4.0)


func test_tower_and_concourse_are_built() -> void:
	assert_object(_terminal().get_node_or_null("TowerShaft")).is_not_null()
	assert_object(_terminal().get_node_or_null("ConcourseFloor")).is_not_null()


func test_rebuilding_does_not_pile_up_copies() -> void:
	var before_count = _terminal().get_child_count()
	_terminal().rebuild()
	assert_int(_terminal().get_child_count()).is_equal(before_count)


func _walk_route() -> Array:
	## This function gives points every half metre along the walk from the hall, through the pier, to the plane door
	const Bridge := preload("res://scripts/airport/jet_bridge.gd")
	var points = []
	var x = Bridge.PIER_START - 2.0
	while x < Bridge.ROTUNDA.x:
		points.append(Vector3(x, 0, Bridge.PIER_Z))
		x += 0.5
	var z = Bridge.PIER_Z
	while z > Bridge.DOOR_FACE_Z + 0.4:
		points.append(Vector3(Bridge.ROTUNDA.x, 0, z))
		z -= 0.5
	return points


func test_the_pier_and_bridge_can_be_walked_to_the_plane_door() -> void:
	var body = CapsuleShape3D.new()
	body.radius = 0.3
	body.height = 1.9
	var last_y = Terminal.FLOOR_Y
	for p in _walk_route():
		var hit = _ray(p + Vector3.UP * 6.0, p + Vector3.DOWN)
		assert_dict(hit).override_failure_message("no floor at %s" % p).is_not_empty()
		var y = hit.position.y
		assert_float(absf(y - last_y)).override_failure_message("step of %.2f at %s" % [y - last_y, p]).is_less(0.2)
		last_y = y
		# room for a player standing there
		var query = PhysicsShapeQueryParameters3D.new()
		query.shape = body
		query.transform = Transform3D(Basis(), Vector3(p.x, y + 1.05, p.z))
		var in_the_way = _world.airport.get_world_3d().direct_space_state.intersect_shape(query)
		assert_array(in_the_way.map(func(h): return str(h.collider.name))).override_failure_message("blocked at %s" % p).is_empty()
	# and it ends at the door sill height
	assert_float(last_y).is_equal_approx(2.82, 0.05)


func test_the_pier_has_walls() -> void:
	# across the pier where it is high up: glass on both sides
	var x = -45.0
	var hit = _ray(Vector3(x, 4.0, -15.0), Vector3(x, 4.0, -25.0))
	assert_dict(hit).is_not_empty()
	assert_float(hit.position.z).is_greater(-17.5)


func test_the_plane_lines_up_on_the_runway_centreline_inside_the_threshold() -> void:
	const Runway := preload("res://scripts/airport/runway.gd")
	var start = _world.airport.get_node("RunwayStart").global_transform
	assert_float(start.origin.x).is_equal_approx(Runway.CENTER_X, 0.01)
	assert_float(start.origin.z).is_less(Runway.SOUTH_END - Runway.THRESHOLD_IN)
	# the takeoff rolls along the start's +z, which must point down the runway (towards the far end)
	var roll = start.basis.z
	assert_float(roll.z).is_less(-0.99)
	# the whole takeoff roll stays on the paved runway
	var takeoff = _world.airport.get_node("Takeoff")
	var liftoff = start * takeoff.path_at(takeoff.roll_time)
	assert_float(liftoff.origin.z).is_greater(Runway.NORTH_END + Runway.THRESHOLD_IN)


func test_the_old_kit_runways_are_gone() -> void:
	var runways = _world.airport.get_node("Runways")
	assert_int(runways.get_child_count()).is_equal(1)
	assert_object(runways.get_node_or_null("Airfield/RunwayPaint")).is_not_null()


func test_giant_props_stay_off_the_paved_areas() -> void:
	const Runway := preload("res://scripts/airport/runway.gd")
	var props = _world.airport.get_node("Buildings/AntScaleProps")
	var shapes = props.find_children("*", "CollisionShape3D", true, false)
	assert_int(shapes.size()).is_greater(0)
	for s in shapes:
		var p = s.global_position
		var on_apron = p.x > -70.0 and p.x < 130.0 and absf(p.z) < 160.0
		var on_runway = absf(p.x - Runway.CENTER_X) < Runway.WIDTH / 2.0 + 15.0
		var on_taxiway = absf(p.x - Runway.TAXI_X) < Runway.TAXI_WIDTH / 2.0 + 5.0 and p.z < Runway.TAXI_SOUTH and p.z > Runway.TAXI_NORTH
		assert_bool(on_apron or on_runway or on_taxiway).override_failure_message("prop collision at %s" % p).is_false()


func test_props_are_at_ant_scale() -> void:
	# a soda can is 12.2 cm tall: about 49 m to a 2 m ant
	var props = _world.airport.get_node("Buildings/AntScaleProps")
	assert_float(props.real(0.122)).is_equal_approx(48.8, 0.1)
