extends GdUnitTestSuite
## The title screen and the lobby overlay, without a network: messages, the code box,
## the saved username, the host box and the Tab menu.
## The saved username file is backed up first and put back after, so a local run never changes it.

# Getting References for the scenes under test
const TitleScene := preload("res://scenes/ui/title_screen.tscn") # first screen
const HudScene := preload("res://scenes/ui/lobby_hud.tscn") # lobby overlay

# Declaring tracking variables
var _saved_cfg: String = "" # player.cfg as it was before the tests ("" if there was none)
var _had_cfg: bool = false # if player.cfg existed before the tests
var _saved_user: String = "" # the username in the autoload before each test
var _node: Node # the screen made for the current test


func before() -> void:
	_had_cfg = FileAccess.file_exists(TitleScreen.SAVE_PATH)
	if _had_cfg:
		_saved_cfg = FileAccess.get_file_as_string(TitleScreen.SAVE_PATH)


func after() -> void:
	# putting the saved username file back the way it was
	if _had_cfg:
		var file = FileAccess.open(TitleScreen.SAVE_PATH, FileAccess.WRITE)
		file.store_string(_saved_cfg)
		file.close()
	elif FileAccess.file_exists(TitleScreen.SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TitleScreen.SAVE_PATH))


func before_test() -> void:
	_saved_user = HighLevelNetworkHandler.username
	_node = null


func after_test() -> void:
	HighLevelNetworkHandler.username = _saved_user
	HighLevelNetworkHandler.last_error = ""
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _node != null:
		_node.queue_free()
	await await_idle_frame()


func _title() -> Control:
	## This function puts a fresh title screen in the tree
	_node = TitleScene.instantiate()
	get_tree().root.add_child(_node)
	return _node


func _hud() -> CanvasLayer:
	## This function puts a fresh lobby overlay in the tree
	_node = HudScene.instantiate()
	get_tree().root.add_child(_node)
	return _node


func _save_name(user_name: String) -> void:
	## This function writes a username into player.cfg like the title screen does
	# user_name: the name to remember
	var cfg = ConfigFile.new()
	cfg.set_value("player", "username", user_name)
	cfg.save(TitleScreen.SAVE_PATH)


# ---------------- title screen ----------------

func test_the_code_box_types_in_capitals() -> void:
	var title = _title()
	title._on_code_changed("ab3x")
	assert_str(title.get_node("%CodeInput").text).is_equal("AB3X")


func test_create_with_no_name_shows_why() -> void:
	var title = _title()
	title.get_node("%NameInput").text = "   "
	title._on_create()
	assert_str(title.get_node("%Message").text).is_equal("Please enter a username.")
	assert_bool(title.get_node("%CreateButton").disabled).is_false() # still free to try again
	assert_bool(LobbyDirectory._asking).is_false() # the front desk was never asked


func test_join_with_no_code_shows_why_and_remembers_the_name() -> void:
	var title = _title()
	title.get_node("%NameInput").text = "  Kim  "
	title.get_node("%CodeInput").text = ""
	title._on_join()
	assert_str(title.get_node("%Message").text).is_equal("Type the lobby code your friend shared.")
	assert_bool(LobbyDirectory._asking).is_false()

	# the good name was trimmed, kept for the lobby and saved for next time
	assert_str(HighLevelNetworkHandler.username).is_equal("Kim")
	assert_str(title._load_name()).is_equal("Kim")


func test_the_name_from_last_time_is_filled_in() -> void:
	_save_name("Remembered")
	var title = _title()
	assert_str(title.get_node("%NameInput").text).is_equal("Remembered")


func test_the_reason_we_were_sent_back_is_shown_once() -> void:
	HighLevelNetworkHandler.last_error = "Lost connection to the server."
	var title = _title()
	assert_str(title.get_node("%Message").text).is_equal("Lost connection to the server.")
	assert_str(HighLevelNetworkHandler.last_error).is_empty() # not shown again next time


