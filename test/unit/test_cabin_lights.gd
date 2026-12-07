extends GdUnitTestSuite
## Cabin lights: the rig is built, holds steady normally, and flickers while the electrical box is broken.

const CabinLights := preload("res://scripts/polish/cabin_lights.gd")

# a stand-in for the electrical box and turbulence: only the flags the lights read
class Flags extends Node:
	var broken: bool = false
	var active: bool = false


func _make() -> Array:
	var flags := Flags.new()
	var lights = auto_free(CabinLights.new())
	lights.electrical_box = flags
	lights.turbulence = flags
	add_child(lights) # headless: _ready skips building
	lights._build()
	return [lights, flags]


func test_builds_ceiling_lights_exit_sign_and_probe() -> void:
	var pair = _make()
	var lights = pair[0]
	assert_int(lights.cabin_lights.size()).is_equal(CabinLights.CABIN_LIGHT_Z.size())
	assert_object(lights.get_node_or_null("ExitSign")).is_not_null()
	var probe = lights.get_node_or_null("CabinProbe") as ReflectionProbe
	assert_object(probe).is_not_null()
	assert_bool(probe.interior).is_true()
	pair[1].free()


func test_lights_steady_when_nothing_is_wrong() -> void:
	var pair = _make()
	var lights = pair[0]
	lights._process(0.1)
	for light in lights.cabin_lights:
		assert_float(light.light_energy).is_equal_approx(lights.cabin_energy, 0.0001)
	pair[1].free()


func test_lights_flicker_while_the_box_is_broken() -> void:
	var pair = _make()
	var lights = pair[0]
	pair[1].broken = true
	var dimmest := 999.0
	for i in 60:
		lights._process(0.05)
		dimmest = minf(dimmest, lights.cabin_lights[0].light_energy)
	assert_float(dimmest).is_less(lights.cabin_energy * 0.9)
	pair[1].broken = false
	lights._process(0.05)
	assert_float(lights.cabin_lights[0].light_energy).is_equal_approx(lights.cabin_energy, 0.0001)
	pair[1].free()


class FakeIntegrity extends Node:
	var integrity: float = 100.0


func test_cabin_turns_red_as_integrity_runs_low() -> void:
	var pair = _make()
	var lights = pair[0]
	var integ := FakeIntegrity.new()
	lights.integrity = integ
	assert_float(lights.alert_level()).is_equal(0.0)
	integ.integrity = 20.0
	assert_float(lights.alert_level()).is_equal_approx(0.5, 0.0001)
	lights._process(0.1)
	var c: Color = lights.cabin_lights[0].light_color
	assert_float(c.g).is_less(CabinLights.WARM.g)
	integ.free()
	pair[1].free()


func test_danger_vignette_follows_integrity() -> void:
	var vignette = auto_free(preload("res://scripts/polish/danger_vignette.gd").new())
	var integ := FakeIntegrity.new()
	vignette.integrity = integ
	add_child(vignette)
	assert_float(vignette.target_danger()).is_equal(0.0)
	integ.integrity = 0.0
	assert_float(vignette.target_danger()).is_equal(1.0)
	integ.free()
