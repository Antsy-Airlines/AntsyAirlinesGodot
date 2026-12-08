extends GdUnitTestSuite
## Turbulence in the real airport without a network: the altitude control on the cockpit console, shaking the
## camera, draining Integrity and lowering the rating while it lasts, climbing out of it at the control, the climb
## pausing when the pilot walks off, throwing passengers out of their seats, and the director starting it.

# Getting References for the helpers
const TestWorld := preload("res://test/helpers/test_world.gd") # current scene with the airport

# Declaring Default/Const variables
const AT_CONTROL := Vector3(-1.6, -0.55, 11.8) # plane space: standing in the cockpit at the altitude control
const FAR_AWAY := Vector3(-1.315, -0.55, 0.0) # plane space: down the aisle, nowhere near it

# Declaring tracking variables
var _world # fresh airport for each test
var _plane # its plane
var _rough # the turbulence (the altitude control)
var _integrity # the integrity
var _rating # the passenger rating


func before_test() -> void:
	_world = TestWorld.new()
	_plane = _world.airport.get_node("Plane")
	_rough = _plane.get_node("Turbulence")
	_integrity = _world.airport.get_node("Integrity")
	_rating = _world.airport.get_node("PassengerRating")
	await await_idle_frame()


func after_test() -> void:
	_world.close()
	await await_idle_frame()


func _pilot() -> Node3D:
	## This function adds our player standing at the altitude control
	return _world.add_player(1, _plane.to_global(AT_CONTROL))


# ---------------- the control ----------------

func test_the_control_is_on_the_cockpit_console() -> void:
	var spot = _plane.to_local(_rough.global_position)
	var shift = _plane.to_local(_plane.get_node("antsy-airplane/Fuselage/ShiftHandle").global_position)
	assert_float(spot.distance_to(shift)).is_less(1.5) # beside the engine handle
	assert_float(spot.y).is_greater(0.0) # up on the console, not on the floor


func test_the_altitude_label_reads_the_right_way_from_the_pilots_seat() -> void:
	var label: Label3D = null
	for child in _rough.get_children():
		if child is Label3D and child.text == "ALTITUDE":
			label = child
	assert_object(label).is_not_null()
	# a Label3D reads the right way round from its +z side, so that side must face the pilot
	var to_pilot = _plane.to_global(AT_CONTROL) - label.global_position
	assert_float(to_pilot.dot(label.global_basis.z)).is_greater(0.0)


func test_calm_at_the_start_with_nothing_to_do() -> void:
	var me = _pilot()
	assert_bool(_rough.active).is_false()
	assert_str(_rough.get_prompt(me)).is_equal("")
	assert_bool(_rough._warning.visible).is_false()


# ---------------- while it lasts ----------------

func test_starting_shows_the_warning_and_offers_the_climb() -> void:
	var me = _pilot()
	assert_bool(_rough.start()).is_true()
	await await_idle_frame()
	assert_bool(_rough._warning.visible).is_true()
	assert_str(_rough._warning.text).starts_with("TURBULENCE!")
	assert_str(_rough.get_prompt(me)).is_equal("Press E to climb out of the turbulence")
	assert_bool(_rough.can_interact(me)).is_true()


func test_shakes_the_camera_and_puts_it_back() -> void:
	_pilot()
	await await_idle_frame()
	var cam = _world.root.get_viewport().get_camera_3d()
	assert_object(cam).is_not_null() # our player's camera
	_rough.start()
	await await_millis(150)
	assert_float(absf(cam.h_offset) + absf(cam.v_offset)).is_greater(0.0)
	_rough._set_active(false)
	await await_millis(50)
	assert_float(cam.h_offset).is_equal(0.0)
	assert_float(cam.v_offset).is_equal(0.0)


func test_drains_integrity_and_scares_the_passengers() -> void:
	_rough.drain_per_sec = 20.0
	_rough.scare_every = 0.1
	_rough.start()
	await await_millis(300)
	assert_float(_integrity.integrity).is_less(100.0)
	assert_float(_rating.rating).is_less(5.0)


# ---------------- climbing out ----------------

func test_climbing_at_the_control_ends_it() -> void:
	var me = _pilot()
	_rough.climb_time = 0.3
	_rough.start()
	_rough.interact(1)
	assert_int(_rough.pilot_id).is_equal(1)
	assert_str(_rough.get_prompt(me)).starts_with("Climbing")
	await await_millis(600)
	assert_bool(_rough.active).is_false()
	assert_int(_rough.pilot_id).is_equal(0)


func test_e_again_stops_climbing() -> void:
	_pilot()
	_rough.start()
	_rough.interact(1)
	_rough.interact(1)
	assert_int(_rough.pilot_id).is_equal(0)
	assert_bool(_rough.active).is_true()


func test_only_one_pilot_at_a_time() -> void:
	_pilot()
	var other = _world.add_player(2, _plane.to_global(AT_CONTROL + Vector3(0.3, 0, 0)))
	_rough.start()
	_rough.interact(1)
	assert_str(_rough.get_prompt(other)).is_equal("")
	_rough.interact(2)
	assert_int(_rough.pilot_id).is_equal(1)


func test_walking_off_pauses_the_climb_and_keeps_the_progress() -> void:
	var me = _pilot()
	_rough.start()
	_rough.interact(1)
	await await_millis(300)
	_world.place(me, _plane.to_global(FAR_AWAY))
	await await_millis(100)
	assert_int(_rough.pilot_id).is_equal(0)
	assert_bool(_rough.active).is_true()
	assert_float(_rough.progress).is_greater(0.1)


# ---------------- throwing passengers out ----------------

func test_rough_air_throws_one_passenger_out_early_in_the_flight() -> void:
	var escort = _plane.get_node("PassengerEscort")
	_plane.get_node("Passengers").seat_everyone()
	assert_int(_rough.knock_count()).is_equal(_rough.knock_early)
	_rough.start()
	assert_int(escort.out.size()).is_equal(1)
	for seat_name in escort.out:
		assert_bool(escort.out[seat_name].knocked).is_true()


func test_later_in_the_flight_it_throws_out_more() -> void:
	var escort = _plane.get_node("PassengerEscort")
	var director = _world.airport.get_node("ChallengeDirector")
	_plane.get_node("Passengers").seat_everyone()
	director.time_flying = director.ramp_time * _rough.LATE_FROM
	assert_int(_rough.knock_count()).is_equal(_rough.knock_late)
	_rough.start()
	assert_int(escort.out.size()).is_equal(_rough.knock_late)


func test_nobody_seated_means_nobody_thrown_out() -> void:
	# at the start nobody has boarded yet
	var escort = _plane.get_node("PassengerEscort")
	assert_bool(_rough.start()).is_true()
	assert_int(escort.out.size()).is_equal(0)


# ---------------- for the director ----------------

func test_the_director_can_start_it_once_at_a_time() -> void:
	assert_bool(_rough.can_start()).is_true()
	assert_int(_rough.active_count()).is_equal(0)
	assert_bool(_rough.start()).is_true()
	assert_int(_rough.active_count()).is_equal(1)
	assert_bool(_rough.can_start()).is_false()
	assert_bool(_rough.start()).is_false()


func test_a_late_joiner_gets_the_air() -> void:
	_rough._apply_state(true, 1.5, 3, 1.0)
	assert_bool(_rough.active).is_true()
	assert_float(_rough.progress).is_equal(1.5)
	assert_int(_rough.pilot_id).is_equal(3)
