extends Interactable
## Gear lever: on the cockpit console between the pilot seats. During the final approach, E lowers the landing
## gear (see landing.gd); the rest of the flight it does nothing, so nobody drops the wheels by accident.
## A pilot can reach it from their seat. The lever flips down with the gear on every computer.

# Declaring Default/Const variables
const BASE_SIZE := Vector3(0.18, 0.05, 0.16) # the plate it sits on (metres)
const LEVER_SIZE := Vector3(0.05, 0.2, 0.05) # the lever
const KNOB_RADIUS := 0.045 # the wheel-shaped knob on top
const BASE_COLOR := Color(0.18, 0.2, 0.24)
const LEVER_COLOR := Color(0.85, 0.86, 0.88)
const KNOB_COLOR := Color(0.95, 0.25, 0.2) # red until the gear is down
const DOWN_COLOR := Color(0.35, 0.85, 0.4) # green once it is

@export var landing: Node # the landing that the lever belongs to

# Declaring tracking variables
var _arm: Node3D # the lever and knob, tipped back when the gear is up
var _knob_mat: StandardMaterial3D
var _label: Label3D


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	interact_range = 1.8
	_build()


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(_delta: float) -> void:
	var down = landing != null and landing.gear_down()
	_arm.rotation_degrees.x = lerpf(_arm.rotation_degrees.x, 35.0 if down else -35.0, 0.2)
	_knob_mat.albedo_color = DOWN_COLOR if down else KNOB_COLOR
	_label.modulate = Color(1.0, 0.55, 0.2) if _wanted() else Color.WHITE


func pick_bonus() -> float:
	## This function makes the lever win over the pilot seat beside it while it needs pulling
	return 1.0 if _wanted() else 0.0


func get_prompt(_player: Node3D) -> String:
	## This function says what pressing E would do (see Interactable)
	return "Press E to lower the landing gear" if _wanted() else ""


func interact(_id: int) -> void:
	## This function lowers the gear (server only)
	if _wanted():
		landing.lower_gear()


func _wanted() -> bool:
	## This function says if the lever is the thing to pull right now: approach on, gear still up
	return landing != null and landing.is_flying_approach() and not landing.gear_down()


func _build() -> void:
	## This function builds the plate, the lever with its knob, and the GEAR label
	var plate = MeshInstance3D.new()
	var plate_mesh = BoxMesh.new()
	plate_mesh.size = BASE_SIZE
	plate.mesh = plate_mesh
	plate.position.y = BASE_SIZE.y / 2.0
	var plate_mat = StandardMaterial3D.new()
	plate_mat.albedo_color = BASE_COLOR
	plate.material_override = plate_mat
	add_child(plate)

	_arm = Node3D.new()
	_arm.position.y = BASE_SIZE.y
	add_child(_arm)
	var lever = MeshInstance3D.new()
	var lever_mesh = BoxMesh.new()
	lever_mesh.size = LEVER_SIZE
	lever.mesh = lever_mesh
	lever.position.y = LEVER_SIZE.y / 2.0
	var lever_mat = StandardMaterial3D.new()
	lever_mat.albedo_color = LEVER_COLOR
	lever.material_override = lever_mat
	_arm.add_child(lever)

	var knob = MeshInstance3D.new()
	var knob_mesh = SphereMesh.new()
	knob_mesh.radius = KNOB_RADIUS
	knob_mesh.height = KNOB_RADIUS * 2.0
	knob.mesh = knob_mesh
	knob.position.y = LEVER_SIZE.y
	_knob_mat = StandardMaterial3D.new()
	_knob_mat.albedo_color = KNOB_COLOR
	_knob_mat.emission_enabled = true
	_knob_mat.emission = KNOB_COLOR * 0.4
	knob.material_override = _knob_mat
	_arm.add_child(knob)

	# facing back toward the pilots (-z), so it reads the right way round, like the ALTITUDE label
	_label = Label3D.new()
	_label.text = "GEAR"
	_label.font_size = 24
	_label.pixel_size = 0.003
	_label.position = Vector3(0, BASE_SIZE.y + LEVER_SIZE.y + 0.1, 0)
	_label.rotation_degrees.y = 180.0
	add_child(_label)
