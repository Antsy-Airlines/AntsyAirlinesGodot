extends GdUnitTestSuite
## Plane effects: each one switches on with the challenge that drives it and off again after.

const PlaneVfx := preload("res://scripts/polish/plane_vfx.gd")


class Fake extends Node3D:
	var broken: bool = false
	var active: bool = false
	var doorway: Vector3 = Vector3(0.9, 0.0, -1.88)
	var integrity: float = 100.0
	var has_crashed: bool = false
	var speed: float = 0.0
	var max_speed: float = 6.0


func _make() -> Array:
	var fake := Fake.new()
	add_child(fake)
	var vfx = PlaneVfx.new()
	vfx.electrical_box = fake
	vfx.emergency_door = fake
	vfx.turbulence = fake
	vfx.integrity = fake
	vfx.propellers = fake
	add_child(vfx) # headless: _ready skips building
	vfx.build()
	return [vfx, fake]


func _close(pair: Array) -> void:
	pair[0].free()
	pair[1].free()


func test_everything_is_off_on_a_calm_flight() -> void:
	var pair = _make()
	var vfx = pair[0]
	vfx._process(0.1)
	assert_bool(vfx.box_smoke.emitting).is_false()
	assert_bool(vfx.door_wind.emitting).is_false()
	assert_bool(vfx.engine_smoke.emitting).is_false()
	assert_bool(vfx.engine_fire.emitting).is_false()
	for v in vfx.vapor:
		assert_bool(v.emitting).is_false()
	for d in vfx.prop_discs:
		assert_bool(d.visible).is_false()
	_close(pair)


func test_challenges_switch_their_effects_on() -> void:
	var pair = _make()
	var vfx = pair[0]
	var fake = pair[1]
	fake.broken = true
	fake.active = true
	fake.speed = fake.max_speed
	vfx._process(0.1)
	assert_bool(vfx.box_smoke.emitting).is_true()
	assert_bool(vfx.door_wind.emitting).is_true()
	assert_bool(vfx.door_paper.emitting).is_true()
	for v in vfx.vapor:
		assert_bool(v.emitting).is_true()
	for d in vfx.prop_discs:
		assert_bool(d.visible).is_true()
	_close(pair)


func test_engine_smokes_then_burns_as_integrity_drops() -> void:
	var pair = _make()
	var vfx = pair[0]
	var fake = pair[1]
	fake.integrity = 25.0
	vfx._process(0.1)
	assert_bool(vfx.engine_smoke.emitting).is_true()
	assert_bool(vfx.engine_fire.emitting).is_false()
	fake.integrity = 5.0
	vfx._process(0.1)
	assert_bool(vfx.engine_fire.emitting).is_true()
	_close(pair)
