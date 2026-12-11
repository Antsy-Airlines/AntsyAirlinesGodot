class_name Interactor
extends Node
## Sits under a player. For our own player it picks the Interactable E would use, shows its prompt and a marker over
## it, and asks the server to use it when E is pressed. The server checks again before anything happens.
## Everything uses E. Of the things in reach, the one we aim at wins (how far it is off our view counts as extra
## metres, AIM_WEIGHT), so a door and the galley counter beside it are told apart by looking at one. Something that
## says it is 0 m away (a crate in our hands, a broken box with the toolkit) always wins, wherever we look.
## A few things use the left mouse button instead of E (Interactable.CLICK: carrying a passenger). They are picked
## the same way but on their own, so E and the click each have their own target and their own line in the hint.
## A click only uses something if the mouse was already captured the frame before, so the click that takes the
## mouse back (after the Esc menu or a picker) never grabs anything.
## Things you hold the button on (hold_to_use) are grabbed on the press and let go on the release.
## Holding is checked every frame, so a release we never got (the window lost focus, the menu opened) still
## lets go.
## G drops whatever our hands hold: it asks the server, which hands the item back to the system it came from (Carry.drop).
## A dead player (Life) uses nothing: no prompt, no keys, and the server ignores their requests.

signal prompt_changed(text: String) # this computer: what the hint should say ("" hides it)

# Declaring Default/Const variables
const SERVER_SLACK := 0.75 # extra metres the server allows, since it sees our position a little late
const DROP_LINE_ITEMS := ["food", "water", "toolkit"] # held items that get a "Press G" line (crates have E, passengers the click)
const AIM_WEIGHT := 1.5 # metres a thing counts as further away per radian it is off where we look (left/right)
const EYE_HEIGHT := 1.75 # metres: where we look from when there is no camera pivot (matches the player rig)
const SAME_SPOT := 0.6 # metres: our marker hides when a task marker already points within this of it

# Getting References for everyone in the scene
@onready var _player: Node3D = get_parent() # the player this belongs to

# Declaring tracking variables
var prompt: String = "" # what the hint says right now
var target: Interactable = null # what pressing E would use right now (null if nothing)
var click_target: Interactable = null # what a left click would use right now (null if nothing)
var dragging: Interactable = null # what we hold a button on and haven't let go of yet (null if nothing)
var marker: WorldMarker = null # the marker over the target (our own player only; null elsewhere)
var _drag_action: StringName = &"" # the button we hold on dragging
var _was_captured: bool = false # true if the game had the mouse at the end of the last frame


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# only our own player looks for things to use; the others just take requests on the server
	var mine = is_multiplayer_authority()
	set_process(mine)
	set_process_unhandled_input(mine)

	# Guard case for other players and screenless servers: no marker to show
	if not mine or HighLevelNetworkHandler.is_server_launch():
		return
	marker = WorldMarker.new()
	marker.name = "InteractMarker"
	marker.kind = WorldLabel.Kind.WARNING # yellow, so it reads apart from the amber task marker
	marker.top_level = true # placed in world space, wherever we are
	add_child(marker)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(_delta: float) -> void:
	# Guard case for a dead player: nothing to use, and nothing held
	if Life.is_dead(_player):
		dragging = null
		clear_prompt()
		return

	target = _pick_target(Interactable.PRESS)
	click_target = _pick_target(Interactable.CLICK)

	# letting go when the button isn't held any more, or the game lost the mouse (menu open, focus lost)
	if dragging != null and (not Input.is_action_pressed(_drag_action) or not _mouse_in_game()):
		_let_go()
	_was_captured = _mouse_in_game()

	# one line for E and one for the click when there is something to use, and one for G while holding
	var lines = []
	for thing in [target, click_target]:
		if thing != null:
			lines.append(thing.get_prompt(_player))
	var drop_line = drop_prompt()
	if drop_line != "":
		lines.append(drop_line)
	var text = "\n".join(lines)
	if text != prompt:
		prompt = text
		prompt_changed.emit(text)
	_place_marker()


func clear_prompt() -> void:
	## This function drops what we were about to use and hides the hint and marker (for when this stops looking, like in a cutscene)
	target = null
	click_target = null
	if marker != null:
		marker.hide_marker()
	if prompt != "":
		prompt = ""
		prompt_changed.emit("")


