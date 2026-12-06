extends Node3D
## The lobby players wait in. When the host starts the game, the waiting room is swapped
## for the airport and every player moves to their own spawn point inside terminal 1.
## When the flight is over the airport is swapped back for the waiting room.

# Declaring Default/Const variables
const AIRPORT_PATH := "res://scenes/levels/airport.tscn" # the map the game starts in

# Getting References for everyone in the scene
@onready var _lobby_room: Node3D = $LobbyRoom # floor and light of the waiting room

# Declaring tracking variables
var _airport: Node3D # the loaded airport, null until the game starts


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# Decorative lounge exists only on visual clients; lobby gameplay stays unchanged.
	if DisplayServer.get_name() != "headless" and is_instance_valid(_lobby_room):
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

	# every player stands up and empties their hands, since the seats and items go away with the airport
	for node in get_children():
		if not node is CharacterBody3D:
			continue
		if node.seat != null:
			node.leave_seat(node.seat)
		node.held_item = ""
		node.speed_mul = 1.0
		node.hands_free = true

	_airport.queue_free()
	_airport = null
	add_child(_lobby_room)
	print("[lobby] back in the waiting room")

	# Guard case for a computer without a player (the server)
	var me = get_node_or_null(str(multiplayer.get_unique_id()))
	if me == null:
		return

	# only we move our player, back to where players first appear in the waiting room
	me.global_transform = Transform3D.IDENTITY
	me.velocity = Vector3.ZERO


func restart_airport_round() -> void:
	# Keep the same lobby and network players, but create a fresh airport.
	if not is_instance_valid(_airport):
		return

	for child in get_children():
		if child is CharacterBody3D:
			var old_seat = child.get("seat")
			if is_instance_valid(old_seat):
				child.call("leave_seat", old_seat)
			child.set("speed_mul", 1.0)
			child.velocity = Vector3.ZERO

	var old_airport = _airport
	_airport = null
	remove_child(old_airport)
	old_airport.queue_free()

	_airport = load(AIRPORT_PATH).instantiate()
	add_child(_airport)
	_place_my_player()

	if DisplayServer.get_name() != "headless":
		var cutscene_runtime = load("res://scenes/cutscenes/cutscene_runtime.tscn").instantiate()
		_airport.add_child(cutscene_runtime)

	var me = get_node_or_null(str(multiplayer.get_unique_id()))
	if me != null:
		var pivot = me.get_node_or_null("CameraPivot")
		if pivot != null:
			var cameras = pivot.get("cameras")
			var index = int(pivot.get("camera_index"))
			if cameras is Array and index >= 0 and index < cameras.size():
				var active_camera = cameras[index] as Camera3D
				if active_camera != null:
					active_camera.make_current()


func _on_child_entered(node: Node) -> void:
	## This function places our player if it just spawned and the airport is already here
	# node: the child that was added (players are named by their peer id)
	if node.name == str(multiplayer.get_unique_id()):
		_place_my_player.call_deferred() # waiting a frame so the player is fully ready


func _place_my_player() -> void:
	## This function moves our own player to our spawn point in the airport
	# Guard case for when the game hasn't started yet
	if _airport == null:
		return

	# Guard case for our player not being spawned yet (the server has no player at all)
	var me = get_node_or_null(str(multiplayer.get_unique_id()))
	if me == null:
		return

	# only we move our player, the synchronizer shows it to everyone else
	me.global_transform = _airport.get_spawn(HighLevelNetworkHandler.my_slot)
	me.velocity = Vector3.ZERO
	print("[lobby] placed at spawn %d" % HighLevelNetworkHandler.my_slot)
