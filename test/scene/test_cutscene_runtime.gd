extends GdUnitTestSuite
## The local cutscene runtime in the real airport: locking our player must also hide the E hint, since the
## Interactor stops updating while locked and would leave the last hint (like "Press E to start the engines") on screen.

# Getting References for the helpers
const TestWorld := preload("res://test/helpers/test_world.gd") # current scene with the airport
const RUNTIME_SCENE := preload("res://scenes/cutscenes/cutscene_runtime.tscn") # the cutscene runtime

# Declaring tracking variables
var _world # fresh airport for each test


func before_test() -> void:
	_world = TestWorld.new()
	await await_millis(50)


func after_test() -> void:
	_world.close()
	await await_idle_frame()


func _stand_at_the_handle() -> CharacterBody3D:
	## This function adds our player right by the shift handle (where the engine hint shows), and once they have
	## settled turns them to look at it (E uses what we look at, and the pilot seats are right beside it)
	var shift_handle = _world.airport.get_node("Plane").shift_handle
	var handle: Vector3 = shift_handle.door.to_global(shift_handle._reach_point)
	var me = _world.add_player(1, handle)
	await await_millis(100)
	var level = Vector3(handle.x, me.global_position.y, handle.z)
	if level.distance_to(me.global_position) > 0.05:
		me.look_at(level, Vector3.UP, true) # the rig faces +Z
	return me


func test_locking_the_player_hides_the_engine_hint() -> void:
	# standing at the shift handle, the hint is there
	var me = await _stand_at_the_handle()
	var interactor = me.get_node("Interactor")
	await await_millis(100)
	assert_str(interactor.prompt).is_equal("Press E to start the engines")

	# the runtime frees itself on a machine without a screen, so locking right away, in the same frame
	var runtime = RUNTIME_SCENE.instantiate()
	_world.airport.add_child(runtime)
	var hints = []
	interactor.prompt_changed.connect(func(text): hints.append(text))
	runtime._lock_local_player()

	assert_str(interactor.prompt).is_empty()
	assert_array(hints).is_equal([""])
	assert_bool(interactor.is_processing()).is_false()
	runtime._unlock_local_player()


func test_the_hint_comes_back_after_the_cutscene() -> void:
	var me = await _stand_at_the_handle()
	var interactor = me.get_node("Interactor")
	await await_millis(100)
	var runtime = RUNTIME_SCENE.instantiate()
	_world.airport.add_child(runtime)
	runtime._lock_local_player()
	runtime._unlock_local_player()
	await await_millis(100)
	assert_str(interactor.prompt).is_equal("Press E to start the engines")
