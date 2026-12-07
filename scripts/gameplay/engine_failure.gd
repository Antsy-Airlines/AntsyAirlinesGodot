extends Interactable
## Mechanical failure: now and then in flight (when the challenge director says) the right engine fails. Its
## propeller winds down, black smoke pours off it, and Integrity drains until it is restarted. A player restarts
## it at the engine panel on the cabin wall by the right wing door: hold left click to crank the starter until the
## engine catches. Letting go or walking away pauses the crank; what was done so far is kept.
## The server keeps the crank going and decides who cranks; every computer shows the result.
## This node is the engine panel itself, on the wall; its front faces its +z.

signal fixed(ids: Array, seconds: float) # server: these players restarted the engine after it was out this long

# Declaring Default/Const variables
const CRANK_SLACK := 0.75 # extra metres the cranker can drift before the crank pauses
const PANEL_SIZE := Vector3(0.45, 0.5, 0.12) # width, height, depth (metres)
const PANEL_COLOR := Color(0.32, 0.34, 0.38)
const HANDLE_COLOR := Color(0.95, 0.55, 0.12)
const WARNING_COLOR := Color(1.0, 0.45, 0.2)

@export var propellers: Propellers # the propellers: the failed one winds down
@export var integrity: Node # the integrity it drains
@export var failed_blade: int = 1 # which propeller fails (index into the propellers' blades; 1 = right)
@export var crank_time: float = 6.0 # seconds of cranking to restart it
@export var drain_per_sec: float = 1.2 # integrity lost every second it is out

# Declaring tracking variables
var active: bool = false # true while the engine is out, on every computer
var progress: float = 0.0 # seconds of cranking done, on every computer
var cranker_id: int = 0 # who is cranking (0 = nobody), on every computer
var out_for: float = 0.0 # server: seconds the engine has been out this time
var _handle: Node3D # the crank handle, turns while cranking
var _smoke: CPUParticles3D # smoke pouring off the engine (null on the server)
var _warning: Label3D # text over the panel while it is out


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	use_action = &"drag"
	interact_range = 1.8
	_build()

	# everyone but the server asks if the engine is already out
	if not multiplayer.is_server():
		_request_state.rpc_id(1)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	if active and cranker_id != 0:
		progress += delta
		_handle.rotate_object_local(Vector3.BACK, delta * 8.0)
	_show()

	# Guard case for clients, or a running engine: the server decides the rest
	if not multiplayer.is_server() or not active:
		return
	_while_out(delta)


# ---------------- cranking (hold left click at the panel) ----------------

func pick_bonus() -> float:
	## This function makes the panel win over the seats beside it while the engine is out
	return 1.0 if active else 0.0


func get_prompt(player: Node3D) -> String:
	## This function says what holding left click would do at the panel (see Interactable)
	# Guard case for a running engine, or a seated player
	if not active or player.get("seat") != null:
		return ""
	var id = player.name.to_int()
	if cranker_id == id:
		return "Cranking %d%% (keep holding)" % percent()
	if cranker_id != 0:
		return ""
	return "Hold left click to crank the engine back to life"


func interact(id: int) -> void:
	## This function starts a player cranking (server only)
	# id: the player who pressed
	if active and cranker_id == 0:
		_set_cranker.rpc(id, progress)


func release(id: int) -> void:
	## This function stops a player cranking when they let go (server only)
	# id: the player who let go
	if cranker_id == id:
		_set_cranker.rpc(0, progress)


func percent() -> int:
	## This function gives how much of the restart is done, 0 to 100
	return int(clampf(progress / crank_time, 0.0, 1.0) * 100.0)


# ---------------- for the director ----------------

func can_start() -> bool:
	## This function says if the engine could fail now (for the director)
	return not active and propellers != null and propellers.is_spinning


func start() -> bool:
	## This function fails the engine (server only, for the director)
	# returns: true if it failed
	if not can_start():
		return false
	out_for = 0.0
	_set_active.rpc(true)
	return true


func active_count() -> int:
	## This function says if the engine is out, as a count (for the director)
	return 1 if active else 0


# ---------------- while it is out (server) ----------------

func _while_out(delta: float) -> void:
	## This function drains integrity, pauses a cranker who walked off, and restarts the engine when the crank is done
	# delta: seconds since the last frame
	out_for += delta
	if integrity != null:
		integrity.damage(drain_per_sec * delta)

	# Guard case for nobody cranking
	if cranker_id == 0:
		return
	var cranker = _player(cranker_id)
	if cranker == null or get_distance(cranker) > interact_range + CRANK_SLACK:
		_set_cranker.rpc(0, progress)
		return
	if progress >= crank_time:
		fixed.emit([cranker_id], out_for)
		_set_active.rpc(false)


