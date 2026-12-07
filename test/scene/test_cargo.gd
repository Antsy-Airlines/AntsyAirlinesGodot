extends GdUnitTestSuite
## Cargo in the real airport without a network: picking up, dropping, loading, heavy crates and their edge cases.
## cargo.interact(id) is what the server runs when player <id> presses E (through their Interactor).

# Getting References for the helpers
const TestWorld := preload("res://test/helpers/test_world.gd") # current scene with the airport
const ManagerScript := preload("res://scripts/gameplay/cargo_manager.gd") # the cargo constants

# Declaring Default/Const variables
const FACE_OUT := 90.0 # yaw that faces +x
const INSIDE_STAND := 1.5 # metres behind the cabin middle to stand, facing +x (towards the cockpit) so drops land inside
const GLASS_X := -75.65 # inside face of the terminal's glass front
const GLASS_Z := -46.0 # a stretch of the glass front with no door or furniture next to it

# Declaring tracking variables
var _world # fresh airport for each test
var _cargo # its cargo manager
var _counts: Array # every "loaded/total" the manager announced


func before_test() -> void:
	_world = TestWorld.new()
	_cargo = _world.cargo()
	_counts = []
	_cargo.cargo_changed.connect(func(l, t): _counts.append("%d/%d" % [l, t]))
	await await_millis(50)


func after_test() -> void:
	_world.close()
	await await_idle_frame()


func _zone() -> Node3D:
	## This function gives the marker in the middle of the cabin floor
	return _world.airport.get_node("Plane/InsideZone")


func _inside(along: float = 0.0) -> Vector3:
	## This function gives a spot on the cabin floor, read from the level so moving the plane does not break tests
	# along: metres from the middle towards the cockpit (negative goes back towards the cargo door)
	return _zone().to_global(Vector3(0, 0.05, along))


func _inside_back() -> Vector3:
	## This function gives a spot just behind the cabin middle (stand there facing +x to drop inside)
	return _inside() + Vector3(-INSIDE_STAND, 0, 0)


func _next_to(crate_name: String, side: float = -1.0) -> Vector3:
	## This function gives a spot to stand beside a crate, on its -x side (or +x with side = 1)
	# crate_name: which crate
	# side: -1 for the -x side, 1 for the +x side
	var crate = _world.crate(crate_name)
	var gap = 1.5 if crate.heavy else 1.0
	return crate.global_position + Vector3(gap * side, 0.03, 0)


func _prompt() -> String:
	## This function gives the E hint our own player (1) sees right now
	return _world.root.get_node("1/Interactor").prompt


func _floor_under(spot: Vector3) -> float:
	## This function gives the floor height under a spot
	# spot: point to look under
	var query = PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 2, spot + Vector3.DOWN * 4)
	# skipping players, so the ray only finds the floor
	for node in _world.root.get_children():
		if node is CharacterBody3D:
			query.exclude.append(node.get_rid())
	var hit = _world.airport.get_world_3d().direct_space_state.intersect_ray(query)
	return hit.position.y if hit else -100.0


# ---------------- light crates ----------------

func test_no_hint_with_nothing_in_reach() -> void:
	_world.add_player(1, _world.airport.get_spawn(0).origin)
	await await_millis(50)
	assert_str(_prompt()).is_empty()


func test_pick_up_and_drop_a_crate() -> void:
	var me = _world.add_player(1, _next_to("Crate1"), FACE_OUT)
	await await_millis(50)
	assert_str(_prompt()).is_equal("Press E to pick up")

	# picking up: we hold it, it is not solid, and it floats with us
	_cargo.interact(1)
	var crate = _world.crate("Crate1")
	assert_int(crate.holder_id).is_equal(1)
	assert_int(crate.collision_layer).is_equal(0)
	await await_millis(50)
	assert_str(_prompt()).is_equal("Press E to drop the crate")

	# dropping inside the terminal: on the floor, in front of us, solid again
	_world.place(me, Vector3(-90, 0.45, -20), FACE_OUT)
	await await_millis(50)
	_cargo.interact(1)
	await await_millis(50)
	assert_int(crate.holder_id).is_equal(0)
	assert_bool(crate.loaded).is_false()
	assert_float(crate.global_position.y).is_equal_approx(0.42, 0.05)
	assert_float(crate.global_position.x).is_greater(-90.0)
	assert_int(crate.collision_layer).is_equal(1)


