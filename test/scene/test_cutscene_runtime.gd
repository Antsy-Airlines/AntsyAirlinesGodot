extends GdUnitTestSuite
## The local cutscene runtime in the real airport: the crash flies nose first and says why, the death shot says what
## killed us, and locking our player (the director does it) must also hide the E hint, since the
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
	runtime.director._lock_player()

	assert_str(interactor.prompt).is_empty()
	assert_array(hints).is_equal([""])
	assert_bool(interactor.is_processing()).is_false()
	runtime.director._unlock_player()


func test_the_hint_comes_back_after_the_cutscene() -> void:
	var me = await _stand_at_the_handle()
	var interactor = me.get_node("Interactor")
	await await_millis(100)
	var runtime = RUNTIME_SCENE.instantiate()
	_world.airport.add_child(runtime)
	runtime.director._lock_player()
	runtime.director._unlock_player()
	await await_millis(100)
	assert_str(interactor.prompt).is_equal("Press E to start the engines")


func test_the_crash_flies_nose_first() -> void:
	# the stand-in's nose is +Z (the landing rolls that way too): the crash must travel along +Z, tail behind
	var runtime = RUNTIME_SCENE.instantiate()
	_world.airport.add_child(runtime) # frees itself at the end of the frame on a headless machine
	assert_bool(runtime._make_stage("TestCrashStage")).is_true()
	runtime._crash_frame(0.0)
	var start: Vector3 = runtime._stage_plane.position
	runtime._crash_frame(0.6)
	var later: Vector3 = runtime._stage_plane.position
	assert_float(later.z).is_greater(start.z + 50.0)
	runtime._clear_stage()


func test_the_crash_caption_says_why() -> void:
	var fell_apart := CutsceneRuntime.crash_caption(0.1, GameLoopManager.EndReason.INTEGRITY_FAILED)
	var crew_gone := CutsceneRuntime.crash_caption(0.95, GameLoopManager.EndReason.CREW_DEAD)
	assert_str(fell_apart).is_equal("MAYDAY  |  THE PLANE FELL APART")
	assert_str(crew_gone).is_equal("GAME OVER  |  NOBODY WAS LEFT TO FLY IT")


func test_the_death_shot_says_what_killed_us_and_can_be_skipped() -> void:
	var runtime = RUNTIME_SCENE.instantiate()
	_world.airport.add_child(runtime)
	var plane: Node3D = _world.airport.get_node("Plane")

	var fall: Cutscene = runtime.death_cutscene(Life.Cause.FALL, plane.global_position + Vector3(0, -33, 0))
	var prop: Cutscene = runtime.death_cutscene(Life.Cause.PROPELLER, plane.global_position + Vector3(5, 0, 2))
	assert_int(fall.skip).is_equal(Cutscene.Skip.LOCAL)
	assert_int(prop.skip).is_equal(Cutscene.Skip.LOCAL)
	assert_str(fall.shots[0]["title"]).is_equal("YOU FELL OUT OF THE PLANE")
	assert_str(prop.shots[0]["title"]).is_equal("CAUGHT IN A PROPELLER")
	# straight under the plane still gives a usable camera (never looking straight up)
	var view: Transform3D = fall.shots[0]["from"]
	assert_bool(view.basis.is_finite()).is_true()
	assert_float(absf(view.basis.z.normalized().dot(Vector3.UP))).is_less(0.99)


func test_the_crash_comes_in_at_flight_speed_and_drops_from_the_first_frame() -> void:
	var takeoff: Takeoff = _world.airport.get_node("Takeoff")
	var step := 0.01 # progress
	var seconds := step * CutsceneRuntime.CRASH_SECONDS # seconds that step takes
	var start := CutsceneRuntime.crash_distance(0.0, takeoff.flight_speed) # metres
	var speed := (CutsceneRuntime.crash_distance(step, takeoff.flight_speed) - start) / seconds # m/s
	assert_float(speed).is_equal_approx(takeoff.flight_speed, takeoff.flight_speed * 0.05)
	assert_float(CutsceneRuntime.crash_distance(1.0, takeoff.flight_speed)).is_equal_approx(CutsceneRuntime.CRASH_TRAVEL, 0.001)
	assert_float(CutsceneRuntime.crash_height(step)).is_less(CutsceneRuntime.crash_height(0.0) - 0.1)
