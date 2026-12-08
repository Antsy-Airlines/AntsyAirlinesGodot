class_name Turbulence
extends Challenge
## Turbulence: now and then in flight (when the challenge director says) the plane hits rough air. Every screen
## shakes, Integrity drains a little, and every so often the scared passengers lower the rating. A player fixes it
## at the altitude control on the cockpit console: E starts climbing out of it (E again stops) and they stay there
## until the climb is done. Walking away pauses the climb; what was done so far is kept.
## Hitting rough air also throws passengers out of their seats (1 early in the flight, 2 later on). Putting them
## back is the passenger escort's job (see passenger_escort.gd), so fixing it fully is climbing out of it and
## leading everyone back to their row.
## A pilot with Pro Pilot training (Upgrade.PILOT) climbs trained_speed times as fast.
## The server keeps the climb going and decides who is at the control; every computer shakes its own camera.
## This node is the altitude control itself, on the cockpit console.

# Declaring Default/Const variables
const CLIMB_SLACK := 0.75 # extra metres the pilot can drift before the climb pauses
const SHAKE_METRES := 0.06 # how far the camera jolts at most
const SHAKE_SPEED := 18.0 # how fast the jolts come
const LEVER_SIZE := Vector3(0.08, 0.22, 0.08) # the altitude lever (metres)
const BASE_SIZE := Vector3(0.24, 0.05, 0.18) # the plate it sits on
const LEVER_COLOR := Color(0.95, 0.75, 0.15) # yellow, stands out on the console
const BASE_COLOR := Color(0.18, 0.2, 0.24)
const LATE_FROM := 0.5 # director difficulty (0 to 1) from which turbulence throws out knock_late passengers

@export var integrity: Integrity # the integrity it drains
@export var rating: PassengerRating # the passenger rating it lowers
@export var escort: PassengerEscort # the passenger escort: who gets thrown out of their seat
@export var director: ChallengeDirector # the challenge director: how far into the flight we are
@export var knock_early: int = 1 # passengers thrown out early in the flight
@export var knock_late: int = 2 # passengers thrown out later on
@export var climb_time: float = 3.0 # seconds at the control to climb out of it
@export var trained_speed: float = 2.0 # how many times as fast a pilot with Pro Pilot training climbs
@export var drain_per_sec: float = 0.5 # integrity lost every second it lasts
@export var scare_every: float = 10.0 # seconds between rating drops while it lasts
@export var scare_cost: float = 0.25 # rating lost each time

# Declaring tracking variables
var active: bool = false # true while the plane is in rough air, on every computer
var progress: float = 0.0 # seconds of climbing done, on every computer
var pilot_id: int = 0 # who is at the control (0 = nobody), on every computer
var climb_rate: float = 1.0 # seconds of climbing done per second by the current pilot, on every computer
var _scare_in: float = 0.0 # server: seconds until the next rating drop
var _shake_time: float = 0.0 # this computer: drives the jolts
var _shaken: Camera3D = null # this computer: the camera we moved, so it can be put back
var _warning: WorldLabel # text over the control while it lasts


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	interact_range = 1.6
	_make_control()

	# everyone but the server asks if the plane is already in rough air
	if not multiplayer.is_server():
		_request_state.rpc_id(1)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	# climbing on every computer (the server's count is the one that matters)
	if active and pilot_id != 0:
		progress += delta * climb_rate
	_shake(delta)
	_show_warning()

	# Guard case for clients, or calm air: the server decides the rest
	if not multiplayer.is_server() or not active:
		return
	_while_rough(delta)


# ---------------- the altitude control (E on the console) ----------------

func pick_bonus() -> float:
	## This function makes the altitude control win over the pilot seat beside it while the plane is in rough air
	return 1.0 if active else 0.0


