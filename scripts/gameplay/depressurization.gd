extends Interactable
## Depressurization: now and then in flight (when the challenge director says) a cabin window blows out. The air
## rushes out through the hole: everyone standing is dragged toward it (harder the closer they are), loose bags slide
## to it, a couple more bags are ripped out of the bins, the oxygen masks drop, Integrity drains and the passengers
## panic. A player patches it by holding left click at the hole; letting go or walking away pauses the patch, what
## was done so far is kept.
## The server picks the window, keeps the patch going and decides who patches; every computer shows the masks and
## the rushing air, and drags its own player.
## This node is the breach itself: it moves to the window that blew, and its front (+z) faces the aisle.

signal fixed(ids: Array, seconds: float) # server: these players patched the hole after it was open this long

# Declaring Default/Const variables
const PATCH_SLACK := 0.75 # extra metres the patcher can drift before the patch pauses
const WINDOWS := [ # where a window can blow (plane space): left wall x 0.95, right wall x -3.58, between the doors
	Vector3(0.95, 0.35, 4.5), Vector3(0.95, 0.35, 1.8), Vector3(0.95, 0.35, -6.0), Vector3(0.95, 0.35, -8.6),
	Vector3(-3.58, 0.35, 4.5), Vector3(-3.58, 0.35, 1.8), Vector3(-3.58, 0.35, -6.0), Vector3(-3.58, 0.35, -8.6),
]
const ROWS := [5.814, 3.155, 0.495, -4.617, -7.276, -9.935] # the seat rows (plane z), for where the masks drop
const SEAT_X := [0.347, -2.983] # the seats on each side (plane x)
const HOLE_SIZE := Vector2(0.32, 0.4) # the blown window (width, height)
const PATCH_COLOR := Color(0.75, 0.75, 0.7) # the patch plate as it goes on
const MASK_COLOR := Color(0.98, 0.85, 0.15) # oxygen mask yellow
const WARNING_COLOR := Color(1.0, 0.4, 0.35)
const FALLOFF := 6.0 # metres from the hole the pull fades over

@export var integrity: Node # the integrity it drains
@export var rating: Node # the passenger rating: panicking passengers lower it
@export var luggage: Node # the loose luggage: bags are ripped out and dragged to the hole
@export var patch_time: float = 5.0 # seconds of holding at the hole to patch it
@export var drain_per_sec: float = 1.0 # integrity lost every second it is open
@export var pull_near: float = 2.6 # m/s a standing player is dragged right by the hole
@export var pull_far: float = 0.7 # m/s a standing player is dragged FALLOFF metres away (and further)
@export var bag_pull: float = 3.0 # m/s² loose bags are dragged toward the hole
@export var bags_ripped: int = 2 # bags ripped out of the bins when it blows
@export var panic_every: float = 6.0 # seconds between rating drops while it is open
@export var panic_cost: float = 0.3 # rating lost each time

# Declaring tracking variables
var active: bool = false # true while a window is blown out, on every computer
var window: int = 0 # which window blew (index into WINDOWS), on every computer
var progress: float = 0.0 # seconds of patching done, on every computer
var patcher_id: int = 0 # who is patching (0 = nobody), on every computer
var open_for: float = 0.0 # server: seconds the hole has been open this time
var _panic_in: float = 0.0 # server: seconds until the next rating drop
var _hole: MeshInstance3D # the dark hole in the wall
var _patch: MeshInstance3D # the plate that grows over it while patching
var _masks: Array[Node3D] = [] # the oxygen masks over every seat (hidden until it blows)
var _wind: CPUParticles3D # air streaking toward the hole (null on the server)
var _warning: Label3D # text over the hole while it is open
var _mask_time: float = 0.0 # this computer: makes the masks swing


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	use_action = &"drag"
	interact_range = 1.9
	_build()
	_place(0)

	# everyone but the server asks if a window is already blown
	if not multiplayer.is_server():
		_request_state.rpc_id(1)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	if active and patcher_id != 0:
		progress += delta
	_show(delta)

	# Guard case for clients, or a sealed cabin: the server decides the rest
	if not multiplayer.is_server() or not active:
		return
	_while_open(delta)


