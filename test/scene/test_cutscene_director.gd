extends GdUnitTestSuite
## The cutscene contract (CutsceneDirector.play with a Cutscene): it says when a cutscene has the screen
## (CutsceneDirector.is_playing), hides the HUDs in its group and puts them back, locks our player (and keeps them
## locked only when asked), and lets our skip key end a LOCAL cutscene, never a NONE or CREW_VOTE one.

# Getting References for the helpers
const TestWorld := preload("res://test/helpers/test_world.gd") # current scene (no airport needed)
const DIRECTOR_SCENE := preload("res://scenes/cutscenes/cutscene_director.tscn") # the cinematic director

# Declaring tracking variables
var _world # fresh scene for each test
var _director: CutsceneDirector # the director under test
var _finished := [false] # true once the director said cutscene_finished


func before_test() -> void:
	_world = TestWorld.new(false)
	_director = DIRECTOR_SCENE.instantiate()
	_director.fade_seconds = 0.0
	_world.root.add_child(_director)
	_finished = [false]
	_director.cutscene_finished.connect(func(): _finished[0] = true)
	await await_idle_frame()


func after_test() -> void:
	_world.close()
	await await_idle_frame()


func _wait_for(condition: Callable, ms: int = 2000) -> void:
	## This function waits until something is true, or gives up after a while
	# condition: what to wait for
	# ms: longest wait
	var waited = 0
	while not condition.call() and waited < ms:
		await await_millis(20)
		waited += 20


func _long(skip_mode: int) -> Cutscene:
	## This function makes a cutscene far longer than any test waits
	# skip_mode: its Cutscene.Skip
	return Cutscene.from_motion(30.0, func(_p: float): pass, skip_mode)


func _press_skip() -> void:
	## This function presses the skip key, as the director gets it
	var press := InputEventAction.new()
	press.action = Cutscene.SKIP_ACTION
	press.pressed = true
	_director._unhandled_input(press)


func test_is_playing_says_when_a_cutscene_has_the_screen() -> void:
	assert_bool(CutsceneDirector.is_playing()).is_false()
	_director.play(_long(Cutscene.Skip.NONE))
	await await_millis(50)
	assert_bool(CutsceneDirector.is_playing()).is_true()
	assert_int(_director.skip_mode()).is_equal(Cutscene.Skip.NONE)

	_director.skip_to_end()
	await _wait_for(func(): return _finished[0])
	assert_bool(CutsceneDirector.is_playing()).is_false()
	assert_int(_director.skip_mode()).is_equal(Cutscene.Skip.NONE)


func test_the_skip_key_ends_a_local_cutscene_once_it_settled() -> void:
	_director.play(_long(Cutscene.Skip.LOCAL))
	await await_millis(50)
	_press_skip() # too soon: a key held over from gameplay
	await await_millis(50)
	assert_bool(_director.playing).is_true()
	assert_bool(_director.can_skip_locally()).is_false()

	await await_millis(int(CutsceneDirector.SKIP_DELAY * 1000.0) + 100)
	assert_bool(_director.can_skip_locally()).is_true()
	assert_bool(_director.skip_panel.visible).is_true()
	_press_skip()
	await _wait_for(func(): return _finished[0])
	assert_bool(_finished[0]).is_true()
	assert_bool(_director.skip_panel.visible).is_false()


func test_the_skip_key_leaves_other_cutscenes_alone() -> void:
	for skip_mode in [Cutscene.Skip.NONE, Cutscene.Skip.CREW_VOTE]:
		_finished[0] = false
		_director.play(_long(skip_mode))
		await await_millis(int(CutsceneDirector.SKIP_DELAY * 1000.0) + 100)
		_press_skip()
		await await_millis(50)
		assert_bool(_director.playing).is_true()
		assert_bool(_director.skip_panel.visible).is_false()
		_director.skip_to_end() # what the crew vote does
		await _wait_for(func(): return _finished[0])
		assert_bool(_finished[0]).is_true()


