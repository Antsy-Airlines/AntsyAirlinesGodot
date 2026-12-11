extends Node

signal player_joined(id: int, user_name: String) # server: a player passed the name check
signal player_left(id: int) # server: a player with a name left
signal lobby_joined(code: String) # client: the server let us in, code is the lobby code ("" if none)
signal room_state_changed(host: int, count: int, started: bool) # client: host, player count or start changed
signal game_started # everyone: the host started the game, time to load the airport
signal game_ended

const PORT: int = 42069
## Fallback used when no --host arg and no ANTSY_HOST env var is present.
## Point this at your EC2 Elastic IP (or a domain pointing at it) before shipping builds.
const DEFAULT_HOST: String = "play.rdor.net" # the EC2 server (Elastic IP, A record at Porkbun); "localhost" for local testing
# a domain, not an IP: wss:// needs one, and an IP change only needs a DNS update, not a new build

# Declaring title screen variables
const TITLE_SCENE: String = "res://scenes/ui/title_screen.tscn" # where players go back to when the connection breaks
const CONNECT_TIMEOUT: float = 5.0 # seconds to wait for the server before giving up
const KICK_DELAY: float = 2.0 # seconds before kicking a refused player, so the reason reaches them first
const REJOIN_AFTER: float = 3.0 # seconds a browser tab may stay hidden (its game paused) before we rejoin to resync
const HEARTBEAT_SEND: float = 2.0 # seconds between a player's "still here" messages to the server

# Declaring lobby room variables
const MAX_PLAYERS: int = 4 # most players allowed in one lobby (the game is for 2-4 friends)
const MIN_PLAYERS: int = 1 # players needed before the host can start (1 so the host can also play alone)
const EMPTY_TIMEOUT: float = 60.0 # seconds a room can stay empty before it shuts down
const GAME_VERSION: int = 4 # raise this when servers and players must update together (2: WebSocket connections, 3: heartbeats and rejoin keys, 4: lobby chairs and their seat sync)
const STATUS_TIME: float = 2.0 # seconds between a room's ALIVE reports to the front desk
const FREEZE_NOTE: float = 3.0 # seconds: a room logs any frame this long (the front desk stops rooms silent for 25 s)
const SILENT_DROP: float = 30.0 # seconds without a heartbeat before the server drops a player (a hidden browser tab,
								# a frozen game; WebSocket never times out on its own). Like ENet's 20-40 s.
const AWAY_KEEP: int = 32 # server: most players who left that a room remembers, so they get their things back on rejoin
const KEY_BYTES: int = 16 # random bytes in a rejoin key

var peer: MultiplayerPeer # our game connection (WebSocket or ENet, see NetTransport)
var username: String = "" # name typed on the title screen
var last_error: String = "" # message the title screen shows after we get sent back
var room_code: String = "" # code of this lobby (server: from --code, client: sent on join)
var room_port: int = 0 # client only: room port the front desk sent us to (0 = use --port / PORT)
var host_id: int = 0 # peer who can start the game (the room's creator, or the next player if they leave)
var player_count: int = 0 # client: how many players are in the lobby
var is_started: bool = false # true once the host started the game
var my_slot: int = 0 # client: which airport spawn point is ours
var is_singleplayer: bool = false # true while playing alone: this computer is the server and the only player, with no connection
var is_admin: bool = false # true in Singleplayer admin: singleplayer with the debug panel (F9), even in a release build
var _names: Dictionary = {} # server only: peer id -> username
var _slots: Dictionary = {} # server only: peer id -> spawn slot
var _is_room: bool = false # server only: started with --room, so it closes when empty
var _time_empty: float = 0.0 # server only: how long the room has had nobody in it
var _empty_limit: float = EMPTY_TIMEOUT # room only: seconds empty before closing (--empty-timeout=<seconds> changes it, for tests)
var _status_udp: PacketPeerUDP # room only: sends READY / ALIVE to the front desk
var _time_status: float = 0.0 # room only: time since the last ALIVE report
var rejoin_key: String = "" # client: our secret key for the last lobby we joined; joining it again with this gets our old things back
var rejoin_code: String = "" # client: a lobby the title screen joins again by itself (set by rejoin(), cleared once used)
var _time_heartbeat: float = 0.0 # client: seconds since our last heartbeat
var _in_lobby: bool = false # client: true once a server let us in, until we leave
var _keys: Dictionary = {} # server only: peer id -> rejoin key
var _heard: Dictionary = {} # server only: peer id -> Time.get_ticks_msec() of their last heartbeat
var _silent_limit: float = SILENT_DROP # server only: seconds of silence before dropping (--silent-drop=<seconds>, for tests)
var _away: Dictionary = {} # server only: rejoin key -> {"name", "slot", "data": {what -> saved state}} of players who left
var _returning: Dictionary = {} # server only: peer id -> the saved data of a player who came back (see recall)


