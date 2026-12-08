extends GdUnitTestSuite
## Flight results in the real airport without a network: the crew stats the server counts (crates loaded,
## requests served, fixes), the results after a crash or a landing, the screen that shows them, and ready-up
## or the countdown sending everyone back to the lobby.
## Offline we are the server, so service.interact(id) is what the server runs when player <id> presses E.

# Getting References for the helpers
const TestWorld := preload("res://test/helpers/test_world.gd") # current scene with the airport
const Results := preload("res://scripts/gameplay/flight_results.gd") # the formula and its constants

# Declaring tracking variables
var _world # fresh airport for each test
var _results # the flight results
var _screen # its screen
var _was_started: bool # the autoload's started flag before each test, put back after
var _ended: Array # every game_ended the autoload announced


func before_test() -> void:
	_world = TestWorld.new()
	_results = _world.airport.get_node("FlightResults")
	_screen = _results.get_node("ResultsScreen")
	_was_started = HighLevelNetworkHandler.is_started
	_ended = []
	HighLevelNetworkHandler.game_ended.connect(_on_game_ended)
	await await_idle_frame()


func after_test() -> void:
	HighLevelNetworkHandler.game_ended.disconnect(_on_game_ended)
	HighLevelNetworkHandler.is_started = _was_started
	_world.close()
	await await_idle_frame()


func _on_game_ended() -> void:
	_ended.append(true)


func _load_crate(id: int, crate_name: String) -> void:
	## This function has a player pick a crate up and put it down inside the plane
	# id: the player, already added
	# crate_name: which crate
	var me = _world.root.get_node(str(id))
	_world.place(me, _world.crate(crate_name).global_position + Vector3(-1.0, 0.03, 0), 90.0)
	_world.cargo().interact(id)
	var zone = _world.airport.get_node("Plane/InsideZone")
	_world.place(me, zone.to_global(Vector3(0, 0.05, 0)) + Vector3(-1.5, 0, 0), 90.0)
	_world.cargo().interact(id)


# ---------------- crew stats ----------------

func test_nothing_shows_while_flying() -> void:
	assert_bool(_results.results.is_empty()).is_true()
	assert_bool(_screen.visible).is_false()


func test_counts_who_loaded_served_and_fixed() -> void:
	_world.add_player(1, Vector3.ZERO)
	_world.add_player(2, Vector3.ZERO)
	_load_crate(1, "Crate1")
	_world.airport.get_node("Plane/FoodService").request_served.emit(2)
	_world.airport.get_node("Plane/ElectricalBox").fixed.emit([2], 40.0)

	_results.finish_flight(true)
	var payout: int = _results.results.payout
	var crew = _results.results.crew
	assert_array(crew).is_equal([
		{"id": 1, "name": "P1", "cargo": 1, "served": 0, "fixes": 0, "survived": 0, "earned": payout},
		{"id": 2, "name": "P2", "cargo": 0, "served": 1, "fixes": 1, "survived": 0, "earned": payout},
	])


func test_serving_a_request_counts_for_the_server() -> void:
	var service = _world.airport.get_node("Plane/FoodService")
	service.passengers.seat_everyone()
	var seat_name = service.open_request(service.passengers.passengers[0].seat.name, "", "water")
	var passenger = service._passenger_at(seat_name)
	_world.add_player(1, passenger.global_position + Vector3(0.6, 0, 0))
	service._set_held(1, "water")
	service.interact(1)
	assert_int(_results.served.get(1, 0)).is_equal(1)


func test_shutting_the_door_quickly_is_a_fast_fix_for_both() -> void:
	var door = _world.airport.get_node("Plane/EmergencyDoor")
	door.burst_open()
	door.interact(1)
	door.interact(2)
	assert_int(_results.fixes.get(1, 0)).is_equal(1)
	assert_int(_results.fixes.get(2, 0)).is_equal(1)
	assert_int(_results.fast_fixes).is_equal(1)


func test_a_slow_fix_counts_but_is_not_fast() -> void:
	_world.airport.get_node("Plane/ElectricalBox").fixed.emit([1], Results.FAST_FIX_TIME + 1.0)
	assert_int(_results.fixes.get(1, 0)).is_equal(1)
	assert_int(_results.fast_fixes).is_equal(0)


func test_a_crate_taken_back_out_does_not_count() -> void:
	_world.add_player(1, Vector3.ZERO)
	_load_crate(1, "Crate1")
	assert_int(_results.cargo_value()).is_equal(Results.CRATE_VALUE)
	_world.crate("Crate1").loaded = false
	assert_int(_results.cargo_value()).is_equal(0)
	_results.finish_flight(true)
	assert_int(_results.results.crew[0].cargo).is_equal(0)


# ---------------- the results ----------------

func test_landing_adds_up_the_payout() -> void:
	_world.add_player(1, Vector3.ZERO)
	_load_crate(1, "Crate1")
	_world.airport.get_node("PassengerRating").change(-1.0)
	_world.airport.get_node("Integrity").damage(10.0)
	_world.airport.get_node("Plane/EmergencyDoor").fixed.emit([1], 2.0)

	_results.finish_flight(true)
	var res = _results.results
	assert_bool(res.landed).is_true()
	assert_int(res.cargo_value).is_equal(100)
	assert_float(res.rating).is_equal(4.0)
	assert_int(res.fix_bonus).is_equal(Results.FAST_FIX_BONUS)
	assert_int(res.damage_cost).is_equal(10 * Results.DAMAGE_COST)
	assert_int(res.payout).is_equal(80 + Results.FAST_FIX_BONUS - 10 * Results.DAMAGE_COST)


