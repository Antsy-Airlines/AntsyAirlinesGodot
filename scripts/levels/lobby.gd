extends Node3D
## The lobby players wait in. When the host starts the game, the waiting room is swapped
## for the airport and every player moves to their own spawn point inside terminal 1.
## When the flight is over the airport is swapped back for the waiting room. A late joiner (or a player rejoining)
## lands where the round is: the terminal while loading, the cockpit once the plane has left.

# Declaring Default/Const variables
const AIRPORT_PATH := "res://scenes/levels/airport.tscn" # the map the game starts in
const WAITING_GAP := 1.6 # metres between players' spots in the waiting room, so nobody spawns inside someone else

# Getting References for everyone in the scene
@onready var _lobby_room: Node3D = $LobbyRoom # the waiting room: a plain box with its lights, environment and the shop

# Declaring tracking variables
var _airport: Node3D # the loaded airport, null until the game starts


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# loading the airport when the host starts (or right away for a late joiner)
	HighLevelNetworkHandler.game_started.connect(_load_airport)
	HighLevelNetworkHandler.game_ended.connect(_unload_airport)

	# our player can show up after the airport, so placing it when it arrives
	child_entered_tree.connect(_on_child_entered)

	# the waiting room's chairs are made before a client connects, so the server tells each joiner who sits where
	multiplayer.peer_connected.connect(_on_peer_connected)

	if HighLevelNetworkHandler.is_server_launch(): # checks if --server or --room was an argument when the program launched
		HighLevelNetworkHandler.start_server()
	elif HighLevelNetworkHandler.is_singleplayer: # the title screen's Singleplayer: no connection, we are the server
		HighLevelNetworkHandler.start_singleplayer()
	else:
		print("Client mode")
		HighLevelNetworkHandler.start_client()


# Called when the node leaves the scene tree (going back to the title screen)
func _exit_tree() -> void:
	# the waiting room isn't freed with us while the airport is in its place
	if _airport != null:
		_lobby_room.queue_free()


func _load_airport() -> void:
	## This function removes the waiting room and puts the airport in its place
	# Guard case for a second start message
	if _airport != null:
		return

	# everyone gets up first: a chair out of the tree can't keep its player or send messages
	_release_lobby_seats()

	# swapping the waiting room for the airport (the server loads it too, for later cargo physics)
	remove_child(_lobby_room) # kept, so it can come back after the flight
	_airport = load(AIRPORT_PATH).instantiate()
	add_child(_airport)
	print("[lobby] airport loaded")

	_place_my_player()

	if DisplayServer.get_name() != "headless":
		var cutscene_runtime = load("res://scenes/cutscenes/cutscene_runtime.tscn").instantiate()
		_airport.add_child(cutscene_runtime)


func _unload_airport() -> void:
	## This function removes the airport after a flight and puts the waiting room back
	# Guard case for no airport to remove
	if _airport == null:
		return

	# every player stands up and empties their hands (the seats and items go away with the airport), and comes back to life
	for node in get_children():
		if not node is CharacterBody3D:
			continue
		if node.seat != null:
			node.leave_seat(node.seat)
		node.carry.reset()
		node.life.reset() # a new round starts with everyone alive

	_airport.queue_free()
	_airport = null
	add_child(_lobby_room)
	print("[lobby] back in the waiting room")

	# Guard case for a computer without a player (the server)
	var me = get_node_or_null(str(multiplayer.get_unique_id()))
	if me == null:
		return

	# only we move our player, back to our own spot in the waiting room
	me.global_transform = waiting_spot(HighLevelNetworkHandler.my_slot)
	me.velocity = Vector3.ZERO


func _release_lobby_seats() -> void:
	## This function empties every seat in the waiting room on this computer (every computer does it as the game starts)
	for seat in _lobby_seats():
		seat.release_here()


func _on_peer_connected(id: int) -> void:
	## This function tells a computer that just joined who sits in the waiting room's chairs (server only)
	# id: the computer that joined
	# Guard case for clients, and a waiting room put away for a flight (its chairs are all free then)
	if not multiplayer.is_server() or _airport != null:
		return
	for seat in _lobby_seats():
		seat.send_state_to(id)


func _lobby_seats() -> Array[Seat]:
	## This function lists every seat in the waiting room (the airport chairs' seats)
	var seats: Array[Seat] = []
	for node in _lobby_room.find_children("*", "Node3D", true, false):
		if node is Seat:
			seats.append(node)
	return seats


func _on_child_entered(node: Node) -> void:
	## This function places our player if it just spawned and the airport is already here
	# node: the child that was added (players are named by their peer id)
	if node.name == str(multiplayer.get_unique_id()):
		_place_my_player.call_deferred() # waiting a frame so the player is fully ready


func _place_my_player() -> void:
	## This function moves our own player to our spawn point in the airport (or our spot in the waiting room)
	# Guard case for our player not being spawned yet (the server has no player at all)
	var me = get_node_or_null(str(multiplayer.get_unique_id()))
	if me == null:
		return

	# before the game starts: our own spot in the waiting room, side by side with the others
	if _airport == null:
		me.global_transform = waiting_spot(HighLevelNetworkHandler.my_slot)
		me.velocity = Vector3.ZERO
		return

	# only we move our player, the synchronizer shows it to everyone else: our spawn point, or our cockpit spot once
	# the plane has left (a late joiner whose player arrived after the takeoff caught up)
	me.global_transform = _airport.respawn_spot(HighLevelNetworkHandler.my_slot)
	me.velocity = Vector3.ZERO
	print("[lobby] placed at slot %d" % HighLevelNetworkHandler.my_slot)


static func waiting_spot(slot: int) -> Transform3D:
	## This function gives a player's spot in the waiting room: one per slot in a row, facing the front wall
	# slot: the player's slot (0 to 3)
	return Transform3D(Basis(), Vector3((slot - 1.5) * WAITING_GAP, 0, 0))
