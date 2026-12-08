class_name EmergencyDoor
extends Challenge
## Emergency door: now and then in flight (when the challenge director says) a wing door bursts open. Two players must push it shut together:
## each presses E at the door to start pushing (E again lets go), and once two are pushing it closes.
## A player with the 405 Benchpress upgrade (Upgrade.BENCHPRESS) shuts it on their own.
## While it is open the wind drains Integrity a little; every time the countdown runs out the plane takes
## a big hit and the countdown starts over, until it is shut.
## The server keeps the countdown and decides who is pushing; every computer shows the result.
## This node sits under the plane with no offset, like the food service.


# Declaring Default/Const variables
const PUSH_SLACK := 0.75 # extra metres a pusher can drift before they stop pushing
const DOORWAY_MARKER := 2.1 # metres above the doorway's floor the marker points (over the frame)

@export var door: PlaneDoor # the plane door that bursts open
@export var integrity: Integrity # the integrity it drains
@export var doorway: Vector3 = Vector3(0.9, 0.0, -1.88) # plane space: the middle of the door frame, where players push from
@export var warning_spot: Vector3 = Vector3(-1.0, 1.1, -1.88) # plane space: where the countdown floats, over the aisle by the door
@export var time_limit: float = 15.0 # seconds to shut it before the big hit
@export var miss_cost: float = 25.0 # integrity lost each time the countdown runs out
@export var drain_per_sec: float = 1.0 # integrity lost every second it is open

# Declaring tracking variables
var active: bool = false # true while the door is burst open, on every computer
var time_left: float = 0.0 # seconds until the next big hit, on every computer
var pushers: Array[int] = [] # peer ids pushing the door, on every computer
var open_for: float = 0.0
var _warning: WorldLabel # the countdown over the door


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	_make_warning()

	# everyone but the server asks if the door is already open
	if not multiplayer.is_server():
		_request_state.rpc_id(1)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	# counting down on every computer (the server's count is the one that matters)
	if active:
		time_left -= delta
	_show_warning()

	# Guard case for clients, or a shut door: the server decides the rest
	if not multiplayer.is_server() or not active:
		return
	_hold_open(delta)


# ---------------- pushing (E at the door) ----------------

func get_distance(player: Node3D) -> float:
	## This function measures to the door frame (not the handle, which swings outside when it bursts open);
	## an open door in reach counts as nearest, so E pushes it instead of picking up a crate loaded beside it
	## (see Interactable)
	# player: the player asking
	var dist = to_global(doorway).distance_to(player.global_position)
	if active and dist <= interact_range:
		return 0.0
	return dist


func get_marker_position(_player: Node3D) -> Vector3:
	## This function floats the marker over the door frame (see Interactable)
	# _player: the player asking
	return to_global(doorway + Vector3.UP * DOORWAY_MARKER)


func get_prompt(player: Node3D) -> String:
	## This function says what pressing E would do at the burst door (see Interactable)
	# player: the player asking
	# Guard case for a shut door, or a seated player
	if not active or player.get("seat") != null:
		return ""

	if pushers.has(player.name.to_int()):
		return "Pushing, need one more (E to let go)"
	if pushers.is_empty():
		if Wallet.has_upgrade(player, Upgrade.BENCHPRESS):
			return "Press E to push the door shut"
		return "Press E to push the door shut (needs 2 players)"
	return "Press E to help push the door shut"


func interact(id: int) -> void:
	## This function starts or stops a player pushing, and shuts the door once two push, or one with the
	## 405 Benchpress (server only)
	# id: the player who pressed E
	# Guard case for a shut door
	if not active:
		return

	var now = pushers.duplicate()
	if now.has(id):
		now.erase(id)
	else:
		now.append(id)

	if is_enough(now):
		fixed.emit(now, open_for)
		shut()
	else:
		_set_pushers.rpc(now)


func is_enough(ids: Array) -> bool:
	## This function says if these pushers can shut the door: two of them, or one with the 405 Benchpress
	# ids: everyone pushing
	if ids.size() >= 2:
		return true
	return ids.any(func(id): return Wallet.has_upgrade(_player(id), Upgrade.BENCHPRESS))


