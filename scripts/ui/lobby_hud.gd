extends CanvasLayer
## Lobby overlay for players: the lobby code to share in the corner, and a menu (Tab) to copy it or leave.
## Tab opens and closes the menu. Esc is left alone: in a browser it frees the mouse and leaves full screen.
## Before the game starts it also shows who the host is, and gives the host a Start button.
## In the waiting room (between flights) it shows our money (Wallet), what the last flight paid, and where to spend it.
## In the bottom left corner it lists the upgrades we own, all the time (lobby and flight; hidden in cutscenes).

# Declaring Default/Const variables
const COPIED_TIME := 1.5 # seconds the copy button says "Copied!" (or that copying failed)
const COPY_TEXT := "Copy code" # the copy button's usual text
const COPIED_TEXT := "Copied!" # the copy button after the code reached the clipboard
const COPY_FAILED_TEXT := "Copy failed, type it in" # the copy button when the browser refused the clipboard
const MENU_ACTION := &"toggle_menu" # the input action that opens and closes the menu (Tab)
const HIDDEN_NOTE := "UI hidden. Press %s to show it" # under the menu while the UI is hidden, %s is the key
const BROWSER_NOTE := "Esc frees the mouse and exits full screen" # under the menu in a browser build
const CODE_HINT := "%s to copy or leave" # under the code in the corner, %s is the menu key

# Getting References for everyone in the scene
@onready var _code_panel: PanelContainer = %CodePanel # corner box with the code
@onready var _code_label: Label = %CodeLabel # the code in the corner
@onready var _menu: Control = %Menu # the menu (Tab), hidden while playing
@onready var _menu_code: Label = %MenuCode # the code inside the menu
@onready var _copy_button: Button = %CopyButton # copies the code
@onready var _back_button: Button = %BackButton # closes the menu
@onready var _leave_button: Button = %LeaveButton # goes back to the title screen
@onready var _start_button: Button = %StartButton # host only: starts the game for everyone
@onready var _status_panel: PanelContainer = %StatusPanel # top box: host / waiting and player count
@onready var _status_label: Label = %StatusLabel # "You're the host" or "Waiting for the host"
@onready var _status_hint: Label = %StatusHint # player count and what to do next
@onready var _wallet_panel: PanelContainer = %WalletPanel # our money, in the waiting room only
@onready var _money_label: Label = %MoneyLabel # "$350"
@onready var _earned_label: Label = %EarnedLabel # "Last flight +$120" (hidden before the first flight)
@onready var _upgrades_panel: PanelContainer = %UpgradesPanel # bottom left: the upgrades we own (hidden if none)
@onready var _upgrades_list: VBoxContainer = %UpgradesList # one label per owned upgrade
@onready var _code_hint: Label = %CodeHint # under the code: how to open the menu
@onready var _hidden_note: Label = %HiddenNote # under the menu: the UI is hidden and how to show it
@onready var _browser_note: Label = %BrowserNote # under the menu (below the hidden note): what Esc does in a browser

# Declaring tracking variables
var _shown_upgrades: Array[String] = [] # the upgrade ids the list shows now, so it is only rebuilt when they change


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# the server has no screen, so it doesn't need the overlay
	if HighLevelNetworkHandler.is_server_launch():
		queue_free()
		return

	# hiding everything until the server lets us in
	_menu.visible = false

	# the menu stays usable while the UI is hidden (H), with a note saying so
	UiHider.keep(_menu)
	_hidden_note.text = HIDDEN_NOTE % KeyNames.of(UiHider.ACTION, "H")
	_show_hidden_note(HideUi.ui_hidden)
	HideUi.ui_hidden_changed.connect(_show_hidden_note)
	_browser_note.text = BROWSER_NOTE
	_browser_note.visible = Platform.is_web()
	_code_hint.text = CODE_HINT % _menu_key()
	_show_code(HighLevelNetworkHandler.room_code)

	# connecting the buttons and the join signal
	HighLevelNetworkHandler.lobby_joined.connect(_show_code)
	_copy_button.pressed.connect(_on_copy)
	_back_button.pressed.connect(_close_menu)
	_leave_button.pressed.connect(HighLevelNetworkHandler.leave_lobby)

	# showing who can start, and hiding it all once the game starts
	HighLevelNetworkHandler.room_state_changed.connect(_show_room)
	HighLevelNetworkHandler.game_started.connect(_on_game_started)
	_start_button.pressed.connect(_on_start)

	# alone there is no lobby to leave, just the game
	if HighLevelNetworkHandler.is_singleplayer:
		_leave_button.text = "Quit to title"


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(_delta: float) -> void:
	_show_wallet()


func _show_wallet() -> void:
	## This function shows our money while we are in the waiting room (our player may arrive after the HUD)
	var scene = get_tree().current_scene
	var me = scene.get_node_or_null(str(multiplayer.get_unique_id())) if scene != null else null
	var wallet = Wallet.of(me)
	_show_upgrades(wallet)
	_wallet_panel.visible = wallet != null and not HighLevelNetworkHandler.is_started
	# Guard case for nothing to show
	if not _wallet_panel.visible:
		return
	_money_label.text = "$%d" % wallet.money
	_earned_label.text = "Last flight +$%d" % wallet.last_earned
	_earned_label.visible = wallet.last_earned > 0