func test_a_crash_shows_the_results_and_pays_nothing() -> void:
	_world.add_player(1, Vector3.ZERO)
	_load_crate(1, "Crate1")
	_world.airport.get_node("Integrity").damage(200.0)
	_results.finish_flight(false)
	assert_bool(_results.results.landed).is_false()
	assert_int(_results.results.payout).is_equal(0)


func test_a_crash_alone_does_not_show_the_results() -> void:
	# the game loop decides when the flight ends and when the results show, not the integrity
	_world.airport.get_node("Integrity").damage(200.0)
	assert_bool(_results.final.is_empty()).is_true()
	assert_bool(_results.results.is_empty()).is_true()


func test_ending_freezes_the_numbers_until_they_show() -> void:
	_world.add_player(1, Vector3.ZERO)
	_load_crate(1, "Crate1")
	_results.end_flight(true)
	assert_bool(_results.results.is_empty()).is_true() # frozen, but not on screen yet
	assert_bool(_screen.visible).is_false()

	# damage during the landing cinematic doesn't count
	_world.airport.get_node("Integrity").damage(30.0)
	_results.show_results()
	assert_bool(_results.results.landed).is_true()
	assert_int(_results.results.damage_cost).is_equal(0)
	assert_int(_results.results.payout).is_equal(_results.final.payout)
	assert_bool(_screen.visible).is_true()


func test_nothing_to_show_before_the_flight_ends() -> void:
	_results.show_results()
	assert_bool(_results.results.is_empty()).is_true()


func test_the_flight_only_ends_once() -> void:
	_world.add_player(1, Vector3.ZERO)
	_results.finish_flight(true)
	_results.finish_flight(false)
	_world.airport.get_node("Integrity").damage(200.0)
	assert_bool(_results.results.landed).is_true()


# ---------------- going back to the lobby ----------------

func test_everyone_ready_sends_the_crew_home() -> void:
	HighLevelNetworkHandler.is_started = true
	_world.add_player(1, Vector3.ZERO)
	_results.finish_flight(true)
	_results.ready_up()
	assert_array(_results.ready_ids).is_equal([1])
	await await_idle_frame()
	assert_array(_ended).has_size(1)
	assert_bool(HighLevelNetworkHandler.is_started).is_false()


func test_waits_while_someone_is_not_ready() -> void:
	HighLevelNetworkHandler.is_started = true
	_world.add_player(1, Vector3.ZERO)
	_world.add_player(2, Vector3.ZERO)
	_results.finish_flight(true)
	_results.ready_up()
	_results.ready_up() # pressing twice still counts once
	await await_millis(100)
	assert_array(_results.ready_ids).is_equal([1])
	assert_array(_ended).is_empty()
	assert_str(_screen.get_node("%ReadyButton").text).is_equal("Ready 1/2")


func test_the_countdown_sends_the_crew_home() -> void:
	HighLevelNetworkHandler.is_started = true
	_world.add_player(1, Vector3.ZERO)
	_world.add_player(2, Vector3.ZERO)
	_results.finish_flight(true)
	assert_float(_results.time_left).is_equal(Results.READY_TIME)
	_results.time_left = 0.05
	await await_millis(200)
	assert_array(_ended).has_size(1)


func test_no_trip_home_before_the_game_started() -> void:
	HighLevelNetworkHandler.is_started = false
	HighLevelNetworkHandler.end_game()
	assert_array(_ended).is_empty()


# ---------------- the screen ----------------

func test_landed_screen() -> void:
	_world.add_player(1, Vector3.ZERO)
	_world.add_player(2, Vector3.ZERO)
	_load_crate(1, "Crate1")
	_results.finish_flight(true)
	assert_bool(_screen.visible).is_true()
	assert_str(_screen.get_node("%Header").text).is_equal("LANDED")
	assert_str(_screen.get_node("%CrewCount").text).is_equal("Crew of 2")
	assert_int(_screen.get_node("%CrewRow").get_child_count()).is_equal(2)
	assert_str(_screen.get_node("%CargoValue").text).is_equal("[right]$100[/right]")
	assert_str(_screen.get_node("%RatingValue").text).is_equal("[right]5.0 / 5[/right]")
	assert_str(_screen.get_node("%ReadyButton").text).is_equal("Ready 0/2")


func test_crashed_screen_strikes_the_values_through() -> void:
	_world.add_player(1, Vector3.ZERO)
	_world.airport.get_node("Integrity").damage(200.0)
	_results.finish_flight(false)
	assert_str(_screen.get_node("%Header").text).is_equal("CRASHED")
	assert_str(_screen.get_node("%CargoValue").text).is_equal("[right][color=#%s][s]$0[/s][/color][/right]" % UiPalette.STRUCK.to_html(false))
	assert_str(_screen.get_node("%PayoutValue").text).is_equal("$0")
	var dim: ColorRect = _screen.get_node("%Dim")
	assert_bool(dim.color.is_equal_approx(_screen.CRASH_DIM_COLOR)).is_true()


func test_lines_fade_in_then_the_payout_counts_up() -> void:
	_world.add_player(1, Vector3.ZERO)
	_load_crate(1, "Crate1")
	_results.finish_flight(true)
	assert_float(_screen.get_node("%DamageLine").modulate.a).is_equal(0.0)
	assert_str(_screen.get_node("%PayoutValue").text).is_equal("$0")
	await await_millis(2200)
	assert_float(_screen.get_node("%DamageLine").modulate.a).is_equal(1.0)
	assert_str(_screen.get_node("%PayoutValue").text).is_equal("$100")


func test_a_late_joiner_gets_the_results() -> void:
	var result = {"landed": true, "cargo_value": 0, "rating": 5.0, "fix_bonus": 0, "damage_cost": 0, "payout": 0, "crew": []}
	_results._apply_state(result, [], 7.0)
	assert_bool(_screen.visible).is_true()
	assert_float(_results.time_left).is_less_equal(7.0)
