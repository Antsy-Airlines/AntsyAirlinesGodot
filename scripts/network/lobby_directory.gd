extends Node
## Lobby codes. The front desk (--server) hands out codes and starts a room server for each lobby.
## Players ask the front desk to create or find a lobby, then join that room's port.
## A room that can't listen on its port reports FAIL with the reason; the front desk then avoids that port for a while
## and starts the lobby on another one, and only tells the player the reason once every try failed.
## Ports another process still holds (a room left over from a front desk that crashed) are skipped up front.

signal lobby_found(code: String, port: int) # client: the front desk sent us to a room
signal lobby_failed(reason: String) # client: the front desk couldn't help, or we couldn't reach it

# Declaring Default/Const variables
const FIRST_ROOM_PORT := 42070 # rooms use ports 42070-42089
const ROOM_COUNT := 20 # most lobbies running at once
const STATUS_PORT := 42068 # local-only port where rooms report READY / ALIVE
const CODE_LETTERS := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789" # no 0/O or 1/I, so codes are easy to read
const CODE_LEN := 5 # letters in a lobby code
const START_TIMEOUT := 10.0 # seconds a new room gets to say READY
const ROOM_TRIES := 3 # rooms the front desk starts for one "create" before giving up (each on another port)
const CHECK_TIME := 2.0 # seconds between front desk cleanups
# each try gets its own START_TIMEOUT and the cleanup only notices every CHECK_TIME, so the desk can take up to
# ROOM_TRIES * START_TIMEOUT + CHECK_TIME to answer; a player must wait longer than that before giving up
const ASK_TIMEOUT := ROOM_TRIES * START_TIMEOUT + CHECK_TIME + 5.0 # seconds a connected player waits for the answer
const BAD_PORT_TIME := 70.0 # seconds a port that failed to bind is skipped (a leftover room closes within 60 s empty)
const SILENT_TIMEOUT := 25.0 # seconds without ALIVE before the front desk stops a room (long enough to ride out a hitch)

# Declaring tracking variables
var _api: SceneMultiplayer # our own connection, kept apart from the game connection
var _peer: MultiplayerPeer # front desk: our listening connection; player: our link to the desk (see NetTransport)
var _status_udp: PacketPeerUDP # front desk: listens for room reports
var _rooms: Dictionary = {} # front desk: code -> {port, pid, players, ready, last_seen, waiting, tries}
var _bad_ports: Dictionary = {} # front desk: port -> msec when a room failed to bind it
var _is_desk: bool = false # true when this game is the front desk
var _time_check: float = 0.0 # front desk: time since the last cleanup
var _asking: bool = false # client: waiting for the front desk to answer
var _ask_action: String = "" # client: "create" or "join"
var _ask_code: String = "" # client: the code we are looking for


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# giving this node its own multiplayer, so front desk calls never mix with the game
	_api = SceneMultiplayer.new()
	get_tree().set_multiplayer(_api, get_path())

	# client-side signals
	_api.connected_to_server.connect(_on_desk_connected)
	_api.connection_failed.connect(_on_desk_unreachable)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	# only the front desk has rooms to look after
	if not _is_desk:
		return

	# reading every report the rooms sent
	while _status_udp.get_available_packet_count() > 0:
		_on_room_report(_status_udp.get_packet().get_string_from_utf8())

	# cleaning up every few seconds
	_time_check += delta
	if _time_check >= CHECK_TIME:
		_time_check = 0.0
		_check_rooms()


func _exit_tree() -> void:
	# stopping every room when the front desk closes
	if not _is_desk:
		return
	for code in _rooms:
		if OS.is_process_running(_rooms[code]["pid"]):
			OS.kill(_rooms[code]["pid"])


# ---------------- front desk ----------------

func desk_port() -> int:
	## This function gives the front desk's port: --desk-port=<number> if given (tests), else the normal PORT
	var port_arg = HighLevelNetworkHandler.get_arg("--desk-port=")
	return port_arg.to_int() if port_arg.is_valid_int() else HighLevelNetworkHandler.PORT


func status_port() -> int:
	## This function gives the port rooms report to: --status-port=<number> if given (tests), else STATUS_PORT
	var port_arg = HighLevelNetworkHandler.get_arg("--status-port=")
	return port_arg.to_int() if port_arg.is_valid_int() else STATUS_PORT


