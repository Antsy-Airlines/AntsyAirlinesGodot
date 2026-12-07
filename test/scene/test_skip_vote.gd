extends GdUnitTestSuite
## Voting to skip the takeoff, landing or crash cinematic, in the real airport with the real game loop next to it (offline,
## so we are the server and peer 1). Everyone must vote; other players' votes are given to the server handler
## directly. A skip brings the results forward (once), a skipped takeoff jumps straight to FLYING (once), a leaver
## lowers the total, and votes reset per cinematic (takeoff votes never carry over to the landing or crash).
## Also the director's skip_to_end, which every screen uses to jump its cinematic to the last frame.

# Getting References for the helpers
const TestWorld := preload("res://test/helpers/test_world.gd") # current scene with the airport
const DIRECTOR_SCENE := preload("res://scenes/cutscenes/cutscene_director.tscn") # the cinematic director

# Declaring tracking variables
var _world # fresh airport for each test
var _loop: GameLoopManager # the game loop next to the airport
var _vote: CinematicSkipVote # the game loop's skip vote
var _results # the flight results
var _shown: int = 0 # how many times the results screen came up
var _was_started: bool # the autoload's started flag before each test, put back after


func before_test() -> void:
	_world = TestWorld.new()
	_results = _world.airport.get_node("FlightResults")
	_was_started = HighLevelNetworkHandler.is_started
	HighLevelNetworkHandler.is_started = true # so ready-up can send the crew home
	_world.add_player(1, Vector3.ZERO)

	_loop = GameLoopManager.new()
	_loop.name = "GameLoop"
	_loop.landing_seconds = 30.0 # far longer than any test waits: only a skip shows the results
	_loop.game_over_seconds = 30.0
	_loop.skip_results_seconds = 0.1
	_world.root.add_child(_loop)
	_vote = _loop.skip_vote
	_shown = 0
	_results.results_shown.connect(func(_r): _shown += 1)
	_loop._on_game_started()
	await _wait_for(func(): return _loop.phase == GameLoopManager.Phase.LOADING)


func after_test() -> void:
	HighLevelNetworkHandler.is_started = _was_started
	_world.close()
	await await_idle_frame()


func _wait_for(condition: Callable, ms: int = 3000) -> void:
	## This function waits until something is true, or gives up after a while
	# condition: what to wait for
	# ms: the longest to wait
	var waited = 0
	while not condition.call() and waited < ms:
		await await_millis(20)
		waited += 20


func _land() -> void:
	## This function puts the round in the air and lands it, so the landing cinematic starts
	_loop._on_takeoff_phase_changed(2)
	_loop.finish_flight(GameLoopManager.EndReason.LANDED)
	assert_int(_loop.phase).is_equal(GameLoopManager.Phase.LANDING)


func _press_skip() -> void:
	## This function presses and lets go of the skip key, through the normal input path
	for down in [true, false]:
		var ev = InputEventAction.new()
		ev.action = CinematicSkipVote.ACTION
		ev.pressed = down
		Input.parse_input_event(ev)


func test_the_game_loop_has_a_skip_vote_at_the_same_path_everywhere() -> void:
	assert_object(_vote).is_not_null()
	assert_object(_loop.get_node("SkipVote")).is_same(_vote)
	assert_bool(_vote.open).is_false()


func test_the_skip_key_is_space() -> void:
	assert_bool(InputMap.has_action(CinematicSkipVote.ACTION)).is_true()
	assert_str(CinematicSkipVote.key_name()).is_equal("SPACE")


func test_alone_one_vote_skips_and_the_results_show_once() -> void:
	_land()
	assert_bool(_vote.open).is_true()
	assert_int(_vote.total).is_equal(1)
	assert_int(_vote.votes).is_equal(0)

	_vote.request_skip()
	assert_bool(_vote.has_voted).is_true()
	assert_int(_vote.votes).is_equal(1)
	assert_bool(_vote.is_skipped).is_true()

	await _wait_for(func(): return _loop.phase == GameLoopManager.Phase.RESULTS)
	assert_int(_loop.phase).is_equal(GameLoopManager.Phase.RESULTS)
	assert_bool(_results.results.landed).is_true()
	await await_millis(300)
	assert_int(_shown).is_equal(1)
	assert_bool(_vote.open).is_false()


func test_the_crash_can_be_skipped_too() -> void:
	_loop._on_takeoff_phase_changed(2)
	_loop.finish_flight(GameLoopManager.EndReason.INTEGRITY_FAILED)
	assert_int(_loop.phase).is_equal(GameLoopManager.Phase.GAME_OVER)
	_vote.request_skip()
	await _wait_for(func(): return _loop.phase == GameLoopManager.Phase.RESULTS)
	assert_int(_loop.phase).is_equal(GameLoopManager.Phase.RESULTS)
	assert_bool(_results.results.landed).is_false()


func test_no_vote_outside_a_cinematic() -> void:
	_loop._on_takeoff_phase_changed(2)
	_vote.request_skip()
	_vote.register_vote(1)
	assert_bool(_vote.has_voted).is_false()
	assert_int(_vote.votes).is_equal(0)
	assert_int(_loop.phase).is_equal(GameLoopManager.Phase.FLYING)