func _ready() -> void:
	# Server-side signals
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	# Client-side signals
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	_check_hidden()
	_send_heartbeat(delta)
	_drop_silent()

	# only lobby rooms shut down on their own
	if not _is_room:
		return

	# noting a freeze: no ALIVE goes out while the room is stuck, so a long one gets the room stopped
	if delta >= FREEZE_NOTE:
		print("[room %s] froze for %.1f s (no ALIVE sent meanwhile)" % [room_code, delta])

	# telling the front desk we are still alive and how full we are
	_time_status += delta
	if _time_status >= STATUS_TIME:
		_time_status = 0.0
		_send_status("ALIVE")

	# counting how long nobody has been in the room
	if not _names.is_empty():
		_time_empty = 0.0
		return
	_time_empty += delta

	if _time_empty >= _empty_limit:
		print("[room %s] empty for %.0f s, shutting down" % [room_code, _empty_limit])
		get_tree().quit()


func start_server() -> void:
	var port: int = get_port()

	# remembering if this server is a lobby room and what its code is
	_is_room = has_flag("--room")
	room_code = get_arg("--code=").to_upper()

	# a room reports to the front desk on this computer, even if it can't start
	if _is_room:
		_status_udp = PacketPeerUDP.new()
		_status_udp.set_dest_address("127.0.0.1", LobbyDirectory.status_port())

	var opened: Array = NetTransport.listen(port)
	var err: Error = opened[1]
	if err != OK:
		push_error("Failed to create server on port %d: %s" % [port, error_string(err)])
		# telling the front desk why, so it can try another port and show the player the reason
		if _is_room:
			_status_udp.put_packet(("FAIL %s %d %s" % [room_code, port, error_string(err)]).to_utf8_buffer())
		get_tree().quit(1) # a room that can't listen is useless, so closing it
		return
	peer = opened[0]
	multiplayer.multiplayer_peer = peer
	print("Server listening on %s port %d" % [NetTransport.kind_name(), port])

	# a shorter silence before dropping players, if one was given (for tests)
	var silent_arg = get_arg("--silent-drop=")
	if silent_arg.is_valid_float():
		_silent_limit = silent_arg.to_float()
	if _is_room:
		print("[room %s] waiting for players (max %d)" % [room_code, MAX_PLAYERS])

		# a shorter empty timeout, if one was given
		var limit_arg = get_arg("--empty-timeout=")
		if limit_arg.is_valid_float():
			_empty_limit = limit_arg.to_float()

		# telling the front desk this room is listening
		_send_status("READY")


func _send_status(kind: String) -> void:
	## This function sends "KIND CODE players" to the front desk on this computer
	# kind: "READY" when the room starts, "ALIVE" every few seconds after
	var msg = "%s %s %d" % [kind, room_code, _names.size()]
	_status_udp.put_packet(msg.to_utf8_buffer())


func start_singleplayer() -> void:
	## This function starts a game on this computer alone: we are peer 1, the server and the only player, with no connection
	## (an OfflineMultiplayerPeer), so every server-authoritative path runs locally through the same code as multiplayer
	is_singleplayer = true
	room_code = "" # nobody to share a code with
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	print("Singleplayer: playing offline as %s" % username)

	# joining ourselves the way a client joins a room (name check, spawn slot, host), once the lobby's spawner is ready
	(func() -> void: _request_join.rpc_id(1, username, "")).call_deferred()


