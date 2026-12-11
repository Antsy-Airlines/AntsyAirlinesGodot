class_name Life
extends Node
## Life: whether a player is alive or dead, and what killed them. There is no ragdoll: a dead player's body is
## hidden and stops colliding, they can't move or interact, and their own camera spectates the living (Spectator).
## Only two things kill: falling below kill_height (out of the plane, off the map), and touching a spinning
## propeller (Propellers.touches).
## Movement is client-authoritative, so the player's own computer notices its death cause and asks the server
## (_request_die). The server decides: during the flight the player dies for everyone (_set_dead); in any other
## phase dying makes no sense, so the server tells the player's computer to put them back where the phase expects
## them instead (_set_respawn: the lobby's waiting room, the airport spawn while loading, the cockpit once the
## plane has left). When the last living player dies in flight, the server crashes the plane (finish_flight with CREW_DEAD).
## Like Carry, the server owns this node (authority 1) and late joiners ask for the dead state with _request_state.
## Every computer brings everyone back to life when the airport unloads at the end of a round (reset).
## A player who dies and rejoins in the same flight (a hidden browser tab) stays dead: the server remembers it by
## rejoin key. A living player leaving doesn't crash the plane at once: the game loop waits for them to come back
## (GameLoopManager.check_crew_soon).

signal dead_changed(dead: bool) # every computer: this player just died, or came back to life

enum Cause { FALL, PROPELLER }

# Declaring Default/Const variables
const ASK_AGAIN := 1.0 # seconds before our computer asks the server again about the same death (lost on the way)
const LOBBY_SCRIPT := preload("res://scripts/levels/lobby.gd") # the waiting room's spots, for respawning there
# The game loop and the airport are reached through a group and duck-typed methods, not their class names: those
# load the challenges and passengers, which preload the player scene this node sits in (a load cycle).
const GAME_LOOP_GROUP := &"game_loop" # GameLoopManager.GROUP

# The airport's ground is at y 0, the plane's floor about 3 (parked or flying: in flight the plane holds still and
# the world moves around it), the lobby's floor -3.9 and the flight's sea 80 below the plane, so -30 is well under
# every floor and is reached about 2.5 s into a fall.
@export var kill_height: float = -30.0 # metres (world y): below this a player has fallen to their death

# Getting References for everyone in the scene
@onready var _player: CharacterBody3D = get_parent() # the player this belongs to

# Declaring tracking variables
var dead: bool = false # true while this player is dead, on every computer
var cause: int = Cause.FALL # what killed them last (only meaningful while dead)
var _ask_wait: float = 0.0 # our computer: seconds left before a death may be asked about again


# Called when the node enters the scene tree.
func _enter_tree() -> void:
	# the player is owned by its client, but life and death are the server's call
	set_multiplayer_authority(1)


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# the server keeps a death for a player who rejoins during the same flight
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		_restore.call_deferred() # after the player's own _ready
		HighLevelNetworkHandler.player_left.connect(_on_player_left)

	# a computer that just got this player asks the server whether they are dead
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		_request_state.rpc_id(1)


# Called when the node leaves the scene tree.
func _exit_tree() -> void:
	# a living player leaving can leave only the dead behind (server only); the game loop gives them a moment to
	# rejoin before it crashes the plane
	# Guard case for clients, the dead, or the whole scene going away (not just this player)
	if not multiplayer.is_server() or dead or not _player.is_queued_for_deletion():
		return
	var scene := get_tree().current_scene
	if scene == null or scene.is_queued_for_deletion():
		return
	var loop = get_tree().get_first_node_in_group(GAME_LOOP_GROUP)
	if loop != null:
		loop.check_crew_soon()


func _restore() -> void:
	## This function kills a player who rejoined during the flight they died in, without the death sound (server only;
	## every computer then asks for the dead state as usual)
	var saved = HighLevelNetworkHandler.recall(_player.name.to_int(), "life") # [cause, round] of their death, or null
	var loop = get_tree().get_first_node_in_group(GAME_LOOP_GROUP)
	# Guard case for a new player, a living one, or a death in an earlier round (everyone lives again between rounds)
	if saved == null or loop == null or not loop.is_flying() or saved[1] != loop.round_number:
		return
	print("[life] %s rejoined, still dead" % _player.name)
	cause = saved[0]
	_show_dead(true)


