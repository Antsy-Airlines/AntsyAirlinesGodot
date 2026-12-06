extends GdUnitTestSuite
## The alert list (what is going wrong, where, and how long is left), the first-time hints, and the cargo panel
## once the plane has left, in the real airport without a network.

# Getting References for the helpers
const TestWorld := preload("res://test/helpers/test_world.gd") # current scene with the airport
const HintHud := preload("res://scripts/ui/hint_hud.gd") # the hint texts

# Declaring tracking variables
var _world # fresh airport for each test
var _alerts # the alert list
var _plane # the plane, where the challenges are
var _takeoff # the takeoff, to put the plane in the air


func before_test() -> void:
	_world = TestWorld.new()
	_alerts = _world.airport.get_node("AlertHud")
	_plane = _world.airport.get_node("Plane")
	_takeoff = _world.airport.get_node("Takeoff")
	_plane.get_node("Passengers").seat_everyone()
	await await_idle_frame()


func after_test() -> void:
	_world.close()
	await await_idle_frame()


func _fly() -> void:
	## This function puts the plane in the air without the takeoff ride
	_takeoff.phase = _takeoff.Phase.FLYING


func _panel() -> PanelContainer:
	## This function gives the alert panel
	return _alerts.get_child(0)


func test_nothing_shows_with_nothing_wrong() -> void:
	_fly()
	await await_idle_frame()
	assert_array(_alerts.alerts()).is_empty()
	assert_bool(_panel().visible).is_false()


func test_crash_threats_say_what_and_where() -> void:
	_fly()
	_plane.get_node("EmergencyDoor").start()
	_plane.get_node("ElectricalBox").start()
	_plane.get_node("Turbulence").start()
	await await_idle_frame()
	var lines = _alerts.alerts()
	assert_int(lines.size()).is_greater_equal(3) # turbulence may also throw passengers out of their seats
	assert_str(lines[0]).contains("DOOR OPEN").contains("Left wing door")
	assert_str(lines[1]).contains("ELECTRICAL BOX").contains("Back of the cabin")
	assert_str(lines[2]).contains("TURBULENCE").contains("Cockpit")
	assert_bool(_panel().visible).is_true()


func test_passenger_problems_come_after_crash_threats() -> void:
	_fly()
	var food = _plane.get_node("FoodService")
	food.open_request("", "food")
	food.open_request("", "water")
	_plane.get_node("PassengerEscort").send_out()
	_plane.get_node("ElectricalBox").start()
	await await_idle_frame()
	var lines = _alerts.alerts()
	assert_int(lines.size()).is_equal(3)
	assert_str(lines[0]).contains("ELECTRICAL BOX")
	assert_str(lines[1]).contains("REQUESTS").contains("1 food").contains("1 water")
	assert_str(lines[2]).contains("OUT OF SEAT").contains("1 passenger")


func test_alerts_stay_hidden_while_parked() -> void:
	_plane.get_node("ElectricalBox").fail()
	await await_idle_frame()
	assert_bool(_panel().visible).is_false()


func test_hints_show_once_per_phase() -> void:
	var hints = _world.airport.get_node("HintHud")
	await await_millis(300)
	assert_str(hints.showing()).is_equal(HintHud.LOADING_HINT)

	_fly()
	await await_millis(300)
	assert_str(hints.showing()).is_equal(HintHud.FLYING_HINT)
	assert_array(hints._shown).has_size(2)


func test_the_cargo_panel_only_keeps_the_value_once_flying() -> void:
	var hud = _world.cargo().get_node("CargoHud")
	await await_idle_frame()
	assert_bool(hud.get_node("%Counter").visible).is_true()
	_fly()
	await await_idle_frame()
	assert_bool(hud.get_node("%Counter").visible).is_false()
	assert_bool(hud.get_node("%Clock").visible).is_false()
	assert_bool(hud.get_node("%Value").visible).is_true()