func get_prompt(player: Node3D) -> String:
	## This function says what pressing E would do at the altitude control (see Interactable)
	# player: the player asking
	# Guard case for calm air
	if not active:
		return ""

	var id = player.name.to_int()
	if pilot_id == id:
		return "Climbing %d%% (E to stop)" % percent()
	# Guard case for someone else already at it
	if pilot_id != 0:
		return ""
	return "Press E to climb out of the turbulence"


func interact(id: int) -> void:
	## This function starts or stops a player climbing (server only)
	# id: the player who pressed E
	# Guard case for calm air
	if not active:
		return

	if pilot_id == id:
		_set_pilot.rpc(0, progress, 1.0)
	elif pilot_id == 0:
		_set_pilot.rpc(id, progress, rate_for(id))


func rate_for(id: int) -> float:
	## This function says how fast a player climbs: trained_speed with Pro Pilot training, 1 otherwise (server)
	# id: the player
	return trained_speed if Wallet.has_upgrade(_player(id), Upgrade.PILOT) else 1.0


func percent() -> int:
	## This function gives how much of the climb is done, 0 to 100
	return int(clampf(progress / climb_time, 0.0, 1.0) * 100.0)


# ---------------- for the director ----------------

func can_start() -> bool:
	## This function says if the plane could hit rough air now (for the director)
	return not active


func start() -> bool:
	## This function puts the plane in rough air (server only, for the director)
	# returns: true if it started
	if active:
		return false
	_scare_in = scare_every
	_set_active.rpc(true)

	# the jolt throws passengers out of their seats
	if escort != null:
		escort.knock_out(knock_count())
	return true


func knock_count() -> int:
	## This function says how many passengers the next rough air throws out: more later in the flight
	if director != null and director.difficulty(director.time_flying) >= LATE_FROM:
		return knock_late
	return knock_early


func active_count() -> int:
	## This function says if the plane is in rough air, as a count (for the director)
	return 1 if active else 0


# ---------------- while it lasts (server) ----------------

func _while_rough(delta: float) -> void:
	## This function drains integrity, scares the passengers now and then, pauses a pilot who walked off,
	## and ends it when the climb is done (server only)
	# delta: seconds since the last frame
	if integrity != null:
		integrity.damage(drain_per_sec * delta)

	_scare_in -= delta
	if _scare_in <= 0.0:
		_scare_in = scare_every
		if rating != null:
			rating.change(-scare_cost)

	# Guard case for nobody at the control
	if pilot_id == 0:
		return

	# walked off: the climb pauses, keeping what was done
	var pilot = _player(pilot_id)
	if pilot == null or get_distance(pilot) > interact_range + CLIMB_SLACK:
		_set_pilot.rpc(0, progress, 1.0)
		return
	if progress >= climb_time:
		_set_active.rpc(false)


@rpc("authority", "call_local", "reliable")
func _set_active(on: bool) -> void:
	## This function runs on everyone when rough air starts or ends (the climb starts over either way)
	# on: true when it starts
	# the whole plane shakes, so the start isn't positional; the fix sounds at the control
	if on and not active:
		Sfx.play_ui(&"turbulence_start")
	elif active and not on:
		Sfx.play(&"challenge_fixed", global_position)
	active = on
	progress = 0.0
	pilot_id = 0
	climb_rate = 1.0


@rpc("authority", "call_local", "reliable")
func _set_pilot(id: int, done: float, rate: float) -> void:
	## This function runs on everyone when someone starts or stops climbing
	# id: who is at the control now (0 = nobody)
	# done: seconds of climbing done so far, so every computer agrees
	# rate: how fast they climb (see rate_for)
	if id != pilot_id:
		Sfx.play(&"altitude_switch", global_position)
	pilot_id = id
	progress = done
	climb_rate = rate


# ---------------- showing it ----------------

