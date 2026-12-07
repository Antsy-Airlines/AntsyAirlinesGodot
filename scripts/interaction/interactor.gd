class_name Interactor
extends Node
## Sits under a player. For our own player it finds the nearest Interactable we can use, shows its E prompt,
## and asks the server to use it when E is pressed. The server checks again before anything happens.
## Galley counters use Q instead (they stand next to the front doors), so the nearest Q thing is found
## on its own, and when both are in reach the hint shows both lines.
## Things you drag (a passenger out of their seat) use the left mouse button: pressing it asks the server to grab
## the nearest one and letting go asks it to let go. Holding is checked every frame, so a release we never got
## (the window lost focus, the Esc menu opened) still lets go.
## G drops whatever our hands hold: it asks the server, which hands the item back to the system it came from (Carry.drop).
## A dead player (Life) uses nothing: no prompt, no keys, and the server ignores their requests.

signal prompt_changed(text: String) # this computer: what the E hint should say ("" hides it)

# Declaring Default/Const variables
const SERVER_SLACK := 0.75 # extra metres the server allows, since it sees our position a little late
const DROP_LINE_ITEMS := ["food", "water", "toolkit"] # held items that get a "Press G" line (crates and passengers already have E or the mouse)

# Getting References for everyone in the scene
@onready var _player: Node3D = get_parent() # the player this belongs to

# Declaring tracking variables
var prompt: String = "" # what the E hint says right now
var target: Interactable = null # what pressing E would use right now (null if nothing)
var pick_target: Interactable = null # what pressing Q would use right now (null if nothing)
var drag_target: Interactable = null # what holding left click would grab right now (null if nothing)
var dragging: Interactable = null # what we asked to grab and haven't let go of yet (null if nothing)
var _mouse_was_in_game: bool = false # if the mouse was captured last frame, so the click that takes it back never grabs


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# only our own player looks for things to use; the others just take requests on the server
	var mine = is_multiplayer_authority()
	set_process(mine)
	set_process_unhandled_input(mine)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(_delta: float) -> void:
	# Guard case for a dead player: nothing to use, and nothing held to drag
	if Life.is_dead(_player):
		dragging = null
		clear_prompt()
		return

	target = _nearest_usable(&"interact")
	pick_target = _nearest_usable(&"pick_up")
	drag_target = _nearest_usable(&"drag")

	# letting go when the button isn't held any more, or the mouse left the game (Esc menu, focus lost)
	if dragging != null and (not Input.is_action_pressed("drag") or not _mouse_in_game()):
		_let_go()
	_mouse_was_in_game = _mouse_in_game()

	# one line for E, one for Q and one for the mouse, when there is something for each, and one for G while holding
	var lines = []
	for thing in [target, pick_target, drag_target]:
		if thing != null:
			lines.append(thing.get_prompt(_player))
	var drop_line = drop_prompt()
	if drop_line != "":
		lines.append(drop_line)
	var text = "
".join(lines)
	if text != prompt:
		prompt = text
		prompt_changed.emit(text)


func clear_prompt() -> void:
	## This function drops what we were about to use and hides the E hint (for when this stops looking, like in a cutscene)
	target = null
	pick_target = null
	drag_target = null
	if prompt != "":
		prompt = ""
		prompt_changed.emit("")


func drop_prompt() -> String:
	## This function says what pressing G would drop for our player ("" if nothing worth a line)
	var hands = Carry.of(_player)

	# Guard case for empty hands, or an item whose own key already puts it down
	if hands == null or not DROP_LINE_ITEMS.has(hands.item):
		return ""
	return "Press G to drop the %s" % hands.item