func drop_prompt() -> String:
	## This function says what pressing G would drop for our player ("" if nothing worth a line)
	var hands = Carry.of(_player)

	# Guard case for empty hands, or an item whose own key already puts it down
	if hands == null or not DROP_LINE_ITEMS.has(hands.item):
		return ""
	return "Press G to drop the %s" % ServiceMenu.main().kind_name(hands.item) # "snack"/"drink"; others keep their name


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

	# letting go of the button we hold lets go of what we hold it on
	if dragging != null and event.is_action_released(_drag_action):
		get_viewport().set_input_as_handled()
		_let_go()
		return

	# E uses the E target; a click uses the click target, but only once the game has the mouse
	var thing: Interactable = null
	if event.is_action_pressed(Interactable.PRESS):
		thing = target
	elif event.is_action_pressed(Interactable.CLICK) and _was_captured:
		thing = click_target

	# Guard case for any other key, or a button with nothing to use
	if thing == null:
		return

	if thing.hold_to_use:
		dragging = thing
		_drag_action = thing.use_action
	get_viewport().set_input_as_handled()
	_request_interact.rpc_id(1, thing.get_path())


func _pick_target(action: StringName) -> Interactable:
	## This function picks what a button would use right now: of the things in reach, the one we aim at, then the nearest
	# action: the button, Interactable.PRESS (E) or Interactable.CLICK
	var eye: Transform3D = _eye()
	var best: Interactable = null
	var best_score = INF
	for node in get_tree().get_nodes_in_group(Interactable.GROUP):
		var thing = node as Interactable
		# Guard case for things used by the other button, out of reach or with nothing to do
		if thing == null or thing.use_action != action or not thing.can_interact(_player):
			continue

		var dist: float = thing.get_distance(_player)
		var score: float = dist - thing.pick_bonus()
		# something that says it is 0 m away always wins wherever we look; the rest count how far off our view they are
		if dist > 0.0:
			score += AIM_WEIGHT * _off_aim(eye, thing)
		if score < best_score:
			best = thing
			best_score = score
	return best


func _off_aim(eye: Transform3D, thing: Interactable) -> float:
	## This function says how far a thing is off where we look, left or right only, in radians (0 = dead ahead,
	## PI = behind us); up and down don't count, so something at our feet isn't beaten by something farther ahead
	# eye: where we look from, looking down its -Z
	# thing: what to measure
	var spot: Vector3 = thing.get_marker_position(_player)
	if not spot.is_finite():
		spot = thing.global_position
	var to_it := Vector2(spot.x - eye.origin.x, spot.z - eye.origin.z)
	var look := Vector2(-eye.basis.z.x, -eye.basis.z.z)
	# Guard case for a thing straight under or over us, or looking straight up or down
	if to_it.length() < 0.05 or look.is_zero_approx():
		return 0.0
	return absf(look.angle_to(to_it))


func _eye() -> Transform3D:
	## This function says where our player looks from and which way (down its -Z): the camera pivot, or the body
	var pivot := _player.get_node_or_null("CameraPivot") as Node3D
	if pivot != null:
		return pivot.global_transform
	# the rig faces +Z, so turn it around to look down -Z
	var body: Transform3D = _player.global_transform
	return Transform3D(body.basis.rotated(body.basis.y.normalized(), PI), body.origin + Vector3.UP * EYE_HEIGHT)


func _place_marker() -> void:
	## This function floats our marker over the E target, else the click target, or hides it (nothing to use, or a
	## task marker already points there)
	# Guard case for no marker on this computer
	if marker == null:
		return
	var thing: Interactable = target if target != null else click_target
	var spot: Vector3 = thing.get_marker_position(_player) if thing != null else Interactable.NO_MARKER
	if not spot.is_finite() or WorldMarker.another_near(marker, spot, SAME_SPOT):
		marker.hide_marker()
		return
	marker.point_at(spot)


func _mouse_in_game() -> bool:
	## This function says if the mouse is captured by the game, not free for a menu
	## (a headless game has no mouse at all, like the test bots, so there it always counts as in the game)
	return Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or DisplayServer.get_name() == "headless"


func _let_go() -> void:
	## This function asks the server to let go of what we hold a button on
	var thing = dragging
	dragging = null

	# Guard case for something that was taken out of the scene meanwhile
	if not is_instance_valid(thing) or not thing.is_inside_tree():
		return
	_request_release.rpc_id(1, thing.get_path())


@rpc("any_peer", "call_local", "reliable")
func _request_interact(target_path: NodePath) -> void:
	## This function runs on the server when this player presses E or clicks on something
	# target_path: what they used
	# Guard case for someone using things for a player that isn't theirs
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
	## This function runs on the server when this player lets go of the button on something they hold it on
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
