extends GdUnitTestSuite
## Passenger Rating in the real airport without a network: starting at 5, losing 0.5 for a missed food or water
## request, winning a little back for serving one (more when fast), staying between 0 and 5, and the bar that
## shows it from the takeoff on, changes colour and flashes red on a drop.

# Getting References for the helpers
const TestWorld := preload("res://test/helpers/test_world.gd") # current scene with the airport
const RatingScript := preload("res://scripts/gameplay/passenger_rating.gd") # the rating rules
const HudScript := preload("res://scripts/ui/rating_hud.gd") # the flash colour

# Declaring Default/Const variables
const AISLE_X := -1.315 # plane space: the middle of the aisle
const FLOOR_Y := -0.55 # plane space: just above the cabin floor

# Declaring tracking variables
var _world # fresh airport for each test
var _plane # its plane
var _service # the food service
var _rating # the passenger rating
var _hud # its bar
var _takeoff # the takeoff


func before_test() -> void:
	_world = TestWorld.new()
	_plane = _world.airport.get_node("Plane")
	_service = _plane.get_node("FoodService")
	_rating = _world.airport.get_node("PassengerRating")
	_hud = _rating.get_node("RatingHud")
	_takeoff = _world.airport.get_node("Takeoff")
	await await_millis(50)
	_plane.get_node("Passengers").seat_everyone()


func after_test() -> void:
	_world.close()
	await await_idle_frame()


func _first_seat() -> String:
	## This function gives the seat of the first passenger
	return _plane.get_node("Passengers").passengers[0].seat.name


func _serve(seat_name: String, variety: String = "") -> void:
	## This function has player 1 take a variety from its counter and hand it to the passenger in a seat
	# seat_name: who asked
	# variety: what to hand them, or "" for what they asked for
	if variety == "":
		variety = _service.requests[seat_name].variety
	var item = ServiceMenu.main().kind_of(variety) # which counter
	var at_counter = _service.get_node("%sCounter" % item.capitalize()).global_transform * Vector3(0, 0.05, 0.6)
	var me = get_tree().current_scene.get_node_or_null("1") # already here from an earlier serve
	if me == null:
		me = _world.add_player(1, at_counter)
	else:
		_world.place(me, at_counter)
	_service.take(1, variety) # what choosing in the picker asks the server
	var seat = _plane.get_node("Passengers").seats.get_node(seat_name)
	_world.place(me, _plane.to_global(Vector3(AISLE_X, FLOOR_Y, seat.position.z)))
	await await_millis(50)
	_service.interact(1)


# ---------------- the rules ----------------

func test_starts_at_five() -> void:
	assert_float(_rating.rating).is_equal(5.0)
	assert_str(_hud.get_node("%RatingLabel").text).is_equal("Passenger Rating 5.0 / 5")


func test_how_much_each_request_moves_it() -> void:
	assert_float(RatingScript.change_for(false, 0.0, 35.0)).is_equal(-0.5)
	assert_float(RatingScript.change_for(true, 30.0, 35.0)).is_equal(0.2)
	assert_float(RatingScript.change_for(true, 17.5, 35.0)).is_equal(0.2)
	assert_float(RatingScript.change_for(true, 10.0, 35.0)).is_equal(0.1)


func test_stays_between_zero_and_five() -> void:
	_rating.change(1.0)
	assert_float(_rating.rating).is_equal(5.0)
	_rating.change(-12.0)
	assert_float(_rating.rating).is_equal(0.0)
	_rating.change(0.3)
	assert_float(_rating.rating).is_equal_approx(0.3, 0.001)


# ---------------- requests move it ----------------

func test_a_missed_request_costs_half_a_star() -> void:
	var seat_name = _service.open_request(_first_seat(), "food")
	_service.requests[seat_name].time_left = 0.05
	await await_millis(200)
	assert_float(_rating.rating).is_equal_approx(4.5, 0.001)
	assert_str(_hud.get_node("%RatingLabel").text).is_equal("Passenger Rating 4.5 / 5")
	assert_float(_hud.get_node("%RatingBar").value).is_equal_approx(4.5, 0.001)


func test_serving_fast_wins_more_back() -> void:
	_rating.change(-2.0)
	var seat_name = _service.open_request(_first_seat(), "water")
	await _serve(seat_name)
	assert_float(_rating.rating).is_equal_approx(3.2, 0.001)


func test_serving_slowly_wins_a_little_back() -> void:
	_rating.change(-2.0)
	var seat_name = _service.open_request(_first_seat(), "food")
	_service.requests[seat_name].time_left = 5.0
	await _serve(seat_name)
	assert_float(_rating.rating).is_equal_approx(3.1, 0.001)


func test_the_wrong_item_costs_a_quarter_star_each_time() -> void:
	var seat_name = _service.open_request(_first_seat(), "", "milk")
	await _serve(seat_name, "orange_juice")
	assert_float(_rating.rating).is_equal_approx(4.75, 0.001)
	assert_bool(_service.requests.has(seat_name)).is_true()
	await _serve(seat_name, "red_chips")
	assert_float(_rating.rating).is_equal_approx(4.5, 0.001)


func test_a_late_joiner_gets_the_rating_without_a_flash() -> void:
	_rating._apply_state(2.5)
	assert_float(_rating.rating).is_equal(2.5)
	assert_str(_hud.get_node("%RatingLabel").text).is_equal("Passenger Rating 2.5 / 5")
	assert_bool(_hud.get_node("%RatingPanel").modulate.is_equal_approx(Color(1, 1, 1))).is_true()


# ---------------- the bar ----------------

func test_bar_shows_from_the_takeoff_on() -> void:
	var panel = _hud.get_node("%RatingPanel")
	assert_bool(panel.visible).is_false()
	_takeoff.phase = _takeoff.Phase.TAKEOFF
	_takeoff.phase_changed.emit(_takeoff.Phase.TAKEOFF)
	assert_bool(panel.visible).is_true()


func test_bar_goes_green_to_yellow_to_red() -> void:
	var bar: PixelMeter = _hud.get_node("%RatingBar")
	assert_that(bar.current_color()).is_equal(UiPalette.GOOD)
	_rating.change(-2.5)
	assert_that(bar.current_color()).is_equal(UiPalette.WARN)
	_rating.change(-1.5)
	assert_that(bar.current_color()).is_equal(UiPalette.BAD)


func test_bar_flashes_red_on_a_drop_only() -> void:
	var panel = _hud.get_node("%RatingPanel")
	_rating.change(-0.5)
	assert_bool(panel.modulate.is_equal_approx(HudScript.FLASH_COLOR)).is_true()

	# going back up does not flash, and the flash fades out
	await await_millis(1000)
	assert_bool(panel.modulate.is_equal_approx(Color(1, 1, 1))).is_true()
	_rating.change(0.2)
	assert_bool(panel.modulate.is_equal_approx(Color(1, 1, 1))).is_true()
