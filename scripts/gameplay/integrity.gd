extends Node
## Integrity: how much more the plane can take, out of 100. Crash-type challenges (the emergency door, the
## electrical box) call damage() while they go unfixed. At 0 the plane crashes: `crashed` fires on every computer
## and the server tells the game loop (anything in the current scene with finish_flight()) that the flight failed.
## The server keeps the exact number; everyone gets it in whole points and shows it in the bar (the IntegrityHud
## under this node), so a slow drain doesn't flood the network.

signal integrity_changed(value: float, dif: float) # everyone: the new integrity and how much it just moved
signal crashed # everyone: integrity hit 0

# Declaring Default/Const variables
const MAX_INTEGRITY := 100.0 # a plane in one piece
const SlowMotionScript := preload("res://scripts/cinematics/slow_motion.gd") # near-crash slow motion

@export var takeoff: Node # the bar shows from takeoff on

# Declaring tracking variables
var integrity: float = MAX_INTEGRITY # what everyone shows, in whole points (rounded up, so 0 only at a real 0)
var has_crashed: bool = false # true once integrity hit 0 (challenges stop then)
var held: bool = false # server: true once the flight is over, so challenges left going no longer do damage
var _exact: float = MAX_INTEGRITY # server: the real number, drains a little every frame


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# slow motion when the plane nearly goes down (same path on every computer, so its RPCs line up)
	var slow_motion = SlowMotionScript.new()
	slow_motion.name = "SlowMotion"
	add_child(slow_motion)

	# everyone but the server asks for the integrity so far
	if not multiplayer.is_server():
		_request_state.rpc_id(1)


func damage(amount: float) -> void:
	## This function takes integrity away, keeping it at 0 or more, and crashes the plane at 0 (server only)
	# amount: how much to take (a drain passes rate * delta every frame)
	# Guard case for clients, a plane already down, or nothing to take
	if not multiplayer.is_server() or has_crashed or held or amount <= 0.0:
		return

	_exact = maxf(_exact - amount, 0.0)
	var shown = ceilf(_exact)
	if shown != integrity:
		_set_integrity.rpc(shown)

	# Guard case for a plane still flying
	if _exact > 0.0:
		return
	_crash.rpc()
	_tell_game_loop()


func hold() -> void:
	## This function stops all further damage once the flight is over (server only; the game loop calls it)
	held = true


func _tell_game_loop() -> void:
	## This function tells the game loop the flight failed, if there is one next to the airport (server only)
	var scene = get_tree().current_scene
	# Guard case for no current scene (the map loaded by a tool or test)
	if scene == null:
		return
	for node in scene.get_children():
		if node.has_method("finish_flight"):
			node.finish_flight(false)
			return


@rpc("authority", "call_local", "reliable")
func _set_integrity(value: float) -> void:
	## This function runs on everyone when the integrity changes by a whole point
	# value: the new integrity
	var dif = value - integrity
	integrity = value
	integrity_changed.emit(integrity, dif)


@rpc("authority", "call_local", "reliable")
func _crash() -> void:
	## This function runs on everyone when the integrity hits 0
	has_crashed = true
	crashed.emit()


@rpc("any_peer", "call_remote", "reliable")
func _request_state() -> void:
	## This function runs on the server when a computer loads the airport and asks for the integrity
	_apply_state.rpc_id(multiplayer.get_remote_sender_id(), integrity, has_crashed)


@rpc("authority", "call_remote", "reliable")
func _apply_state(value: float, down: bool) -> void:
	## This function runs on a client with the server's integrity (no flash, it didn't just drop)
	# value: the integrity
	# down: whether the plane already crashed
	integrity = value
	has_crashed = down
	integrity_changed.emit(integrity, 0.0)