func _on_player_left(id: int) -> void:
	## This function remembers this player's death when they leave, in case they rejoin the same flight (server only)
	# id: the player who left
	# Guard case for someone else, or a living player
	if str(id) != _player.name or not dead:
		return
	var loop = get_tree().get_first_node_in_group(GAME_LOOP_GROUP)
	if loop != null:
		HighLevelNetworkHandler.remember(id, "life", [cause, loop.round_number])


static func of(player: Node) -> Life:
	## This function finds the life of a player (or null for a node that isn't a player)
	# player: the player node
	# Guard case for no player
	if player == null:
		return null
	return player.get_node_or_null("Life") as Life


static func is_dead(player: Node) -> bool:
	## This function says if a node is a dead player (false for anything without a Life)
	# player: the node
	var life := of(player)
	return life != null and life.dead


static func cause_name(which: int) -> String:
	## This function gives a death cause's name, for logs
	# which: the Cause
	match which:
		Cause.FALL: return "fall"
		Cause.PROPELLER: return "propeller"
	return "unknown"


# Called every physics frame. 'delta' is the elapsed time since the previous frame.
func _physics_process(delta: float) -> void:
	_ask_wait = maxf(_ask_wait - delta, 0.0)

	# Guard case for someone else's player (their own computer watches them), the dead, or a death already asked about
	if not _player.is_multiplayer_authority() or dead or _ask_wait > 0.0:
		return

	var found := death_cause()
	# Guard case for nothing killing us
	if found < 0:
		return
	_ask_wait = ASK_AGAIN
	_request_die.rpc_id(1, found)


func death_cause() -> int:
	## This function says what is killing this player right now, where they stand on this computer (-1 if nothing)
	if _player.global_position.y < kill_height:
		return Cause.FALL
	if _touching_propeller():
		return Cause.PROPELLER
	return -1


func _touching_propeller() -> bool:
	## This function says if this player touches a spinning propeller
	for node in get_tree().get_nodes_in_group(Propellers.GROUP):
		var props := node as Propellers
		if props != null and props.touches(_player):
			return true
	return false


# ---------------- the server decides ----------------

@rpc("any_peer", "call_local", "reliable")
func _request_die(what: int) -> void:
	## This function runs on the server when a player's computer says they hit a death cause
	# what: the Cause
	var sender := multiplayer.get_remote_sender_id()
	# Guard case for someone asking for a player that isn't theirs
	if sender != 0 and sender != _player.name.to_int():
		return

	# Guard case for a cause the server can tell isn't there (a propeller that stopped meanwhile)
	if what == Cause.PROPELLER and not _any_propeller_spinning():
		return
	kill(what)


func kill(what: int) -> void:
	## This function kills this player for everyone during the flight, or puts them back where they belong in any
	## other phase (server only)
	# what: the Cause
	# Guard case for clients, or a player who is already dead
	if not multiplayer.is_server() or dead:
		return

	# Guard case for a phase where dying makes no sense: back to where the phase expects them
	if not _deaths_count():
		print("[life] %s respawned (%s)" % [_player.name, cause_name(what)])
		_set_respawn.rpc(what)
		return

	# letting go of whatever they held (it goes back to where it came from), and getting up from a seat
	var hands := Carry.of(_player)
	if hands != null:
		hands.drop()
	var seat = _player.get("seat")
	if seat != null:
		seat.stand_up()

	print("[life] %s died (%s)" % [_player.name, cause_name(what)])
	_set_dead.rpc(true, what)
	_crash_if_everyone_dead()


func _deaths_count() -> bool:
	## This function says if dying is for real right now: only while the plane is flying (server)
	var loop = get_tree().get_first_node_in_group(GAME_LOOP_GROUP)
	return loop != null and loop.is_flying()


func _crash_if_everyone_dead(leaving: Node = null) -> void:
	## This function crashes the plane once nobody is left alive in flight (server only; finish_flight runs once)
	# leaving: a player on their way out, who doesn't count
	# Guard case for anyone still alive
	if anyone_alive(get_tree().current_scene, leaving):
		return

	var loop = get_tree().get_first_node_in_group(GAME_LOOP_GROUP)
	# Guard case for no game loop (or one that isn't flying: finish_flight checks)
	if loop == null:
		return
	print("[life] everyone is dead: the plane goes down")
	loop.finish_flight(loop.EndReason.CREW_DEAD)