func test_a_front_desk_problem_unlocks_the_buttons() -> void:
	var title = _title()
	title._set_busy(true)
	assert_bool(title.get_node("%JoinButton").disabled).is_true()

	title._on_lobby_failed("No lobby with code ZZZZZ.")
	assert_str(title.get_node("%Message").text).is_equal("No lobby with code ZZZZZ.")
	assert_bool(title.get_node("%JoinButton").disabled).is_false()
	assert_bool(title.get_node("%NameInput").editable).is_true()


func test_the_first_page_offers_the_modes() -> void:
	var title = _title()
	assert_bool(title.get_node("%ModeMenu").visible).is_true()
	assert_bool(title.get_node("%MultiplayerMenu").visible).is_false()
	assert_bool(title.get_node("%QuitButton").visible).is_true()


func test_the_admin_badge_explains_admin_mode_on_hover() -> void:
	var title = _title()
	var info: Control = title.get_node("%AdminInfo")
	assert_bool(info.visible).is_false()
	title.get_node("%AdminBadge").mouse_entered.emit()
	assert_bool(info.visible).is_true()
	assert_str(title.get_node("%Text").text).contains("F9")
	assert_float(info.size.y).is_less(info.size.x) # wraps at its set width instead of growing tall
	title.get_node("%AdminBadge").mouse_exited.emit()
	assert_bool(info.visible).is_false()


func test_multiplayer_shows_the_lobby_page_and_back_returns() -> void:
	var title = _title()
	title.get_node("%MultiplayerButton").pressed.emit()
	assert_bool(title.get_node("%MultiplayerMenu").visible).is_true()
	assert_bool(title.get_node("%ModeMenu").visible).is_false()

	title.get_node("%BackButton").pressed.emit()
	assert_bool(title.get_node("%ModeMenu").visible).is_true()
	assert_bool(title.get_node("%MultiplayerMenu").visible).is_false()


func test_a_network_error_opens_the_multiplayer_page() -> void:
	HighLevelNetworkHandler.last_error = "Can't reach the server."
	var title = _title()
	assert_bool(title.get_node("%MultiplayerMenu").visible).is_true()
	assert_bool(title.get_node("%ModeMenu").visible).is_false()


func test_back_is_locked_while_the_front_desk_answers() -> void:
	var title = _title()
	title._set_busy(true)
	assert_bool(title.get_node("%BackButton").disabled).is_true()
	title._set_busy(false)
	assert_bool(title.get_node("%BackButton").disabled).is_false()


func test_singleplayer_uses_the_saved_name_or_a_stand_in() -> void:
	_save_name("Remembered")
	var title = _title()
	assert_str(title._solo_name()).is_equal("Remembered")

	_save_name("bad!name")
	assert_str(title._solo_name()).is_equal(TitleScreen.SOLO_NAME)


# ---------------- lobby overlay ----------------

func test_the_code_shows_only_once_we_have_one() -> void:
	var hud = _hud()
	hud._show_code("")
	assert_bool(hud.get_node("%CodePanel").visible).is_false()
	assert_bool(hud.get_node("%CopyButton").visible).is_false()

	hud._show_code("K7QXM")
	assert_bool(hud.get_node("%CodePanel").visible).is_true()
	assert_str(hud.get_node("%CodeLabel").text).is_equal("K7QXM")
	assert_str(hud.get_node("%MenuCode").text).is_equal("Code: K7QXM")


func test_the_host_sees_the_start_button() -> void:
	# offline we are peer 1, so host 1 is us
	var hud = _hud()
	hud._show_room(1, 1, false)
	assert_str(hud.get_node("%StatusLabel").text).starts_with("You")
	assert_str(hud.get_node("%StatusHint").text).is_equal("1/4 players · TAB to start")
	assert_bool(hud.get_node("%StartButton").visible).is_true()
	assert_bool(hud.get_node("%StartButton").disabled).is_false()
	assert_str(hud.get_node("%StartButton").text).is_equal("Start game")


