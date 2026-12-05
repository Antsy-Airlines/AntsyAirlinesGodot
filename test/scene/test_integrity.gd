extends GdUnitTestSuite
## Integrity in the real airport without a network: starting at 100, taking damage in whole points (rounded up,
## so 0 only at a real 0), crashing at 0 and telling the game loop, and the bar that shows it from the takeoff on,
## changes colour, flashes red on damage and says when the plane crashed.

# Getting References for the helpers
const TestWorld := preload("res://test/helpers/test_world.gd") # current scene with the airport
const HudScript := preload("res://scripts/ui/integrity_hud.gd") # the bar colours


class FakeGameLoop extends Node:
	## Stands in for the game loop next to the airport: remembers how the flight finished
	var finished: Variant = null # null until finish_flight() is called, then true or false

	func finish_flight(success: bool) -> void:
		finished = success


# Declaring tracking variables
var _world # fresh airport for each test
var _integrity # the integrity
var _hud # its bar
var _takeoff # the takeoff


func before_test() -> void:
	_world = TestWorld.new()
	_integrity = _world.airport.get_node("Integrity")
	_hud = _integrity.get_node("IntegrityHud")
	_takeoff = _world.airport.get_node("Takeoff")
	await await_idle_frame()


func after_test() -> void:
	_world.close()
	await await_idle_frame()


# ---------------- the rules ----------------

func test_starts_at_a_hundred() -> void:
	assert_float(_integrity.integrity).is_equal(100.0)
	assert_bool(_integrity.has_crashed).is_false()
	assert_str(_hud.get_node("%IntegrityLabel").text).is_equal("Plane Integrity 100%")


func test_damage_shows_in_whole_points_rounded_up() -> void:
	_integrity.damage(0.4)
	assert_float(_integrity.integrity).is_equal(100.0)
	_integrity.damage(0.6)
	assert_float(_integrity.integrity).is_equal(99.0)
	_integrity.damage(10.5)
	assert_float(_integrity.integrity).is_equal(89.0)
	assert_str(_hud.get_node("%IntegrityLabel").text).is_equal("Plane Integrity 89%")


func test_nothing_or_negative_damage_does_nothing() -> void:
	_integrity.damage(0.0)
	_integrity.damage(-20.0)
	assert_float(_integrity.integrity).is_equal(100.0)


func test_crashes_at_zero_and_tells_the_game_loop() -> void:
	var loop = FakeGameLoop.new()
	_world.root.add_child(loop)
	var signals = []
	_integrity.crashed.connect(func(): signals.append(true))

	_integrity.damage(99.5)
	assert_float(_integrity.integrity).is_equal(1.0)
	assert_bool(_integrity.has_crashed).is_false()

	_integrity.damage(5.0)
	assert_float(_integrity.integrity).is_equal(0.0)
	assert_bool(_integrity.has_crashed).is_true()
	assert_int(signals.size()).is_equal(1)
	assert_bool(loop.finished).is_false()
	assert_str(_hud.get_node("%IntegrityLabel").text).is_equal("The plane crashed!")


func test_no_more_damage_or_crashes_after_crashing() -> void:
	var signals = []
	_integrity.crashed.connect(func(): signals.append(true))
	_integrity.damage(200.0)
	_integrity.damage(10.0)
	assert_int(signals.size()).is_equal(1)
	assert_float(_integrity.integrity).is_equal(0.0)


func test_a_late_joiner_gets_the_integrity_without_a_flash() -> void:
	_integrity._apply_state(42.0, false)
	assert_float(_integrity.integrity).is_equal(42.0)
	assert_str(_hud.get_node("%IntegrityLabel").text).is_equal("Plane Integrity 42%")
	assert_bool(_hud.get_node("%IntegrityPanel").modulate.is_equal_approx(Color(1, 1, 1))).is_true()


# ---------------- the bar ----------------

func test_bar_shows_from_the_takeoff_on() -> void:
	var panel = _hud.get_node("%IntegrityPanel")
	assert_bool(panel.visible).is_false()
	_takeoff.phase = _takeoff.Phase.TAKEOFF
	_takeoff.phase_changed.emit(_takeoff.Phase.TAKEOFF)
	assert_bool(panel.visible).is_true()


func test_bar_goes_green_to_yellow_to_red() -> void:
	assert_bool(HudScript.bar_color(100.0).is_equal_approx(HudScript.GOOD_COLOR)).is_true()
	assert_bool(HudScript.bar_color(50.0).is_equal_approx(HudScript.OK_COLOR)).is_true()
	assert_bool(HudScript.bar_color(0.0).is_equal_approx(HudScript.BAD_COLOR)).is_true()
	_integrity.damage(80.0)
	assert_float(_hud.get_node("%IntegrityBar").value).is_equal(20.0)
	assert_bool(_hud._fill.bg_color.is_equal_approx(HudScript.bar_color(20.0))).is_true()


func test_bar_flashes_red_on_damage() -> void:
	var panel = _hud.get_node("%IntegrityPanel")
	_integrity.damage(5.0)
	assert_bool(panel.modulate.is_equal_approx(HudScript.FLASH_COLOR)).is_true()
	await await_millis(1000)
	assert_bool(panel.modulate.is_equal_approx(Color(1, 1, 1))).is_true()
