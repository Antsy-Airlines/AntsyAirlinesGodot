extends Interactable
## Electrical box: a fuse box on the wall at the back of the cabin. Now and then in flight it fails: its light
## turns red, it sparks a warning, and Integrity drains until it is fixed. A player brings the toolkit, presses E
## at the box to start repairing (E again stops) and stays there until the repair finishes. Walking away or
## letting go of the toolkit pauses the repair; what was done so far is kept.
## The server picks when it fails, keeps the repair going and decides who repairs; every computer shows the result.
## The box's front faces its +z.

signal fixed(ids: Array, seconds: float) # server: these players fixed the box after it was broken this long

# Declaring Default/Const variables
const REPAIR_SLACK := 0.75 # extra metres a repairer can drift before the repair pauses
const BOX_SIZE := Vector3(0.5, 0.6, 0.18) # width, height, depth (metres)
const BOX_COLOR := Color(0.45, 0.47, 0.5) # grey metal
const OK_LIGHT := Color(0.2, 1.0, 0.35) # green while working
const BROKEN_LIGHT := Color(1.0, 0.15, 0.1) # red while broken
const WARNING_COLOR := Color(1.0, 0.75, 0.2) # the warning text

@export var toolkit: Toolkit # what it needs to be repaired
@export var takeoff: Node # it only fails while the plane is flying
@export var integrity: Node # the integrity it drains
@export var repair_time: float = 5.0 # seconds of repairing to fix it
@export var drain_per_sec: float = 1.5 # integrity lost every second it is broken
@export var first_delay: float = 45.0 # seconds of flying before it can first fail
@export var gap_start: float = 80.0 # seconds between failures at the start of the flight
@export var gap_end: float = 40.0 # seconds between failures once the flight has gone on a while
@export var ramp_time: float = 480.0 # seconds of flying until it fails every gap_end

# Declaring tracking variables
var broken: bool = false # true while it needs repairing, on every computer
var progress: float = 0.0 # seconds of repair done, on every computer
var repairer_id: int = 0 # who is repairing it (0 = nobody), on every computer
var time_flying: float = 0.0 # server: seconds the plane has been flying
var broken_for: float = 0.0 # server: seconds the box has been broken this time
var _next_in: float = 0.0 # server: seconds until the next failure
var _light_mat: StandardMaterial3D # the light on the front, green or red
var _warning: Label3D # text over the box while it is broken


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	interact_range = 1.6
	_next_in = first_delay
	_make_box()

	# everyone but the server asks if the box is already broken
	if not multiplayer.is_server():
		_request_state.rpc_id(1)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	# repairing on every computer (the server's count is the one that matters)
	if broken and repairer_id != 0:
		progress += delta
	_show_box()

	# Guard case for clients: the server decides the rest
	if not multiplayer.is_server():
		return
	if broken:
		_while_broken(delta)
	else:
		_spawn(delta)


# ---------------- repairing (E at the box) ----------------

func get_prompt(player: Node3D) -> String:
	## This function says what pressing E would do at the broken box (see Interactable)
	# player: the player asking
	# Guard case for a working box, or a seated player
	if not broken or player.get("seat") != null:
		return ""

	var id = player.name.to_int()
	if repairer_id == id:
		return "Repairing %d%% (E to stop)" % percent()
	# Guard case for someone else already repairing it
	if repairer_id != 0:
		return ""
	if toolkit != null and toolkit.holds(id):
		return "Press E to repair the electrical box"
	return "Needs the toolkit (at the front of the cabin)"


func interact(id: int) -> void:
	## This function starts or stops a player repairing (server only)
	# id: the player who pressed E
	# Guard case for a working box
	if not broken:
		return

	if repairer_id == id:
		_set_repairer.rpc(0, progress)
	elif repairer_id == 0 and toolkit != null and toolkit.holds(id):
		_set_repairer.rpc(id, progress)


func percent() -> int:
	## This function gives how much of the repair is done, 0 to 100
	return int(clampf(progress / repair_time, 0.0, 1.0) * 100.0)


# ---------------- failing and fixing (server) ----------------

func gap_at(flying: float) -> float:
	## This function gives the wait between failures after flying a while (shorter as the flight goes on)
	# flying: seconds the plane has been flying
	return lerpf(gap_start, gap_end, clampf(flying / ramp_time, 0.0, 1.0))


func fail() -> void:
	## This function breaks the box for everyone (server only)
	# Guard case for a box already broken
	if broken:
		return
	broken_for = 0.0
	_set_broken.rpc(true)


