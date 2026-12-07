extends GdUnitTestSuite
## The airline between rounds: payouts bank into it, the bank unlocks harder routes, only unlocked routes can be
## picked (and not mid-game), a harder route makes the flight harder and pays more, the results show the bank,
## the host's lobby menu offers the routes, and the Storm Front forecasts a storm.

# Getting References for the helpers
const TestWorld := preload("res://test/helpers/test_world.gd") # current scene with the airport
const HudScene := preload("res://scenes/ui/lobby_hud.tscn")

# Declaring tracking variables
var _world # fresh airport for each test, with an airline next to it like the lobby has
var _airline # the airline
var _results # the flight results
var _was_started: bool


func before_test() -> void:
	_was_started = HighLevelNetworkHandler.is_started
	HighLevelNetworkHandler.is_started = false
	_world = TestWorld.new()
	_airline = Airline.new()
	_airline.name = "Airline"
	_world.root.add_child(_airline)
	_results = _world.airport.get_node("FlightResults")
	await await_idle_frame()


func after_test() -> void:
	HighLevelNetworkHandler.is_started = _was_started
	_world.close()
	await await_idle_frame()


func test_starts_with_an_empty_bank_on_the_first_route() -> void:
	assert_int(_airline.bank).is_equal(0)
	assert_int(_airline.route).is_equal(0)
	assert_bool(_airline.is_unlocked(0)).is_true()
	assert_bool(_airline.is_unlocked(1)).is_false()


func test_payouts_bank_up_and_unlock_routes() -> void:
	var first = _airline.bank_payout(1000)
	assert_int(first.bank).is_equal(1000)
	assert_array(first.unlocked).is_empty()
	var second = _airline.bank_payout(600)
	assert_int(second.bank).is_equal(1600)
	assert_array(second.unlocked).contains_exactly(["Coastal Run"])
	assert_bool(_airline.is_unlocked(1)).is_true()
	assert_int(_airline.flights).is_equal(2)


func test_only_unlocked_routes_can_be_picked_and_not_mid_game() -> void:
	_airline.choose_route(1)
	assert_int(_airline.route).is_equal(0)
	_airline.bank_payout(1500)
	_airline.choose_route(1)
	assert_int(_airline.route).is_equal(1)
	HighLevelNetworkHandler.is_started = true
	_airline.choose_route(0)
	assert_int(_airline.route).is_equal(1)


func test_a_harder_route_makes_the_flight_harder() -> void:
	var director = _world.airport.get_node("ChallengeDirector")
	var landing = _world.airport.get_node("Plane/Landing")
	var gap = director.gap_start
	var busy = director.busy_end
	var wind = landing.wind_max
	_airline.bank_payout(5000)
	_airline.choose_route(2)
	_airline.apply_route(_world.airport)
	assert_float(director.gap_start).is_less(gap)
	assert_int(director.busy_end).is_greater(busy)
	assert_float(landing.wind_max).is_greater(wind)


func test_the_first_route_leaves_the_flight_as_it_is() -> void:
	var director = _world.airport.get_node("ChallengeDirector")
	var gap = director.gap_start
	_airline.apply_route(_world.airport)
	assert_float(director.gap_start).is_equal(gap)


func test_a_landing_banks_the_payout_with_the_route_pay() -> void:
	_airline.bank = 1500
	_airline.route = 1
	_results.finish_flight(true)
	var pay = _results.final.payout
	assert_float(_results.final.route_pay).is_equal(1.5)
	assert_str(_results.final.route).is_equal("Coastal Run")
	assert_int(_results.final.bank).is_equal(1500 + pay)
	assert_int(_airline.bank).is_equal(1500 + pay)


func test_a_crash_banks_nothing() -> void:
	_airline.bank = 700
	_results.finish_flight(false)
	assert_int(_airline.bank).is_equal(700)
	assert_int(_results.final.bank).is_equal(700)


func test_the_results_show_the_bank_and_new_routes() -> void:
	var screen = _results.get_node("ResultsScreen")
	_results.final = {}
	_results.results = {}
	_results._show_results({"landed": true, "cargo_value": 800, "rating": 5.0, "fix_bonus": 0, "damage_cost": 0,
		"payout": 800, "crew": [], "route": "Island Hop", "route_pay": 1.0, "bank": 1600, "unlocked": ["Coastal Run"]})
	assert_bool(screen.airline_line.visible).is_true()
	assert_str(screen.airline_line.text).contains("$1600")
	assert_str(screen.airline_line.text).contains("New route unlocked: Coastal Run")


func test_the_host_picks_the_route_in_the_lobby_menu() -> void:
	var hud = HudScene.instantiate()
	_world.root.add_child(hud)
	await await_idle_frame()
	hud._show_room(multiplayer.get_unique_id(), 2, false)
	var picker: OptionButton = hud.route_picker
	assert_bool(picker.visible).is_true()
	assert_int(picker.item_count).is_equal(Airline.ROUTES.size())
	assert_bool(picker.is_item_disabled(1)).is_true()
	assert_str(hud.get_node("%StatusHint").text).contains("bank $0")

	_airline.bank_payout(2000)
	await await_idle_frame()
	assert_bool(picker.is_item_disabled(1)).is_false()
	picker.select(1)
	picker.item_selected.emit(1)
	assert_int(_airline.route).is_equal(1)
	hud.queue_free()


func _fake_weather() -> Node:
	## This function stands in for the airport's weather: remembers the storm it was told about
	var script := GDScript.new()
	script.source_code = "extends Node\nvar storm := false\nfunc set_forecast(now_storm: bool, _night: bool = false) -> void:\n\tstorm = now_storm\n"
	script.reload()
	var weather = _world.airport.get_node_or_null("Weather")
	if weather == null:
		weather = Node.new()
		weather.name = "Weather"
		_world.airport.add_child(weather)
	weather.set_script(script)
	return weather


func test_the_storm_front_forecasts_a_storm() -> void:
	var weather = _fake_weather()
	_airline.bank_payout(5000)
	_airline.choose_route(2)
	_airline.apply_route(_world.airport)
	assert_bool(weather.storm).is_true()


func test_the_easier_routes_leave_the_weather_alone() -> void:
	var weather = _fake_weather()
	_airline.bank_payout(5000)
	_airline.choose_route(1)
	_airline.apply_route(_world.airport)
	assert_bool(weather.storm).is_false()
