extends GdUnitTestSuite
## Loading timer and cargo value in the real airport without a network: the countdown in the cargo overlay, turning
## red near the end, starting the engines (and so the takeoff) when it runs out, stopping once the plane leaves,
## and what the loaded crates are worth.

# Getting References for the helpers
const TestWorld := preload("res://test/helpers/test_world.gd") # current scene with the airport
const TimerScript := preload("res://scripts/gameplay/loading_timer.gd") # the clock text
const HudScript := preload("res://scripts/ui/top_bar.gd") # the countdown colours

# Declaring tracking variables
var _world # fresh airport for each test
var _timer # the loading timer
var _hud # the top bar
var _takeoff # the takeoff
var _cargo # the cargo manager


func before_test() -> void:
	_world = TestWorld.new()
	_timer = _world.airport.get_node("LoadingTimer")
	_timer._delay_left = 0.0 # skipping the wait for the intro cinematic (test_waits_while_the_intro_plays covers it)
	_cargo = _world.cargo()
	_hud = _world.airport.get_node("TopBar")
	_takeoff = _world.airport.get_node("Takeoff")
	await await_millis(50)


func after_test() -> void:
	_world.close()
	await await_idle_frame()


func _load(crate_name: String) -> void:
	## This function puts a crate down inside the plane, as the server would
	# crate_name: like "Crate1" or "HeavyCrate1"
	var inside = _world.airport.get_node("Plane/InsideZone").global_position
	_cargo._set_placed(crate_name, Transform3D(Basis(), inside), true)


# ---------------- the countdown ----------------

func test_clock_text() -> void:
	assert_str(TimerScript.clock(240.0)).is_equal("4:00")
	assert_str(TimerScript.clock(185.0)).is_equal("3:05")
	assert_str(TimerScript.clock(0.2)).is_equal("0:01")
	assert_str(TimerScript.clock(0.0)).is_equal("0:00")
	assert_str(TimerScript.clock(-3.0)).is_equal("0:00")


func test_starts_with_the_whole_loading_time_in_the_overlay() -> void:
	assert_float(_timer.time_left).is_less_equal(_timer.loading_time)
	assert_float(_timer.time_left).is_greater(_timer.loading_time - 1.0)
	await await_idle_frame()
	assert_str(_hud.clock_caption.text).is_equal("DEPARTS IN")
	assert_str(_hud.clock_label.text).is_equal("4:00")


func test_counts_down_while_parked() -> void:
	var before = _timer.time_left
	await await_millis(300)
	assert_float(_timer.time_left).is_less(before - 0.2)


func test_waits_while_the_intro_plays() -> void:
	_timer._delay_left = 0.5
	var before = _timer.time_left
	await await_millis(300)
	assert_float(_timer.time_left).is_equal(before) # still the intro: the clock holds
	await await_millis(500)
	assert_float(_timer.time_left).is_less(before) # the intro is over: counting down


func test_turns_red_near_the_end() -> void:
	var clock = _hud.clock_label
	await await_idle_frame()
	assert_bool(clock.get_theme_color("font_color").is_equal_approx(HudScript.CLOCK_COLOR)).is_true()
	_timer.time_left = 20.0
	await await_idle_frame()
	assert_bool(clock.get_theme_color("font_color").is_equal_approx(HudScript.HURRY_COLOR)).is_true()


func test_running_out_starts_the_engines_and_the_takeoff() -> void:
	var ups = []
	_timer.time_up.connect(func(): ups.append(true))
	_timer.time_left = 0.05
	await await_millis(200)
	assert_int(ups.size()).is_equal(1)
	assert_bool(_world.airport.get_node("Plane").shift_handle.is_open).is_true()
	assert_int(_takeoff.phase).is_equal(_takeoff.Phase.TAKEOFF)


func test_stops_and_hides_once_the_plane_leaves() -> void:
	_takeoff.phase = _takeoff.Phase.TAKEOFF
	var left = _timer.time_left
	await await_millis(200)
	assert_float(_timer.time_left).is_equal(left)
	assert_str(_hud.clock_caption.text).is_equal("TAKING OFF") # the departure countdown is gone
	assert_bool(_hud.cargo_segment.visible).is_false()


func test_a_late_joiner_gets_the_count() -> void:
	_timer._apply_state(93.0)
	assert_float(_timer.time_left).is_equal(93.0)


# ---------------- cargo value ----------------

func test_heavy_crates_are_worth_more() -> void:
	assert_int(_world.crate("Crate1").value).is_equal(100)
	assert_int(_world.crate("HeavyCrate1").value).is_equal(250)


func test_value_of_what_is_loaded_shows_in_the_overlay() -> void:
	assert_int(_cargo.loaded_value()).is_equal(0)
	await await_idle_frame()
	assert_str(_hud.payout_label.text).is_equal("$0")
	_load("Crate1")
	_load("HeavyCrate1")
	assert_int(_cargo.loaded_value()).is_equal(350)
	await await_idle_frame()
	assert_str(_hud.payout_label.text).is_equal("$350")