# Called every physics frame.
func _physics_process(_delta: float) -> void:
	_drag_local_player()


# ---------------- patching (hold left click at the hole) ----------------

func pick_bonus() -> float:
	## This function makes the hole win over the seats beside it while it is open
	return 1.0 if active else 0.0


func get_prompt(player: Node3D) -> String:
	## This function says what holding left click would do at the hole (see Interactable)
	# Guard case for a sealed cabin, or a seated player
	if not active or player.get("seat") != null:
		return ""
	var id = player.name.to_int()
	if patcher_id == id:
		return "Patching %d%% (keep holding)" % percent()
	if patcher_id != 0:
		return ""
	return "Hold left click to patch the blown window"


func interact(id: int) -> void:
	## This function starts a player patching (server only)
	# id: the player who pressed
	if active and patcher_id == 0:
		_set_patcher.rpc(id, progress)


func release(id: int) -> void:
	## This function stops a player patching when they let go (server only)
	# id: the player who let go
	if patcher_id == id:
		_set_patcher.rpc(0, progress)


func get_distance(player: Node3D) -> float:
	## This function says how far a player is from the hole across the floor (it is up on the wall, behind the seats)
	var gap = player.global_position - global_position
	return (gap - global_basis.y * gap.dot(global_basis.y)).length()


func percent() -> int:
	## This function gives how much of the patch is done, 0 to 100
	return int(clampf(progress / patch_time, 0.0, 1.0) * 100.0)


# ---------------- for the director ----------------

func can_start() -> bool:
	## This function says if a window could blow now (for the director)
	return not active


func start() -> bool:
	## This function blows a window out (server only, for the director)
	# returns: true if it blew
	if active:
		return false
	open_for = 0.0
	_panic_in = panic_every
	_set_active.rpc(true, randi() % WINDOWS.size())

	# the blast rips bags out of the bins
	if luggage != null:
		luggage.spill(bags_ripped)
	return true


func active_count() -> int:
	## This function says if a window is blown, as a count (for the director)
	return 1 if active else 0


func alert() -> Array:
	## This function gives the alert list's line while a window is blown: [crash threat?, title, detail], or []
	if not active:
		return []
	var doing = "patching %d%%" % percent() if patcher_id != 0 else "hold left click at the hole to patch it"
	return [true, "DEPRESSURIZATION", "%s: %s" % [where(), doing]]


func where() -> String:
	## This function says where the blown window is, for the alert ("Left wall, row 2")
	var spot: Vector3 = WINDOWS[window]
	var side = "Left wall" if spot.x > -1.315 else "Right wall"
	var row = 1
	var best = INF
	for i in ROWS.size():
		if absf(ROWS[i] - spot.z) < best:
			best = absf(ROWS[i] - spot.z)
			row = i + 1
	return "%s, row %d" % [side, row]


func pull_at(local_pos: Vector3) -> Vector3:
	## This function gives how fast the air drags someone standing at a spot, in the plane's space (zero when sealed)
	# local_pos: where they stand, in the plane's space
	if not active:
		return Vector3.ZERO
	var to = Vector3(WINDOWS[window].x - local_pos.x, 0, WINDOWS[window].z - local_pos.z)
	var dist = to.length()
	if dist < 0.3:
		return Vector3.ZERO # already up against the hole
	var speed = lerpf(pull_near, pull_far, clampf(dist / FALLOFF, 0.0, 1.0))
	return to / dist * speed


# ---------------- while it is open (server) ----------------