func test_the_takeoff_opens_a_vote_that_closes_once_flying() -> void:
	_loop._on_takeoff_phase_changed(Takeoff.Phase.TAKEOFF)
	assert_int(_loop.phase).is_equal(GameLoopManager.Phase.TAKEOFF)
	assert_bool(_vote.open).is_true()
	assert_int(_vote.total).is_equal(1)

	_loop._on_takeoff_phase_changed(Takeoff.Phase.FLYING)
	assert_bool(_vote.open).is_false()
	assert_int(_vote.votes).is_equal(0)


func test_skipping_the_takeoff_jumps_straight_to_flying_once() -> void:
	var takeoff: Takeoff = _world.airport.get_node("Takeoff")
	var plane: Airplane = _world.airport.get_node("Plane")
	var flown := [0] # how many times the takeoff announced FLYING
	takeoff.phase_changed.connect(func(p: int) -> void:
		if p == Takeoff.Phase.FLYING:
			flown[0] += 1)

	# the real takeoff starts from the cockpit lever, and the round follows it
	plane.shift_handle.interact(1)
	assert_int(takeoff.phase).is_equal(Takeoff.Phase.TAKEOFF)
	assert_int(_loop.phase).is_equal(GameLoopManager.Phase.TAKEOFF)
	assert_bool(_vote.open).is_true()

	# the whole crew (just us) votes: the takeoff skips itself to the end of the climb
	var skipped_at := Time.get_ticks_msec() # ms
	_vote.request_skip()
	assert_bool(_vote.is_skipped).is_true()
	assert_bool(takeoff.is_skipped).is_true()
	await _wait_for(func(): return _loop.phase == GameLoopManager.Phase.FLYING, 2000)
	var took := (Time.get_ticks_msec() - skipped_at) / 1000.0 # seconds from the vote to FLYING

	assert_int(takeoff.phase).is_equal(Takeoff.Phase.FLYING)
	assert_int(_loop.phase).is_equal(GameLoopManager.Phase.FLYING)
	assert_float(took).is_less(Takeoff.SKIP_COVER_SECONDS + 1.0) # promptly, not after the rest of the takeoff
	assert_float(takeoff.time_in).is_equal_approx(takeoff.roll_time + takeoff.climb_time, 0.001)
	assert_bool(plane.landing_gear.is_down).is_false()
	assert_bool(_world.airport.get_node("FlightLoop").running).is_true()
	assert_bool(_vote.open).is_false()
	assert_int(_shown).is_equal(0)

	# another skip, or the climb's own end, changes nothing: the plane switched to flying once
	takeoff.skip_to_flying()
	takeoff._set_skip_takeoff()
	takeoff._fly()
	await await_millis(int(Takeoff.SKIP_COVER_SECONDS * 1000.0) + 200)
	assert_int(flown[0]).is_equal(1)
	assert_int(_loop.phase).is_equal(GameLoopManager.Phase.FLYING)


func test_skipping_the_takeoff_fades_out_the_roar() -> void:
	var takeoff: Takeoff = _world.airport.get_node("Takeoff")
	_world.airport.get_node("Plane").shift_handle.interact(1)
	var roar = takeoff._roar # the flat player the roar plays on
	assert_bool(Sfx.is_playing(roar, Takeoff.ROAR_SLOT)).is_true()
	var volume_db: float = roar.volume_db # decibels before the fade

	_vote.request_skip()
	await await_millis(int(Takeoff.SKIP_COVER_SECONDS * 1000.0) + 200)
	assert_bool(roar.playing).is_false() # gone under the clouds
	assert_float(roar.volume_db).is_equal(volume_db) # the shared player is ready for the next sound


func test_takeoff_votes_do_not_carry_over_to_the_landing() -> void:
	_world.add_player(2, Vector3(2, 0, 0))
	_loop._on_takeoff_phase_changed(Takeoff.Phase.TAKEOFF)
	_vote.request_skip()
	assert_int(_vote.votes).is_equal(1)
	assert_bool(_vote.has_voted).is_true()

	_loop._on_takeoff_phase_changed(Takeoff.Phase.FLYING)
	_loop.finish_flight(GameLoopManager.EndReason.LANDED)
	assert_bool(_vote.open).is_true()
	assert_bool(_vote.has_voted).is_false()
	assert_bool(_vote.is_skipped).is_false()
	assert_int(_vote.votes).is_equal(0)
	assert_int(_vote.total).is_equal(2)


func test_everyone_must_vote() -> void:
	_world.add_player(2, Vector3(2, 0, 0))
	_land()
	assert_int(_vote.total).is_equal(2)

	_vote.register_vote(1)
	assert_int(_vote.votes).is_equal(1)
	assert_bool(_vote.is_skipped).is_false()

	# a second vote from the same player, or one from someone who isn't playing, counts nothing
	_vote.register_vote(1)
	_vote.register_vote(99)
	assert_int(_vote.votes).is_equal(1)
	await await_millis(300)
	assert_int(_loop.phase).is_equal(GameLoopManager.Phase.LANDING)

	_vote.register_vote(2)
	assert_int(_vote.votes).is_equal(2)
	assert_bool(_vote.is_skipped).is_true()
	await _wait_for(func(): return _loop.phase == GameLoopManager.Phase.RESULTS)
	assert_int(_loop.phase).is_equal(GameLoopManager.Phase.RESULTS)
	assert_int(_shown).is_equal(1)


