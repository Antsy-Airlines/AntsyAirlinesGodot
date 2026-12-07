extends Node3D

# Local guide signs / floor accents; cargo and airport collisions are untouched.


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var airport := get_parent() as Node3D
	if airport == null:
		return
	var crate := airport.get_node_or_null("Cargo/Crates/Crate1") as Node3D
	var ramp := airport.get_node_or_null("Plane/Doors/CargoDoor/OutsideReach") as Node3D
	if crate == null or ramp == null:
		return

	var blue := _material(Color(0.06, 0.33, 0.60, 0.20))
	var gold := _material(Color(0.97, 0.69, 0.14, 0.92))
	var guide := _material(Color(0.12, 0.73, 0.87, 0.78))

	var pad_center := Vector3(-95.0, 0.05, -12.5)
	_box("CrateZoneTint", pad_center, Vector3(10.0, 0.025, 8.0), blue)
	for x in [-100.0, -90.0]:
		_box("CrateZoneEdge", Vector3(x, 0.08, -12.5), Vector3(0.12, 0.025, 8.0), gold)
	for z in [-16.5, -8.5]:
		_box("CrateZoneEdge", Vector3(-95.0, 0.08, z), Vector3(10.0, 0.025, 0.12), gold)

	var crate_sign := crate.global_position + Vector3(0.0, 3.7, 0.0)
	_label("CrateObjective", "01  PICK UP THE CARGO", to_local(crate_sign), 53, Color(1.0, 0.84, 0.43))
	_label("CrateHint", "LIGHT: 1 PLAYER   /   HEAVY: 2 PLAYERS", to_local(crate_sign + Vector3(0.0, -0.75, 0.0)), 26, Color(0.82, 0.95, 1.0))

	var door_sign := ramp.global_position + Vector3(0.0, 3.3, 0.0)
	_label("RampObjective", "02  LOAD INTO THE AIRCRAFT", to_local(door_sign), 49, Color(1.0, 0.84, 0.43))
	_label("RampHint", "CARRY THE CRATES TO THE REAR RAMP", to_local(door_sign + Vector3(0.0, -0.73, 0.0)), 26, Color(0.82, 0.95, 1.0))

	for i in range(3):
		var at := Vector3(-90.0 + float(i) * 0.7, 0.13, -12.5)
		_box("RouteMark", at, Vector3(0.36, 0.025, 0.09), guide)

	var light := OmniLight3D.new()
	light.position = to_local(crate.global_position + Vector3(0.0, 5.0, 0.0))
	light.light_color = Color(1.0, 0.80, 0.49)
	light.light_energy = 0.65
	light.omni_range = 13.0
	add_child(light)

	var takeoff := airport.get_node_or_null("Takeoff")
	if takeoff != null:
		takeoff.phase_changed.connect(_on_takeoff_changed)
		visible = int(takeoff.get("phase")) == 0


func _on_takeoff_changed(new_phase: int) -> void:
	visible = new_phase == 0


func _material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.7
	if color.a < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return mat


func _box(item_name: String, place: Vector3, dimensions: Vector3, mat: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	mesh.material = mat
	var part := MeshInstance3D.new()
	part.name = item_name
	part.mesh = mesh
	part.position = place
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)


func _label(item_name: String, words: String, place: Vector3, size: int, color: Color) -> void:
	var label := Label3D.new()
	label.name = item_name
	label.text = words
	label.font_size = size
	label.pixel_size = 0.0065
	label.modulate = color
	label.outline_size = 8
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = place
	add_child(label)
