extends GdUnitTestSuite
## Cabin sway: passengers' bodies rock in rough air and go back exactly to rest afterwards.

const CabinSway := preload("res://scripts/polish/cabin_sway.gd")


class Rough extends Node:
	var active: bool = false


func test_bodies_rock_in_rough_air_and_settle_back() -> void:
	var rough := Rough.new()
	var passengers := Node3D.new()
	var passenger := Node3D.new()
	var body := Node3D.new()
	body.name = "CharacterMesh"
	body.rotation = Vector3(0, 0.5, 0)
	passenger.add_child(body)
	passengers.add_child(passenger)
	var sway = CabinSway.new()
	sway.turbulence = rough
	sway.passengers = passengers
	add_child(sway)
	add_child(rough)
	add_child(passengers)

	rough.active = true
	var moved := false
	for i in 30:
		sway._process(0.1)
		if not body.rotation.is_equal_approx(Vector3(0, 0.5, 0)):
			moved = true
	assert_bool(moved).is_true()
	assert_float(body.rotation.y).is_equal_approx(0.5, 0.0001)

	rough.active = false
	for i in 30:
		sway._process(0.1)
	assert_vector(body.rotation).is_equal_approx(Vector3(0, 0.5, 0), Vector3.ONE * 0.0001)
	sway.free()
	rough.free()
	passengers.free()