func start_desk() -> void:
	## This function turns this game into the front desk that hands out lobby codes
	var port = desk_port()
	var opened: Array = NetTransport.listen(port)
	if opened[1] != OK:
		push_error("Front desk failed to open port %d: %s" % [port, error_string(opened[1])])
		get_tree().quit(1)
		return
	_peer = opened[0]
	_api.multiplayer_peer = _peer

	# listening for room reports from this computer only
	_status_udp = PacketPeerUDP.new()
	_status_udp.bind(status_port(), "127.0.0.1")

	_is_desk = true
	print("[desk] front desk listening on %s port %d (rooms on %d-%d)" % [NetTransport.kind_name(), port, FIRST_ROOM_PORT,
		FIRST_ROOM_PORT + ROOM_COUNT - 1])


@rpc("any_peer", "call_remote", "reliable")
func _ask(action: String, code: String, version: int) -> void:
	## This function runs on the front desk when a player wants to create or join a lobby
	# action: "create" or "join"
	# code: the lobby code for "join"
	# version: the player's GAME_VERSION
	var id = _api.get_remote_sender_id()

	# Guard case for a game that isn't the front desk
	if not _is_desk:
		return

	# checking the player runs the same version as the servers
	if version != HighLevelNetworkHandler.GAME_VERSION:
		_send_fail(id, "Your game is out of date. Please update.")
		return

	if action == "create":
		_create_room(id)
	elif action == "join":
		_find_room(id, code.strip_edges().to_upper())


func _create_room(id: int) -> void:
	## This function starts a new room server with a fresh code
	# id: the player who asked for it
	_start_room([id], 1)


func _start_room(waiting: Array, tries: int) -> void:
	## This function starts a room server with a fresh code on a free port, for players waiting on it
	# waiting: the players to send there once it says READY
	# tries: which try this is for them (1 = the first)
	var port = _free_port()

	# Guard case for when every port is taken
	if port == 0:
		for id in waiting:
			_send_fail(id, "All lobbies are busy, try again soon.")
		return
	var code = _new_code()

	# starting the room as its own copy of the game, writing to its own log (not over the front desk's lines)
	var log_path = room_log_path(code)
	DirAccess.make_dir_recursive_absolute(log_path.get_base_dir())
	var args = []
	if not OS.has_feature("template"): # running from the editor, so pointing at the project folder
		args += ["--path", ProjectSettings.globalize_path("res://")]
	args += ["--headless", "--log-file", log_path]
	args += ["--room", "--port=%d" % port, "--code=%s" % code, "--status-port=%d" % status_port()]
	args += Array(NetTransport.room_args()) # rooms listen the same way the desk does (transport, certificate)
	var pid = OS.create_process(OS.get_executable_path(), args)

	# if the room process didn't start at all
	if pid == -1:
		for id in waiting:
			_send_fail(id, "Couldn't start a lobby. Please try again.")
		return

	# remembering the room; the player gets the port once it says READY
	_rooms[code] = {
		"port": port,
		"pid": pid,
		"players": 0,
		"ready": false,
		"last_seen": Time.get_ticks_msec(),
		"waiting": waiting,
		"tries": tries,
	}
	print("[desk] starting room %s on port %d (pid %d), try %d, log in %s" % [code, port, pid, tries, log_path])


func _find_room(id: int, code: String) -> void:
	## This function sends a player to the room with this code, or says why it can't
	# id: the player who asked
	# code: the code they typed, already uppercase
	if code.length() != CODE_LEN:
		_send_fail(id, "Please enter a %d-character code." % CODE_LEN)
		return

	# checking the room exists and has space
	if not _rooms.has(code) or not _rooms[code]["ready"]:
		_send_fail(id, "No lobby with code %s." % code)
		return
	if _rooms[code]["players"] >= HighLevelNetworkHandler.MAX_PLAYERS:
		_send_fail(id, "This lobby is full.")
		return

	_answer_ok.rpc_id(id, code, _rooms[code]["port"])


