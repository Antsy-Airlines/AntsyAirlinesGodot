extends GdUnitTestSuite
## Character life in the real airport without a network: the body language layer posing the arms, carrying,
## bracing and stumbling in turbulence, knockdowns, panic when integrity runs low, and the emotes.

# Getting References for the helpers
const TestWorld := preload("res://test/helpers/test_world.gd") # current scene with the airport

# Declaring Default/Const variables
const AISLE := Vector3(-1.315, -0.55, 0.0) # plane space: standing in the aisle

# Declaring tracking variables
var _world # fresh airport for each test
var _plane # its plane
var _rough # the turbulence
var _player # our player, standing in the aisle
var _life # its character life (driven by hand in these tests)
var _body # its body language


func before_test() -> void:
	_world = TestWorld.new()
	_plane = _world.airport.get_node("Plane")
	_rough = _plane.get_node("Turbulence")
	_player = _world.add_player(1, _plane.to_global(AISLE))
	_life = _player.get_node("CharacterLife")
	_body = _player.get_node("CharacterMesh/Armature/Skeleton3D/BodyLanguage")
	await await_idle_frame()
	_life.set_process(false) # the tests step it themselves
	_life._airport = _world.airport


func after_test() -> void:
	_world.close()
	await await_idle_frame()


func _fly() -> void:
	_world.airport.get_node("Takeoff").phase = 2


func _watch_bones(seen: Dictionary) -> Callable:
	## This function gives a reader that notes where each bone points (skeleton space) during the skeleton update,
	## the only time the poses hold (connect it to skeleton_updated, wait, then read seen)
	var skeleton: Skeleton3D = _body.get_skeleton()
	return func():
		for bone in seen.keys():
			seen[bone] = skeleton.get_bone_global_pose(bone).basis.y.normalized()


func _tick(times: int = 1) -> void:
	## This function steps our character life like a frame does
	for i in times:
		_life._decide(0.1)
		_life._show(0.1)


# ---------------- the pose layer ----------------

func test_every_character_has_the_pose_layer() -> void:
	assert_object(_body).is_not_null()
	assert_object(_body).is_instanceof(BodyLanguage)
	for bone in [_body.upper_arm_l, _body.forearm_l, _body.upper_arm_r, _body.forearm_r, _body.torso_bone, _body.head_bone]:
		assert_int(_body._bones[bone]).is_greater_equal(0)


func test_nothing_shows_when_nothing_is_happening() -> void:
	_tick(3)
	assert_bool(_body.is_posing()).is_false()


func test_weights_ease_in_and_out() -> void:
	_body.carry_goal = 1.0
	_body.step(0.05)
	assert_float(_body.carry).is_between(0.05, 0.9) # on its way, not snapped
	for i in 40:
		_body.step(0.05)
	assert_float(_body.carry).is_greater(0.98)
	_body.carry_goal = 0.0
	for i in 40:
		_body.step(0.05)
	assert_float(_body.carry).is_less(0.02)


func test_aiming_points_a_bone_where_asked() -> void:
	var bone = _body._bones[_body.upper_arm_r]
	for dir in [Vector3(0, 1, 0), Vector3(-0.3, -0.3, 1.0), Vector3(-1, 0.2, 0)]:
		var basis = _body.aim_rotation(bone, dir)
		assert_float(basis.y.normalized().dot(dir.normalized())).is_greater(0.999)


func test_carrying_raises_both_arms_in_front() -> void:
	_body.carry_goal = 1.0
	for i in 40:
		_body.step(0.05)
	var seen = {_body._bones[_body.upper_arm_l]: Vector3.ZERO, _body._bones[_body.upper_arm_r]: Vector3.ZERO}
	var read = _watch_bones(seen)
	_body.get_skeleton().skeleton_updated.connect(read)
	for i in 3:
		await await_idle_frame()
	_body.get_skeleton().skeleton_updated.disconnect(read)
	for arm in seen.values():
		assert_float(arm.z).is_greater(0.6) # reaching forward (the rig faces +Z)


# ---------------- what the body shows ----------------

func test_holding_food_carries_it() -> void:
	_player.held_item = "food"
	_tick()
	assert_float(_body.carry_goal).is_equal(1.0)
	_player.held_item = ""
	_tick()
	assert_float(_body.carry_goal).is_equal(0.0)


func test_standing_players_brace_in_turbulence() -> void:
	_fly()
	_rough.start()
	_tick()
	assert_float(_body.brace_goal).is_equal(1.0)
	assert_bool(_player.knocked_down).is_false() # standing still and holding on keeps you up
	_rough._set_active(false)
	_tick()
	assert_float(_body.brace_goal).is_equal(0.0)


func test_the_pilot_at_the_control_doesnt_flail() -> void:
	_fly()
	_rough.start()
	_rough._set_pilot(1, 0.0)
	_tick()
	assert_float(_body.brace_goal).is_equal(0.0)


func test_panic_grows_as_integrity_runs_out() -> void:
	var integrity = _world.airport.get_node("Integrity")
	_fly()
	integrity.integrity = 80.0
	assert_float(_life.panic_amount()).is_equal(0.0)
	integrity.integrity = 25.0
	var some = _life.panic_amount()
	assert_float(some).is_greater(0.0)
	integrity.integrity = 5.0
	assert_float(_life.panic_amount()).is_greater(some)
	_tick()
	assert_float(_body.panic_goal).is_equal(1.0)


