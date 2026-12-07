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
