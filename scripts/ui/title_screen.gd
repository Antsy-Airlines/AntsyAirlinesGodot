class_name TitleScreen
extends Control
## First screen of the game: Multiplayer, Singleplayer, Singleplayer admin or Quit.
## Multiplayer asks for a username, then creates a lobby or joins one with a code (through the front desk).
## Singleplayer goes straight to the lobby scene with no connection at all (HighLevelNetworkHandler.start_singleplayer).
## Singleplayer admin is the same, plus the debug panel (HighLevelNetworkHandler.is_admin); hovering its "?" explains it.

# Declaring Default/Const variables
const LOBBY_SCENE := "res://scenes/levels/lobby.tscn" # scene we go to once we have a lobby
const DESK_SCENE := "res://scenes/network/front_desk.tscn" # scene the --server build runs
const SAVE_PATH := "user://player.cfg" # file that remembers the username for next time
const MAX_NAME_LEN := 16 # longest username allowed
const ERROR_LOOK := &"DangerLabel" # red text for problems
const STATUS_LOOK := &"MutedLabel" # dim text for "Creating lobby..."
const SOLO_NAME := "Pilot" # singleplayer name when no good username was saved yet
const MODE_SUBTITLE := "Fly alone or with friends" # subtitle on the first page
const MULTI_SUBTITLE := "Pick a name, then start a lobby or join one" # subtitle on the multiplayer page
const ADMIN_TEXT := "Singleplayer with the debug panel (%s), for testing the game fast: start any challenge, " 		+ "land or crash on demand, or give yourself money for shop upgrades." # the admin note, %s is the panel key
const INFO_GAP := 12 # px: room between the "?" badge and the admin note
const SCREEN_EDGE := 8 # px: closest the admin note gets to the window's edge

# Getting References for everyone in the scene
@onready var _subtitle: Label = %Subtitle # line under the title, says what to do on this page
@onready var _mode_menu: Control = %ModeMenu # first page: Multiplayer, Singleplayer, Quit
@onready var _multi_menu: Control = %MultiplayerMenu # multiplayer page: username, create or join
@onready var _multi_button: Button = %MultiplayerButton # opens the multiplayer page
@onready var _solo_button: Button = %SingleplayerButton # starts a game alone, offline
@onready var _admin_button: Button = %AdminButton # starts a game alone with the debug panel
@onready var _admin_badge: Control = %AdminBadge # the "?" inside the admin button; hovering it shows the note
@onready var _admin_info: Control = %AdminInfo # the note explaining Singleplayer admin
@onready var _back_button: Button = %BackButton # multiplayer page back to the first page
@onready var _name_input: LineEdit = %NameInput # box where the username is typed
@onready var _code_input: LineEdit = %CodeInput # box where a friend's lobby code is typed
@onready var _message: Label = %Message # text for problems and progress
@onready var _create_button: Button = %CreateButton # makes a new lobby
@onready var _join_button: Button = %JoinButton # joins the lobby in the code box
@onready var _quit_button: Button = %QuitButton # closes the game