func _show_upgrades(wallet: Wallet) -> void:
	## This function lists the upgrades we own in the bottom left corner, by name
	# wallet: our wallet (null: our player isn't here yet, nothing to list)
	var owned: Array[String] = wallet.upgrades if wallet != null else ([] as Array[String])
	_upgrades_panel.visible = not owned.is_empty()
	# Guard case for the same upgrades as last frame
	if owned == _shown_upgrades:
		return
	_shown_upgrades = owned.duplicate()
	for label in _upgrades_list.get_children():
		label.queue_free()
	for id in owned:
		var upgrade = UpgradeCatalog.main().find(id)
		var label = Label.new()
		label.text = upgrade.display_name if upgrade != null else id
		label.theme_type_variation = &"AccentLabel"
		_upgrades_list.add_child(label)


# Called for every input event, before the GUI sees it.
func _input(event: InputEvent) -> void:
	# Guard case for anything but Tab while the menu is open (opening waits for _unhandled_input)
	if not _menu.visible or not event.is_action_pressed(MENU_ACTION):
		return

	# Tab closes the menu; handled here, or a focused button would take Tab to move the focus on
	_close_menu()
	get_viewport().set_input_as_handled()


# Called for input nothing else used (an open item picker takes Tab first and closes itself).
func _unhandled_input(event: InputEvent) -> void:
	# Guard case for anything but Tab: the player and camera handle it
	if not event.is_action_pressed(MENU_ACTION):
		return

	_open_menu()
	get_viewport().set_input_as_handled() # the camera doesn't need to see this Tab


func _open_menu() -> void:
	## This function shows the menu and frees the mouse so the buttons can be clicked
	_menu.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _close_menu() -> void:
	## This function hides the menu and locks the mouse again for looking around
	_menu.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _menu_key() -> String:
	## This function gives the name of the key that opens the menu, like "TAB"
	return KeyNames.of(MENU_ACTION, "Tab")


func _show_hidden_note(ui_hidden: bool) -> void:
	## This function shows the note under the menu while the UI is hidden
	# ui_hidden: true while the HUDs are hidden
	_hidden_note.visible = ui_hidden


func _show_code(code: String) -> void:
	## This function puts the lobby code on screen, or hides it if there is none
	# code: the lobby code from the server
	var has_code = code != ""

	_code_label.text = code
	_menu_code.text = "Code: %s" % code
	_code_panel.visible = has_code
	_menu_code.visible = has_code
	_copy_button.visible = has_code


func _show_room(host: int, count: int, started: bool) -> void:
	## This function updates the top box and the Start button when the lobby changes
	# host: peer id of the host
	# count: players in the lobby
	# started: true once the game started
	var is_host = host == multiplayer.get_unique_id()
	var enough = count >= HighLevelNetworkHandler.MIN_PLAYERS
	var players = "%d/%d players" % [count, HighLevelNetworkHandler.MAX_PLAYERS]

	# Guard case for a game that already started (nothing to wait for)
	if started:
		_on_game_started()
		return

	# host sees what they need, everyone else sees they are waiting
	_status_panel.visible = true
	if HighLevelNetworkHandler.is_singleplayer and HighLevelNetworkHandler.is_admin:
		_status_label.text = "Singleplayer admin"
		_status_hint.text = "%s to start · %s debug panel" % [_menu_key(), KeyNames.of(DebugPanel.ACTION, "F9")]
	elif HighLevelNetworkHandler.is_singleplayer:
		_status_label.text = "Singleplayer"
		_status_hint.text = "%s to start" % _menu_key()
	elif is_host:
		_status_label.text = "You're the host"
		_status_hint.text = players + (" · %s to start" % _menu_key() if enough else " · need %d to start" % HighLevelNetworkHandler.MIN_PLAYERS)
	else:
		_status_label.text = "Waiting for the host to start"
		_status_hint.text = players

	# Start button only for the host, locked until enough players are in
	_start_button.visible = is_host
	_start_button.disabled = not enough
	_start_button.text = "Start game" if enough else "Need %d players" % HighLevelNetworkHandler.MIN_PLAYERS


func _on_start() -> void:
	## This function asks the server to start, then goes back to playing
	_start_button.disabled = true # no double starts while we wait for the server
	HighLevelNetworkHandler.request_start()
	_close_menu()


func _on_game_started() -> void:
	## This function hides the lobby-only parts once everyone is in the airport
	_status_panel.visible = false
	_start_button.visible = false


func _on_copy() -> void:
	## This function copies the lobby code so it can be pasted to friends
	var copied = Platform.copy_text(HighLevelNetworkHandler.room_code)

	# saying how it went for a moment (the tween stops if the overlay is gone)
	_copy_button.text = COPIED_TEXT if copied else COPY_FAILED_TEXT
	var tween = create_tween()
	tween.tween_callback(func(): _copy_button.text = COPY_TEXT).set_delay(COPIED_TIME)
