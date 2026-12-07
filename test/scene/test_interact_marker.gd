extends GdUnitTestSuite
## The marker over what E would use, in the real airport without a network: it floats over the target our player
## looks at, hides when nothing is in reach, while E is unusable (clear_prompt: cutscenes, death) and for a crate in
## our own hands, and steps aside when the amber loading marker already points at the same thing.
## Also the shared WorldMarker: the arrow under optional text.

# Getting References for the helpers
const TestWorld := preload("res://test/helpers/test_world.gd") # current scene with the airport

# Declaring Default/Const variables
const AT_KIT := Vector3(0.0, -0.55, 7.2) # plane space: standing by the toolkit

# Declaring tracking variables
var _world # fresh airport for each test
var _plane # its plane
var _cargo # the cargo manager
var _kit # the toolkit


func before_test() -> void:
	_world = TestWorld.new()
	_plane = _world.airport.get_node("Plane")
	_cargo = _world.cargo()
	_kit = _plane.get_node("Toolkit")
	await await_idle_frame()


func after_test() -> void:
	_world.close()
	await await_idle_frame()


func _by_kit() -> CharacterBody3D:
	## This function adds our player beside the toolkit, looking at it
	var me = _world.add_player(1, _plane.to_global(AT_KIT))
	_face(me, _kit.global_position)
	return me


func _face(me: Node3D, spot: Vector3) -> void:
	## This function turns a player to look at a spot, level (the rig faces +Z)
	# me: the player
	# spot: what to look at (global)
	me.look_at(Vector3(spot.x, me.global_position.y, spot.z), Vector3.UP, true)


func test_the_marker_floats_over_what_e_would_use() -> void:
	var me = _by_kit()
	await await_millis(100)
	var hands: Interactor = me.get_node("Interactor")
	assert_object(hands.target).is_same(_kit)
	assert_bool(hands.marker.visible).is_true()
	assert_float(hands.marker.global_position.distance_to(_kit.get_marker_position(me))).is_less(0.01)
	assert_str(hands.marker.text).is_equal(WorldMarker.ARROW)


func test_the_marker_is_yellow_and_hidden_by_walls() -> void:
	var me = _by_kit()
	await await_millis(100)
	var marker: WorldMarker = me.get_node("Interactor").marker
	assert_int(marker.kind).is_equal(WorldLabel.Kind.WARNING)
	assert_bool(marker.see_through).is_false()
	assert_bool(marker.no_depth_test).is_false()


func test_the_marker_hides_with_nothing_in_reach() -> void:
	var me = _by_kit()
	await await_millis(100)
	var hands: Interactor = me.get_node("Interactor")
	assert_bool(hands.marker.visible).is_true()

	me.global_position += Vector3.UP * 50.0 # high in the air: nothing in reach
	await await_millis(50)
	assert_object(hands.target).is_null()
	assert_bool(hands.marker.visible).is_false()


func test_clearing_the_prompt_hides_the_marker() -> void:
	var me = _by_kit()
	await await_millis(100)
	var hands: Interactor = me.get_node("Interactor")
	hands.set_process(false) # like PlayerLock: stops looking, then clears
	hands.clear_prompt()
	assert_bool(hands.marker.visible).is_false()
	assert_str(hands.prompt).is_equal("")


func test_no_marker_for_a_crate_in_our_hands() -> void:
	var crate = _world.crate("Crate1")
	var me = _world.add_player(1, crate.global_position + Vector3(-1.0, 0.03, 0), 90.0)
	await await_millis(100)
	assert_bool(_cargo.get_marker_position(me).is_finite()).is_true()

	_cargo.interact(1)
	assert_bool(_cargo.get_marker_position(me).is_finite()).is_false()


func test_the_marker_steps_aside_for_another_marker_on_the_same_thing() -> void:
	var me = _by_kit()
	await await_millis(100)
	var hands: Interactor = me.get_node("Interactor")
	assert_bool(hands.marker.visible).is_true()

	# a task marker pointing at the toolkit from higher up, like the loading marker does over a crate
	var task := WorldMarker.new()
	_world.airport.add_child(task)
	task.point_at(_kit.get_marker_position(me) + Vector3.UP, "TOOLKIT")
	await await_millis(50)
	assert_bool(hands.marker.visible).is_false()

	task.hide_marker()
	await await_millis(50)
	assert_bool(hands.marker.visible).is_true()


func test_a_world_marker_puts_its_text_over_the_arrow() -> void:
	var marker := WorldMarker.new()
	_world.airport.add_child(marker)
	marker.point_at(Vector3(1, 2, 3), "CRATE\n4 m")
	assert_bool(marker.visible).is_true()
	assert_str(marker.text).is_equal("CRATE\n4 m\n" + WorldMarker.ARROW)
	assert_bool(marker.global_position.is_equal_approx(Vector3(1, 2, 3))).is_true()
	marker.hide_marker()
	assert_bool(marker.visible).is_false()


func test_a_world_marker_bobs_over_its_spot_without_moving_the_spot() -> void:
	# the bob is a sine between the spot and BOB_HEIGHT above it
	for i in 40:
		var up := WorldMarker.bob_offset(i * 0.05)
		assert_float(up).is_between(0.0, WorldMarker.BOB_HEIGHT)
	assert_float(WorldMarker.bob_offset(0.0)).is_equal_approx(WorldMarker.BOB_HEIGHT * 0.5, 0.001)

	var marker := WorldMarker.new()
	_world.airport.add_child(marker)
	marker.point_at(Vector3(1, 2, 3))
	var seen := {}
	for i in 6:
		await await_millis(70)
		seen[snappedf(marker.offset.y, 0.5)] = true
	assert_int(seen.size()).is_greater(1) # it moved
	assert_bool(marker.global_position.is_equal_approx(Vector3(1, 2, 3))).is_true() # the spot did not
	marker.queue_free()