# Declaring tracking variables
var _rejoining: String = "" # the lobby code we are joining again by ourselves ("" when the player asked)


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# servers have no screen: the front desk hands out codes, a room runs one lobby
	if HighLevelNetworkHandler.has_flag("--server"):
		get_tree().change_scene_to_file.call_deferred(DESK_SCENE)
		return
	if HighLevelNetworkHandler.has_flag("--room"):
		get_tree().change_scene_to_file.call_deferred(LOBBY_SCENE)
		return

	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE # the lobby locks the mouse, so freeing it here

	# the title must always be usable: H does nothing here, and quitting with the UI hidden shows it again
	add_to_group(UiHider.BLOCK_GROUP)
	UiHider.keep(self)
	HideUi.set_ui_hidden(false)

	# connecting the buttons
	_multi_button.pressed.connect(_show_multiplayer)
	_solo_button.pressed.connect(_on_singleplayer)
	_admin_button.pressed.connect(_on_singleplayer.bind(true))
	_admin_badge.mouse_entered.connect(_show_admin_info.bind(true))
	_admin_badge.mouse_exited.connect(_show_admin_info.bind(false))
	%Text.text = ADMIN_TEXT % KeyNames.of(DebugPanel.ACTION, "F9")
	_back_button.pressed.connect(_show_modes)
	_create_button.pressed.connect(_on_create)
	_join_button.pressed.connect(_on_join)
	_quit_button.pressed.connect(get_tree().quit)
	_quit_button.visible = Platform.can_quit() # a browser tab can't close itself

	# connecting the text boxes
	_name_input.text_submitted.connect(func(_text): _code_input.grab_focus()) # enter moves on to the code box
	_name_input.text_changed.connect(func(_text): _show_message("")) # clearing old errors while typing
	_code_input.text_submitted.connect(func(_text): _on_join()) # enter in the code box joins
	_code_input.text_changed.connect(_on_code_changed)

	# connecting the front desk answers
	LobbyDirectory.lobby_found.connect(_on_lobby_found)
	LobbyDirectory.lobby_failed.connect(_on_lobby_failed)

	# filling in the name from last time
	_name_input.text = _load_name()
	_name_input.caret_column = _name_input.text.length()

	# showing why we came back here, if the network sent us back (on the multiplayer page, where it happened)
	var error = HighLevelNetworkHandler.last_error
	HighLevelNetworkHandler.last_error = ""
	if error != "":
		_show_multiplayer()
		_show_message(error)
	else:
		_show_modes()

	# coming back to a lobby we just left to catch up (a hidden browser tab, a lost connection)
	var code: String = HighLevelNetworkHandler.rejoin_code
	HighLevelNetworkHandler.rejoin_code = ""
	if code != "":
		_rejoin(code)


func _show_modes() -> void:
	## This function shows the first page: Multiplayer, Singleplayer, Quit
	_multi_menu.visible = false
	_mode_menu.visible = true
	_subtitle.text = MODE_SUBTITLE
	_multi_button.grab_focus()


func _show_multiplayer() -> void:
	## This function shows the multiplayer page: username, then create or join a lobby
	_mode_menu.visible = false
	_multi_menu.visible = true
	_show_admin_info(false)
	_subtitle.text = MULTI_SUBTITLE
	_show_message("")
	_name_input.grab_focus()


func _on_singleplayer(admin: bool = false) -> void:
	## This function starts a game alone: no front desk, no server, everything runs on this computer
	# admin: true for Singleplayer admin, which also gets the debug panel
	HighLevelNetworkHandler.username = _solo_name()
	HighLevelNetworkHandler.is_singleplayer = true # the lobby scene starts offline instead of connecting
	HighLevelNetworkHandler.is_admin = admin

	_solo_button.disabled = true # no double starts while the scene changes
	_admin_button.disabled = true
	_show_admin_info(false)
	SceneTransition.change_scene(LOBBY_SCENE)


func _show_admin_info(open: bool) -> void:
	## This function shows the Singleplayer admin note beside the "?" badge, or hides it
	# open: true while the mouse is over the badge
	_admin_info.visible = open
	# Guard case for hiding
	if not open:
		return

	# shrinking to fit the text (a free-floating container only grows by itself), then to the right of the badge,
	# top edges level, kept inside the window
	_admin_info.reset_size()
	var badge := _admin_badge.get_global_rect()
	var room := (get_viewport_rect().size - _admin_info.size - Vector2.ONE * SCREEN_EDGE).max(Vector2.ONE * SCREEN_EDGE)
	_admin_info.global_position = Vector2(badge.end.x + INFO_GAP, badge.position.y).clamp(Vector2.ONE * SCREEN_EDGE, room)


func _on_create() -> void:
	## This function asks the front desk for a brand new lobby
	# Guard case for a bad username
	if not _check_and_save_name():
		return

	_set_busy(true)
	_show_message("Creating lobby...", false)
	LobbyDirectory.create_lobby()