static func anyone_alive(scene: Node, leaving: Node = null) -> bool:
	## This function says if any player in the scene is alive (true with no scene: nothing to judge)
	# scene: the scene the players are in
	# leaving: a player on their way out, who doesn't count
	# Guard case for no scene to look in
	if scene == null:
		return true
	for node in scene.get_children():
		var life := of(node)
		if life != null and node != leaving and not life.dead:
			return true
	return false


func _any_propeller_spinning() -> bool:
	## This function says if any propeller spins right now, as the server sees it
	for node in get_tree().get_nodes_in_group(Propellers.GROUP):
		var props := node as Propellers
		if props != null and props.is_dangerous():
			return true
	return false


# ---------------- every computer shows it ----------------

@rpc("authority", "call_local", "reliable")
func _set_dead(now_dead: bool, what: int) -> void:
	## This function runs on everyone when this player dies (or comes back): the body goes, the death sound plays
	# now_dead: true when they just died
	# what: the Cause
	cause = what
	_show_dead(now_dead)
	if now_dead:
		Sfx.play(&"death", _player.global_position)


@rpc("authority", "call_local", "reliable")
func _set_respawn(what: int) -> void:
	## This function runs on everyone when this player hit a death cause outside the flight: their own computer puts
	## them back where the current phase expects them (only the owner moves their body)
	# what: the Cause (only for logs)
	# Guard case for someone else's player
	if not _player.is_multiplayer_authority():
		return
	_ask_wait = 0.0
	_player.global_transform = respawn_transform()
	_player.velocity = Vector3.ZERO
	print("[life] back on my feet after a %s" % cause_name(what))


func respawn_transform() -> Transform3D:
	## This function gives where our player belongs in the current phase: the waiting room in the lobby, otherwise
	## where the airport puts them (its spawn while loading, the cockpit once the plane has left)
	var slot := HighLevelNetworkHandler.my_slot
	var scene := get_tree().current_scene
	var airport = scene.get_node_or_null("Airport") if scene != null else null
	# Guard case for no airport: the lobby's waiting room
	if airport == null or not airport.has_method("respawn_spot"):
		return LOBBY_SCRIPT.waiting_spot(slot)
	return airport.respawn_spot(slot)


@rpc("any_peer", "call_remote", "reliable")
func _request_state() -> void:
	## This function runs on the server when a computer gets this player and asks if they are dead
	_apply_state.rpc_id(multiplayer.get_remote_sender_id(), dead, cause)


@rpc("authority", "call_remote", "reliable")
func _apply_state(now_dead: bool, what: int) -> void:
	## This function sets the dead state without the death sound (the server's snapshot for a late joiner)
	# now_dead: whether the player is dead
	# what: the Cause
	cause = what
	_show_dead(now_dead)


func reset() -> void:
	## This function brings the player back to life on this computer only (every computer does it when the airport
	## unloads at the end of a round)
	_ask_wait = 0.0
	_show_dead(false)


func _show_dead(now_dead: bool) -> void:
	## This function hides or shows the body and turns its collision off or on, on this computer
	# now_dead: true to hide the body
	# Guard case for no change
	if dead == now_dead:
		return
	dead = now_dead

	var mesh := _player.get_node_or_null("CharacterMesh") as Node3D
	if mesh != null:
		mesh.visible = not dead
	var tag := _player.get_node_or_null("NameTag") as Node3D
	if tag != null:
		tag.visible = not dead and not _player.is_multiplayer_authority() # our own tag stays hidden
	var shape := _player.get_node_or_null("CollisionShape3D") as CollisionShape3D
	if shape != null:
		shape.set_deferred("disabled", dead) # may run during a physics callback
	if dead:
		_player.velocity = Vector3.ZERO
		var interactor := _player.get_node_or_null("Interactor") as Interactor
		if interactor != null:
			interactor.clear_prompt()
	dead_changed.emit(dead)