func _spawn(delta: float) -> void:
	## This function breaks the box every so often while the plane is flying (server only)
	# delta: seconds since the last frame
	# Guard case for the plane not flying (or already down)
	if takeoff == null or takeoff.phase != takeoff.Phase.FLYING or _crashed():
		return

	time_flying += delta
	_next_in -= delta
	if _next_in > 0.0:
		return
	_next_in = gap_at(time_flying)
	fail()


func _while_broken(delta: float) -> void:
	## This function drains integrity, pauses a repairer who walked off, and fixes the box when done (server only)
	# delta: seconds since the last frame
	broken_for += delta
	if integrity != null:
		integrity.damage(drain_per_sec * delta)

	# Guard case for nobody repairing
	if repairer_id == 0:
		return

	# walked off or put the toolkit down: the repair pauses, keeping what was done
	if not _can_keep_repairing(repairer_id):
		_set_repairer.rpc(0, progress)
		return
	if progress >= repair_time:
		fixed.emit([repairer_id], broken_for)
		_set_broken.rpc(false)


func _can_keep_repairing(id: int) -> bool:
	## This function says if a repairer is still at the box with the toolkit, as the server sees it
	# id: the player
	var player = _player(id)
	if player == null or toolkit == null or not toolkit.holds(id):
		return false
	return get_distance(player) <= interact_range + REPAIR_SLACK


func _crashed() -> bool:
	## This function says if the plane already went down
	return integrity != null and integrity.has_crashed


@rpc("authority", "call_local", "reliable")
func _set_broken(on: bool) -> void:
	## This function runs on everyone when the box fails or is fixed (the repair starts over either way)
	# on: true when it fails
	broken = on
	progress = 0.0
	repairer_id = 0


@rpc("authority", "call_local", "reliable")
func _set_repairer(id: int, done: float) -> void:
	## This function runs on everyone when someone starts or stops repairing
	# id: who repairs now (0 = nobody)
	# done: seconds of repair done so far, so every computer agrees
	repairer_id = id
	progress = done


# ---------------- showing it ----------------

func _make_box() -> void:
	## This function builds the grey box with its light, and the warning text, on every computer
	var box = MeshInstance3D.new()
	var box_mesh = BoxMesh.new()
	box_mesh.size = BOX_SIZE
	box.mesh = box_mesh
	box.position.z = -BOX_SIZE.z / 2.0 # the front sits at the origin, the box goes back into the wall
	var box_mat = StandardMaterial3D.new()
	box_mat.albedo_color = BOX_COLOR
	box.material_override = box_mat
	add_child(box)

	# the light on the front: glows green, or red when broken
	var light = MeshInstance3D.new()
	var bulb = SphereMesh.new()
	bulb.radius = 0.05
	bulb.height = 0.1
	light.mesh = bulb
	light.position = Vector3(0, BOX_SIZE.y / 2.0 - 0.1, 0.02)
	_light_mat = StandardMaterial3D.new()
	_light_mat.emission_enabled = true
	_light_mat.emission_energy_multiplier = 2.0
	light.material_override = _light_mat
	add_child(light)

	_warning = Label3D.new()
	_warning.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_warning.no_depth_test = true # seen through the seats
	_warning.modulate = WARNING_COLOR
	_warning.outline_size = 12
	_warning.font_size = 40
	_warning.pixel_size = 0.004
	_warning.position = Vector3(0, BOX_SIZE.y / 2.0 + 0.35, 0.2)
	_warning.visible = false
	add_child(_warning)
	_show_box()


func _show_box() -> void:
	## This function keeps the light and the warning up to date
	var color = BROKEN_LIGHT if broken else OK_LIGHT
	_light_mat.albedo_color = color
	_light_mat.emission = color
	_warning.visible = broken
	if not broken:
		return
	if repairer_id != 0:
		_warning.text = "REPAIRING %d%%" % percent()
	else:
		_warning.text = "ELECTRICAL FAILURE!\nBring the toolkit"


# ---------------- joining late ----------------

@rpc("any_peer", "call_remote", "reliable")
func _request_state() -> void:
	## This function runs on the server when a computer loads the airport and asks about the box
	_apply_state.rpc_id(multiplayer.get_remote_sender_id(), broken, progress, repairer_id)


@rpc("authority", "call_remote", "reliable")
func _apply_state(on: bool, done: float, id: int) -> void:
	## This function runs on a client with the server's view of the box
	# on: whether it is broken
	# done: seconds of repair done
	# id: who is repairing (0 = nobody)
	broken = on
	progress = done
	repairer_id = id


# ---------------- helpers ----------------

func _player(id: int) -> Node3D:
	## This function finds a player by peer id (players are named by their id)
	# id: the peer
	# Guard case for no current scene (the map loaded by a tool or test, not by the game)
	var scene = get_tree().current_scene
	if scene == null:
		return null
	return scene.get_node_or_null(str(id))
