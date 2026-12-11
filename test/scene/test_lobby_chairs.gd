extends GdUnitTestSuite
## The lobby's airport chairs (scenes/props/airport_chair.tscn) without a network: solid, four seats facing away
## from the backrest, sitting and getting up through the same Seat code as the plane, and emptying a seat locally
## when the waiting room is put away. Also checks the lobby places eight of them and the vending machine is solid.

# Getting References for the helpers
const TestWorld := preload("res://test/helpers/test_world.gd") # current scene, no airport
const CHAIR_SCENE := preload("res://scenes/props/airport_chair.tscn") # one chair unit

# Declaring tracking variables
var _world # fresh world for each test
var _chair: Node3D # the chair in it


func before_test() -> void:
	_world = TestWorld.new(false)
	_chair = CHAIR_SCENE.instantiate()
	_world.root.add_child(_chair)
	await await_millis(50)


func after_test() -> void:
	Input.action_release("jump")
	_world.close()
	await await_idle_frame()


func _seats() -> Array[Seat]:
	## This function lists the chair's seats
	var seats: Array[Seat] = []
	for node in _chair.get_node("Seats").get_children():
		seats.append(node as Seat)
	return seats


func _sit(seat: Seat) -> Node3D:
	## This function adds our player in front of a seat and sits them in it
	# seat: the seat to use
	var me = _world.add_player(1, seat.exit_transform().origin)
	await await_millis(50)
	seat.interact(1)
	await await_millis(50)
	return me


func test_the_chair_is_solid_and_two_sided() -> void:
	var collision: CollisionShape3D = _chair.get_node("Body/Collision")
	var shape := collision.shape as ConcavePolygonShape3D
	assert_object(shape).is_not_null()
	assert_bool(shape.backface_collision).is_true()
	assert_int(shape.get_faces().size()).is_greater(0)


func test_four_seats_face_away_from_the_backrest_and_stand_up_clear_of_it() -> void:
	var seats = _seats()
	assert_int(seats.size()).is_equal(4)
	for seat in seats:
		# the backrest runs along the chair's middle (x = 0): each seat faces out, and its exit point is past the edge
		var out = signf(seat.position.x)
		assert_float(seat.basis.z.x).override_failure_message("%s faces the backrest" % seat.name).is_equal_approx(out, 0.001)
		assert_float(absf(_chair.to_local(seat.exit_transform().origin).x)).is_greater(1.1)


func test_sitting_and_getting_up_use_the_seat_code() -> void:
	var seat: Seat = _seats()[0]
	var me = await _sit(seat)
	assert_object(me.seat).is_same(seat)
	assert_int(seat.occupant).is_equal(1)
	assert_vector(me.global_position).is_equal_approx(seat.sit_transform().origin, Vector3.ONE * 0.01)

	Input.action_press("jump")
	await await_millis(50)
	Input.action_release("jump")
	await await_millis(50)
	assert_object(me.seat).is_null()
	assert_int(seat.occupant).is_equal(0)


func test_a_taken_seat_offers_nothing() -> void:
	var seat: Seat = _seats()[0]
	await _sit(seat)
	var other = _world.add_player(2, seat.exit_transform().origin)
	assert_str(seat.get_prompt(other)).is_empty()


func test_release_here_gets_the_player_up_without_the_network() -> void:
	var seat: Seat = _seats()[1]
	var me = await _sit(seat)
	seat.release_here()
	assert_object(me.seat).is_null()
	assert_int(seat.occupant).is_equal(0)
	assert_vector(me.global_position).is_equal_approx(seat.exit_transform().origin, Vector3.ONE * 0.01)


func test_the_lobby_has_eight_chairs_and_a_solid_vending_machine() -> void:
	var lobby: Node = auto_free(load("res://scenes/levels/lobby.tscn").instantiate())
	var chairs = lobby.get_node("LobbyRoom/Chairs").get_children()
	assert_int(chairs.size()).is_equal(8)
	for chair in chairs:
		assert_str(chair.scene_file_path).is_equal(CHAIR_SCENE.resource_path)
		assert_vector(chair.scale).is_equal(Vector3.ONE) # a scaled chair would scale the seated player too
	assert_object(lobby.get_node("LobbyRoom/UpgradeShop/Body/Collision").shape).is_not_null()
	assert_bool(lobby.get_node("LobbyRoom/UpgradeShop/Sign").sharp).is_true()