func test_shift_runs_only_with_free_hands() -> void:
	var open_grass = Vector3(300, 0.05, 300) # far from every building
	var me = _world.add_player(1, _next_to("Crate1"), FACE_OUT)
	await await_millis(50)
	_world.place(me, open_grass)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await await_millis(100)
	var running = Vector2(me.velocity.x, me.velocity.z).length()

	# with a crate in hand, Shift does nothing
	_world.place(me, _next_to("Crate1"), FACE_OUT)
	await await_millis(50)
	_cargo.interact(1)
	_world.place(me, open_grass)
	await await_millis(100)
	var carrying = Vector2(me.velocity.x, me.velocity.z).length()
	Input.action_release("move_forward")
	Input.action_release("sprint")

	assert_float(running).is_equal_approx(me.SPEED * me.sprint_multiplier, 0.01)
	assert_float(carrying).is_equal_approx(me.SPEED, 0.01)


func test_load_a_crate_inside_the_plane() -> void:
	var me = _world.add_player(1, _next_to("Crate1"), FACE_OUT)
	_cargo.interact(1)

	_world.place(me, _inside_back(), FACE_OUT)
	await await_millis(50)
	assert_str(_prompt()).is_equal("Press E to load the crate")
	_cargo.interact(1)

	# it stays where it was put down, on the cabin floor
	var crate = _world.crate("Crate1")
	assert_bool(crate.loaded).is_true()
	assert_int(crate.holder_id).is_equal(0)
	assert_bool(_cargo._in_plane(crate.global_position)).is_true()
	assert_float(crate.global_position.y).is_equal_approx(_zone().global_position.y, 0.05)
	assert_array(_counts).contains(["1/8"])


func test_a_loaded_crate_can_be_taken_out_again() -> void:
	var me = _world.add_player(1, _next_to("Crate1"), FACE_OUT)
	_cargo.interact(1)
	_world.place(me, _inside_back(), FACE_OUT)
	_cargo.interact(1)
	assert_str(_counts.back()).is_equal("1/8")

	# picking it back up takes it out of the count
	var crate = _world.crate("Crate1")
	_world.place(me, crate.global_position + Vector3(-1, 0.05, 0), FACE_OUT)
	await await_millis(50)
	assert_str(_prompt()).is_equal("Press E to pick up")
	_cargo.interact(1)
	assert_int(crate.holder_id).is_equal(1)
	assert_bool(crate.loaded).is_false()
	assert_str(_counts.back()).is_equal("0/8")

	# putting it down back in the terminal keeps it unloaded
	_world.place(me, _next_to("Crate2", 1.0) + Vector3(0, 0, -3), FACE_OUT)
	await await_millis(50)
	assert_str(_prompt()).is_equal("Press E to drop the crate")
	_cargo.interact(1)
	assert_bool(crate.loaded).is_false()


func test_loaded_crates_stay_put_once_the_plane_leaves() -> void:
	var me = _world.add_player(1, _next_to("Crate1"), FACE_OUT)
	_cargo.interact(1)
	_world.place(me, _inside_back(), FACE_OUT)
	_cargo.interact(1)
	assert_str(_counts.back()).is_equal("1/8")

	# in flight nobody can pick the cargo back up, so the payout can't lose a crate someone is holding
	var takeoff = _world.airport.get_node("Takeoff")
	takeoff.phase = takeoff.Phase.FLYING
	var crate = _world.crate("Crate1")
	_world.place(me, crate.global_position + Vector3(-1, 0.05, 0), FACE_OUT)
	await await_millis(50)
	assert_str(_prompt()).is_not_equal("Press E to pick up")
	_cargo.interact(1)
	assert_int(crate.holder_id).is_equal(0)
	assert_bool(crate.loaded).is_true()
	assert_str(_counts.back()).is_equal("1/8")


