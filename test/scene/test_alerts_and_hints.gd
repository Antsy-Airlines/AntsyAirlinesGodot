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
	assert_str(lines[1]).contains("REQUESTS").contains("1 snack").contains("1 drink")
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


# ---------------- loading tasks ----------------

func test_loading_tasks_walk_a_player_through_one_crate() -> void:
	var tasks = _world.airport.get_node("ObjectiveHud")
	var me = _world.add_player(1, Vector3(-92, 0.6, -30))
	await await_millis(100)
	assert_bool(_plane.get_door("CargoDoor").is_open).is_true() # the ramp starts lowered
	assert_str(tasks.step).starts_with("Pick up a crate")
	assert_bool(tasks.target.distance_to(_world.crate("Crate1").global_position) < 10.0).is_true()

	# carrying it: into the plane, then load it
	var crate = _world.crate("Crate6")
	_world.place(me, crate.global_position + Vector3(0, 0.2, -1.6))
	_world.cargo().interact(1)
	await await_millis(50)
	assert_str(tasks.step).is_equal("Carry it up the ramp into the plane")
	_world.place(me, _plane.get_node("InsideZone").global_position + Vector3(0, 0.3, 0))
	await await_millis(50)
	assert_str(tasks.step).is_equal("Press E to load the crate here")

	# the marker points into the cargo hold by the ramp, not the middle of the cabin
	var drop: Vector3 = _plane.get_node("CargoDropPoint").global_position
	assert_vector(tasks.target).is_equal_approx(drop, Vector3.ONE * 0.01)
	assert_bool(_world.cargo().is_in_plane(drop + Vector3.UP * 0.1)).is_true()
	var ramp_top: Vector3 = _plane.get_node("Doors/CargoDoor/InsideReach").global_position
	var middle: Vector3 = _plane.get_node("InsideZone").global_position
	assert_bool(drop.distance_to(ramp_top) < middle.distance_to(ramp_top)).is_true()


func test_a_closed_ramp_says_to_put_the_crate_down_first() -> void:
	var tasks = _world.airport.get_node("ObjectiveHud")
	var me = _world.add_player(1, Vector3(-92, 0.6, -30))
	_plane.get_door("CargoDoor").set_open(false)
	var crate = _world.crate("Crate6")
	_world.place(me, crate.global_position + Vector3(0, 0.2, -1.6))
	_world.cargo().interact(1)
	await await_millis(50)
	assert_str(tasks.step).contains("put the crate down")


func test_light_crates_come_before_heavy_ones_then_the_lever() -> void:
	var tasks = _world.airport.get_node("ObjectiveHud")
	var me = _world.add_player(1, _world.crate("HeavyCrate1").global_position + Vector3(0, 0.2, -1.6))
	await await_millis(50)
	assert_str(tasks.step).starts_with("Pick up a crate") # a light one, though a heavy one is nearer

	var inside = _plane.get_node("InsideZone").global_position
	for crate in _world.cargo().get_node("Crates").get_children():
		_world.cargo()._set_placed(crate.name, Transform3D(Basis(), inside), true)
	await await_millis(50)
	assert_str(tasks.step).starts_with("All cargo is in")


func test_loading_tasks_hide_once_flying() -> void:
	var tasks = _world.airport.get_node("ObjectiveHud")
	_world.add_player(1, Vector3(-92, 0.6, -30))
	await await_millis(50)
	assert_bool(tasks.get_child(0).visible).is_true()
	_fly()
	await await_millis(100)
	assert_bool(tasks.get_child(0).visible).is_false()