func start_client() -> void:
	var host: String = get_host()
	var port: int = get_port()
	var dialed: Array = NetTransport.dial(host, port)
	var err: Error = dialed[1]
	if err != OK:
		push_error("Failed to create client for %s:%d: %s" % [host, port, error_string(err)])
		_back_to_title.call_deferred("Can't reach the server.")
		return
	peer = dialed[0]
	multiplayer.multiplayer_peer = peer
	print("Client connecting to %s:%d over %s" % [host, port, NetTransport.kind_name()])

	# giving up if the server doesn't answer in time
	var time_left = get_tree().create_timer(CONNECT_TIMEOUT)
	time_left.timeout.connect(_on_connect_timeout.bind(peer))


## Resolve which server to connect to, in priority order:
##   1. --host=<address> on the command line
##   2. ?host=<address> in the page address (web build)
##   3. ANTSY_HOST environment variable
##   4. DEFAULT_HOST const
func get_host() -> String:
	var args: PackedStringArray = OS.get_cmdline_args() + OS.get_cmdline_user_args()
	for arg: String in args:
		if arg.begins_with("--host="):
			return arg.trim_prefix("--host=")

	var page_host: String = Platform.page_param("host")
	if not page_host.is_empty():
		return page_host

	var env_host: String = OS.get_environment("ANTSY_HOST")
	if not env_host.is_empty():
		return env_host

	return DEFAULT_HOST


func get_port() -> int:
	## This function gives the room port from the front desk, then --port=<number>, then the normal PORT
	# if the front desk sent us to a room
	if room_port != 0:
		return room_port

	var port_arg = get_arg("--port=")

	# if no port was given or it isn't a number
	if not port_arg.is_valid_int():
		return PORT

	return port_arg.to_int()


func get_arg(key: String) -> String:
	## This function finds a --key=value argument and gives back the value ("" if missing)
	# key: the start of the argument, like "--code="
	var args = OS.get_cmdline_args() + OS.get_cmdline_user_args()
	for arg in args:
		if arg.begins_with(key):
			return arg.trim_prefix(key)
	return ""


func has_flag(flag: String) -> bool:
	## This function says if a plain flag like "--room" was on the command line
	# flag: the flag to look for
	return flag in OS.get_cmdline_args() + OS.get_cmdline_user_args()


func is_server_launch() -> bool:
	## This function says if the game was started as a server (--server or --room)
	return has_flag("--server") or has_flag("--room")


func leave_lobby() -> void:
	## This function leaves the lobby on purpose and goes back to the title screen
	print("[client] leaving the lobby")
	_back_to_title("")


func _on_peer_connected(id: int) -> void:
	print("[server] peer %d connected" % id)
	_be_patient(id)


func _be_patient(id: int) -> void:
	## This function keeps the connection to a peer open through freezes and idle times (see NetTransport.keep_alive)
	# id: the peer (1 is the server)
	# Guard case for a client hearing about another player: a client is only linked to the server (1)
	if not multiplayer.is_server() and id != 1:
		return
	NetTransport.keep_alive(multiplayer.multiplayer_peer, id)


func _on_peer_disconnected(id: int) -> void:
	print("[server] peer %d disconnected" % id)

	# if they never got a name, there is no player to remove
	if not _names.has(id):
		return

	# remembering them, so they get their name, slot and things back if they rejoin (systems add to this in
	# player_left through remember())
	var key: String = _keys.get(id, "")
	if key != "":
		_away.erase(key) # moved to the end: the newest are kept longest
		_away[key] = {"name": _names[id], "slot": _slots.get(id, -1), "data": {}}
		while _away.size() > AWAY_KEEP:
			_away.erase(_away.keys()[0])

	_names.erase(id)
	_slots.erase(id) # their spawn point is free again
	_heard.erase(id)
	player_left.emit(id)
	_keys.erase(id)
	_returning.erase(id)

	# handing the host to the player who has been here longest
	if id == host_id:
		host_id = _names.keys()[0] if not _names.is_empty() else 0
		print("[server] host left, new host is %d" % host_id)
	_send_room_state()


func _on_connected_to_server() -> void:
	print("[client] connected, my id is %d" % multiplayer.get_unique_id())
	_be_patient(1)
	_time_heartbeat = 0.0
	_request_join.rpc_id(1, username, rejoin_key) # asking the server to let us in with our name (and our key, if we were here before)