func test_the_ground_under_the_plane_is_not_inside() -> void:
	# the apron right under the cabin and right behind the cargo door
	var mid = _zone().global_position
	assert_bool(_cargo._in_plane(Vector3(mid.x, 0.0, mid.z))).is_false()
	assert_bool(_cargo._in_plane(_world.airport.get_node("Plane/Doors/CargoDoor/OutsideReach").global_position)).is_false()


func test_dropping_at_a_wall_keeps_the_crate_inside() -> void:
	# facing the glass from 0.8 m away: a normal drop spot would be past it
	var me = _world.add_player(1, _next_to("Crate1"), FACE_OUT)
	_cargo.interact(1)
	_world.place(me, Vector3(GLASS_X - 0.8, 0.45, GLASS_Z), FACE_OUT)
	await await_millis(50)
	_cargo.interact(1)

	var crate = _world.crate("Crate1")
	assert_float(crate.global_position.x + 0.4).is_less(GLASS_X) # its far side is still inside the glass
	assert_float(crate.global_position.y).is_equal_approx(0.42, 0.05)


func test_dropping_against_the_glass_does_not_shove_the_holder() -> void:
	# pressed up against the glass, the drop spot backs off onto us
	var me = _world.add_player(1, _next_to("Crate1"), FACE_OUT)
	_cargo.interact(1)
	_world.place(me, Vector3(GLASS_X - 0.4, 0.45, GLASS_Z), FACE_OUT)
	await await_millis(50)
	var before = me.global_position
	_cargo.interact(1)
	await await_millis(250)

	# we must not get shoved, and the crate waits for us to step off before it turns solid
	var crate = _world.crate("Crate1")
	assert_float(me.global_position.distance_to(before)).is_less(0.3)
	assert_int(crate.collision_layer).is_equal(0)

	_world.place(me, Vector3(GLASS_X - 3.5, 0.45, GLASS_Z), FACE_OUT)
	await await_millis(75)
	assert_int(crate.collision_layer).is_equal(1)


func test_pressing_e_near_another_crate_drops_ours_first() -> void:
	_world.add_player(1, _next_to("Crate1"), FACE_OUT)
	_cargo.interact(1)
	_cargo.interact(1) # Crate2 is right there too, but we only put Crate1 down
	assert_int(_world.crate("Crate1").holder_id).is_equal(0)
	assert_int(_world.crate("Crate2").holder_id).is_equal(0)


func test_two_players_cannot_take_the_same_crate() -> void:
	_world.add_player(1, _next_to("Crate1"), FACE_OUT)
	_world.add_player(2, _next_to("Crate1") + Vector3(0, 0, 0.6), FACE_OUT)
	_cargo.interact(1)
	_cargo.interact(2) # takes a different crate in reach, never Crate1
	assert_int(_world.crate("Crate1").holder_id).is_equal(1)
	var held_by_two = _world.airport.get_node("Cargo/Crates").get_children().filter(func(c): return c.holder_id == 2)
	assert_int(held_by_two.size()).is_less_equal(1)
	if held_by_two.size() == 1:
		assert_str(held_by_two[0].name).is_not_equal("Crate1")


func test_leaving_while_carrying_drops_the_crate() -> void:
	var me = _world.add_player(1, _next_to("Crate1"), FACE_OUT)
	_cargo.interact(1)
	_world.place(me, Vector3(-90, 0.45, -20), FACE_OUT)
	await await_millis(50)

	_cargo._on_player_left(1)
	var crate = _world.crate("Crate1")
	assert_int(crate.holder_id).is_equal(0)
	assert_float(crate.global_position.y).is_equal_approx(_floor_under(crate.global_position), 0.05)


# ---------------- heavy crates ----------------

