extends CanvasLayer
## Lobby overlay for players: the lobby code to share in the corner, and an Esc menu to copy it or leave.
## Before the game starts it also shows who the host is, and gives the host a Start button.

# Declaring Default/Const variables
const COPIED_TIME := 1.5 # seconds the copy button says "Copied!"

# Getting References for everyone in the scene
@onready var _code_panel: PanelContainer = %CodePanel # corner box with the code
@onready var _code_label: Label = %CodeLabel # the code in the corner
@onready var _menu: Control = %Menu # Esc menu, hidden while playing
@onready var _menu_code: Label = %MenuCode # the code inside the menu
@onready var _copy_button: Button = %CopyButton # copies the code
@onready var _back_button: Button = %BackButton # closes the menu
@onready var _leave_button: Button = %LeaveButton # goes back to the title screen
@onready var _settings_button: Button = %SettingsButton # opens the settings window over the menu
@onready var _start_button: Button = %StartButton # host only: starts the game for everyone
@onready var _status_panel: PanelContainer = %StatusPanel # top box: host / waiting and player count
@onready var _status_label: Label = %StatusLabel # "You're the host" or "Waiting for the host"
@onready var _status_hint: Label = %StatusHint # player count and what to do next

# Declaring tracking variables
var route_picker: OptionButton # host only, before the game: which route to fly (locked ones greyed out)
var _airline: Node # the airline next to this overlay (null in tests without one)
var _room: Array = [0, 0, false] # the last room state: host, count, started


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# the server has no screen, so it doesn't need the overlay
	if HighLevelNetworkHandler.is_server_launch():
		queue_free()
		return

	# hiding everything until the server lets us in
	_menu.visible = false
	_show_code(HighLevelNetworkHandler.room_code)

	# connecting the buttons and the join signal
	HighLevelNetworkHandler.lobby_joined.connect(_show_code)
	_copy_button.pressed.connect(_on_copy)
	_back_button.pressed.connect(_close_menu)
	_leave_button.pressed.connect(HighLevelNetworkHandler.leave_lobby)
	_settings_button.pressed.connect(open_settings)

	# showing who can start, and hiding it all once the game starts
	HighLevelNetworkHandler.room_state_changed.connect(_show_room)
	HighLevelNetworkHandler.game_started.connect(_on_game_started)
	_start_button.pressed.connect(_on_start)

	# the route picker sits under Start; the airline keeps the bank and route
	_airline = get_parent().get_node_or_null("Airline") if get_parent() != null else null
	_make_route_picker()
	if _airline != null:
		_airline.changed.connect(_on_airline_changed)


func _unhandled_input(event: InputEvent) -> void:
	# if it isn't Esc, the player and camera handle it
	if not event.is_action_pressed("ui_cancel"):
		return

	# Esc closes the settings window first, then the menu; or opens the menu
	var settings = get_node_or_null("SettingsPanel")
	if settings != null:
		settings.queue_free()
	elif _menu.visible:
		_close_menu()
	else:
		_open_menu()
	get_viewport().set_input_as_handled() # the camera doesn't need to see this Esc


func open_settings() -> void:
	## This function opens the settings window over the Esc menu
	if get_node_or_null("SettingsPanel") == null:
		add_child(GameSettings.make_panel())


func _open_menu() -> void:
	## This function shows the menu and frees the mouse so the buttons can be clicked
	_menu.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _close_menu() -> void:
	## This function hides the menu and locks the mouse again for looking around
	_menu.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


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
	_room = [host, count, started]
	var is_host = host == multiplayer.get_unique_id()
	var enough = count >= HighLevelNetworkHandler.MIN_PLAYERS
	var players = "%d/%d players" % [count, HighLevelNetworkHandler.MAX_PLAYERS] + _airline_text()

	# Guard case for a game that already started (nothing to wait for)
	if started:
		_on_game_started()
		return

	# host sees what they need, everyone else sees they are waiting
	_status_panel.visible = true
	if is_host:
		_status_label.text = "You're the host"
		_status_hint.text = players + (" · Esc to start" if enough else " · need %d to start" % HighLevelNetworkHandler.MIN_PLAYERS)
	else:
		_status_label.text = "Waiting for the host to start"
		_status_hint.text = players

	# Start button only for the host, locked until enough players are in
	_start_button.visible = is_host
	_start_button.disabled = not enough
	route_picker.visible = is_host and _airline != null
	_fill_route_picker()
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
	if route_picker != null:
		route_picker.visible = false


func _on_copy() -> void:
	## This function copies the lobby code so it can be pasted to friends
	DisplayServer.clipboard_set(HighLevelNetworkHandler.room_code)

	# showing "Copied!" for a moment (the tween stops if the overlay is gone)
	_copy_button.text = "Copied!"
	var tween = create_tween()
	tween.tween_callback(func(): _copy_button.text = "Copy code").set_delay(COPIED_TIME)


# ---------------- routes and the airline bank ----------------

func _make_route_picker() -> void:
	## This function adds the route picker under the Start button, hidden until we know we are the host
	route_picker = OptionButton.new()
	route_picker.name = "RoutePicker"
	route_picker.add_theme_font_size_override("font_size", 16)
	route_picker.visible = false
	_start_button.get_parent().add_child(route_picker)
	_start_button.get_parent().move_child(route_picker, _start_button.get_index() + 1)
	route_picker.item_selected.connect(_on_route_picked)
	_fill_route_picker()


func _fill_route_picker() -> void:
	## This function lists every route, greying out the ones the bank hasn't unlocked yet
	if route_picker == null:
		return
	route_picker.clear()
	for i in Airline.ROUTES.size():
		var info = Airline.ROUTES[i]
		var unlocked = _airline != null and _airline.is_unlocked(i)
		var label = "Route: %s (pay x%.1f)" % [info.name, info.pay] if unlocked else "%s: locked, bank $%d" % [info.name, info.unlock]
		route_picker.add_item(label, i)
		route_picker.set_item_disabled(i, not unlocked)
	if _airline != null:
		route_picker.select(_airline.route)


func _on_route_picked(index: int) -> void:
	## This function asks the server to fly the picked route next
	if _airline != null:
		_airline.choose_route(route_picker.get_item_id(index))


func _on_airline_changed() -> void:
	## This function refreshes the picker and the status line when the bank or route changes
	_fill_route_picker()
	if _status_panel.visible:
		_show_room(_room[0], _room[1], _room[2])


func _airline_text() -> String:
	## This function sums up the airline for the status line: the route and the bank
	if _airline == null:
		return ""
	return " · %s · bank $%d" % [Airline.route_info(_airline.route).name, _airline.bank]