@rpc("any_peer", "call_local", "reliable") # call_local: in singleplayer the server asks itself
func _request_join(user_name: String, key: String) -> void:
	## This function runs on the server when a client sends its username
	# user_name: the name the client typed on the title screen
	# key: the rejoin key this room gave them last time ("" or a key we don't know: a new player)
	var id = multiplayer.get_remote_sender_id()

	# Guard case for a client that already joined
	if _names.has(id):
		return

	# a player coming back (a hidden browser tab, a dropped connection): their old connection goes first, if the
	# server hasn't noticed it is gone yet, so the name, the slot and the space are theirs again
	var old_id := _peer_with_key(key)
	if old_id != 0:
		print("[server] peer %d is back as peer %d, dropping the old connection" % [old_id, id])
		_drop_peer(old_id)
	var back: Dictionary = _away.get(key, {}) if key != "" else {} # what we remember of them ({} for a new player)
	_away.erase(key)

	# checking if there is space left in the lobby
	if _names.size() >= MAX_PLAYERS:
		_refuse(id, "This lobby is full (%d players)." % MAX_PLAYERS)
		return

	# checking the name with the same rules as the title screen
	var name_err = TitleScreen.check_name(user_name)
	if name_err != "":
		_refuse(id, name_err)
		return

	# giving the player a name nobody else has (a returning player keeps theirs)
	var final_name = unique_name(back.get("name", user_name.strip_edges()), _names.values())
	_names[id] = final_name
	var old_slot: int = back.get("slot", -1) # their old spawn point, if they had one
	_slots[id] = old_slot if old_slot >= 0 and not old_slot in _slots.values() else _free_slot()
	_keys[id] = key if not back.is_empty() else _new_key()
	if not back.is_empty():
		_returning[id] = back.data
	if id != multiplayer.get_unique_id():
		_heard[id] = Time.get_ticks_msec() # silence counts from now

	# the first player in made the room, so they are the host
	if host_id == 0:
		host_id = id
	print("[server] peer %d %s as %s (%d/%d)" % [id, "rejoined" if not back.is_empty() else "joined", final_name, _names.size(), MAX_PLAYERS])

	_join_accepted.rpc_id(id, room_code, _slots[id], is_started, _keys[id]) # telling the player which lobby they are in
	player_joined.emit(id, final_name)
	_send_room_state()


func _peer_with_key(key: String) -> int:
	## This function finds the player still in the room with this rejoin key (0 for none)
	# key: the rejoin key
	# Guard case for no key
	if key == "":
		return 0
	for id in _keys:
		if _keys[id] == key:
			return id
	return 0


func _new_key() -> String:
	## This function makes a new secret rejoin key
	return Crypto.new().generate_random_bytes(KEY_BYTES).hex_encode()


func _drop_peer(id: int) -> void:
	## This function drops a player now: closes their connection and removes them right away (the socket may take
	## a while to report it is closed; that later report finds nobody to remove)
	# id: the peer to drop
	if multiplayer.get_peers().has(id):
		multiplayer.multiplayer_peer.disconnect_peer(id)
	_on_peer_disconnected(id)


func remember(id: int, what: String, data: Variant) -> void:
	## This function saves part of a leaving player's state, so they get it back if they rejoin (server only; call it
	## from a player_left handler, the only time the player's key is still known)
	# id: the player who is leaving
	# what: a name for the state, like "wallet"
	# data: the state to keep
	var key: String = _keys.get(id, "")
	# Guard case for a player we can't recognise later (singleplayer, or not remembered)
	if key == "" or not _away.has(key):
		return
	_away[key].data[what] = data


func recall(id: int, what: String) -> Variant:
	## This function gives the state a returning player had saved with remember() (null for none: a new player)
	## (server only; it stays readable while they are in the room)
	# id: the player who just joined
	# what: the name the state was saved under
	return _returning.get(id, {}).get(what)


@rpc("any_peer", "call_remote", "unreliable")
func _request_heartbeat() -> void:
	## This function runs on the server when a player says they are still there
	# Guard case for clients, or someone who never joined
	var id := multiplayer.get_remote_sender_id()
	if not multiplayer.is_server() or not _names.has(id):
		return
	_heard[id] = Time.get_ticks_msec()