@rpc("authority", "call_local", "reliable")
func _set_active(on: bool) -> void:
	## This function runs on everyone when the engine fails or is restarted
	# on: true when it fails
	active = on
	progress = 0.0
	cranker_id = 0
	if propellers != null:
		propellers.stalled_blade = failed_blade if on else -1


@rpc("authority", "call_local", "reliable")
func _set_cranker(id: int, done: float) -> void:
	## This function runs on everyone when someone starts or stops cranking
	# id: who cranks now (0 = nobody)
	# done: seconds of cranking done so far, so every computer agrees
	cranker_id = id
	progress = done


# ---------------- showing it ----------------

func _build() -> void:
	## This function builds the panel with its crank handle, the smoke on the engine, and the warning
	var panel = MeshInstance3D.new()
	var panel_mesh = BoxMesh.new()
	panel_mesh.size = PANEL_SIZE
	panel.mesh = panel_mesh
	var panel_mat = StandardMaterial3D.new()
	panel_mat.albedo_color = PANEL_COLOR
	panel.material_override = panel_mat
	add_child(panel)

	_handle = Node3D.new()
	_handle.position = Vector3(0, -0.05, PANEL_SIZE.z / 2.0 + 0.03)
	add_child(_handle)
	var arm = MeshInstance3D.new()
	var arm_mesh = BoxMesh.new()
	arm_mesh.size = Vector3(0.04, 0.18, 0.04)
	arm.mesh = arm_mesh
	arm.position.y = 0.07
	var handle_mat = StandardMaterial3D.new()
	handle_mat.albedo_color = HANDLE_COLOR
	arm.material_override = handle_mat
	_handle.add_child(arm)

	var label = Label3D.new()
	label.text = "ENGINE START"
	label.font_size = 22
	label.pixel_size = 0.003
	label.position = Vector3(0, PANEL_SIZE.y / 2.0 + 0.06, PANEL_SIZE.z / 2.0)
	add_child(label)

	_warning = Label3D.new()
	_warning.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_warning.no_depth_test = true
	_warning.modulate = WARNING_COLOR
	_warning.outline_size = 12
	_warning.font_size = 40
	_warning.fixed_size = true
	_warning.pixel_size = 0.0008
	_warning.position = Vector3(0, 0.7, 0.3)
	_warning.visible = false
	add_child(_warning)

	# the smoke pours off the failed engine itself (nothing to see on the server)
	if HighLevelNetworkHandler.is_server_launch() or propellers == null or failed_blade >= propellers.blades.size():
		return
	_smoke = CPUParticles3D.new()
	_smoke.emitting = false
	_smoke.amount = 60
	_smoke.lifetime = 2.5
	_smoke.local_coords = false
	_smoke.direction = Vector3(0, 0.4, -1)
	_smoke.spread = 25.0
	_smoke.initial_velocity_min = 4.0
	_smoke.initial_velocity_max = 8.0
	_smoke.gravity = Vector3(0, 0.6, 0)
	_smoke.scale_amount_min = 0.8
	_smoke.scale_amount_max = 1.8
	var puff = SphereMesh.new()
	puff.radius = 0.6
	puff.height = 1.2
	var smoke_mat = StandardMaterial3D.new()
	smoke_mat.albedo_color = Color(0.1, 0.1, 0.1, 0.55)
	smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smoke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	puff.material = smoke_mat
	_smoke.mesh = puff
	propellers.blades[failed_blade].add_child(_smoke)
	_smoke.top_level = true


func _show() -> void:
	## This function keeps the smoke and the warning up to date
	if _smoke != null:
		_smoke.emitting = active
		if active:
			_smoke.global_position = propellers.blades[failed_blade].global_position
	_warning.visible = active
	if not active:
		return
	if cranker_id != 0:
		_warning.text = "CRANKING %d%%" % percent()
	else:
		_warning.text = "ENGINE FAILURE!\nCrank it here"


# ---------------- joining late ----------------

@rpc("any_peer", "call_remote", "reliable")
func _request_state() -> void:
	## This function runs on the server when a computer loads the airport and asks about the engine
	_apply_state.rpc_id(multiplayer.get_remote_sender_id(), active, progress, cranker_id)


@rpc("authority", "call_remote", "reliable")
func _apply_state(on: bool, done: float, id: int) -> void:
	## This function runs on a client with the server's view of the engine
	active = on
	progress = done
	cranker_id = id
	if propellers != null:
		propellers.stalled_blade = failed_blade if on else -1


# ---------------- helpers ----------------

func _player(id: int) -> Node3D:
	## This function finds a player by peer id (players are named by their id)
	var scene = get_tree().current_scene
	if scene == null:
		return null
	return scene.get_node_or_null(str(id))
