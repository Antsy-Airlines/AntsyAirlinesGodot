extends GdUnitTestSuite
## Storms and night flights in the real airport without a network: the forecast stays clear in tests unless
## forced, a storm is overcast on the ground and builds once the plane is flying, lightning flashes and fades,
## a night round swaps in moonlight and night lights, and the airport's own sky settings are never changed.

# Getting References for the helpers
const TestWorld := preload("res://test/helpers/test_world.gd") # current scene with the airport
const Weather := preload("res://scripts/polish/weather.gd")

# Declaring tracking variables
var _world # fresh airport for each test
var _takeoff
var _weather


func _load(storm: int, night: int = 0) -> void:
	Weather.forced_storm = storm
	Weather.forced_night = night
	_world = TestWorld.new()
	_takeoff = _world.airport.get_node("Takeoff")
	_weather = _world.airport.get_node("Weather")
	await await_millis(50)


func after_test() -> void:
	Weather.forced_storm = -1
	Weather.forced_night = -1
	if _world != null:
		_world.close()
		_world = null
	await await_idle_frame()


func _fly(seconds: float) -> void:
	## This function takes off and skips to some seconds into the flight
	_world.airport.get_node("Plane").shift_handle.interact(1)
	_takeoff.time_in = _takeoff.roll_time + _takeoff.climb_time - 0.01
	await await_millis(100)
	_world.airport.get_node("FlightLoop").time_flying = seconds
	await await_millis(50)


func test_tests_stay_clear_unless_forced() -> void:
	await _load(-1)
	assert_bool(_weather.storm).is_false()
	assert_bool(_weather.night).is_false()
	assert_float(_weather.storm_level).is_equal(0.0)
	assert_object(_weather.night_lights).is_null()


func test_storm_is_overcast_on_the_ground_without_touching_the_airport_sky() -> void:
	await _load(1)
	var world_env = _world.airport.get_node("WorldEnvironment")
	assert_bool(_weather.storm).is_true()
	assert_float(_weather.storm_level).is_equal(Weather.AIRPORT_LEVEL)
	assert_bool(_weather.ground_rain.emitting).is_true()
	assert_object(world_env.environment).is_not_same(load("res://assets/env/airport_day.tres"))
	assert_object(load("res://assets/env/airport_day.tres").sky.sky_material).is_not_instanceof(ShaderMaterial)


func test_storm_builds_in_flight_and_rains_past_the_plane() -> void:
	await _load(1)
	await _fly(0.0)
	assert_float(_weather.storm_level).is_less(0.5)
	await _fly(_weather.storm_delay + _weather.storm_build + 1.0)
	assert_float(_weather.storm_level).is_equal(1.0)
	await await_millis(50)
	for rain in _weather.flight_rain:
		assert_bool(rain.emitting).is_true()
	assert_bool(_weather.ground_rain.emitting).is_false()
	var env = _world.airport.get_node("WorldEnvironment").environment
	assert_object(env.sky.sky_material).is_instanceof(ShaderMaterial)


func test_lightning_flashes_then_fades() -> void:
	await _load(1)
	await _fly(_weather.storm_delay + _weather.storm_build + 1.0)
	_weather._next_strike = 99.0
	_weather.strike(300.0)
	assert_int(_weather.strikes).is_greater_equal(1)
	assert_float(_weather.flash).is_greater(0.3)
	assert_bool(_weather.bolt.visible).is_true()
	_weather._next_strike = 99.0
	await await_millis(1500)
	assert_float(_weather.flash).is_less(0.02)
	assert_bool(_weather.bolt.visible).is_false()


func test_flash_curve_flickers_and_fades() -> void:
	assert_float(Weather.flash_curve(-1.0)).is_equal(0.0)
	assert_float(Weather.flash_curve(0.02)).is_equal(1.0)
	assert_float(Weather.flash_curve(0.1)).is_less(0.5)
	assert_float(Weather.flash_curve(0.15)).is_greater(0.5)
	assert_float(Weather.flash_curve(1.0)).is_less(0.01)


func test_storm_sounds_are_made_from_noise() -> void:
	var sounds = preload("res://scripts/polish/weather_sounds.gd")
	var rain = sounds.rain()
	assert_int(rain.loop_mode).is_equal(AudioStreamWAV.LOOP_FORWARD)
	assert_int(rain.data.size()).is_greater(20000)
	assert_int(sounds.thunder().size()).is_equal(3)


func test_windows_get_wet_and_the_drops_blow_back_in_flight() -> void:
	await _load(1)
	await await_millis(100)
	assert_int(_weather.windows.size()).is_greater(3)
	var pane = _weather.windows[0]
	assert_float(pane.get_instance_shader_parameter("rain")).is_equal_approx(Weather.AIRPORT_LEVEL, 0.01)
	assert_float(_weather.window_flow).is_equal(0.0)
	await _fly(_weather.storm_delay + _weather.storm_build + 1.0)
	_weather.window_flow = 0.99
	await await_millis(100)
	assert_float(pane.get_instance_shader_parameter("rain")).is_equal(1.0)
	assert_float(pane.get_instance_shader_parameter("flow")).is_equal(1.0)


func test_dry_weather_leaves_the_windows_dry() -> void:
	await _load(0)
	await await_millis(100)
	assert_array(_weather.windows).is_empty()


func test_night_has_moonlight_stars_and_lights() -> void:
	var day_energy := 1.25 # the airport's golden-hour sun (airport.tscn)
	await _load(0, 1)
	await await_millis(100)
	var sun = _world.airport.get_node("Sun")
	var env = _world.airport.get_node("WorldEnvironment").environment
	assert_bool(_weather.night).is_true()
	assert_float(sun.light_energy).is_less(day_energy * 0.5)
	assert_float(sun.light_color.b).is_greater(sun.light_color.r)
	assert_float(env.sky.sky_material.get_shader_parameter("night")).is_equal(1.0)
	assert_object(_weather.ground_rain).is_null() # no storm: nothing rain-related is made
	var lights = _weather.night_lights
	assert_int(lights.floodlights.size()).is_equal(3)
	assert_int(lights.strobes.size()).is_equal(2)
	assert_bool(lights.runway_lights.is_empty()).is_false()
	# the strobes only flash once the plane is rolling
	await await_millis(1300)
	for strobe in lights.strobes:
		assert_bool(strobe.visible).is_false()


func test_night_carries_into_the_flight() -> void:
	await _load(0, 1)
	await _fly(30.0)
	var env = _world.airport.get_node("WorldEnvironment").environment
	assert_object(env.sky.sky_material).is_instanceof(ShaderMaterial)
	assert_float(env.fog_light_color.v).is_less(0.2)
	# the floodlights stayed behind with the airport, the plane's lights came along
	assert_bool(_weather.night_lights.floodlights[0].is_visible_in_tree()).is_false()
	assert_bool(_weather.night_lights.beacon.is_visible_in_tree()).is_true()


func test_night_storm_together() -> void:
	await _load(1, 1)
	await _fly(_weather.storm_delay + _weather.storm_build + 1.0)
	var sky = _world.airport.get_node("WorldEnvironment").environment.sky.sky_material
	assert_float(sky.get_shader_parameter("night")).is_equal(1.0)
	assert_float(sky.get_shader_parameter("storm")).is_equal(1.0)
	assert_bool(_weather.flight_rain[0].emitting).is_true()