func test_heavy_crate_cannot_be_lifted_alone() -> void:
	var me = _world.add_player(1, _next_to("HeavyCrate1"), FACE_OUT)
	await await_millis(50)
	assert_str(_prompt()).is_equal("Press E to grab (needs 2 players)")

	_cargo.interact(1)
	await await_millis(50)
	var crate = _world.crate("HeavyCrate1")
	assert_int(crate.holder_id).is_equal(1)
	assert_bool(crate.is_lifted()).is_false()
	assert_str(_prompt()).is_equal("Waiting for a second player (E to let go)")
	assert_float(me.speed_mul).is_equal(1.0)

	# pressing E again lets go
	_cargo.interact(1)
	assert_int(crate.holder_id).is_equal(0)


func test_two_players_lift_carry_and_load_a_heavy_crate() -> void:
	var me = _world.add_player(1, _next_to("HeavyCrate1"), FACE_OUT)
	var two = _world.add_player(2, _next_to("HeavyCrate1", 1.0), FACE_OUT)
	_cargo.interact(1)
	_cargo.interact(2)
	await await_millis(50)

	var crate = _world.crate("HeavyCrate1")
	assert_bool(crate.is_lifted()).is_true()
	assert_int(crate.helper_id).is_equal(2)
	assert_float(me.speed_mul).is_equal(ManagerScript.HEAVY_SPEED)

	# both walk into the plane, one on each side of the cabin middle
	_world.place(me, _inside() + Vector3(-1.2, 0, 0))
	_world.place(two, _inside() + Vector3(1.2, 0, 0))
	await await_millis(50)
	assert_str(_prompt()).is_equal("Press E to load the crate")
	_cargo.interact(2)

	assert_bool(crate.loaded).is_true()
	assert_bool(_cargo._in_plane(crate.global_position)).is_true()
	await await_millis(50)
	assert_float(me.speed_mul).is_equal(1.0)


func test_heavy_crate_drops_when_carriers_walk_apart() -> void:
	_world.add_player(1, _next_to("HeavyCrate1"), FACE_OUT)
	var two = _world.add_player(2, _next_to("HeavyCrate1", 1.0), FACE_OUT)
	_cargo.interact(1)
	_cargo.interact(2)
	await await_millis(50)

	_world.place(two, two.global_position + Vector3(ManagerScript.HEAVY_BREAK + 1, 0, 0))
	await await_millis(75)
	var crate = _world.crate("HeavyCrate1")
	assert_bool(crate.is_lifted()).is_false()
	assert_int(crate.holder_id).is_equal(0)
	assert_float(crate.global_position.y).is_equal_approx(0.42, 0.05)


func test_heavy_crate_drops_when_a_carrier_leaves() -> void:
	_world.add_player(1, _next_to("HeavyCrate1"), FACE_OUT)
	_world.add_player(2, _next_to("HeavyCrate1", 1.0), FACE_OUT)
	_cargo.interact(1)
	_cargo.interact(2)
	_cargo._on_player_left(2)
	var crate = _world.crate("HeavyCrate1")
	assert_int(crate.holder_id).is_equal(0)
	assert_int(crate.helper_id).is_equal(0)


func test_a_player_carrying_a_light_crate_cannot_help_lift() -> void:
	_world.add_player(1, _next_to("HeavyCrate1"), FACE_OUT)
	_world.add_player(2, _next_to("Crate6", 1.0), FACE_OUT)
	_cargo.interact(2) # player 2 picks up a light crate
	assert_int(_world.crate("Crate6").holder_id).is_equal(2)
	_cargo.interact(1) # player 1 grabs the heavy one

	# player 2 walks over and presses E: that only puts their light crate down
	_world.place(_world.root.get_node("2"), _next_to("HeavyCrate1", 1.0), FACE_OUT)
	_cargo.interact(2)
	assert_int(_world.crate("HeavyCrate1").helper_id).is_equal(0)
	assert_int(_world.crate("Crate6").holder_id).is_equal(0)


