class_name Carry
extends Node
## Carry: the one place that says what a player holds in their hands (a crate, food or water, the toolkit, or a
## passenger they lead), and how holding it changes their movement (walk speed, sprinting).
## Every system that hands something to a player (cargo, food service, toolkit, passenger escort) asks
## can_pick_up() first and then calls pick_up()/release() here, so the systems never check each other.
## The server decides; every computer gets the result through _set_held, and late joiners ask for it with
## _request_state. The system that handed the item over is remembered on the server as its source, so drop() can
## ask it to take the item back (sources implement drop_held(id)).
## This node sits under the player; the player's own computer reads speed_mul and can_sprint while moving.

signal changed(item: String) # every computer: the hands just changed ("" = empty)

# Declaring tracking variables
var item: String = "" # what the hands hold: "crate", "food", "water", "toolkit", "passenger", or "" for nothing
var speed_mul: float = 1.0 # walk speed scale while holding it (1 = normal)
var can_sprint: bool = true # false while the item blocks sprinting (crates)
var _source: Node = null # server: the system that handed the item over (asked to take it back on drop)


# Called when the node enters the scene tree.
func _enter_tree() -> void:
	# the player is owned by its client, but what it holds is the server's call
	set_multiplayer_authority(1)


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# a computer that just got this player asks the server what it holds
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		_request_state.rpc_id(1)


static func of(player: Node) -> Carry:
	## This function finds the hands of a player (or null for a node that isn't a player)
	# player: the player node
	# Guard case for no player
	if player == null:
		return null
	return player.get_node_or_null("Carry") as Carry


func is_empty() -> bool:
	## This function says if the hands hold nothing
	return item == ""


func holds(what: String) -> bool:
	## This function says if the hands hold a certain item
	# what: the item, like "food"
	return what != "" and item == what


func can_pick_up() -> bool:
	## This function says if the player could take something now: empty hands and standing up
	return item == "" and get_parent().get("seat") == null


func pick_up(what: String, source: Node, speed: float = 1.0, sprint: bool = true) -> bool:
	## This function puts an item in the player's hands for everyone, or updates how the held item moves them (server only)
	# what: the item, like "crate"
	# source: the system handing it over (it takes the item back on drop)
	# speed: walk speed scale while holding it
	# sprint: false if the item blocks sprinting
	# returns: true if the hands now hold it
	# Guard case for hands full with something another system handed over
	if item != "" and _source != source:
		push_warning("Carry: %s can't take %s, already holding %s" % [get_parent().name, what, item])
		return false
	_source = source
	_set_held.rpc(what, speed, sprint)
	return true


func release(source: Node) -> void:
	## This function empties the hands for everyone, if they hold what this system handed over (server only)
	# source: the system taking its item back
	# Guard case for empty hands, or an item from another system
	if item == "" or _source != source:
		return
	_source = null
	_set_held.rpc("", 1.0, true)


func drop() -> void:
	## This function asks the system that handed the item over to take it back (crate falls, food goes back, ...) (server only)
	# Guard case for empty hands
	if item == "":
		return

	# Guard case for no source that can take it back: just emptying the hands
	if _source == null or not _source.has_method("drop_held"):
		release(_source)
		return
	_source.drop_held(get_parent().name.to_int())


func reset() -> void:
	## This function empties the hands on this computer only (every computer does it when the airport unloads)
	_source = null
	_apply_state("", 1.0, true)


@rpc("authority", "call_local", "reliable")
func _set_held(what: String, speed: float, sprint: bool) -> void:
	## This function runs on everyone when the hands change
	# what: the item now held ("" = empty)
	# speed: walk speed scale
	# sprint: false if sprinting is blocked
	_apply_state(what, speed, sprint)


@rpc("any_peer", "call_remote", "reliable")
func _request_state() -> void:
	## This function runs on the server when a computer gets this player and asks what they hold
	_apply_state.rpc_id(multiplayer.get_remote_sender_id(), item, speed_mul, can_sprint)


@rpc("authority", "call_remote", "reliable")
func _apply_state(what: String, speed: float, sprint: bool) -> void:
	## This function sets what the hands hold, without asking anyone (the server's snapshot, or a local reset)
	# what: the item ("" = empty)
	# speed: walk speed scale
	# sprint: false if sprinting is blocked
	var was = item
	item = what
	speed_mul = speed
	can_sprint = sprint
	if was != item:
		changed.emit(item)