func _on_room_report(msg: String) -> void:
	## This function updates a room from its "READY CODE players" or "ALIVE CODE players" message,
	## or handles "FAIL CODE port reason" from a room that couldn't start
	# msg: the text the room sent
	var parts = msg.split(" ")

	# Guard case for messages we don't understand or rooms we don't know
	if parts.size() < 3 or not _rooms.has(parts[1]):
		return

	# a room that couldn't listen: trying another port
	if parts[0] == "FAIL":
		var reason = " ".join(parts.slice(3)) if parts.size() > 3 else "unknown error"
		_on_room_failed(parts[1], parts[2].to_int(), reason)
		return

	var room = _rooms[parts[1]]
	room["last_seen"] = Time.get_ticks_msec()
	room["players"] = parts[2].to_int()

	# the first report means the room is listening, so sending the waiting players there
	if not room["ready"]:
		room["ready"] = true
		print("[desk] room %s ready" % parts[1])
		for id in room["waiting"]:
			if id in _api.get_peers(): # if they are still waiting
				_answer_ok.rpc_id(id, parts[1], room["port"])
		room["waiting"].clear()


func _on_room_failed(code: String, port: int, reason: String) -> void:
	## This function handles a room that couldn't start: its port is skipped for a while, and the players waiting
	## on it get a new room on another port, or the reason once every try failed
	# code: the room's code
	# port: the port it couldn't listen on (as it reported it)
	# reason: error_string() of what went wrong
	var room = _rooms[code]
	_rooms.erase(code)
	_bad_ports[port] = Time.get_ticks_msec()
	if OS.is_process_running(room["pid"]):
		OS.kill(room["pid"])
	print("[desk] room %s couldn't start on port %d: %s (try %d of %d)" % [code, port, reason, room["tries"], ROOM_TRIES])

	# Guard case for nobody still waiting
	var waiting = room["waiting"].filter(func(id): return id in _api.get_peers())
	if waiting.is_empty():
		return

	# Guard case for every try used up: telling them why
	if room["tries"] >= ROOM_TRIES:
		for id in waiting:
			_send_fail(id, fail_message(port, reason))
		return
	_start_room(waiting, room["tries"] + 1)


static func fail_message(port: int, reason: String) -> String:
	## This function says on the title screen why a lobby couldn't start
	# port: the port the last room couldn't listen on
	# reason: error_string() of what went wrong
	return "Couldn't start a lobby (port %d: %s). Please try again." % [port, reason]


func _check_rooms() -> void:
	## This function forgets rooms that closed, went silent, or never started
	var now = Time.get_ticks_msec()

	for code in _rooms.keys():
		var room = _rooms[code]
		var time_quiet = (now - room["last_seen"]) / 1000.0
		var limit = SILENT_TIMEOUT if room["ready"] else START_TIMEOUT

		# if the room is still fine
		var running = OS.is_process_running(room["pid"])
		if running and time_quiet < limit:
			continue

		# working out why, before the process is stopped (-1: no exit code while it still runs)
		var exit_code = -1 if running else OS.get_process_exit_code(room["pid"])
		var reason = close_reason(running, room["ready"], time_quiet, exit_code)

		# telling anyone still waiting that it didn't work
		for id in room["waiting"]:
			_send_fail(id, "Couldn't start a lobby. Please try again.")

		# stopping it if it is stuck, then forgetting it
		if OS.is_process_running(room["pid"]):
			OS.kill(room["pid"])
		_rooms.erase(code)
		print("[desk] room %s closed: %s (%d player(s) in it)" % [code, reason, room["players"]])


static func close_reason(running: bool, said_ready: bool, time_quiet: float, exit_code: int) -> String:
	## This function says in words why the front desk is closing a room, for its log
	# running: true if the room's process is still running
	# said_ready: true if the room already said READY
	# time_quiet: seconds since the room's last report
	# exit_code: how the process ended (-1 if it still runs or nobody knows)
	if not running:
		return "its process ended (exit code %d)" % exit_code
	if not said_ready:
		return "it never said READY within %.0f s, stopping it" % START_TIMEOUT
	return "it was silent for %.1f s, stopping it" % time_quiet


func room_log_path(code: String) -> String:
	## This function gives where a room writes its own log: user://logs/room_<code>.log
	# code: the room's lobby code
	return OS.get_user_data_dir().path_join("logs").path_join("room_%s.log" % code)


func _free_port() -> int:
	## This function gives the first room port that no room of ours uses, that didn't just fail to bind, and that
	## no other process holds (a leftover room), or 0 if none is free
	var used = _rooms.values().map(func(r): return r["port"])
	var now = Time.get_ticks_msec()
	for i in ROOM_COUNT:
		var port = FIRST_ROOM_PORT + i
		if port in used:
			continue
		# Guard case for a port that failed to bind not long ago
		if _bad_ports.has(port) and (now - _bad_ports[port]) / 1000.0 < BAD_PORT_TIME:
			continue
		if can_bind(port):
			return port
	return 0


