extends GdUnitTestSuite
## Player death in the real airport with the real game loop next to it, without a network (we are the server and
## player 1): falling below the height limit or touching a spinning propeller kills during the flight and puts the
## player back where the phase expects them otherwise; death drops what the hands hold, a dead player can't move
## or use anything, the last death crashes the plane once, and a dead player spectates the living.
## Players 2 and 3 are real players owned by other peers, so only their Life state changes here.

# Getting References for the helpers
const TestWorld := preload("res://test/helpers/test_world.gd") # current scene with the airport

# Declaring Default/Const variables
const AT_KIT := Vector3(0.0, -0.55, 7.2) # plane space: standing by the toolkit
const WAIT_MS := 2000 # longest wait for a death or respawn to show

# Declaring tracking variables
var _world # fresh airport for each test
var _loop: GameLoopManager # the game loop next to the airport
var _plane # the plane
var _me: CharacterBody3D # our player (peer 1)
var _was_started: bool # the autoload's started flag before each test, put back after


func before_test() -> void:
	_world = TestWorld.new()
	_plane = _world.airport.get_node("Plane")
	_was_started = HighLevelNetworkHandler.is_started
	HighLevelNetworkHandler.is_started = true
	_me = _world.add_player(1, _plane.to_global(AT_KIT))

	_loop = GameLoopManager.new()
	_loop.name = "GameLoop"
	_world.root.add_child(_loop)
	_loop._on_game_started()
	await _wait_for(func(): return _loop.phase == GameLoopManager.Phase.LOADING)


func after_test() -> void:
	Input.action_release("move_forward")
	HighLevelNetworkHandler.is_started = _was_started
	_world.close()
	await await_idle_frame()


func _wait_for(condition: Callable, ms: int = WAIT_MS) -> void:
	## This function waits until something is true, or gives up after a while
	# condition: what to wait for
	# ms: the longest to wait
	var waited = 0
	while not condition.call() and waited < ms:
		await await_millis(20)
		waited += 20


func _fly() -> void:
	## This function puts the round in the air, as if the takeoff just finished
	_loop._on_takeoff_phase_changed(Takeoff.Phase.FLYING)
	assert_int(_loop.phase).is_equal(GameLoopManager.Phase.FLYING)


func _life(player: Node) -> Life:
	## This function gives a player's Life
	# player: the player
	return Life.of(player)


func _other(id: int) -> CharacterBody3D:
	## This function adds another peer's player standing in the cabin
	# id: their peer id
	return _world.add_player(id, _plane.to_global(AT_KIT + Vector3(0.0, 0.0, -1.0 * id)))


func _spectator() -> Spectator:
	## This function gives our player's spectating camera
	return _me.get_node("Spectator") as Spectator


# ---------------- falling ----------------

func test_falling_below_the_limit_kills_during_the_flight() -> void:
	_other(2)
	_fly()
	_world.place(_me, Vector3(0.0, _life(_me).kill_height - 10.0, 0.0))
	await _wait_for(func(): return _life(_me).dead)
	await await_idle_frame() # the collision turns off at the end of the frame

	assert_bool(_life(_me).dead).is_true()
	assert_int(_life(_me).cause).is_equal(Life.Cause.FALL)
	assert_bool(_me.get_node("CharacterMesh").visible).is_false()
	assert_bool(_me.get_node("CollisionShape3D").disabled).is_true()
	assert_int(_loop.phase).is_equal(GameLoopManager.Phase.FLYING) # player 2 still flies the plane


func test_the_limit_is_below_every_floor() -> void:
	var limit = _life(_me).kill_height
	assert_float(limit).is_less(-3.9 - 10.0) # the lobby's floor
	assert_float(limit).is_less(_world.airport.get_spawn(0).origin.y - 10.0) # the airport
	assert_float(limit).is_less(_plane.global_position.y - 10.0) # the plane, parked or flying (it holds still)


