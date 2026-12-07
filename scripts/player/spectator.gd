class_name Spectator
extends Camera3D
## Spectator: once our player is dead (Life), this camera watches the living players from just behind and above
## them. A left click moves on to the next living player; if the one we watch dies or leaves, it moves on by itself.
## Coming back to life (a new round) hands the view back to the player's own camera.
## Local only: it sits under our own player and is removed from everyone else's (and the server's).

signal target_changed(target_name: String) # this computer: who we watch now (their username, "" for nobody)

# Declaring Default/Const variables
const LOOK_HEIGHT := 1.5 # metres above the watched player's feet that the camera looks at (about their head)

@export var offset: Vector3 = Vector3(0.0, 2.2, -2.6) # metres behind (-z, the rig faces +z) and above the watched player
@export var follow_speed: float = 10.0 # how quickly the camera catches up with the watched player (1/s)

# Getting References for everyone in the scene
@onready var _player: CharacterBody3D = get_parent() # our own player

# Declaring tracking variables
var spectating: bool = false # true while we are dead and watching others
var target: Node3D = null # the living player we watch (null for nobody)


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# only our own player spectates; the server has no screen
	if HighLevelNetworkHandler.is_server_launch() or not is_multiplayer_authority():
		queue_free()
		return

	top_level = true # moves on its own, not with our hidden body
	set_process(false)
	var life := Life.of(_player)
	if life != null:
		life.dead_changed.connect(_on_dead_changed)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	# the one we watch died or left: moving on to the next
	if not _watchable(target):
		next_target()
	# Guard case for nobody left to watch: the camera stays where it is
	if target == null:
		return

	var goal := _view_of(target)
	global_transform = global_transform.interpolate_with(goal, clampf(follow_speed * delta, 0.0, 1.0))


func _unhandled_input(event: InputEvent) -> void:
	# Guard case for being alive
	if not spectating:
		return

	# a left click moves on to the next living player
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		get_viewport().set_input_as_handled()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		next_target()


func start() -> void:
	## This function starts watching the living, from where our own camera is now
	# Guard case for watching already
	if spectating:
		return
	spectating = true
	var own := get_viewport().get_camera_3d()
	if own != null and own != self:
		global_transform = own.global_transform
	make_current()
	set_process(true)
	next_target()
	if target != null:
		global_transform = _view_of(target)


func stop() -> void:
	## This function stops watching and gives the view back to our own camera
	# Guard case for not watching
	if not spectating:
		return
	spectating = false
	set_process(false)
	_set_target(null)
	var pivot := _player.get_node_or_null("CameraPivot")
	if pivot != null and pivot.has_method("use_own_view"):
		pivot.use_own_view()


func living() -> Array[Node3D]:
	## This function gives the players we could watch, in a steady order (by peer id): alive and not ourselves
	var found: Array[Node3D] = []
	var scene := get_tree().current_scene
	# Guard case for no scene to look in
	if scene == null:
		return found
	for node in scene.get_children():
		if _watchable(node):
			found.append(node)
	found.sort_custom(func(a, b): return a.name.to_int() < b.name.to_int())
	return found


func next_target() -> void:
	## This function moves on to the next living player after the one we watch (wraps around; nobody if none)
	var players := living()
	# Guard case for nobody alive to watch
	if players.is_empty():
		_set_target(null)
		return

	var at := players.find(target) if is_instance_valid(target) else -1
	_set_target(players[(at + 1) % players.size()])


func target_name() -> String:
	## This function gives the username of who we watch ("" for nobody)
	if not is_instance_valid(target):
		return ""
	var user = target.get("username")
	return user if user is String and user != "" else str(target.name)


func _watchable(node) -> bool:
	## This function says if a node is a living player other than us, still in the game
	# node: the node to check (untyped: it may be a player that was freed)
	return is_instance_valid(node) and node.is_inside_tree() and not node.is_queued_for_deletion() \
			and node != _player and Life.of(node) != null and not Life.is_dead(node)


func _set_target(next: Node3D) -> void:
	## This function changes who we watch and tells the HUD
	# next: the living player to watch (null for nobody)
	target = next
	target_changed.emit(target_name())


func _view_of(watched: Node3D) -> Transform3D:
	## This function gives where the camera goes to watch a player: behind and above them, looking at their head
	# watched: the player
	var flat := Basis(Vector3.UP, watched.global_basis.get_euler().y) # their facing, without any tilt or scale
	var from := watched.global_position + flat * offset
	var look_at_point := watched.global_position + Vector3.UP * LOOK_HEIGHT
	return Transform3D(Basis(), from).looking_at(look_at_point, Vector3.UP)


func _on_dead_changed(dead: bool) -> void:
	## This function starts spectating when our player dies, and stops when they come back to life
	# dead: true when we just died
	if dead:
		start()
	else:
		stop()