func _while_open(delta: float) -> void:
	## This function drains integrity, scares the passengers, drags the loose bags, pauses a patcher who walked off,
	## and seals the hole when the patch is done (server only)
	# delta: seconds since the last frame
	open_for += delta
	if integrity != null:
		integrity.damage(drain_per_sec * delta)
	_panic_in -= delta
	if _panic_in <= 0.0:
		_panic_in = panic_every
		if rating != null:
			rating.change(-panic_cost)
	if luggage != null:
		luggage.pull_toward(Vector2(WINDOWS[window].x, WINDOWS[window].z), bag_pull, delta)

	# Guard case for nobody patching
	if patcher_id == 0:
		return
	var patcher = _player(patcher_id)
	if patcher == null or get_distance(patcher) > interact_range + PATCH_SLACK:
		_set_patcher.rpc(0, progress)
		return
	if progress >= patch_time:
		fixed.emit([patcher_id], open_for)
		_set_active.rpc(false, window)


@rpc("authority", "call_local", "reliable")
func _set_active(on: bool, which: int) -> void:
	## This function runs on everyone when a window blows or is patched
	# on: true when it blows
	# which: the window (index into WINDOWS)
	active = on
	progress = 0.0
	patcher_id = 0
	_place(which)


@rpc("authority", "call_local", "reliable")
func _set_patcher(id: int, done: float) -> void:
	## This function runs on everyone when someone starts or stops patching
	# id: who patches now (0 = nobody)
	# done: seconds of patching done so far, so every computer agrees
	patcher_id = id
	progress = done


# ---------------- every computer ----------------

func _drag_local_player() -> void:
	## This function drags our own standing player toward the hole while it is open
	if not active:
		return
	var me = _local_player()
	if me == null or me.get("seat") != null:
		return
	var parent = get_parent() as Node3D
	var local = parent.to_local(me.global_position)
	if local.y > 1.5 or local.y < -1.5:
		return # not in the cabin (outside on the wing, or still at the airport)
	var pull = parent.global_basis * pull_at(local)
	if pull.length() > me.push.length():
		me.push = pull


func _place(which: int) -> void:
	## This function moves the breach to a window, facing the aisle
	# which: the window (index into WINDOWS)
	window = clampi(which, 0, WINDOWS.size() - 1)
	var spot: Vector3 = WINDOWS[window]
	var facing = 90.0 if spot.x < -1.315 else -90.0 # +z toward the aisle (x -1.315)
	transform = Transform3D(Basis(Vector3.UP, deg_to_rad(facing)), spot)


func _build() -> void:
	## This function builds the hole, its patch, the warning, the oxygen masks and the rushing air
	_hole = MeshInstance3D.new()
	var hole_mesh = QuadMesh.new()
	hole_mesh.size = HOLE_SIZE
	_hole.mesh = hole_mesh
	_hole.position.z = 0.02
	var dark = StandardMaterial3D.new()
	dark.albedo_color = Color(0.03, 0.03, 0.05)
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hole.material_override = dark
	_hole.visible = false
	add_child(_hole)

	_patch = MeshInstance3D.new()
	var patch_mesh = BoxMesh.new()
	patch_mesh.size = Vector3(HOLE_SIZE.x + 0.08, HOLE_SIZE.y + 0.08, 0.02)
	_patch.mesh = patch_mesh
	_patch.position.z = 0.04
	var plate = StandardMaterial3D.new()
	plate.albedo_color = PATCH_COLOR
	plate.metallic = 0.6
	plate.roughness = 0.4
	_patch.material_override = plate
	_patch.visible = false
	add_child(_patch)

	_warning = Label3D.new()
	_warning.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_warning.no_depth_test = true
	_warning.modulate = WARNING_COLOR
	_warning.outline_size = 12
	_warning.font_size = 40
	_warning.fixed_size = true
	_warning.pixel_size = 0.0008
	_warning.position = Vector3(0, 0.5, 0.3)
	_warning.visible = false
	add_child(_warning)

	# the masks hang over every seat (they are part of the plane, not of the hole, so they don't move with it)
	var parent = get_parent() as Node3D
	if parent != null:
		var mask_mat = StandardMaterial3D.new()
		mask_mat.albedo_color = MASK_COLOR
		for z in ROWS:
			for x in SEAT_X:
				var mask = _make_mask(mask_mat)
				mask.position = Vector3(x, 1.0, z + 0.25)
				mask.visible = false
				parent.add_child.call_deferred(mask)
				_masks.append(mask)

	# air streaking toward the hole (nothing to see on the server)
	if HighLevelNetworkHandler.is_server_launch():
		return
	_wind = CPUParticles3D.new()
	_wind.emitting = false
	_wind.amount = 80
	_wind.lifetime = 0.6
	_wind.local_coords = true
	_wind.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_wind.emission_box_extents = Vector3(0.9, 0.6, 0.2)
	_wind.position = Vector3(0, 0, 2.0) # out in the aisle, rushing back into the hole
	_wind.direction = Vector3(0, 0, -1)
	_wind.spread = 8.0
	_wind.initial_velocity_min = 3.0
	_wind.initial_velocity_max = 5.0
	_wind.gravity = Vector3.ZERO
	var streak = BoxMesh.new()
	streak.size = Vector3(0.01, 0.01, 0.25)
	var streak_mat = StandardMaterial3D.new()
	streak_mat.albedo_color = Color(0.92, 0.95, 1.0, 0.35)
	streak_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	streak_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	streak.material = streak_mat
	_wind.mesh = streak
	add_child(_wind)