func test_falling_while_loading_respawns_at_the_airport_spawn() -> void:
	_world.place(_me, Vector3(0.0, _life(_me).kill_height - 10.0, 0.0))
	var spawn = _world.airport.get_spawn(HighLevelNetworkHandler.my_slot).origin
	await _wait_for(func(): return _me.global_position.distance_to(spawn) < 1.5)

	assert_bool(_life(_me).dead).is_false()
	assert_float(_me.global_position.distance_to(spawn)).is_less(1.5)
	assert_int(_loop.phase).is_equal(GameLoopManager.Phase.LOADING)


func test_once_the_plane_has_left_a_respawn_goes_to_the_cockpit() -> void:
	var takeoff = _world.airport.get_node("Takeoff") as Takeoff
	takeoff.phase = Takeoff.Phase.FLYING # the plane left, but the round isn't flying (e.g. the cinematic)
	var spot = takeoff.cockpit_spot(HighLevelNetworkHandler.my_slot)
	assert_bool(_life(_me).respawn_transform().is_equal_approx(spot)).is_true()

	_life(_me).kill(Life.Cause.FALL)
	assert_bool(_life(_me).dead).is_false()
	assert_float(_me.global_position.distance_to(spot.origin)).is_less(0.01)


# ---------------- propellers ----------------

func test_propellers_kill_only_while_spinning() -> void:
	var props = _plane.propellers as Propellers
	_other(2)
	_fly()
	_me.set_physics_process(false) # standing still in the disc, so only the propellers decide
	_world.place(_me, props.hazards()[0].global_position)

	# still blades are harmless
	await await_millis(300)
	assert_bool(props.touches(_me)).is_false()
	assert_bool(_life(_me).dead).is_false()

	props.set_spinning(true)
	await _wait_for(func(): return _life(_me).dead)
	assert_bool(_life(_me).dead).is_true()
	assert_int(_life(_me).cause).is_equal(Life.Cause.PROPELLER)


func test_the_server_ignores_a_propeller_death_while_they_stand_still() -> void:
	_fly()
	_life(_me)._request_die(Life.Cause.PROPELLER)
	assert_bool(_life(_me).dead).is_false()


func test_each_blade_has_a_deadly_disc_on_its_hub() -> void:
	var props = _plane.propellers as Propellers
	assert_int(props.hazards().size()).is_equal(props.blades.size())
	for i in props.blades.size():
		var disc = props.hazards()[i].get_child(0).shape as CylinderShape3D
		assert_float(disc.radius).is_greater(0.5)
		assert_float(props.hazards()[i].global_position.distance_to(props.blades[i].global_position)).is_less(0.01)


# ---------------- what death does ----------------

func test_death_drops_what_the_hands_hold() -> void:
	var kit = _plane.get_node("Toolkit")
	_other(2)
	_fly()
	kit.interact(1)
	assert_str(_me.carry.item).is_equal("toolkit")

	_life(_me).kill(Life.Cause.FALL)
	assert_bool(_me.carry.is_empty()).is_true()
	assert_int(kit.holder_id).is_equal(0)


func test_a_dead_player_cant_move_or_interact() -> void:
	var kit = _plane.get_node("Toolkit")
	_other(2)
	_fly()
	_life(_me).kill(Life.Cause.FALL)
	var start = _me.global_position

	Input.action_press("move_forward")
	await await_millis(300)
	Input.action_release("move_forward")
	assert_float(_me.global_position.distance_to(start)).is_less(0.01)

	var interactor = _me.get_node("Interactor") as Interactor
	await await_idle_frame()
	assert_str(interactor.prompt).is_equal("")
	interactor._request_interact(kit.get_path())
	assert_int(kit.holder_id).is_equal(0)
	assert_bool(_me.carry.is_empty()).is_true()


func test_the_last_death_crashes_the_plane_once() -> void:
	var crashes = [0]
	_loop.phase_changed.connect(func(phase, _round):
		if phase == GameLoopManager.Phase.GAME_OVER:
			crashes[0] += 1
	)
	var other = _other(2)
	_fly()

	_life(other).kill(Life.Cause.FALL)
	assert_int(_loop.phase).is_equal(GameLoopManager.Phase.FLYING)

	_life(_me).kill(Life.Cause.PROPELLER)
	assert_int(_loop.phase).is_equal(GameLoopManager.Phase.GAME_OVER)
	assert_int(_loop.end_reason).is_equal(GameLoopManager.EndReason.CREW_DEAD)
	assert_bool(_world.airport.get_node("FlightResults").final.landed).is_false()

	# dying again or checking again changes nothing
	_life(_me).kill(Life.Cause.FALL)
	_life(other)._crash_if_everyone_dead()
	assert_int(crashes[0]).is_equal(1)