func test_shots_can_be_skipped_too() -> void:
	var shots: Array[Dictionary] = [
		_director.make_point_shot(Vector3.ZERO, Vector3(5, 3, 5), Vector3(8, 4, 8), 20.0, "ONE"),
		_director.make_point_shot(Vector3.ZERO, Vector3(-5, 3, 5), Vector3(-8, 4, 8), 20.0, "TWO"),
	]
	_director.play(Cutscene.from_shots(shots, Cutscene.Skip.LOCAL))
	await await_millis(50)
	assert_str(_director.caption.text).is_equal("ONE")
	_director.skip_to_end()
	await _wait_for(func(): return _finished[0])
	assert_bool(_finished[0]).is_true()
	assert_str(_director.caption.text).is_equal("ONE") # the second shot never started


func test_huds_in_the_group_hide_and_come_back() -> void:
	var shown := CanvasLayer.new()
	shown.add_to_group(CutsceneDirector.HIDE_GROUP)
	_world.root.add_child(shown)
	var hidden_before := CanvasLayer.new()
	hidden_before.visible = false
	hidden_before.add_to_group(CutsceneDirector.HIDE_GROUP)
	_world.root.add_child(hidden_before)

	_director.play(_long(Cutscene.Skip.NONE))
	await await_millis(50)
	assert_bool(shown.visible).is_false()
	assert_bool(shown.is_processing_unhandled_input()).is_false()

	_director.skip_to_end()
	await _wait_for(func(): return _finished[0])
	assert_bool(shown.visible).is_true()
	assert_bool(hidden_before.visible).is_false() # put back the way it was, not forced on


func test_our_player_is_locked_while_it_plays_and_only_kept_locked_when_asked() -> void:
	var me = _world.add_player(1, Vector3.ZERO)
	await await_millis(50)

	_director.play(_long(Cutscene.Skip.NONE))
	await await_millis(50)
	assert_bool(me.is_physics_processing()).is_false()
	_director.skip_to_end()
	await _wait_for(func(): return _finished[0])
	assert_bool(me.is_physics_processing()).is_true()

	# the landing and the crash keep the player behind the results screen until the director goes away
	_finished[0] = false
	var ending := _long(Cutscene.Skip.CREW_VOTE)
	ending.keep_locked = true
	_director.play(ending)
	await await_millis(50)
	_director.skip_to_end()
	await _wait_for(func(): return _finished[0])
	assert_bool(me.is_physics_processing()).is_false()
	_director.queue_free()
	await await_idle_frame()
	assert_bool(me.is_physics_processing()).is_true()


func test_a_motion_is_already_moving_on_its_first_visible_frame() -> void:
	# with real fades: the gameplay view fades out, the prepare runs behind the black, and the motion's clock runs
	# while it fades in, so no frame on screen shows it standing still
	_director.fade_seconds = 0.2
	var seen := [] # [progress, alpha] for each frame the motion placed
	var prepared_on_black := [false] # true once prepare ran with the screen black
	var cutscene := Cutscene.from_motion(1.0, func(p: float): seen.append([p, _director.fade_rect.modulate.a]))
	cutscene.prepare = func(_c: Cutscene) -> bool:
		prepared_on_black[0] = is_equal_approx(_director.fade_rect.modulate.a, 1.0) and seen.is_empty()
		return true
	_director.play(cutscene)
	await _wait_for(func(): return _finished[0], 3000)

	assert_bool(_finished[0]).is_true()
	assert_bool(prepared_on_black[0]).is_true()
	assert_float(seen[0][0]).is_equal(0.0) # placed once while still black
	var last := -1.0 # the previous frame's progress
	for frame in seen.slice(1):
		# every frame after the first one (some under the fade in or out) moved on from the one before
		assert_float(frame[0]).is_greater(last)
		last = frame[0]
	assert_float(last).is_equal(1.0)
	# the fade in overlapped the motion: it was still clearing when the clock had moved
	var under_fade := seen.slice(1).filter(func(f): return f[1] > 0.0 and f[1] < 1.0 and f[0] < 0.5)
	assert_bool(under_fade.is_empty()).is_false()
	assert_float(_director.fade_rect.modulate.a).is_equal(0.0)


func test_a_prepare_that_calls_it_off_hands_the_view_back() -> void:
	var frames := [] # progress for each frame placed
	var cutscene := Cutscene.from_motion(5.0, func(p: float): frames.append(p))
	cutscene.prepare = func(_c: Cutscene) -> bool: return false
	_director.play(cutscene)
	await _wait_for(func(): return _finished[0])
	assert_bool(_finished[0]).is_true()
	assert_array(frames).is_empty()
