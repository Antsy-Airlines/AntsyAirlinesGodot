class_name PassengerGaze
extends Node
## Passengers look at players who come close: their head turns to the nearest player in front of them (see
## Passenger.look_point). Stare at one for a while and they say something about it, in their mood ("What're you
## looking at?", "I love this eye contact.").
## The server picks who each passenger looks at and tells everyone when it changes (one peer id each), and says
## the stare lines through the boarding manager. Every computer turns the heads itself from the players' synced
## positions, so the look itself costs no network traffic. A passenger being carried looks at nobody instead
## (Passenger does that by itself).
## The boarding manager makes this node as its child, so it has the same path on every computer.

# Declaring Default/Const variables
const LOOK_RANGE := 3.0 # metres (across the floor) a player must come within to be looked at (covers a window seat from the aisle)
const KEEP_RANGE := 3.7 # metres a player looked at can back off to before the passenger looks away (no flicker at the edge)
const CHECK_GAP := 0.25 # seconds between the server's checks of who looks at whom
const STARE_TIME := 5.0 # seconds of looking at the same player before the passenger says something about it
const STARE_COOLDOWN := 20.0 # seconds after a stare line before that passenger says another

# Declaring tracking variables
var boarding: Boarding # the boarding manager: who is on the plane (our parent; set before adding)
var targets: Dictionary = {} # passenger index (boarding order) -> peer id they look at, on every computer (missing = nobody)
var _stare: Dictionary = {} # server: passenger index -> seconds looking at their current player (-1 = already said something)
var _quiet: Dictionary = {} # server: passenger index -> seconds before they may say another stare line
var _check_in: float = 0.0 # server: seconds until the next check


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# a computer that joins late asks who is looking at whom
	if not multiplayer.is_server():
		_request_state.rpc_id(1)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	# every computer: pointing each passenger at the player they look at (who may only just have spawned here)
	var passengers = boarding.passengers
	for i in passengers.size():
		passengers[i].look_target = _player(targets.get(i, 0))

	# Guard case for clients: the server decides who looks at whom
	if not multiplayer.is_server():
		return
	_count_stares(delta)
	_check_in -= delta
	if _check_in <= 0.0:
		_check_in = CHECK_GAP
		_pick_targets()


func pick_target(p: Passenger, current: int) -> int:
	## This function picks who a passenger should look at: the player they already look at while still close,
	## else the nearest player in range in front of them (0 = nobody)
	# p: the passenger
	# current: the peer id they look at now (0 = nobody)
	# Guard case for someone not on the plane yet, or carried (they look at nobody)
	if not p.visible or p.is_carried():
		return 0

	# keeping the same player while they stay near, so the head doesn't flick between two players
	var kept = _player(current)
	if kept != null and _can_look(p, kept, KEEP_RANGE):
		return current

	var best = 0
	var best_dist = LOOK_RANGE
	for player in _players():
		var dist = _floor_distance(p.global_position, player.global_position)
		if dist <= best_dist and _can_look(p, player, LOOK_RANGE):
			best = player.name.to_int()
			best_dist = dist
	return best


func _pick_targets() -> void:
	## This function checks who every passenger should look at, and tells everyone about the ones that changed (server only)
	var passengers = boarding.passengers
	for i in passengers.size():
		var current: int = targets.get(i, 0)
		var picked = pick_target(passengers[i], current)
		if picked != current:
			_set_target.rpc(i, picked)


func _count_stares(delta: float) -> void:
	## This function counts how long each passenger has looked at their player, and has them say something once
	## it gets long (server only)
	# delta: seconds since the last frame
	for i in _quiet.keys():
		_quiet[i] -= delta
		if _quiet[i] <= 0.0:
			_quiet.erase(i)

	var passengers = boarding.passengers
	for i in targets:
		# Guard case for a passenger this list doesn't have, or one who already said something to this player
		if i >= passengers.size() or _stare.get(i, 0.0) < 0.0:
			continue
		_stare[i] = _stare.get(i, 0.0) + delta
		var p: Passenger = passengers[i]
		# waiting out the stare, a recent stare line, or a line or request already up
		if _stare[i] < STARE_TIME or _quiet.has(i) or p.is_talking() or p.has_request() or p.is_carried():
			continue
		var line = DialogueBank.pick("stare", p.mood)
		_stare[i] = -1.0
		_quiet[i] = STARE_COOLDOWN
		if line != "":
			boarding.say(p, line)


@rpc("authority", "call_local", "reliable")
func _set_target(index: int, id: int) -> void:
	## This function runs on everyone when a passenger starts looking at a player, or looks away
	# index: the passenger, in boarding order
	# id: the player's peer id (0 = nobody)
	if id == 0:
		targets.erase(index)
	else:
		targets[index] = id
	_stare.erase(index) # a new stare starts from nothing


@rpc("any_peer", "call_remote", "reliable")
func _request_state() -> void:
	## This function runs on the server when a computer loads the airport and asks who is looking at whom
	_apply_state.rpc_id(multiplayer.get_remote_sender_id(), targets)


@rpc("authority", "call_remote", "reliable")
func _apply_state(server_targets: Dictionary) -> void:
	## This function runs on a client with who every passenger looks at, as the server sees it
	# server_targets: passenger index -> peer id
	targets = server_targets.duplicate()


# ---------------- helpers ----------------

func _can_look(p: Passenger, player: Node3D, reach: float) -> bool:
	## This function says if a passenger could look at a player: alive and shown, near enough, and in front of them
	# p: the passenger
	# player: the player
	# reach: metres across the floor
	if not player.is_visible_in_tree() or Life.is_dead(player):
		return false
	return _floor_distance(p.global_position, player.global_position) <= reach \
			and p.sees(player.global_position + Vector3.UP * Passenger.EYE_HEIGHT)


func _players() -> Array[Node3D]:
	## This function gives every player in the game (players are named by their peer id, under the current scene)
	var found: Array[Node3D] = []
	var scene = get_tree().current_scene
	# Guard case for no current scene (the map loaded by a tool or test, not by the game)
	if scene == null:
		return found
	for node in scene.get_children():
		if node is Node3D and str(node.name).is_valid_int():
			found.append(node)
	return found


func _player(id: int) -> Node3D:
	## This function finds a player by peer id (null for nobody, or someone not here)
	# id: the peer
	var scene = get_tree().current_scene
	if id == 0 or scene == null:
		return null
	return scene.get_node_or_null(str(id)) as Node3D


func _floor_distance(a: Vector3, b: Vector3) -> float:
	## This function measures between two points on the floor only, so height doesn't matter
	# a: one point
	# b: the other point
	return Vector2(a.x - b.x, a.z - b.z).length()