# ---------------- opening and shutting (server) ----------------

func can_start() -> bool:
	## This function says if the door could burst open now (for the director)
	return not active


func start() -> bool:
	## This function bursts the door open (server only, for the director)
	# returns: true if it opened
	if active:
		return false
	burst_open()
	return true


func active_count() -> int:
	## This function says if the door is open, as a count (for the director)
	return 1 if active else 0


func burst_open() -> void:
	## This function bursts the door open for everyone (server only)
	# Guard case for a door already open
	if active:
		return
	open_for = 0.0
	door.set_open(true)
	_open.rpc(time_limit)


func shut() -> void:
	## This function shuts the door for everyone (server only)
	door.set_open(false)
	_close.rpc()


func _hold_open(delta: float) -> void:
	## This function drains integrity while the door is open, lets go of pushers who walked off,
	## and takes the big hit when the countdown runs out (server only)
	# delta: seconds since the last frame
	open_for += delta
	if integrity != null:
		integrity.damage(drain_per_sec * delta)

	# a pusher who left or walked away stops pushing
	var still = pushers.filter(func(id): return _in_reach(id))
	if still.size() != pushers.size():
		_set_pushers.rpc(still)

	# Guard case for time still left
	if time_left > 0.0:
		return
	if integrity != null:
		integrity.damage(miss_cost)
	_open.rpc(time_limit) # the countdown starts over; the door stays open


func _in_reach(id: int) -> bool:
	## This function says if a player is still at the door, as the server sees it
	# id: the player
	var player = _player(id)
	return player != null and get_distance(player) <= interact_range + PUSH_SLACK


@rpc("authority", "call_local", "reliable")
func _open(seconds: float) -> void:
	## This function runs on everyone when the door bursts open, or the countdown starts over
	# seconds: the countdown
	# bursting open sounds; the countdown starting over on a door already open doesn't
	if not active:
		Sfx.play(&"door_burst", global_position)
	active = true
	time_left = seconds


@rpc("authority", "call_local", "reliable")
func _close() -> void:
	## This function runs on everyone when the door is shut
	if active:
		Sfx.play(&"challenge_fixed", global_position)
	active = false
	time_left = 0.0
	pushers = []


@rpc("authority", "call_local", "reliable")
func _set_pushers(ids: Array) -> void:
	## This function runs on everyone when someone starts or stops pushing
	# ids: everyone pushing now
	pushers.assign(ids)


# ---------------- showing it ----------------

func _make_warning() -> void:
	## This function builds the countdown that floats inside by the door, hidden until it bursts
	_warning = WorldLabel.new()
	_warning.kind = WorldLabel.Kind.DANGER # red
	_warning.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_warning.no_depth_test = true # seen through the seats
	_warning.sharp = true # drawn crisp over the pixelated view
	_warning.font_size = 48
	_warning.fixed_size = true # the same size on screen near or far, so it reads from across the cabin
	_warning.pixel_size = 0.0008
	_warning.position = warning_spot
	_warning.visible = false
	add_child(_warning)


func _show_warning() -> void:
	## This function keeps the countdown over the door up to date
	_warning.visible = active
	if active:
		_warning.text = "DOOR OPEN!\n%d" % ceili(maxf(time_left, 0.0))


# ---------------- joining late ----------------

@rpc("any_peer", "call_remote", "reliable")
func _request_state() -> void:
	## This function runs on the server when a computer loads the airport and asks about the door
	_apply_state.rpc_id(multiplayer.get_remote_sender_id(), active, time_left, pushers)


@rpc("authority", "call_remote", "reliable")
func _apply_state(open: bool, seconds: float, ids: Array) -> void:
	## This function runs on a client with the server's view of the door
	# open: whether it is burst open
	# seconds: the countdown
	# ids: who is pushing
	active = open
	time_left = seconds
	pushers.assign(ids)


# ---------------- helpers ----------------

func _player(id: int) -> Node3D:
	## This function finds a player by peer id (players are named by their id)
	# id: the peer
	# Guard case for no current scene (the map loaded by a tool or test, not by the game)
	var scene = get_tree().current_scene
	if scene == null:
		return null
	return scene.get_node_or_null(str(id))