static func can_bind(port: int) -> bool:
	## This function checks if a room port is free on this computer (TCP for WebSocket rooms, UDP for ENet ones)
	# port: the port to check
	return NetTransport.can_bind(port)


func _new_code() -> String:
	## This function makes a random code that no running room has
	var code = make_code()
	while _rooms.has(code):
		code = make_code()
	return code


static func make_code() -> String:
	## This function makes a random lobby code like "K7QXM"
	var code = ""
	for i in CODE_LEN:
		code += CODE_LETTERS[randi() % CODE_LETTERS.length()]
	return code


func _send_fail(id: int, reason: String) -> void:
	## This function tells a player why the front desk can't help
	# id: the player
	# reason: message for the title screen
	if id in _api.get_peers(): # if they are still connected
		_answer_fail.rpc_id(id, reason)


# ---------------- player side ----------------

func create_lobby() -> void:
	## This function asks the front desk for a brand new lobby
	_ask_desk("create", "")


func join_lobby(code: String) -> void:
	## This function asks the front desk where the lobby with this code is
	# code: the code a friend shared
	_ask_desk("join", code)


func _ask_desk(action: String, code: String) -> void:
	## This function connects to the front desk and asks it for a lobby
	# action: "create" or "join"
	# code: the lobby code for "join"

	# Guard case for asking twice at the same time
	if _asking:
		return
	_asking = true
	_ask_action = action
	_ask_code = code

	# connecting to the front desk with our own connection
	var host = HighLevelNetworkHandler.get_host()
	var dialed: Array = NetTransport.dial(host, desk_port())
	if dialed[1] != OK:
		_finish_fail("Can't reach the server.")
		return
	_peer = dialed[0]
	_api.multiplayer_peer = _peer

	# giving up soon if the front desk isn't there at all (the longer answer wait starts once we are connected)
	var time_left = get_tree().create_timer(HighLevelNetworkHandler.CONNECT_TIMEOUT)
	time_left.timeout.connect(_on_connect_timeout.bind(_peer))


func _on_desk_connected() -> void:
	# asking our question as soon as we are connected, and giving up if the answer takes too long
	_ask.rpc_id(1, _ask_action, _ask_code, HighLevelNetworkHandler.GAME_VERSION)
	var time_left = get_tree().create_timer(ASK_TIMEOUT)
	time_left.timeout.connect(_on_ask_timeout.bind(_peer))


func _on_desk_unreachable() -> void:
	_finish_fail("Can't reach the server.")


func _on_connect_timeout(old_peer: MultiplayerPeer) -> void:
	## This function gives up when the front desk doesn't take our connection in time
	# old_peer: the connection that started the timer

	# Guard case for an older question, an answer we already got, or a connection that went through
	if old_peer != _peer or not _asking or _peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		return
	_finish_fail("Can't reach the server.")


func _on_ask_timeout(old_peer: MultiplayerPeer) -> void:
	## This function gives up when the front desk takes too long
	# old_peer: the connection that started the timer

	# if this timer is from an older question, or we already got an answer
	if old_peer != _peer or not _asking:
		return
	_finish_fail("Can't reach the server.")


@rpc("authority", "call_remote", "reliable")
func _answer_ok(code: String, port: int) -> void:
	## This function runs on the player when the front desk found or made the lobby
	# code: the lobby code
	# port: the room's port to join
	_asking = false
	_close_desk.call_deferred() # hanging up after this call finishes
	lobby_found.emit(code, port)


@rpc("authority", "call_remote", "reliable")
func _answer_fail(reason: String) -> void:
	## This function runs on the player when the front desk can't help
	# reason: message for the title screen
	_finish_fail(reason)


func _finish_fail(reason: String) -> void:
	## This function stops asking and reports the problem
	# reason: message for the title screen
	_asking = false
	_close_desk.call_deferred()
	lobby_failed.emit(reason)


func _close_desk() -> void:
	## This function hangs up on the front desk
	if _peer == null or _is_desk:
		return
	var old_peer = _peer
	_peer = null
	_api.multiplayer_peer = OfflineMultiplayerPeer.new()
	old_peer.close()