func _unhandled_input(event: InputEvent) -> void:
	# Guard case for a dead player: the keys do nothing
	if Life.is_dead(_player):
		return

	# G drops what we hold (the server checks again)
	if event.is_action_pressed("drop"):
		var hands = Carry.of(_player)
		if hands != null and not hands.is_empty():
			get_viewport().set_input_as_handled()
			_request_drop.rpc_id(1)
		return

	# letting go of the mouse button lets go of what we drag
	if event.is_action_released("drag"):
		if dragging != null:
			get_viewport().set_input_as_handled()
			_let_go()
		return

	# E uses the E thing, Q the Q thing, left click grabs the drag thing; other keys don't matter here
	var thing: Interactable = null
	if event.is_action_pressed("interact"):
		thing = target
	elif event.is_action_pressed("pick_up"):
		thing = pick_target
	elif event.is_action_pressed("drag") and _mouse_was_in_game:
		thing = drag_target
		dragging = thing

	# Guard case for nothing to use
	if thing == null:
		return

	get_viewport().set_input_as_handled()
	_request_interact.rpc_id(1, thing.get_path())


func _nearest_usable(action: StringName) -> Interactable:
	## This function finds the closest Interactable our player can use right now with a key (or null)
	# action: "interact" (E), "pick_up" (Q) or "drag" (left click)
	var best: Interactable = null
	var best_dist = INF
	for node in get_tree().get_nodes_in_group(Interactable.GROUP):
		var thing = node as Interactable
		# Guard case for things out of reach or with nothing to do
		if thing == null or thing.use_action != action or not thing.can_interact(_player):
			continue

		var dist = thing.get_distance(_player) - thing.pick_bonus()
		if dist < best_dist:
			best = thing
			best_dist = dist
	return best


func _mouse_in_game() -> bool:
	## This function says if the mouse is captured by the game, not free for a menu
	## (a headless game has no mouse at all, like the test bots, so there it always counts as in the game)
	return Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or DisplayServer.get_name() == "headless"


func _let_go() -> void:
	## This function asks the server to let go of what we drag
	var thing = dragging
	dragging = null

	# Guard case for something that was taken out of the scene meanwhile
	if not is_instance_valid(thing) or not thing.is_inside_tree():
		return
	_request_release.rpc_id(1, thing.get_path())


@rpc("any_peer", "call_local", "reliable")
func _request_interact(target_path: NodePath) -> void:
	## This function runs on the server when this player presses E on something
	# target_path: what they pressed E on
	# Guard case for someone pressing E for a player that isn't theirs
	var sender = multiplayer.get_remote_sender_id()
	if sender != 0 and sender != get_multiplayer_authority():
		return

	# Guard case for a dead player, or a path that isn't something usable
	var thing = get_node_or_null(target_path) as Interactable
	if Life.is_dead(_player) or thing == null:
		return

	# Guard case for being out of reach or nothing to do, as the server sees it
	if thing.get_distance(_player) > thing.interact_range + SERVER_SLACK or thing.get_prompt(_player) == "":
		return

	thing.interact(get_multiplayer_authority())


@rpc("any_peer", "call_local", "reliable")
func _request_release(target_path: NodePath) -> void:
	## This function runs on the server when this player lets go of the left mouse button on something they drag
	# target_path: what they were dragging
	# Guard case for someone letting go for a player that isn't theirs
	var sender = multiplayer.get_remote_sender_id()
	if sender != 0 and sender != get_multiplayer_authority():
		return

	# Guard case for a path that isn't something usable (letting go needs no range check)
	var thing = get_node_or_null(target_path) as Interactable
	if thing == null:
		return

	thing.release(get_multiplayer_authority())


@rpc("any_peer", "call_local", "reliable")
func _request_drop() -> void:
	## This function runs on the server when this player presses G to drop what they hold
	drop_for(multiplayer.get_remote_sender_id())


func drop_for(sender: int) -> void:
	## This function drops what this player holds, if the request really came from them (server only)
	# sender: the peer that asked (0 = this computer)
	# Guard case for someone dropping for a player that isn't theirs
	if sender != 0 and sender != get_multiplayer_authority():
		return

	# Guard case for a dead player (death already dropped it), or empty hands (nothing to drop)
	var hands = Carry.of(_player)
	if Life.is_dead(_player) or hands == null or hands.is_empty():
		return
	hands.drop()
