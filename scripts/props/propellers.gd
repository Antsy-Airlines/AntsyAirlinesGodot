class_name Propellers
extends Node3D
## The plane's propellers: they spin up to speed when started and wind down when stopped.
## Each blade turns about its own axis (local, so it keeps working while the plane moves).
## The server decides on or off; every computer plays the spin itself, so only one bool goes over the network
## (blade angles are not synced, nobody can tell).
## Sound: starting plays the start sound, then the engine loop once it ends; stopping plays the stop sound.
## A late joiner hears the loop straight away if the engines are already running.
## Each blade also gets a flat cylinder Area3D around its disc (sized from the blade's mesh): touching it while the
## blades turn kills a player (Life asks touches()).

# Declaring Default/Const variables
const GROUP := &"propellers" # every Propellers joins this group, so players can check if they touch one

@export var blades: Array[Node3D] = [] # the propeller meshes, each with its origin on its hub
@export var spin_axis: Vector3 = Vector3.BACK # turning axis in each blade's own space
@export var max_speed: float = 6.0 # revolutions per second at full speed
@export var spin_up_time: float = 2.0 # seconds from stopped to full speed (and back)
@export var audio_players: Array[SoundCuePlayer] = [] # one per engine, where the sounds come from (empty = silent)
@export var start_sound: AudioStream # played when the engines start
@export var loop_sound: AudioStream # played on repeat once the start sound ends (import it with loop on)
@export var stop_sound: AudioStream # played when the engines stop
@export var start_sound_offset: float = 0.0 # seconds; > 0 waits before playing, < 0 skips that far into the sound
@export var stop_sound_offset: float = 0.0 # seconds; > 0 waits before playing, < 0 skips that far into the sound
@export var hazard_margin: float = 0.3 # metres added around each blade's disc that still count as touching it
@export var hazard_depth: float = 0.6 # metres: thickness of the deadly disc along the spin axis

# Declaring tracking variables
var is_spinning: bool = false # what the server last said
var speed: float = 0.0 # revolutions per second right now
var _angle: float = 0.0 # radians the blades have turned from rest
var _rest: Array[Quaternion] = [] # each blade's rotation at rest
var _hazards: Array[Area3D] = [] # one deadly disc per blade, kept on its hub


# Called when the node enters the scene tree.
func _enter_tree() -> void:
	add_to_group(GROUP)


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# remembering the rest pose; rotations go through quaternions so mesh scale is never touched
	for blade in blades:
		_rest.append(blade.quaternion)
		_hazards.append(_make_hazard(blade))
	_place_hazards()

	# the loop takes over from the start sound when it ends
	for player in audio_players:
		player.finished.connect(_on_sound_finished.bind(player))

	# a computer that joins late asks whether the propellers are running
	if not multiplayer.is_server():
		_request_state.rpc_id(1)


# Called every physics frame. 'delta' is the elapsed time since the previous frame.
func _physics_process(delta: float) -> void:
	# the deadly discs follow their hubs (the plane jumps onto the runway at the takeoff)
	_place_hazards()

	# winding the speed towards full or stopped
	var goal = max_speed if is_spinning else 0.0
	speed = move_toward(speed, goal, max_speed / spin_up_time * delta)

	# Guard case for propellers standing still
	if speed == 0.0:
		return

	_angle = fmod(_angle + TAU * speed * delta, TAU)
	var turn = Quaternion(spin_axis.normalized(), _angle)
	for i in blades.size():
		blades[i].quaternion = _rest[i] * turn


func is_dangerous() -> bool:
	## This function says if the blades turn (starting, running or winding down), so touching them kills
	return is_spinning or speed > 0.0


func touches(body: PhysicsBody3D) -> bool:
	## This function says if a body touches one of the turning blades' discs
	# body: the body to check, like a player
	# Guard case for blades standing still
	if not is_dangerous():
		return false
	for hazard in _hazards:
		if hazard.overlaps_body(body):
			return true
	return false


func hazards() -> Array[Area3D]:
	## This function gives the deadly discs, one per blade (for tests)
	return _hazards


func _make_hazard(blade: Node3D) -> Area3D:
	## This function builds the deadly disc around one blade: a flat cylinder as wide as the blade's mesh
	# blade: the propeller mesh, with its origin on its hub
	var axis := spin_axis.normalized()
	var radius := 0.0 # metres from the hub to the furthest blade tip
	for mesh in [blade] + blade.find_children("*", "MeshInstance3D", true, false):
		if not mesh is MeshInstance3D:
			continue
		var box: AABB = blade.global_transform.affine_inverse() * mesh.global_transform * mesh.get_aabb()
		for i in 8:
			var corner := box.get_endpoint(i)
			var flat := corner - axis * corner.dot(axis) # in the disc's plane
			radius = maxf(radius, (blade.global_basis * flat).length())

	var hazard := Area3D.new()
	hazard.name = "Hazard" + blade.name
	hazard.monitorable = false
	var shape := CollisionShape3D.new()
	var disc := CylinderShape3D.new()
	disc.radius = radius + hazard_margin
	disc.height = hazard_depth
	shape.shape = disc
	hazard.add_child(shape)
	add_child(hazard)
	return hazard


func _place_hazards() -> void:
	## This function puts each deadly disc on its blade's hub, its round side facing along the spin axis
	for i in _hazards.size():
		var blade := blades[i]
		var hub := blade.global_transform
		var axis := (hub.basis * spin_axis).normalized() # the spin axis in the world
		var side := axis.cross(Vector3.UP)
		if side.length_squared() < 0.01:
			side = axis.cross(Vector3.RIGHT)
		side = side.normalized()
		# a cylinder's height runs along its y, so y goes along the spin axis
		_hazards[i].global_transform = Transform3D(Basis(side, axis, side.cross(axis)), hub.origin)


func set_spinning(on: bool) -> void:
	## This function starts or stops the propellers for everyone (server only)
	# on: true to start, false to stop
	# Guard case for clients, who must ask the server instead
	if not multiplayer.is_server():
		return
	# Guard case for the propellers already doing that
	if on == is_spinning:
		return
	_set_spinning.rpc(on)


@rpc("authority", "call_local", "reliable")
func _set_spinning(on: bool) -> void:
	## This function runs on everyone when the propellers are started or stopped; _physics_process winds them
	# on: true to start, false to stop
	is_spinning = on
	for player in audio_players:
		player.play_cue(start_sound if on else stop_sound, start_sound_offset if on else stop_sound_offset)


@rpc("any_peer", "call_remote", "reliable")
func _request_state() -> void:
	## This function runs on the server when a computer loads the plane and asks if the propellers run
	_apply_state.rpc_id(multiplayer.get_remote_sender_id(), is_spinning)


@rpc("authority", "call_remote", "reliable")
func _apply_state(on: bool) -> void:
	## This function runs on a client with the server's view of the propellers, and jumps to that speed (no wind-up)
	# on: whether the propellers are running
	is_spinning = on
	speed = max_speed if on else 0.0

	# running engines are heard from the moment you join (no start sound); stopped ones are silent
	for player in audio_players:
		if on:
			player.play_cue(loop_sound)
		else:
			player.cancel()


func _on_sound_finished(player: SoundCuePlayer) -> void:
	## This function moves an engine from its start sound to the loop once the start sound ends
	# player: the engine's sound player that finished
	# Guard case for the stop sound ending, or engines stopped meanwhile
	if not is_spinning or player.stream != start_sound:
		return
	player.play_cue(loop_sound)
