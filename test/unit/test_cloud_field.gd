extends GdUnitTestSuite
## Cloud field: clouds never land on the plane's path, and come in closer as the clouds close in.

const CloudField := preload("res://scripts/flight/cloud_field.gd")


func test_clouds_keep_clear_of_the_plane() -> void:
	var field = auto_free(CloudField.new())
	for i in 300:
		var spot: Vector3 = field._spot(500.0, 0.0)
		assert_float(Vector2(spot.x, spot.y).length()).is_greater_equal(field.clearance)
		assert_float(spot.z).is_equal(500.0)


func test_closed_in_clouds_pass_nearer_but_still_clear() -> void:
	var field = auto_free(CloudField.new())
	var nearest := 1e9
	for i in 400:
		var spot: Vector3 = field._spot(500.0, 1.0)
		var d := Vector2(spot.x, spot.y).length()
		assert_float(d).is_greater_equal(field.min_clearance)
		nearest = minf(nearest, d)
	assert_float(nearest).is_less(field.clearance)


func test_weather_tint_without_a_material_is_harmless() -> void:
	var field = auto_free(CloudField.new())
	field.set_weather_tint(Color.GRAY, Color.DIM_GRAY, 1.2)