func test_the_last_living_player_leaving_crashes_only_after_the_grace() -> void:
	var two = _other(2)
	_loop.crew_grace_seconds = 0.4
	_fly()
	_life(_me).kill(Life.Cause.FALL)

	# they may only be rejoining (a hidden browser tab), so the plane keeps flying for a moment
	two.queue_free()
	await await_millis(150)
	assert_int(_loop.phase).is_equal(GameLoopManager.Phase.FLYING)

	await _wait_for(func(): return _loop.phase == GameLoopManager.Phase.GAME_OVER)
	assert_int(_loop.phase).is_equal(GameLoopManager.Phase.GAME_OVER)
	assert_int(_loop.end_reason).is_equal(GameLoopManager.EndReason.CREW_DEAD)


func test_a_player_back_within_the_grace_keeps_the_plane_flying() -> void:
	var two = _other(2)
	_loop.crew_grace_seconds = 0.4
	_fly()
	_life(_me).kill(Life.Cause.FALL)

	# they come back alive under a new peer id before the grace runs out
	two.queue_free()
	await await_millis(100)
	_other(3)
	await await_millis(700)
	assert_int(_loop.phase).is_equal(GameLoopManager.Phase.FLYING)


func test_a_dead_player_who_rejoins_the_flight_stays_dead() -> void:
	var net = HighLevelNetworkHandler
	var two = _other(2)
	_fly()
	_life(two).kill(Life.Cause.FALL)

	# leaving: the server remembers the death (and the wallet) under their rejoin key
	net._names[2] = "P2"
	net._slots[2] = 1
	net._keys[2] = "key2"
	net._on_peer_disconnected(2)
	var saved: Dictionary = net._away["key2"].data
	assert_array(saved.life).is_equal([Life.Cause.FALL, _loop.round_number])
	assert_bool(saved.has("wallet")).is_true()

	# rejoining as peer 5 with that key: still dead, so the crew can't revive by reconnecting
	net._returning[5] = saved
	var five = _other(5)
	await _wait_for(func(): return _life(five).dead)
	assert_bool(_life(five).dead).is_true()

	# a death from an earlier round doesn't follow them
	net._returning[6] = {"life": [Life.Cause.FALL, _loop.round_number - 1]}
	var six = _other(6)
	await await_millis(100)
	assert_bool(_life(six).dead).is_false()
	net._away.clear()
	net._returning.clear()
	net._keys.clear()
	net.host_id = 0


func test_dying_outside_the_flight_never_ends_it() -> void:
	_life(_me).kill(Life.Cause.FALL)
	assert_bool(_life(_me).dead).is_false()
	assert_int(_loop.phase).is_equal(GameLoopManager.Phase.LOADING)


# ---------------- spectating ----------------

func test_a_dead_player_spectates_and_cycles_through_the_living() -> void:
	_other(2)
	_other(3)
	_fly()
	var hud = _me.get_node("SpectateHud")
	assert_str(hud.text()).is_equal("")

	_life(_me).kill(Life.Cause.FALL)
	var spectator = _spectator()
	assert_bool(spectator.spectating).is_true()
	assert_bool(spectator.current).is_true()
	assert_str(spectator.target_name()).is_equal("P2")
	assert_str(hud.text()).contains("Spectating P2")
	assert_str(hud.text()).contains("Left click: next")
	assert_str(hud.text()).contains("Right click: back")

	spectator.next_target()
	assert_str(spectator.target_name()).is_equal("P3")
	spectator.next_target()
	assert_str(spectator.target_name()).is_equal("P2")


func test_a_click_moves_on_to_the_next_player() -> void:
	_other(2)
	_other(3)
	_fly()
	_life(_me).kill(Life.Cause.FALL)

	var click = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	_spectator()._unhandled_input(click)
	assert_str(_spectator().target_name()).is_equal("P3")