func _send_heartbeat(delta: float) -> void:
	## This function tells the server we are still here every HEARTBEAT_SEND seconds (players only). A hidden browser
	## tab stops sending, so the server drops it after SILENT_DROP.
	# delta: seconds since the last frame
	# Guard case for no connection to a server
	if peer == null or multiplayer.is_server() or peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return
	_time_heartbeat += delta
	if _time_heartbeat < HEARTBEAT_SEND:
		return
	_time_heartbeat = 0.0
	_request_heartbeat.rpc_id(1)


func _drop_silent() -> void:
	## This function drops players the server hasn't heard from in _silent_limit seconds (server only). Their messages
	## are read before this runs each frame, so a server that froze itself never drops anyone by mistake.
	# Guard case for nobody to watch
	if _heard.is_empty() or not multiplayer.is_server():
		return
	var now := Time.get_ticks_msec()
	for id in _heard.keys():
		var quiet: float = (now - int(_heard[id])) / 1000.0 # seconds since we heard from them
		if quiet >= _silent_limit:
			print("[server] peer %d silent for %.0f s, dropping them" % [id, quiet])
			_drop_peer(id)


func _check_hidden() -> void:
	## This function rejoins our lobby when our browser tab comes back after being hidden REJOIN_AFTER seconds or more:
	## the game was paused meanwhile, so its cutscenes and timers fell behind everyone else's and some messages may be
	## lost. Rejoining makes us a late joiner, which snaps to where the game is now.
	var hidden := Platform.take_hidden_seconds() # read every frame, so time hidden on the title screen never counts later
	# Guard case for a short hide, or nothing to fall behind on (no server, or singleplayer: we are the server)
	if hidden < REJOIN_AFTER or not _in_lobby or peer == null or multiplayer.is_server():
		return
	print("[client] tab was hidden for %.1f s, rejoining to catch up" % hidden)
	rejoin()


func rejoin() -> void:
	## This function leaves our lobby and joins it again through the title screen (which asks the front desk for its
	## port). The server knows us by rejoin_key, so we keep our name, slot, money and the round's progress.
	# Guard case for no connection (already on our way back)
	if peer == null:
		return
	var code := room_code # the lobby to come back to
	# Guard case for a server with no code (a direct --server): nothing to ask the front desk for
	if code == "":
		_back_to_title("Lost track of the game. Join again.")
		return
	_back_to_title("")
	rejoin_code = code


@rpc("authority", "call_local", "reliable") # call_local: in singleplayer the server accepts itself
func _join_accepted(code: String, slot: int, started: bool, key: String) -> void:
	## This function runs on the client when the server lets it in
	# code: the lobby code to show on screen ("" for a server without one)
	# slot: our spawn point in the airport
	# started: true if the game already started, so we go straight to the airport
	# key: our rejoin key for this lobby
	room_code = code
	my_slot = slot
	rejoin_key = key
	_in_lobby = not multiplayer.is_server() # singleplayer accepts itself: nothing to rejoin
	lobby_joined.emit(code)

	# a late joiner skips the waiting room
	if started:
		is_started = true
		game_started.emit()


func _free_slot() -> int:
	## This function finds the lowest spawn slot nobody is using
	for slot in MAX_PLAYERS:
		if not slot in _slots.values():
			return slot
	return 0


func _send_room_state() -> void:
	## This function tells every player who the host is, how many are in, and if the game started
	_room_state.rpc(host_id, _names.size(), is_started)


@rpc("authority", "call_local", "reliable") # call_local: in singleplayer the server is also the player watching the lobby
func _room_state(host: int, count: int, started: bool) -> void:
	## This function runs on every player (and the server) when the lobby changes
	# host: peer id of the host
	# count: players in the lobby
	# started: true once the game started
	host_id = host
	player_count = count
	room_state_changed.emit(host, count, started)


func is_host() -> bool:
	## This function says if we are the one who can start the game
	return host_id != 0 and host_id == multiplayer.get_unique_id()


func request_start() -> void:
	## This function asks the server to start the game (only works for the host)
	_request_start.rpc_id(1)