func test_a_player_leaving_lowers_the_total_and_can_finish_the_vote() -> void:
	var other = _world.add_player(2, Vector3(2, 0, 0))
	_world.add_player(3, Vector3(-2, 0, 0))
	_land()
	_vote.register_vote(1)
	assert_int(_vote.total).is_equal(3)

	# the connection closes first (the node goes a moment later): 1/2, still waiting for player 3
	_vote._on_peer_disconnected(2)
	other.queue_free()
	await await_idle_frame()
	assert_int(_vote.total).is_equal(2)
	assert_int(_vote.votes).is_equal(1)
	assert_bool(_vote.is_skipped).is_false()

	# player 3 leaves without voting: everyone left has voted
	_world.root.get_node("3").queue_free()
	await await_idle_frame()
	assert_bool(_vote.is_skipped).is_true()
	await _wait_for(func(): return _loop.phase == GameLoopManager.Phase.RESULTS)
	assert_int(_loop.phase).is_equal(GameLoopManager.Phase.RESULTS)


func test_a_leaver_who_had_voted_no_longer_counts() -> void:
	var other = _world.add_player(2, Vector3(2, 0, 0))
	_world.add_player(3, Vector3(-2, 0, 0))
	_land()
	_vote.register_vote(2)
	other.queue_free()
	await await_idle_frame()
	assert_int(_vote.votes).is_equal(0)
	assert_int(_vote.total).is_equal(2)


func test_votes_reset_for_the_next_cinematic() -> void:
	_land()
	_vote.request_skip()
	await _wait_for(func(): return _loop.phase == GameLoopManager.Phase.RESULTS)
	assert_int(_vote.votes).is_equal(0)

	# back to the lobby, then the next round crashes: a fresh vote
	_results.ready_up()
	await _wait_for(func(): return _loop.phase == GameLoopManager.Phase.LOBBY)
	HighLevelNetworkHandler.is_started = true
	_loop._on_game_started()
	await _wait_for(func(): return _loop.phase == GameLoopManager.Phase.LOADING)
	_loop._on_takeoff_phase_changed(2)
	_loop.finish_flight(GameLoopManager.EndReason.INTEGRITY_FAILED)
	assert_bool(_vote.open).is_true()
	assert_bool(_vote.has_voted).is_false()
	assert_bool(_vote.is_skipped).is_false()
	assert_int(_vote.votes).is_equal(0)
	assert_int(_vote.total).is_equal(1)


func test_the_key_votes_only_after_the_cinematic_settled() -> void:
	_world.add_player(2, Vector3(2, 0, 0))
	_land()

	# pressed right as the flight ends (a jump, say): not a vote
	_press_skip()
	await await_idle_frame()
	assert_bool(_vote.has_voted).is_false()

	await await_millis(int(CinematicSkipVote.VOTE_DELAY * 1000.0) + 200)
	_press_skip()
	await await_idle_frame()
	assert_bool(_vote.has_voted).is_true()
	assert_int(_vote.votes).is_equal(1)
	assert_int(_vote.total).is_equal(2)


func test_the_prompt_shows_the_count() -> void:
	var hud: SkipVoteHud = _vote.get_node("SkipVoteHud")
	var panel: Control = hud.get_node("%SkipPanel")
	await await_idle_frame()
	assert_bool(panel.visible).is_false()

	_world.add_player(2, Vector3(2, 0, 0))
	_land()
	await await_idle_frame()
	assert_bool(panel.visible).is_true()
	assert_str(hud.prompt_text()).is_equal("Press SPACE to skip  0/2")

	_vote.request_skip()
	await await_idle_frame()
	assert_str(hud.prompt_text()).is_equal("Voted to skip  1/2")
	assert_str(hud.get_node("%SkipLabel").text).is_equal("Voted to skip  1/2")

	_vote.register_vote(2)
	await await_idle_frame()
	assert_bool(panel.visible).is_false()


func test_the_director_jumps_a_motion_to_its_last_frame_and_ends_normally() -> void:
	var director: CutsceneDirector = DIRECTOR_SCENE.instantiate()
	director.fade_seconds = 0.0
	_world.root.add_child(director)
	var frames: Array[float] = []
	var finished := [false]
	director.cutscene_finished.connect(func(): finished[0] = true)

	director.play(Cutscene.from_motion(20.0, func(p: float): frames.append(p), Cutscene.Skip.CREW_VOTE))
	await await_millis(100)
	assert_bool(director.playing).is_true()
	director.skip_to_end()
	await _wait_for(func(): return finished[0], 1000)

	assert_bool(finished[0]).is_true()
	assert_bool(director.playing).is_false()
	assert_float(frames.back()).is_equal(1.0)
	assert_bool(director.caption.visible).is_false()