func test_singleplayer_says_so_instead_of_a_player_count() -> void:
	HighLevelNetworkHandler.is_singleplayer = true
	var hud = _hud()
	hud._show_room(1, 1, false)
	HighLevelNetworkHandler.is_singleplayer = false
	assert_str(hud.get_node("%StatusLabel").text).is_equal("Singleplayer")
	assert_str(hud.get_node("%StatusHint").text).is_equal("TAB to start")
	assert_bool(hud.get_node("%StartButton").visible).is_true()
	assert_str(hud.get_node("%LeaveButton").text).is_equal("Quit to title")


func test_singleplayer_admin_says_so_and_names_the_debug_key() -> void:
	HighLevelNetworkHandler.is_singleplayer = true
	HighLevelNetworkHandler.is_admin = true
	var hud = _hud()
	hud._show_room(1, 1, false)
	HighLevelNetworkHandler.is_singleplayer = false
	HighLevelNetworkHandler.is_admin = false
	assert_str(hud.get_node("%StatusLabel").text).is_equal("Singleplayer admin")
	assert_str(hud.get_node("%StatusHint").text).is_equal("TAB to start · F9 debug panel")


func test_everyone_else_waits_for_the_host() -> void:
	var hud = _hud()
	hud._show_room(999, 3, false)
	assert_str(hud.get_node("%StatusLabel").text).is_equal("Waiting for the host to start")
	assert_str(hud.get_node("%StatusHint").text).is_equal("3/4 players")
	assert_bool(hud.get_node("%StartButton").visible).is_false()


func test_start_is_locked_with_too_few_players() -> void:
	var hud = _hud()
	hud._show_room(1, 0, false)
	assert_bool(hud.get_node("%StartButton").disabled).is_true()
	assert_str(hud.get_node("%StatusHint").text).ends_with("need 1 to start")


func test_the_lobby_boxes_hide_once_the_game_starts() -> void:
	var hud = _hud()
	hud._show_room(1, 2, false)
	hud._show_room(1, 2, true)
	assert_bool(hud.get_node("%StatusPanel").visible).is_false()
	assert_bool(hud.get_node("%StartButton").visible).is_false()


func test_tab_opens_and_closes_the_menu() -> void:
	var hud = _hud()
	var tab = InputEventAction.new()
	tab.action = "toggle_menu"
	tab.pressed = true

	hud._unhandled_input(tab)
	assert_bool(hud.get_node("%Menu").visible).is_true()
	hud._input(tab) # closing comes first, before a focused button could take Tab
	assert_bool(hud.get_node("%Menu").visible).is_false()


func test_esc_leaves_the_menu_alone() -> void:
	var hud = _hud()
	var esc = InputEventAction.new()
	esc.action = "ui_cancel"
	esc.pressed = true

	hud._unhandled_input(esc)
	assert_bool(hud.get_node("%Menu").visible).is_false()
	hud._open_menu()
	hud._input(esc)
	hud._unhandled_input(esc)
	assert_bool(hud.get_node("%Menu").visible).is_true()
	hud._close_menu()


func test_copying_the_code_says_copied_outside_a_browser() -> void:
	var hud = _hud()
	hud._show_code("K7QXM")
	hud._on_copy()
	assert_str(hud.get_node("%CopyButton").text).is_equal(hud.COPIED_TEXT)


func test_the_corner_names_the_menu_key() -> void:
	var hud = _hud()
	assert_str(hud.get_node("%CodeHint").text).is_equal("TAB to copy or leave")


func test_the_browser_note_shows_only_in_a_browser_below_the_hidden_note() -> void:
	var hud = _hud()
	var hidden_note: Label = hud.get_node("%HiddenNote")
	var browser_note: Label = hud.get_node("%BrowserNote")
	assert_bool(browser_note.visible).is_equal(Platform.is_web())
	assert_object(browser_note.get_parent()).is_same(hidden_note.get_parent())
	assert_int(browser_note.get_index()).is_greater(hidden_note.get_index())
