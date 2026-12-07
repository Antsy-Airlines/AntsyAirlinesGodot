extends GdUnitTestSuite
## The debug panel (DebugPanel autoload): systems add actions, the buttons run them, unavailable ones don't run,
## actions leave with their node, F9 opens and closes it, and the UI style switch lives on it.

# Declaring tracking variables
var _source: Node # the node owning the test's actions
var _runs: int = 0 # how many times the test action ran
var _allowed: bool = true # what the test action's availability check says


func before_test() -> void:
	_runs = 0
	_allowed = true
	_source = Node.new() # freed in after_test: auto_free frees too late and gdUnit counts it as an orphan
	add_child(_source)


func after_test() -> void:
	DebugPanel.set_open(false)
	# Guard case for a test that already freed it
	if is_instance_valid(_source):
		_source.free() # also leaves the tree, so its actions go


func _add_test_action() -> void:
	## This function adds the action the tests press
	DebugPanel.add_action(_source, "Test action", func() -> void: _runs += 1, func() -> bool: return _allowed)


func test_debug_runs_get_the_panel() -> void:
	assert_bool(DebugPanel.is_enabled()).is_true()


func test_an_action_runs_from_its_button() -> void:
	_add_test_action()
	assert_array(Array(DebugPanel.action_labels())).contains(["Test action"])
	assert_bool(DebugPanel.run_action("Test action")).is_true()
	assert_int(_runs).is_equal(1)


func test_an_unavailable_action_does_not_run() -> void:
	_add_test_action()
	_allowed = false
	assert_bool(DebugPanel.run_action("Test action")).is_false()
	assert_int(_runs).is_equal(0)


func test_actions_leave_with_their_node() -> void:
	_add_test_action()
	remove_child(_source)
	assert_array(Array(DebugPanel.action_labels())).not_contains(["Test action"])


func test_f9_opens_and_closes_the_panel() -> void:
	var press := InputEventKey.new()
	press.keycode = KEY_F9
	press.pressed = true
	DebugPanel._unhandled_key_input(press)
	assert_bool(DebugPanel.is_open()).is_true()
	DebugPanel._unhandled_key_input(press)
	assert_bool(DebugPanel.is_open()).is_false()


func test_the_ui_style_switch_is_a_panel_action() -> void:
	assert_array(Array(DebugPanel.action_labels())).contains(["Next UI style"])
	var start: UiStyle = UiStyles.current
	DebugPanel.run_action("Next UI style")
	assert_object(UiStyles.current).is_not_same(start)
	# back to where the developer had it (cycling also saves it again)
	while UiStyles.current != start:
		UiStyles.cycle()
