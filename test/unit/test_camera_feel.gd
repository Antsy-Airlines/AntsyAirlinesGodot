extends GdUnitTestSuite
## Camera feel: trauma decays, big hits jolt more than small ones, and the shake can be switched off.

const CameraFeel := preload("res://scripts/polish/camera_feel.gd")


func _make():
	var feel = auto_free(CameraFeel.new())
	add_child(feel) # headless: _ready connects nothing and _process stays off
	return feel


func after_test() -> void:
	CameraFeel.strength = 1.0


func test_trauma_decays_to_nothing() -> void:
	var feel = _make()
	feel.add_trauma(0.8)
	assert_float(feel.trauma).is_equal_approx(0.8, 0.0001)
	for i in 30:
		feel._process(0.1)
	assert_float(feel.trauma).is_equal(0.0)
	assert_vector(feel.shake_angles()).is_equal(Vector3.ZERO)


func test_trauma_is_capped_at_one() -> void:
	var feel = _make()
	feel.add_trauma(0.7)
	feel.add_trauma(0.7)
	assert_float(feel.trauma).is_equal(1.0)


func test_big_hits_jolt_more_than_small_ones() -> void:
	var feel = _make()
	feel._on_integrity_changed(90.0, -1.0) # a drain tick: nothing
	assert_float(feel.trauma).is_equal(0.0)
	feel._on_integrity_changed(75.0, -25.0) # the door's big hit
	var big = feel.trauma
	feel.trauma = 0.0
	feel._on_integrity_changed(70.0, -5.0)
	assert_float(feel.trauma).is_less(big)
	assert_float(feel.trauma).is_greater(0.0)


func test_takeoff_kicks_the_fov_and_flying_settles_it() -> void:
	var feel = _make()
	feel._on_phase_changed(1)
	for i in 40:
		feel._process(0.1)
	assert_float(feel.fov_kick).is_greater(CameraFeel.FOV_KICK * 0.9)
	feel._on_phase_changed(2)
	for i in 120:
		feel._process(0.1)
	assert_float(feel.fov_kick).is_less(0.1)


func test_strength_zero_turns_the_shake_off() -> void:
	var feel = _make()
	CameraFeel.strength = 0.0
	feel.add_trauma(1.0)
	feel._time = 3.7
	assert_vector(feel.shake_angles()).is_equal(Vector3.ZERO)
