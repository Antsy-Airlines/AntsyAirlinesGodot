extends GdUnitTestSuite
## Key names for prompts and the controls list: keys by their name, mouse buttons as clicks (the left one carries
## passengers), a fallback for actions with nothing bound, and the controls list showing the carry click.

# Getting References for the scripts under test
const ControlsScript := preload("res://scripts/ui/controls_hud.gd") # its ROWS


func test_keys_read_as_their_name() -> void:
	assert_str(KeyNames.of(&"interact")).is_equal("E")
	assert_str(KeyNames.of(&"drop")).is_equal("G")


func test_the_carry_action_is_the_left_click() -> void:
	assert_str(KeyNames.of(Interactable.CLICK)).is_equal("LEFT CLICK")


func test_mouse_buttons_read_as_clicks() -> void:
	assert_str(KeyNames.mouse_name(MOUSE_BUTTON_LEFT)).is_equal("LEFT CLICK")
	assert_str(KeyNames.mouse_name(MOUSE_BUTTON_RIGHT)).is_equal("RIGHT CLICK")
	assert_str(KeyNames.mouse_name(MOUSE_BUTTON_MIDDLE)).is_equal("MIDDLE CLICK")
	assert_str(KeyNames.mouse_name(MOUSE_BUTTON_XBUTTON1)).is_equal("MOUSE %d" % MOUSE_BUTTON_XBUTTON1)


func test_an_unknown_action_gets_the_fallback() -> void:
	assert_str(KeyNames.of(&"no_such_action", "-")).is_equal("-")


func test_the_controls_list_has_a_row_for_carrying() -> void:
	var rows = ControlsScript.ROWS.filter(func(row): return row.actions.has(Interactable.CLICK))
	assert_int(rows.size()).is_equal(1)
	assert_str(rows[0].text).is_equal("Carry passenger")