@rpc("any_peer", "call_local", "reliable") # call_local: in singleplayer the host is the server
func _request_start() -> void:
	## This function runs on the server when the host presses Start
	var id = multiplayer.get_remote_sender_id()

	# Guard case for someone who isn't the host, or a game that already started
	if id != host_id or is_started:
		return

	# Guard case for too few players
	if _names.size() < MIN_PLAYERS:
		print("[server] start refused, only %d player(s)" % _names.size())
		return

	print("[room %s] host %d started the game with %d players" % [room_code, id, _names.size()])
	_start_game.rpc()
	_send_room_state()


@rpc("authority", "call_local", "reliable")
func _start_game() -> void:
	## This function runs on everyone (server too) when the game starts
	is_started = true
	game_started.emit()


func end_game() -> void:
	if not multiplayer.is_server() or not is_started:
		return

	print("[room %s] flight over, back to the lobby" % room_code)
	_end_game.rpc()
	_send_room_state()


@rpc("authority", "call_local", "reliable")
func _end_game() -> void:
	is_started = false
	game_ended.emit()


@rpc("authority", "call_remote", "reliable")
func _join_refused(reason: String) -> void:
	## This function runs on the client when the server won't let it in
	# reason: what to tell the player on the title screen
	print("[client] join refused: %s" % reason)
	_back_to_title(reason)


func _refuse(id: int, reason: String) -> void:
	## This function tells a client why it can't join, then kicks it
	# id: the peer to refuse
	# reason: message for that player
	_join_refused.rpc_id(id, reason)

	# kicking later so the reason arrives first
	await get_tree().create_timer(KICK_DELAY).timeout
	if multiplayer.get_peers().has(id):
		multiplayer.multiplayer_peer.disconnect_peer(id)


static func unique_name(wanted: String, taken: Array) -> String:
	## This function adds " 2", " 3"... to a name until nobody else has it
	# wanted: the checked name the player asked for
	# taken: names already in the lobby

	# comparing in lowercase so "aseel" and "Aseel" count as the same
	var taken_lower = taken.map(func(n): return n.to_lower())
	var final_name = wanted
	var num = 2

	while final_name.to_lower() in taken_lower:
		var suffix = " %d" % num
		final_name = wanted.left(TitleScreen.MAX_NAME_LEN - suffix.length()) + suffix # keeping it under the max length
		num += 1

	return final_name


func _on_connection_failed() -> void:
	print("[client] CONNECTION FAILED to %s:%d" % [get_host(), get_port()])
	_back_to_title.call_deferred("Can't reach the server.")


func _on_server_disconnected() -> void:
	print("[client] server disconnected")
	# Guard case for losing a lobby we were in: try to join it again once (the title screen says if that fails)
	if _in_lobby and room_code != "":
		rejoin.call_deferred()
		return
	_back_to_title.call_deferred("Lost connection to the server.")


func _on_connect_timeout(old_peer: MultiplayerPeer) -> void:
	## This function gives up on a connection that is taking too long
	# old_peer: the connection that started the timer

	# if this timer is from an older try, or we already connected
	if old_peer != peer:
		return
	if peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		return

	print("[client] gave up after %.0f s" % CONNECT_TIMEOUT)
	_back_to_title("Can't reach the server.")


func _back_to_title(msg: String) -> void:
	## This function closes the connection and sends the player back to the title screen
	# msg: what to tell the player on the title screen

	# Guard case for when we already went back (singleplayer never had a connection)
	if peer == null and not is_singleplayer:
		return

	# closing the connection, if there is one
	var old_peer = peer
	peer = null
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if old_peer != null:
		old_peer.close()

	# going back with the message
	last_error = msg
	_in_lobby = false
	room_code = "" # we are not in a lobby anymore
	room_port = 0 # the next lobby gets its own port from the front desk
	host_id = 0
	player_count = 0
	is_started = false
	my_slot = 0
	is_singleplayer = false
	is_admin = false
	_names.clear() # singleplayer ran the server here, so forgetting its players too
	_slots.clear()
	_keys.clear()
	_heard.clear()
	_away.clear()
	_returning.clear()
	SceneTransition.change_scene(TITLE_SCENE)