func test_no_panic_on_the_ground() -> void:
	_world.airport.get_node("Integrity").integrity = 5.0
	assert_float(_life.panic_amount()).is_equal(0.0)


# ---------------- knockdowns ----------------

func test_running_into_turbulence_knocks_you_down() -> void:
	_fly()
	_tick()
	_player.velocity = Vector3(8.0, 0, 0)
	_rough.start()
	_tick()
	assert_bool(_player.knocked_down).is_true()
	assert_bool(_player.shove.is_zero_approx()).is_false()
	assert_float(_body.down_goal).is_equal(1.0)


func test_seated_players_stay_put() -> void:
	_fly()
	_player.seat = _plane.find_children("*", "Seat")[0]
	_player.velocity = Vector3(8.0, 0, 0)
	_rough.start()
	_tick()
	assert_bool(_player.knocked_down).is_false()
	_player.seat = null


func test_a_knocked_down_player_tips_over_and_gets_back_up() -> void:
	_life.knock_down()
	_tick(5)
	assert_float(_life.tip).is_greater(0.9)
	assert_float(_player.get_node("CharacterMesh").rotation.x).is_less(-1.0) # lying on the back
	_tick(int(ceil(_life.DOWN_TIME / 0.1)) + 1)
	assert_bool(_player.knocked_down).is_false()
	_tick(10)
	assert_float(_life.tip).is_equal(0.0)
	assert_float(_player.get_node("CharacterMesh").rotation.x).is_equal_approx(0.0, 0.001)


func test_you_cant_walk_or_jump_while_knocked_down() -> void:
	_life.knock_down()
	_player.shove = Vector3.ZERO
	var start = _player.global_position
	Input.action_press("move_forward")
	Input.action_press("jump")
	await await_millis(300)
	Input.action_release("move_forward")
	Input.action_release("jump")
	var moved = _player.global_position - start
	assert_float(Vector2(moved.x, moved.z).length()).is_less(0.05)
	assert_float(_player.velocity.y).is_less_equal(0.01)


func test_a_shove_pushes_and_fades() -> void:
	var start = _player.global_position
	_player.shove = Vector3(3.0, 0, 0)
	await await_millis(800)
	assert_float(_player.shove.length()).is_less(0.01)
	var moved = _player.global_position - start
	assert_float(Vector2(moved.x, moved.z).length()).is_greater(0.2)


# ---------------- emotes ----------------

func test_emote_keys_exist() -> void:
	for action in _life.EMOTE_ACTIONS:
		assert_bool(InputMap.has_action(action)).is_true()


func test_an_emote_plays_and_ends() -> void:
	assert_bool(_life.play_emote(BodyLanguage.Emote.WAVE)).is_true()
	_tick()
	assert_int(_player.emote).is_equal(BodyLanguage.Emote.WAVE)
	assert_int(_body.emote).is_equal(BodyLanguage.Emote.WAVE)
	assert_float(_body.emote_goal).is_equal(1.0)
	_tick(int(ceil(_life.EMOTE_TIME / 0.1)) + 1)
	assert_int(_player.emote).is_equal(BodyLanguage.Emote.NONE)


func test_walking_off_ends_an_emote() -> void:
	_life.play_emote(BodyLanguage.Emote.CHEER)
	_tick(5)
	_player.velocity = Vector3(3.0, 0, 0)
	_tick()
	assert_int(_player.emote).is_equal(BodyLanguage.Emote.NONE)


func test_no_emotes_with_full_hands_or_on_the_floor() -> void:
	_player.held_item = "water"
	assert_bool(_life.play_emote(BodyLanguage.Emote.POINT)).is_false()
	_player.held_item = ""
	_life.knock_down()
	assert_bool(_life.play_emote(BodyLanguage.Emote.POINT)).is_false()


func test_every_emote_poses_the_arms() -> void:
	var right = _body._bones[_body.upper_arm_r]
	for which in [BodyLanguage.Emote.WAVE, BodyLanguage.Emote.CHEER, BodyLanguage.Emote.SHRUG, BodyLanguage.Emote.POINT]:
		_body.emote = which
		_body.emote_goal = 1.0
		for i in 60:
			_body.step(0.05)
		var seen = {right: Vector3.ZERO}
		var read = _watch_bones(seen)
		_body.get_skeleton().skeleton_updated.connect(read)
		for i in 3:
			await await_idle_frame()
		_body.get_skeleton().skeleton_updated.disconnect(read)
		var arm = seen[right]
		match which:
			BodyLanguage.Emote.WAVE, BodyLanguage.Emote.CHEER:
				assert_float(arm.y).is_greater(0.5) # arm up
			BodyLanguage.Emote.POINT:
				assert_float(arm.z).is_greater(0.8) # arm straight out in front
			BodyLanguage.Emote.SHRUG:
				assert_float(arm.y).is_less(0.0) # elbows down by the sides


# ---------------- passengers ----------------

func test_passengers_borrow_the_pose_layer_and_stay_still() -> void:
	var boarding = _plane.get_node("Passengers")
	await await_millis(200)
	var passenger = boarding.passengers[0] if boarding.passengers.size() > 0 else null
	if passenger == null:
		return
	var layer = passenger.get_node("CharacterMesh/Armature/Skeleton3D/BodyLanguage")
	assert_object(layer).is_not_null()
	assert_bool(layer.is_posing()).is_false()