func _shake(delta: float) -> void:
	## This function jolts this computer's camera while the air is rough, and puts it back after
	# delta: seconds since the last frame
	var cam = get_viewport().get_camera_3d()

	# putting back a camera we moved, if it calmed down or the view switched
	if _shaken != null and (not active or _shaken != cam):
		if is_instance_valid(_shaken):
			_shaken.h_offset = 0.0
			_shaken.v_offset = 0.0
		_shaken = null

	# Guard case for calm air, or no camera (the server)
	if not active or cam == null:
		return

	# two sine waves at odd speeds, so the jolts don't look like a loop
	_shake_time += delta * SHAKE_SPEED
	cam.h_offset = sin(_shake_time * 1.3) * cos(_shake_time * 0.7) * SHAKE_METRES
	cam.v_offset = sin(_shake_time * 1.9 + 1.0) * SHAKE_METRES
	_shaken = cam


func _make_control() -> void:
	## This function builds the lever on its plate (assets/props/altitude_switch.glb once it exists), and the
	## warning text, on every computer
	var plate = MeshInstance3D.new()
	var plate_mesh = BoxMesh.new()
	plate_mesh.size = BASE_SIZE
	plate.mesh = plate_mesh
	plate.position.y = BASE_SIZE.y / 2.0
	var plate_mat = StandardMaterial3D.new()
	plate_mat.albedo_color = BASE_COLOR
	plate.material_override = plate_mat
	var visual = PropVisual.wrap("altitude_switch", plate)

	var lever = MeshInstance3D.new()
	var lever_mesh = BoxMesh.new()
	lever_mesh.size = LEVER_SIZE
	lever.mesh = lever_mesh
	lever.position.y = BASE_SIZE.y + LEVER_SIZE.y / 2.0
	var lever_mat = StandardMaterial3D.new()
	lever_mat.albedo_color = LEVER_COLOR
	lever.material_override = lever_mat
	visual.add_child(lever)
	add_child(visual) # after both placeholders are in, so a model hides them both

	# standing over the lever, facing back toward the pilot (-z), so it reads the right way round
	var label = WorldLabel.new()
	label.text = "ALTITUDE"
	label.font_size = 24
	label.pixel_size = 0.003
	label.position = Vector3(0, BASE_SIZE.y + LEVER_SIZE.y + 0.06, 0)
	label.rotation_degrees.y = 180.0
	label.sharp = true # drawn crisp over the pixelated view
	add_child(label)

	_warning = WorldLabel.new()
	_warning.kind = WorldLabel.Kind.WARNING # yellow
	_warning.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_warning.no_depth_test = true # seen from the cabin too
	_warning.sharp = true # drawn crisp over the pixelated view
	_warning.font_size = 40
	_warning.fixed_size = true # the same size on screen near or far, so it reads from across the cabin
	_warning.pixel_size = 0.0008
	_warning.position = Vector3(0, 0.6, 0)
	_warning.visible = false
	add_child(_warning)


func _show_warning() -> void:
	## This function keeps the warning over the control up to date
	_warning.visible = active
	if not active:
		return
	if pilot_id != 0:
		_warning.text = "CLIMBING %d%%" % percent()
	else:
		_warning.text = "TURBULENCE!\nClimb at the cockpit"


# ---------------- joining late ----------------

@rpc("any_peer", "call_remote", "reliable")
func _request_state() -> void:
	## This function runs on the server when a computer loads the airport and asks about the air
	_apply_state.rpc_id(multiplayer.get_remote_sender_id(), active, progress, pilot_id, climb_rate)


@rpc("authority", "call_remote", "reliable")
func _apply_state(on: bool, done: float, id: int, rate: float) -> void:
	## This function runs on a client with the server's view of the air
	# on: whether it is rough
	# done: seconds of climbing done
	# id: who is at the control (0 = nobody)
	# rate: how fast they climb
	active = on
	progress = done
	pilot_id = id
	climb_rate = rate


# ---------------- helpers ----------------

func _player(id: int) -> Node3D:
	## This function finds a player by peer id (players are named by their id)
	# id: the peer
	# Guard case for no current scene (the map loaded by a tool or test, not by the game)
	var scene = get_tree().current_scene
	if scene == null:
		return null
	return scene.get_node_or_null(str(id))
