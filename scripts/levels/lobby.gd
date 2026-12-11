extends Node3D
## The lobby players wait in. When the host starts the game, the waiting room is swapped
## for the airport and every player moves to their own spawn point inside terminal 1.
## When the flight is over the airport is swapped back for the waiting room. A late joiner (or a player rejoining)
## lands where the round is: the terminal while loading, the cockpit once the plane has left.

# Declaring Default/Const variables
const AIRPORT_PATH := "res://scenes/levels/airport.tscn" # the map the game starts in
const WAITING_GAP := 1.6 # metres between players' spots in the waiting room, so nobody spawns inside someone else

# Getting References for everyone in the scene
@onready var _lobby_room: Node3D = $LobbyRoom # floor and light of the waiting room

# Declaring tracking variables
var _airport: Node3D # the loaded airport, null until the game starts


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# the lounge's walls, benches and colliders exist everywhere; it only builds its visuals where they're seen
	if is_instance_valid(_lobby_room):
		var lounge_scene := load("res://scenes/polish/lobby_environment.tscn") as PackedScene
		if lounge_scene != null:
			_lobby_room.add_child(lounge_scene.instantiate())
	# loading the airport when the host starts (or right away for a late joiner)
	HighLevelNetworkHandler.game_started.connect(_load_airport)
	HighLevelNetworkHandler.game_ended.connect(_unload_airport)

	# our player can show up after the airport, so placing it when it arrives
	child_entered_tree.connect(_on_child_entered)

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
