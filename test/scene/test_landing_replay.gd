extends GdUnitTestSuite
## The landing replay: this computer records the final approach (offset, gear, how it ended), the landing
## cinematic flies the display plane along that line, and the results screen's Watch Replay plays it again.

# Getting References for the helpers
const TestWorld := preload("res://test/helpers/test_world.gd") # current scene with the airport
const RuntimeScript := preload("res://scripts/cutscenes/cutscene_runtime.gd")

# Declaring tracking variables
var _world # fresh airport for each test
var _landing # the landing
var _runtime: RuntimeScript # the cutscene runtime
var _recorder # its landing recorder


func before_test() -> void:
	_world = TestWorld.new()
	_landing = _world.airport.get_node("Plane/Landing")
	_runtime = load("res://scenes/cutscenes/cutscene_runtime.tscn").instantiate() as RuntimeScript
	_runtime.play_loading_intro = false
	_runtime.allow_headless_playback = true
	_world.airport.add_child(_runtime)
	_recorder = _runtime.landing_recorder
	await await_idle_frame()


func after_test() -> void:
	_world.close()
	await await_idle_frame()


func _fly_approach(seconds: float, start: float, end: float) -> void:
	## This function flies an approach that drifts from start to end metres off the centreline, then touches down
	_world.airport.get_node("Plane").landing_gear._apply_state(true)
	_landing.wind_max = 0.0
	_landing.steer_rate = 0.0
	_landing.begin_approach()
	# The test supplies each offset. Pause flight simulation so weather cannot move it.
	_landing.set_process(false)
	_landing.offset = start
	var ms := int(seconds * 1000.0)
	var steps := 8
	for i in range(steps):
		await await_millis(ms / steps)
		_landing.offset = lerpf(start, end, float(i + 1) / steps)
	_landing.touch_down()


func test_records_the_approach() -> void:
	assert_object(_recorder).is_not_null()
	await _fly_approach(1.0, 6.0, 1.0)
	assert_bool(_recorder.has_replay()).is_true()
	assert_str(_recorder.result).is_equal("landed")
	assert_int(_recorder.samples.size()).is_greater(4)
	assert_float(_recorder.offset_at(0.0)).is_equal_approx(6.0, 0.8)
	assert_float(_recorder.offset_at(0.0)).is_equal(float(_recorder.samples[0]["offset"]))
	assert_float(_recorder.touchdown_offset()).is_equal_approx(1.0, 0.01)
	assert_bool(_recorder.gear_at(1.0)).is_true()


func test_a_go_around_starts_a_new_recording() -> void:
	await _fly_approach(0.4, 30.0, 30.0) # far off: goes around
	assert_str(_recorder.result).is_equal("")
	assert_int(_recorder.attempts).is_equal(2)
	assert_bool(_runtime.can_replay_landing()).is_false()


func test_the_cinematic_follows_the_recorded_line() -> void:
	await _fly_approach(1.0, 6.0, 1.0)
	# the end of the cinematic is the touchdown, the start is part way down the recording
	var end_offset := _runtime.replay_offset(1.0)
	var start_offset := _runtime.replay_offset(0.0)
	assert_float(end_offset).is_equal_approx(1.0, 0.01)
	assert_float(start_offset).is_between(1.0, 6.0)
	assert_bool(_runtime.can_replay_landing()).is_true()


func test_captions_say_where_the_plane_was() -> void:
	assert_str(RuntimeScript.landing_caption(0.2, -2.0, true, "landed", true)).contains("2 m LEFT")
	assert_str(RuntimeScript.landing_caption(0.2, 4.2, true, "landed", true)).contains("4 m RIGHT")
	assert_str(RuntimeScript.landing_caption(0.2, -3.0, false, "landed", true)).contains("GEAR UP")
	assert_str(RuntimeScript.landing_caption(0.7, -1.5, true, "landed", true)).contains("1.5 m OFF CENTRE")
	assert_str(RuntimeScript.landing_caption(0.7, 0.0, false, "belly", true)).is_equal("BELLY LANDING!")
	assert_str(RuntimeScript.landing_caption(0.2, 0.0, true, "landed", false)).is_equal("FINAL APPROACH  |  DESCENDING")


func test_watch_replay_plays_and_brings_the_results_back() -> void:
	_world.add_player(1, Vector3(0, 1, 0))
	await _fly_approach(1.0, 6.0, 1.0)
	var screen = _world.airport.get_node("FlightResults/ResultsScreen")
	screen.visible = true
	screen.watch_replay()
	await await_millis(300)
	assert_bool(screen.visible).is_false()
	assert_bool(_runtime.director.playing).is_true()
	assert_bool(_runtime.landing_cinematic_active()).is_true()
	assert_bool(_world.airport.get_node("Plane").visible).is_false() # the display plane stands in
	await await_millis(13500)
	assert_bool(_runtime.director.playing).is_false()
	assert_bool(screen.visible).is_true()
	assert_bool(_world.airport.get_node("Plane").visible).is_true()