func test_heavy_crate_put_down_does_not_trap_its_carriers() -> void:
	# carriers standing close together: the crate lands between them
	var me = _world.add_player(1, _next_to("HeavyCrate2"), FACE_OUT)
	var two = _world.add_player(2, _next_to("HeavyCrate2", 1.0), FACE_OUT)
	_cargo.interact(1)
	_cargo.interact(2)
	_world.place(me, Vector3(-88, 0.45, -20))
	_world.place(two, Vector3(-87, 0.45, -20))
	await await_millis(75)
	var before = me.global_position
	_cargo.interact(1)
	await await_millis(250)

	# nobody may end up inside the solid crate or get shoved far away
	var crate = _world.crate("HeavyCrate2")
	for p in [me, two]:
		var dif = crate.global_position - p.global_position
		var inside = absf(dif.x) < 0.6 and absf(dif.z) < 0.6
		assert_bool(inside and crate.collision_layer != 0).override_failure_message("%s is trapped inside the crate" % p.name).is_false()
	assert_float(me.global_position.distance_to(before)).is_less(0.5)

	# once both step away it is solid again
	_world.place(me, Vector3(-88, 0.45, -24))
	_world.place(two, Vector3(-85, 0.45, -24))
	await await_millis(75)
	assert_int(crate.collision_layer).is_equal(1)


# ---------------- the hold ----------------

func test_every_crate_can_be_loaded() -> void:
	# loading all 8 along the aisle, each one 2.5 m further towards the cockpit
	var me = _world.add_player(1, _inside_back(), FACE_OUT)
	var two = _world.add_player(2, _inside_back(), FACE_OUT)
	var along = -12.0
	for crate in _world.airport.get_node("Cargo/Crates").get_children():
		if crate.heavy:
			crate.set_holders(1, 2)
			_world.place(me, _inside(along) + Vector3(-1.2, 0, 0))
			_world.place(two, _inside(along) + Vector3(1.2, 0, 0))
			await await_millis(50)
		else:
			crate.set_holders(1)
			_world.place(me, _inside(along) + Vector3(-INSIDE_STAND, 0, 0), FACE_OUT)
		_cargo.interact(1)
		assert_bool(crate.loaded).override_failure_message("%s did not load" % crate.name).is_true()
		along += 2.5
	assert_str(_counts.back()).is_equal("8/8")


func test_inside_edges() -> void:
	var zone = _zone()
	var half = _cargo.inside_size / 2.0
	var top = _cargo.inside_size.y

	# the middle and just inside each edge count
	assert_bool(_cargo._in_plane(zone.global_position)).is_true()
	assert_bool(_cargo._in_plane(zone.to_global(Vector3(half.x - 0.05, top - 0.05, half.z - 0.05)))).is_true()

	# just past the sides, the ends, the ceiling and the floor do not
	assert_bool(_cargo._in_plane(zone.to_global(Vector3(half.x + 0.05, 0, 0)))).is_false()
	assert_bool(_cargo._in_plane(zone.to_global(Vector3(0, 0, -half.z - 0.05)))).is_false()
	assert_bool(_cargo._in_plane(zone.to_global(Vector3(0, top + 0.05, 0)))).is_false()
	assert_bool(_cargo._in_plane(zone.to_global(Vector3(0, -0.55, 0)))).is_false()


func test_hud_shows_the_count_and_the_hint() -> void:
	var hud = _cargo.get_node("CargoHud")
	await await_millis(50)
	assert_str(hud.get_node("%Counter").text).is_equal("Cargo 0/8 loaded")

	# the hint is the shared prompt on our own player, hidden until something is in reach
	var me = _world.add_player(1, _world.airport.get_spawn(0).origin)
	var prompt = me.get_node("Interactor/InteractionPrompt")
	await await_millis(50)
	assert_bool(prompt.get_node("%PromptPanel").visible).is_false()

	_world.place(me, _next_to("Crate1"), FACE_OUT)
	await await_millis(50)
	assert_bool(prompt.get_node("%PromptPanel").visible).is_true()
	assert_str(prompt.get_node("%Prompt").text).is_equal("Press E to pick up")