func _on_join() -> void:
	## This function asks the front desk for the lobby in the code box
	# Guard case for a bad username
	if not _check_and_save_name():
		return

	# Guard case for an empty code box
	var code = _code_input.text.strip_edges()
	if code.is_empty():
		_show_message("Type the lobby code your friend shared.")
		_code_input.grab_focus()
		return

	_set_busy(true)
	_show_message("Joining %s..." % code, false)
	LobbyDirectory.join_lobby(code)


func _rejoin(code: String) -> void:
	## This function joins a lobby again by itself, with the name we had there (HighLevelNetworkHandler.rejoin)
	# code: the lobby code
	_show_multiplayer()
	_code_input.text = code
	_rejoining = code
	_set_busy(true)
	_show_message("Catching up: rejoining %s..." % code, false)
	LobbyDirectory.join_lobby(code)


func _solo_name() -> String:
	## This function gives the singleplayer name: the saved username if it is still a good one, else SOLO_NAME
	var saved_name = _load_name()
	return saved_name if check_name(saved_name) == "" else SOLO_NAME


func _on_code_changed(new_text: String) -> void:
	## This function keeps the code box in capitals while typing
	# new_text: what is in the box now
	var caret = _code_input.caret_column
	_code_input.text = new_text.to_upper()
	_code_input.caret_column = caret # keeping the cursor where it was
	_show_message("")


func _on_lobby_found(code: String, port: int) -> void:
	## This function moves the player to the lobby the front desk gave
	# code: the lobby code
	# port: the room's port
	print("[client] front desk sent us to lobby %s on port %d" % [code, port])
	HighLevelNetworkHandler.room_port = port
	SceneTransition.change_scene(LOBBY_SCENE)


func _on_lobby_failed(reason: String) -> void:
	## This function shows why the front desk couldn't help, so the player can try again
	# reason: message from the front desk
	_set_busy(false)
	# saying it was the automatic rejoin that failed, so the player knows why they are here
	if _rejoining != "":
		reason = "Couldn't rejoin %s: %s" % [_rejoining, reason]
		_rejoining = ""
	_show_message(reason)


func _check_and_save_name() -> bool:
	## This function checks the username, saves it, and says if it was fine
	var name_err = check_name(_name_input.text)

	# Guard case for a bad username
	if name_err != "":
		_show_message(name_err)
		_name_input.grab_focus()
		return false

	# remembering the name for the lobby and for next time
	var clean_name = _name_input.text.strip_edges()
	HighLevelNetworkHandler.username = clean_name
	_save_name(clean_name)
	return true


func _set_busy(busy: bool) -> void:
	## This function locks the buttons while we wait for the front desk
	# busy: true while waiting
	_create_button.disabled = busy
	_join_button.disabled = busy
	_back_button.disabled = busy
	_name_input.editable = not busy
	_code_input.editable = not busy


func _show_message(text: String, is_error: bool = true) -> void:
	## This function shows a message under the buttons
	# text: what to show ("" hides it)
	# is_error: red for problems, dim for progress
	_message.text = text
	_message.theme_type_variation = ERROR_LOOK if is_error else STATUS_LOOK


static func check_name(raw_name:String) -> String:
	## This function says what is wrong with a username, or gives "" if it is fine
	# raw_name: the username as the player typed it
	var clean_name = raw_name.strip_edges()

	# checking the length
	if clean_name.is_empty():
		return "Please enter a username."
	if clean_name.length() > MAX_NAME_LEN:
		return "Usernames can be at most %d characters." % MAX_NAME_LEN

	# checking every character is allowed
	var allowed = RegEx.create_from_string("^[A-Za-z0-9 _-]+$")
	if allowed.search(clean_name) == null:
		return "Use only letters, numbers, spaces, _ and -."

	return ""


func _load_name() -> String:
	## This function reads the username saved last time
	var cfg = ConfigFile.new()

	# if nothing is saved yet (first time playing)
	if cfg.load(SAVE_PATH) != OK:
		return ""

	return cfg.get_value("player", "username", "")


func _save_name(user_name:String) -> void:
	## This function saves the username for next time
	# user_name: the username that already passed check_name
	var cfg = ConfigFile.new()
	cfg.set_value("player", "username", user_name)
	cfg.save(SAVE_PATH)
