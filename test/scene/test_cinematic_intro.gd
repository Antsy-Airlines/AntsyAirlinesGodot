extends GdUnitTestSuite
## The opening cinematic: a title card with the flight and crew, a sweep around the plane, the two "what to do"
## shots, letterbox bars, and holding SPACE to skip. All of it is local to each computer.

# Getting References for the helpers
const TestWorld := preload("res://test/helpers/test_world.gd") # current scene with the airport

const RuntimeScript := preload("res://scripts/cutscenes/cutscene_runtime.gd")

# Declaring tracking variables
var _world # fresh airport for each test
var _runtime: RuntimeScript # the cutscene runtime
var _director: CutsceneDirector # its director


func before_test() -> void:
	_world = TestWorld.new()
	# the lobby adds the runtime to the airport in the game
	_runtime = load("res://scenes/cutscenes/cutscene_runtime.tscn").instantiate() as RuntimeScript
	_runtime.play_loading_intro = false # the tests start the intro themselves
	_runtime.allow_headless_playback = true
	_world.airport.add_child(_runtime)
	_director = _runtime.director
	await await_idle_frame()


func after_test() -> void:
	_world.close()
	await await_idle_frame()


func _shots() -> Array[Dictionary]:
	var crate := _world.airport.get_node("Cargo/Crates/Crate1") as Node3D
	var door := _world.airport.get_node("Plane/Doors/CargoDoor/OutsideReach") as Node3D
	return _runtime.intro_shots(crate, door)


func test_title_card_names_the_flight_and_crew() -> void:
	_world.add_player(1, Vector3(0, 1, 0)).username = "Ada"
	_world.add_player(2, Vector3(2, 1, 0)).username = "Bo"
	var lines: String = _runtime.intro_card_lines()
	assert_str(lines).contains("FLIGHT AA-101")
	assert_str(lines).contains("ADA")
	assert_str(lines).contains("BO")


func test_opens_on_a_card_then_sweeps_around_the_plane() -> void:
	var shots := _shots()
	assert_int(shots.size()).is_equal(3)
	assert_bool(shots[0].has("card")).is_true()
	assert_bool(shots[0].get("orbit", false)).is_true()
	# the sweep keeps its distance from the plane
	var plane: Node3D = _world.airport.get_node("Plane")
	for t in [0.0, 0.5, 1.0]:
		var spot: Vector3 = _director.orbit_transform(shots[0], t).origin
		var flat := Vector2(spot.x - plane.global_position.x, spot.z - plane.global_position.z)
		assert_float(flat.length()).is_equal_approx(44.0, 0.01)


func test_fits_inside_the_loading_clock_wait() -> void:
	var timer = _world.airport.get_node("LoadingTimer")
	var shots := _shots()
	var intro_duration := _director.estimate_seconds(shots)
	assert_float(intro_duration + 0.25).is_less(timer.start_delay)


func test_letterbox_bars_cover_the_caption() -> void:
	_director.letterbox = 1.0
	var bottom: ColorRect = _director._bottom_bar
	assert_bool(_director._bars_layer.visible).is_true()
	assert_float(-bottom.offset_top).is_greater_equal(_director.BAR_MIN)
	_director.letterbox = 0.0
	assert_bool(_director._bars_layer.visible).is_false()


func test_skip_cuts_the_intro_short() -> void:
	_world.add_player(1, Vector3(0, 1, 0))
	_director.play_shots(_shots())
	await await_millis(200)
	assert_bool(_director.playing).is_true()
	_director.skip()
	await await_millis(2500) # just the fades back to the game, not the whole 15 s
	assert_bool(_director.playing).is_false()
	assert_bool(_director.skipping).is_false()


func test_holding_space_skips() -> void:
	_world.add_player(1, Vector3(0, 1, 0))
	_runtime._play_intro()
	await await_millis(100)
	assert_bool(_director.playing).is_true()
	Input.action_press("jump")
	await await_millis(900)
	Input.action_release("jump")
	assert_bool(_director.skipping or not _director.playing).is_true()
	await await_millis(2500)
	assert_bool(_director.playing).is_false()
	assert_float(_director.letterbox).is_less(0.01)
