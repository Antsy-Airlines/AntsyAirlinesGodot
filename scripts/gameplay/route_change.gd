extends Interactable
## Route change: now and then in flight (when the challenge director says) air traffic control radios a new
## heading. A player goes to the heading dial on the cockpit console and presses E to turn it, 30 degrees a press,
## until it shows the new heading; the plane then turns onto the new route. If the countdown runs out first the
## plane flies the wrong way for a while: the passengers lose patience (rating) and the detour costs integrity.
## The server keeps the countdown and the dial; every computer shows the result.
## This node is the dial itself, on the cockpit console.

signal fixed(ids: Array, seconds: float) # server: this player set the new heading after the call came this long ago

# Declaring Default/Const variables
const STEP := 30 # degrees the dial turns each press
const DIAL_SIZE := Vector3(0.16, 0.04, 0.16) # the dial plate (metres)
const DIAL_COLOR := Color(0.12, 0.14, 0.18)
const NEEDLE_COLOR := Color(0.3, 0.85, 1.0)
const WARNING_COLOR := Color(0.4, 0.85, 1.0) # the radio call over the dial

@export var rating: Node # the passenger rating a missed call lowers
@export var integrity: Node # the integrity a missed call costs
@export var time_limit: float = 25.0 # seconds to set the new heading
@export var miss_rating: float = 0.5 # rating lost when the call is missed
@export var miss_cost: float = 10.0 # integrity lost when the call is missed

# Declaring tracking variables
var active: bool = false # true while a new heading is waiting to be set, on every computer
var heading: int = 90 # degrees the dial shows, on every computer
var target: int = 90 # degrees air traffic control asked for, on every computer
var time_left: float = 0.0 # seconds until the call is missed, on every computer
var called_for: float = 0.0 # server: seconds since the call came
var _needle: Node3D # turns with the heading
var _readout: Label3D # the heading over the dial
var _warning: Label3D # the radio call, seen from the cabin


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	interact_range = 1.8
	_build()

	# everyone but the server asks if a call is waiting
	if not multiplayer.is_server():
		_request_state.rpc_id(1)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	if active:
		time_left -= delta
	_show()

	# Guard case for clients, or no call waiting: the server decides the rest
	if not multiplayer.is_server() or not active:
		return
	called_for += delta
	if time_left <= 0.0:
		_missed()


# ---------------- the dial (E on the console) ----------------

func pick_bonus() -> float:
	## This function makes the dial win over the pilot seats and the altitude control while a call is waiting
	return 1.0 if active else 0.0


func get_prompt(player: Node3D) -> String:
	## This function says what pressing E would do at the dial (see Interactable)
	# Guard case for no call waiting
	if not active:
		return ""
	return "Press E to turn the heading dial (%03d, need %03d)" % [heading, target]


func interact(id: int) -> void:
	## This function turns the dial one step, and finishes the call when it reaches the new heading (server only)
	# id: the player who pressed E
	# Guard case for no call waiting
	if not active:
		return
	var next = (heading + STEP) % 360
	if next == target:
		fixed.emit([id], called_for)
		_set_state.rpc(false, next, target, 0.0)
	else:
		_set_state.rpc(true, next, target, time_left)


# ---------------- for the director ----------------

func can_start() -> bool:
	## This function says if a new heading could be called now (for the director)
	return not active


func start() -> bool:
	## This function radios a new heading (server only, for the director)
	# returns: true if it started
	if active:
		return false
	# anything but where the dial is now, and at least two presses away so it isn't over in one
	var choices = []
	for step in range(2, 360 / STEP):
		choices.append((heading + step * STEP) % 360)
	called_for = 0.0
	_set_state.rpc(true, heading, choices.pick_random(), time_limit)
	return true


func active_count() -> int:
	## This function says if a call is waiting, as a count (for the director)
	return 1 if active else 0


func _missed() -> void:
	## This function takes the cost of a missed call, and the plane stays on the old heading (server only)
	if rating != null:
		rating.change(-miss_rating)
	if integrity != null:
		integrity.damage(miss_cost)
	_set_state.rpc(false, heading, heading, 0.0)


@rpc("authority", "call_local", "reliable")
func _set_state(on: bool, now_heading: int, now_target: int, seconds: float) -> void:
	## This function runs on everyone when a call comes, the dial turns, or the call ends
	active = on
	heading = now_heading
	target = now_target
	time_left = seconds


# ---------------- showing it ----------------

func _build() -> void:
	## This function builds the dial plate with its needle, the heading readout, and the radio call text
	var plate = MeshInstance3D.new()
	var plate_mesh = CylinderMesh.new()
	plate_mesh.top_radius = DIAL_SIZE.x / 2.0
	plate_mesh.bottom_radius = DIAL_SIZE.x / 2.0
	plate_mesh.height = DIAL_SIZE.y
	plate.mesh = plate_mesh
	plate.position.y = DIAL_SIZE.y / 2.0
	var plate_mat = StandardMaterial3D.new()
	plate_mat.albedo_color = DIAL_COLOR
	plate.material_override = plate_mat
	add_child(plate)

	_needle = Node3D.new()
	_needle.position.y = DIAL_SIZE.y + 0.005
	add_child(_needle)
	var needle = MeshInstance3D.new()
	var needle_mesh = BoxMesh.new()
	needle_mesh.size = Vector3(0.012, 0.01, DIAL_SIZE.z * 0.45)
	needle.mesh = needle_mesh
	needle.position.z = DIAL_SIZE.z * 0.2
	var needle_mat = StandardMaterial3D.new()
	needle_mat.albedo_color = NEEDLE_COLOR
	needle_mat.emission_enabled = true
	needle_mat.emission = NEEDLE_COLOR * 0.6
	needle.material_override = needle_mat
	_needle.add_child(needle)

	# facing back toward the pilots (-z), like the ALTITUDE and GEAR labels
	_readout = Label3D.new()
	_readout.font_size = 24
	_readout.pixel_size = 0.003
	_readout.position = Vector3(0, DIAL_SIZE.y + 0.12, 0)
	_readout.rotation_degrees.y = 180.0
	add_child(_readout)

	_warning = Label3D.new()
	_warning.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_warning.no_depth_test = true
	_warning.modulate = WARNING_COLOR
	_warning.outline_size = 12
	_warning.font_size = 40
	_warning.fixed_size = true
	_warning.pixel_size = 0.0008
	_warning.position = Vector3(0, 0.6, 0)
	_warning.visible = false
	add_child(_warning)


func _show() -> void:
	## This function keeps the dial, its readout and the radio call up to date
	_needle.rotation_degrees.y = -heading
	_readout.text = "HDG %03d" % heading if not active else "HDG %03d > %03d" % [heading, target]
	_warning.visible = active
	if active:
		_warning.text = "ROUTE CHANGE!\nSet heading %03d  %ds" % [target, ceili(maxf(time_left, 0.0))]


# ---------------- joining late ----------------

@rpc("any_peer", "call_remote", "reliable")
func _request_state() -> void:
	## This function runs on the server when a computer loads the airport and asks about the route
	_set_state.rpc_id(multiplayer.get_remote_sender_id(), active, heading, target, time_left)