func _make_mask(mat: Material) -> Node3D:
	## This function builds one oxygen mask on its tube, hanging down from the bins
	var root = Node3D.new()
	var tube = MeshInstance3D.new()
	var tube_mesh = CylinderMesh.new()
	tube_mesh.top_radius = 0.008
	tube_mesh.bottom_radius = 0.008
	tube_mesh.height = 0.35
	tube.mesh = tube_mesh
	tube.position.y = -0.175
	var clear = StandardMaterial3D.new()
	clear.albedo_color = Color(0.85, 0.9, 0.9)
	tube.material_override = clear
	root.add_child(tube)
	var cup = MeshInstance3D.new()
	var cup_mesh = CylinderMesh.new()
	cup_mesh.top_radius = 0.035
	cup_mesh.bottom_radius = 0.06
	cup_mesh.height = 0.07
	cup.mesh = cup_mesh
	cup.position.y = -0.38
	cup.material_override = mat
	root.add_child(cup)
	return root


func _show(delta: float) -> void:
	## This function keeps the hole, the patch, the masks, the rushing air and the warning up to date
	# delta: seconds since the last frame
	_hole.visible = active
	_patch.visible = active and progress > 0.0
	if _patch.visible:
		var grown = clampf(progress / patch_time, 0.05, 1.0)
		_patch.scale = Vector3(grown, grown, 1.0)
	_mask_time += delta
	for i in _masks.size():
		_masks[i].visible = active
		if active:
			_masks[i].rotation.z = sin(_mask_time * 7.0 + i) * 0.25 # swinging in the rushing air
	if _wind != null:
		_wind.emitting = active
	_warning.visible = active
	if not active:
		return
	if patcher_id != 0:
		_warning.text = "PATCHING %d%%" % percent()
	else:
		_warning.text = "DEPRESSURIZATION!\nPatch the hole"


# ---------------- joining late ----------------

@rpc("any_peer", "call_remote", "reliable")
func _request_state() -> void:
	## This function runs on the server when a computer loads the airport and asks about the cabin air
	_apply_state.rpc_id(multiplayer.get_remote_sender_id(), active, window, progress, patcher_id)


@rpc("authority", "call_remote", "reliable")
func _apply_state(on: bool, which: int, done: float, id: int) -> void:
	## This function runs on a client with the server's view of the cabin air
	active = on
	_place(which)
	progress = done
	patcher_id = id


# ---------------- helpers ----------------

func _local_player() -> Node3D:
	## This function finds the player this computer moves (none on a dedicated server)
	var scene = get_tree().current_scene
	if scene == null or HighLevelNetworkHandler.is_server_launch():
		return null
	var me = scene.get_node_or_null(str(multiplayer.get_unique_id()))
	return me if me is CharacterBody3D else null


func _player(id: int) -> Node3D:
	## This function finds a player by peer id (players are named by their id)
	var scene = get_tree().current_scene
	if scene == null:
		return null
	return scene.get_node_or_null(str(id))
