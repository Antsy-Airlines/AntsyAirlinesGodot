class_name Airplane
extends Node3D
## The plane as a whole: one place to set its states (landing gear, propellers, doors) from gameplay code.
## The setters run on the server only; each part then syncs and animates itself on every computer.
## (Not named Plane: Godot already has a built-in Plane type.)

# Declaring Default/Const variables
const WHEEL_DROP := 3.4 # metres from the plane's origin down to the bottom of its wheels (where the ground goes)
@export var landing_gear: LandingGear # the wheels that retract into the fuselage
@export var propellers: Propellers # both propellers
@export var doors_root: Node3D # parent of every PlaneDoor (side doors and the cargo ramp)
@export var shift_handle: PlaneDoor # the cockpit lever (a hinged part, like a door)


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# the model's "-col" meshes import as one-sided trimeshes; players are inside the fuselage, so block both ways
	for s in find_children("*", "CollisionShape3D", true, false):
		if s.shape is ConcavePolygonShape3D:
			s.shape.backface_collision = true
	# throwing the shift handle starts the propellers (and the takeoff, see takeoff.gd)
	shift_handle.toggled.connect(_on_shift_handle_toggled)


func set_gear_down(down: bool) -> void:
	## This function lowers or retracts the landing gear (server only)
	# down: true to lower, false to retract
	landing_gear.set_down(down)


func set_propellers_spinning(on: bool) -> void:
	## This function starts or stops the propellers (server only)
	# on: true to start, false to stop
	propellers.set_spinning(on)


func get_door(door_name: StringName) -> PlaneDoor:
	## This function gives one door by its node name under the doors root (null if there is none)
	# door_name: like "FrontDoorL" or "CargoDoor"
	return doors_root.get_node_or_null(NodePath(door_name)) as PlaneDoor


func set_door_open(door_name: StringName, open: bool) -> void:
	## This function opens or closes one door (server only)
	# door_name: like "FrontDoorL" or "CargoDoor"
	# open: true to open, false to close
	var door = get_door(door_name)
	# Guard case for a name that isn't a door
	if door == null:
		push_warning("Airplane has no door named %s" % door_name)
		return
	door.set_open(open)


func set_all_doors_open(open: bool) -> void:
	## This function opens or closes every door, the cargo ramp included (server only)
	# open: true to open, false to close
	for door in doors_root.get_children():
		if door is PlaneDoor:
			door.set_open(open)


func set_controls_locked(locked: bool) -> void:
	## This function locks (or unlocks) every door and the shift handle, so E does nothing on them (runs on every computer)
	# locked: true to lock
	shift_handle.locked = locked
	for door in doors_root.get_children():
		if door is PlaneDoor:
			door.locked = locked


func _on_shift_handle_toggled(on: bool) -> void:
	## This function starts or stops the propellers with the shift handle (the takeoff also listens to it)
	# on: true when the handle was pushed forward
	# Guard case for clients: the server sets the states and they sync to everyone
	if not multiplayer.is_server():
		return
	set_propellers_spinning(on)
