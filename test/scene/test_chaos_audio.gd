extends GdUnitTestSuite
## Chaos sounds in the real airport without a network: alarms at the door and the electrical box while they are
## going, the rumble in rough air, the request chime, the gear warning on the approach, and the flight music.

# Getting References for the helpers
const TestWorld := preload("res://test/helpers/test_world.gd") # current scene with the airport

# Declaring tracking variables
var _world # fresh airport for each test
var _audio # the chaos audio
var _takeoff # the takeoff
var _plane # the plane


func before_test() -> void:
	_world = TestWorld.new()
	_audio = _world.airport.get_node("ChaosAudio")
	_takeoff = _world.airport.get_node("Takeoff")
	_plane = _world.airport.get_node("Plane")
	await await_idle_frame()


func after_test() -> void:
	_world.close()
	await await_idle_frame()


func _fly() -> void:
	_takeoff.phase = _takeoff.Phase.FLYING


func test_quiet_while_parked() -> void:
	_plane.get_node("EmergencyDoor").burst_open()
	await await_idle_frame()
	await await_idle_frame()
	assert_bool(_audio.on.get("door", false)).is_false()
	assert_bool(_audio.on.get("music", false)).is_false()


func test_the_sounds_are_on_the_sfx_and_music_buses() -> void:
	assert_int(AudioServer.get_bus_index("SFX")).is_greater(0)
	assert_int(AudioServer.get_bus_index("Music")).is_greater(0)
	assert_str(String(_audio._door_player.bus)).is_equal("SFX")
	assert_str(String(_audio._music.bus)).is_equal("Music")


func test_the_door_alarm_sounds_at_the_door_while_it_is_open() -> void:
	_fly()
	var door = _plane.get_node("EmergencyDoor")
	door.burst_open()
	await await_idle_frame()
	await await_idle_frame()
	assert_bool(_audio.on["door"]).is_true()
	assert_object(_audio._door_player.stream).is_same(_audio.door_alarm)
	assert_float(_audio._door_player.position.distance_to(door.doorway)).is_less(0.01)
	door.shut()
	await await_idle_frame()
	await await_idle_frame()
	assert_bool(_audio.on["door"]).is_false()


func test_the_electrical_alarm_sounds_at_the_box_while_it_is_broken() -> void:
	_fly()
	var box = _plane.get_node("ElectricalBox")
	box.start()
	await await_idle_frame()
	await await_idle_frame()
	assert_bool(_audio.on["box"]).is_true()
	assert_object(_audio._box_player.get_parent()).is_same(box)


func test_rough_air_rumbles() -> void:
	_fly()
	_plane.get_node("Turbulence").start()
	await await_idle_frame()
	await await_idle_frame()
	assert_bool(_audio.on["rumble"]).is_true()
	assert_object(_audio._rumble.stream).is_same(_audio.turbulence_rumble)


func test_a_new_request_chimes() -> void:
	_fly()
	await await_idle_frame()
	_audio._chimes.stream = null
	var food = _plane.get_node("FoodService")
	food.requests["Row1L"] = {"item": "food", "time_left": 30.0}
	await await_idle_frame()
	await await_idle_frame()
	assert_object(_audio._chimes.stream).is_same(_audio.request_chime)


func test_the_music_plays_in_flight() -> void:
	_fly()
	await await_idle_frame()
	await await_idle_frame()
	assert_bool(_audio.on["music"]).is_true()
	assert_object(_audio._music.stream).is_same(_audio.flight_music)


func test_the_approach_chimes_and_warns_while_the_gear_is_up() -> void:
	_fly()
	var landing = _plane.get_node("Landing")
	_plane.landing_gear._apply_state(false)
	landing.begin_approach()
	await await_idle_frame()
	assert_object(_audio._chimes.stream).is_same(_audio.approach_chime)
	assert_bool(_audio.on.get("gear", false)).is_false() # not yet: the runway is still far

	landing.time_left = 20.0
	await await_idle_frame()
	await await_idle_frame()
	assert_bool(_audio.on["gear"]).is_true()
	landing.lower_gear()
	await await_idle_frame()
	await await_idle_frame()
	assert_bool(_audio.on["gear"]).is_false()


func test_a_safe_touchdown_plays_the_jingle() -> void:
	_fly()
	var landing = _plane.get_node("Landing")
	landing.wind_max = 0.0
	landing.begin_approach()
	landing.offset = 0.0
	landing.touch_down()
	assert_object(_audio._chimes.stream).is_same(_audio.landed_jingle)


func test_every_loop_is_set_to_loop() -> void:
	for stream in [_audio.door_alarm, _audio.electrical_alarm, _audio.turbulence_rumble, _audio.gear_warning, _audio.flight_music]:
		assert_bool(stream.loop).is_true()
	for stream in [_audio.request_chime, _audio.approach_chime, _audio.landed_jingle]:
		assert_bool(stream.loop).is_false()
