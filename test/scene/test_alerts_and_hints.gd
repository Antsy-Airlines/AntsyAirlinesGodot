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


func _panel() -> Control:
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


func test_the_top_bar_swaps_cargo_for_the_flight_once_flying() -> void:
	var bar = _world.airport.get_node("TopBar")
	await await_idle_frame()
	assert_bool(bar.cargo_segment.visible).is_true()
	assert_bool(bar.health_segment.visible).is_false()
	assert_str(bar.payout_caption.text).is_equal("CARGO VALUE")
	_fly()
	await await_idle_frame()
	assert_bool(bar.cargo_segment.visible).is_false()
	assert_bool(bar.health_segment.visible).is_true()
	assert_bool(bar.rating_segment.visible).is_true()
	assert_str(bar.payout_caption.text).is_equal("PAYOUT")
	assert_str(bar.clock_caption.text).is_equal("LANDS IN")
	assert_str(bar.clock_label.text).is_equal("10:00")


func test_the_payout_follows_the_damage_and_rating() -> void:
	var bar = _world.airport.get_node("TopBar")
	var inside = _plane.get_node("InsideZone").global_position
	_world.cargo()._set_placed("Crate1", Transform3D(Basis(), inside), true)
	_world.cargo()._set_placed("HeavyCrate1", Transform3D(Basis(), inside), true)
	_fly()
	await await_idle_frame()
	assert_int(bar.payout()).is_equal(350) # 350 x 5/5, nothing lost yet
	_world.airport.get_node("PassengerRating").change(-1.0)
	assert_int(bar.payout()).is_equal(280) # 350 x 4/5
	await await_idle_frame()
	assert_str(bar.payout_label.text).is_equal("$280")


# ---------------- task cards ----------------

func test_each_problem_gets_a_card_that_slides_in_and_out() -> void:
	_fly()
	var door = _plane.get_node("EmergencyDoor")
	door.start()
	await await_millis(600)
	assert_bool(_alerts.cards.has("door")).is_true()
	var slot = _alerts.cards["door"]
	assert_float(slot.open).is_equal(1.0) # fully slid in
	assert_str(slot.card.title_label.text).is_equal("DOOR OPEN")
	assert_str(slot.card.time_label.text).ends_with("s")

	door.shut()
	await await_millis(100)
	assert_bool(_alerts.cards.has("door")).is_false() # sliding out
	await await_millis(600)
	assert_bool(is_instance_valid(slot)).is_false() # and gone
	assert_bool(_panel().visible).is_false()


func test_a_card_goes_red_as_its_time_runs_out() -> void:
	_fly()
	var food = _plane.get_node("FoodService")
	var seat_name = food.open_request("", "food")
	await await_idle_frame()
	var card = _alerts.cards["requests"].card
	assert_bool(card.urgent).is_false()
	assert_float(card.fraction).is_greater(0.9)
	food.requests[seat_name].time_left = 1.0
	await await_idle_frame()
	assert_bool(card.urgent).is_true()
	assert_bool(card.ring_color().is_equal_approx(card.color)).is_false() # on its way to red


func test_a_long_list_drops_details_to_stay_clear_of_the_hint() -> void:
	_fly()
	for name in ["EmergencyDoor", "ElectricalBox", "RouteChange", "EngineFailure", "Turbulence"]:
		_plane.get_node(name).start()
	_plane.get_node("FoodService").open_request("", "food")
	await await_millis(600)
	var bottom = _panel().get_global_rect().end.y
	var room = _alerts.get_viewport().get_visible_rect().size.y - _alerts.LIST_BOTTOM_GAP
	assert_float(bottom).is_less_equal(room + 1.0)
	assert_bool(_alerts.cards.values()[0].card.compact).is_false() # the most urgent keeps its detail


# ---------------- the plane diagram ----------------

func test_problems_know_where_they_are() -> void:
	_fly()
	_plane.get_node("EmergencyDoor").start()
	_plane.get_node("FoodService").open_request("", "water")
	await await_idle_frame()
	var problems = _alerts.problems()
	assert_str(problems[0].kind).is_equal("door")
	assert_bool(problems[0].danger).is_true()
	assert_float(problems[0].time_limit).is_greater(0.0)
	assert_int(problems[0].spots.size()).is_equal(1)
	var requests = problems.filter(func(p): return p.kind == "requests")[0]
	assert_str(requests.icon).is_equal("water")
	assert_int(requests.spots.size()).is_equal(1)


func test_the_diagram_shows_while_flying_with_the_nose_up() -> void:
	var map = _alerts.diagram
	await await_idle_frame()
	assert_bool(map.is_visible_in_tree()).is_false()
	_fly()
	await await_idle_frame()
	assert_bool(map.is_visible_in_tree()).is_true()

	# cockpit at the top, the electrical box (back of the cabin) at the bottom, the left wing door on the left
	var cockpit = map.to_map(_plane.get_node("RouteChange").global_position)
	var back = map.to_map(_plane.get_node("ElectricalBox").global_position)
	var door = map.to_map(_plane.to_global(_plane.get_node("EmergencyDoor").doorway))
	assert_float(cockpit.y).is_less(map.SIZE.y * 0.25)
	assert_float(back.y).is_greater(map.SIZE.y * 0.6)
	assert_float(door.x).is_less(map.SIZE.x / 2.0)
	assert_bool(Rect2(Vector2.ZERO, map.SIZE).has_point(cockpit)).is_true()
	assert_bool(Rect2(Vector2.ZERO, map.SIZE).has_point(back)).is_true()


# ---------------- edge arrows ----------------

func test_arrows_point_to_problems_out_of_sight_only() -> void:
	_fly()
	_world.add_player(1, _plane.get_node("InsideZone").global_position + Vector3(0, 0.3, 0), 90.0) # facing the nose
	_plane.get_node("ElectricalBox").start() # behind us, at the back of the cabin
	_plane.get_node("RouteChange").start() # ahead of us, in the cockpit
	await await_millis(200)
	var arrows = _alerts.edge_arrows.arrows
	var kinds = arrows.map(func(a): return a.problem.kind)
	assert_array(kinds).contains(["box"])
	assert_array(kinds).not_contains(["route"])

	# behind us: the arrow sits low on the screen and points down
	var box = arrows.filter(func(a): return a.problem.kind == "box")[0]
	assert_float(box.dir.y).is_greater(0.2)
	assert_float(box.metres).is_greater(5.0)

	# and never on a HUD panel
	for arrow in arrows:
		for panel in _alerts.get_tree().get_nodes_in_group("hud_panel"):
			if panel.is_visible_in_tree():
				assert_bool(panel.get_global_rect().has_point(arrow.at)).is_false()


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