func test_a_right_click_goes_back_to_the_previous_player() -> void:
	_other(2)
	_other(3)
	_other(4)
	_fly()
	_life(_me).kill(Life.Cause.FALL)
	assert_str(_spectator().target_name()).is_equal("P2")

	var click = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_RIGHT
	click.pressed = true
	_spectator()._unhandled_input(click)
	assert_str(_spectator().target_name()).is_equal("P4") # wraps around to the last one
	_spectator()._unhandled_input(click)
	assert_str(_spectator().target_name()).is_equal("P3")


func test_spectating_moves_on_when_the_watched_player_dies_or_leaves() -> void:
	var two = _other(2)
	var three = _other(3)
	_loop.crew_grace_seconds = 0.0 # no wait for the last living player to rejoin
	_fly()
	_life(_me).kill(Life.Cause.FALL)
	assert_str(_spectator().target_name()).is_equal("P2")

	_life(two).kill(Life.Cause.FALL)
	await _wait_for(func(): return _spectator().target_name() == "P3")
	assert_str(_spectator().target_name()).is_equal("P3")

	three.queue_free()
	await _wait_for(func(): return _spectator().target_name() == "")
	assert_str(_spectator().target_name()).is_equal("")
	assert_str(_me.get_node("SpectateHud").text()).is_equal("Nobody left to watch")
	await _wait_for(func(): return _loop.phase == GameLoopManager.Phase.GAME_OVER)
	assert_int(_loop.phase).is_equal(GameLoopManager.Phase.GAME_OVER) # the last living player left


func test_the_spectator_camera_follows_the_watched_player() -> void:
	var two = _other(2)
	_fly()
	_life(_me).kill(Life.Cause.FALL)
	await await_millis(500)
	assert_float(_spectator().global_position.distance_to(two.global_position)).is_less(5.0)


func test_a_wall_pulls_the_spectator_camera_in() -> void:
	var two = _other(2)
	_fly()
	_life(_me).kill(Life.Cause.FALL)
	var spectator = _spectator()
	var head: Vector3 = two.global_position + Vector3.UP * Spectator.LOOK_HEIGHT
	var open_view: Transform3D = spectator._view_of(two)
	# a wall halfway between the watched player's head and where the camera wants to be
	var wall = StaticBody3D.new()
	var box = CollisionShape3D.new()
	box.shape = BoxShape3D.new()
	box.shape.size = Vector3(4.0, 4.0, 0.2)
	wall.add_child(box)
	_world.root.add_child(wall)
	wall.global_transform = Transform3D(Basis(Vector3.UP, two.global_basis.get_euler().y), head.lerp(open_view.origin, 0.5))
	await await_millis(100)

	var view: Transform3D = spectator._clear_of_walls(open_view, two)
	assert_float(view.origin.distance_to(head)).is_less(open_view.origin.distance_to(head) * 0.5)
	wall.queue_free()


# ---------------- late joiners and the next round ----------------

func test_a_late_joiner_gets_the_dead_state_without_the_death_sound() -> void:
	var other = _other(2)
	_life(other)._apply_state(true, Life.Cause.PROPELLER)
	assert_bool(_life(other).dead).is_true()
	assert_int(_life(other).cause).is_equal(Life.Cause.PROPELLER)
	assert_bool(other.get_node("CharacterMesh").visible).is_false()


func test_reset_brings_everyone_back_for_the_next_round() -> void:
	_other(2)
	_fly()
	_life(_me).kill(Life.Cause.FALL)
	var own_camera = _me.get_node("CameraPivot/FirstPersonCamera") as Camera3D

	_life(_me).reset()
	assert_bool(_life(_me).dead).is_false()
	assert_bool(_me.get_node("CharacterMesh").visible).is_true()
	assert_bool(_spectator().spectating).is_false()
	assert_bool(own_camera.current).is_true()
	assert_str(_me.get_node("SpectateHud").text()).is_equal("")
	await await_idle_frame()
	assert_bool(_me.get_node("CollisionShape3D").disabled).is_false()
