extends GdUnitTestSuite


func test_starts_waiting_for_the_lobby() -> void:
	var loop = GameLoopManager.new()
	assert_int(loop.phase).is_equal(GameLoopManager.Phase.LOBBY)
	assert_int(loop.round_number).is_equal(0)
	assert_bool(loop.all_cargo_loaded).is_false()
	loop.free()


func test_every_phase_has_a_readable_name() -> void:
	assert_str(GameLoopManager.phase_name(GameLoopManager.Phase.LOBBY)).is_equal("LOBBY")
	assert_str(GameLoopManager.phase_name(GameLoopManager.Phase.LOADING)).is_equal("LOADING")
	assert_str(GameLoopManager.phase_name(GameLoopManager.Phase.TAKEOFF)).is_equal("TAKEOFF")
	assert_str(GameLoopManager.phase_name(GameLoopManager.Phase.FLYING)).is_equal("FLYING")
	assert_str(GameLoopManager.phase_name(GameLoopManager.Phase.LANDING)).is_equal("LANDING")
	assert_str(GameLoopManager.phase_name(GameLoopManager.Phase.GAME_OVER)).is_equal("GAME_OVER")
	assert_str(GameLoopManager.phase_name(GameLoopManager.Phase.RESULTS)).is_equal("RESULTS")


func test_phase_changed_emits_once_per_change() -> void:
	var loop = GameLoopManager.new()
	var changes = []
	loop.phase_changed.connect(func(p: int, r: int): changes.append([p, r]))
	loop.round_number = 1
	loop._set_phase(GameLoopManager.Phase.LOADING)
	loop._set_phase(GameLoopManager.Phase.LOADING)
	loop._set_phase(GameLoopManager.Phase.TAKEOFF)
	assert_int(changes.size()).is_equal(2)
	assert_array(changes).contains([[GameLoopManager.Phase.LOADING, 1], [GameLoopManager.Phase.TAKEOFF, 1]])
	loop.free()
