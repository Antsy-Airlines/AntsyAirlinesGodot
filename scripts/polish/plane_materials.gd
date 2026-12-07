extends Node
## Surface pass on the player's plane: the imported model gives every part the same matte finish (roughness 0.5),
## so paint, fabric, carpet and metal all look alike. This gives each its own finish at runtime, on this plane
## only (decorative planes and the .glb import stay untouched):
## - painted skin (fuselage, wings, tail, engines, doors): glossy clearcoat, like real aircraft paint
## - seats and shelves: soft fabric with a little sheen at the edges
## - carpet: fully matte
## - metal bits (handles, gear, controls, propellers): slightly metallic
## Local visuals only: skipped on a headless server.

# Declaring Default/Const variables
const PAINT := ["Fuselage", "CargoDoor", "Wings", "HorizontalStabilizers", "VerticalStabilizer", "Engines",
		"FrontDoor_L", "FrontDoor_R", "WingDoor_L", "WingDoor_R"]
const FABRIC := ["Seat_001", "Seat_002", "Seat_005", "Seat_006", "Seat_007", "Shelves"]
const CARPET := ["Floor-col"]
const METAL := ["Doorhandle", "Doorhandle_001", "Doorhandle_002", "Doorhandle_003", "LandingGearWheels",
		"Propellor_L", "Propellor_R", "ControlWheel", "Shaft", "Shift", "ShiftHandle"]

@export var model: Node3D # the imported plane model (antsy-airplane)


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	if DisplayServer.get_name() == "headless" or model == null:
		return
	apply()


func apply() -> void:
	## This function gives each part its finish (each kind of part shares one tweaked copy of its material)
	var made := {} # original material -> tweaked copy, so meshes that shared a material still share one
	for mesh in model.find_children("*", "MeshInstance3D", true, false):
		var kind := _kind(mesh.name)
		if kind == "":
			continue
		for i in mesh.mesh.get_surface_count():
			var original = mesh.get_active_material(i)
			if not original is StandardMaterial3D:
				continue
			var key = [original, kind]
			if not made.has(key):
				made[key] = _tweak(original.duplicate(), kind)
			mesh.set_surface_override_material(i, made[key])


func _kind(part: String) -> String:
	if part in PAINT:
		return "paint"
	if part in FABRIC:
		return "fabric"
	if part in CARPET:
		return "carpet"
	if part in METAL:
		return "metal"
	return ""


func _tweak(mat: StandardMaterial3D, kind: String) -> StandardMaterial3D:
	match kind:
		"paint":
			mat.roughness = 0.42
			mat.clearcoat_enabled = true
			mat.clearcoat = 0.35
			mat.clearcoat_roughness = 0.12
		"fabric":
			mat.roughness = 0.92
			mat.rim_enabled = true
			mat.rim = 0.25
			mat.rim_tint = 0.6
		"carpet":
			mat.roughness = 1.0
			mat.metallic_specular = 0.2
		"metal":
			mat.roughness = 0.32
			mat.metallic = 0.55
	return mat
