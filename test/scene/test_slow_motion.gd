extends GdUnitTestSuite
## Near-crash slow motion in the real airport without a network: integrity falling into the danger zone or a
## go-around slows the whole game for a moment and then speeds it back up; only mid-flight, once per cooldown, and
## never when the plane actually crashes.

# Getting References for the helpers
const TestWorld := preload("res://test/helpers/test_world.gd") # current scene with the airport
const SlowScript := preload("res://scripts/cinematics/slow_motion.gd")


class FakeGameLoop extends Node:
	## Stands in for the game loop next to the airport
	var phase: int = GameLoopManager.Phase.FLYING

	func finish_flight(_success: bool) -> void:
		pass


# Declaring tracking variables
var _world # fresh airport for each test
var _integrity # the integrity
var _slow # its slow motion
var _loop # the fake game loop


func before_test() -> void:
	_world = TestWorld.new()
	_loop = FakeGameLoop.new()
	_loop.name = "GameLoop"
	_world.root.add_child(_loop)
	_integrity = _world.airport.get_node("Integrity")
	_slow = _integrity.get_node("SlowMotion")
	await await_idle_frame()


func after_test() -> void:
	_world.close()
	await await_idle_frame()
	Engine.time_scale = 1.0
	AudioServer.playback_speed_scale = 1.0


func test_the_curve_eases_down_holds_and_comes_back() -> void:
	assert_float(SlowScript.scale_at(0.0, 0.3)).is_equal_approx(1.0, 0.001)
	assert_float(SlowScript.scale_at(SlowScript.RAMP_IN + 0.5, 0.3)).is_equal_approx(0.3, 0.001)
	var back_up = SlowScript.scale_at(SlowScript.RAMP_IN + SlowScript.HOLD + SlowScript.RAMP_OUT * 0.5, 0.3)
	assert_float(back_up).is_between(0.31, 0.99)
	assert_float(SlowScript.scale_at(SlowScript.total_seconds() + 0.1, 0.3)).is_equal_approx(1.0, 0.001)


func test_falling_into_the_danger_zone_slows_everything_down() -> void:
	_integrity.damage(50.0)
	assert_bool(_slow.active).is_false() # 50 left: not close yet
	_integrity.damage(32.0)
	assert_bool(_slow.active).is_true() # 18 left
	assert_str(_slow.reason).is_equal("CLOSE CALL!")
	await await_millis(600)
	assert_float(Engine.time_scale).is_less(0.5)
	assert_float(AudioServer.playback_speed_scale).is_equal_approx(Engine.time_scale, 0.001)


func test_it_speeds_back_up_by_itself() -> void:
	_integrity.damage(85.0)
	assert_bool(_slow.active).is_true()
	await await_millis(int(SlowScript.total_seconds() * 1000.0) + 400)
	assert_bool(_slow.active).is_false()
	assert_float(Engine.time_scale).is_equal(1.0)
	assert_float(AudioServer.playback_speed_scale).is_equal(1.0)


func test_a_real_crash_is_not_a_near_crash() -> void:
	_integrity.damage(100.0)
	assert_bool(_slow.active).is_false()
	assert_float(Engine.time_scale).is_equal(1.0)


func test_a_crash_during_slow_motion_ends_it_at_once() -> void:
	_integrity.damage(85.0)
	assert_bool(_slow.active).is_true()
	_integrity.damage(50.0)
	assert_bool(_slow.active).is_false()
	assert_float(Engine.time_scale).is_equal(1.0)


func test_a_go_around_slows_things_down() -> void:
	_world.airport.get_node("Plane/Landing").touched_down.emit("go_around")
	assert_bool(_slow.active).is_true()
	assert_str(_slow.reason).is_equal("GO AROUND!")


func test_only_mid_flight() -> void:
	_loop.phase = GameLoopManager.Phase.LANDING
	_integrity.damage(85.0)
	assert_bool(_slow.active).is_false()


func test_once_per_cooldown() -> void:
	_slow.trigger("CLOSE CALL!")
	_slow.stop()
	_slow.trigger("GO AROUND!")
	assert_bool(_slow.active).is_false()
	_slow._last_trigger_us = Time.get_ticks_usec() - int((_slow.cooldown + 1.0) * 1000000.0)
	_slow.trigger("GO AROUND!")
	assert_bool(_slow.active).is_true()


func test_leaving_the_airport_puts_the_speed_back() -> void:
	_integrity.damage(85.0)
	await await_millis(400)
	assert_float(Engine.time_scale).is_less(1.0)
	_world.airport.queue_free()
	await await_idle_frame()
	await await_idle_frame()
	assert_float(Engine.time_scale).is_equal(1.0)
