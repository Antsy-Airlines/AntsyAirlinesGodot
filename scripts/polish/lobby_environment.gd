extends Node3D

# A decorative terminal waiting room for the pre-game lobby.
# Local visuals only: never adds collision or changes networked players.


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return

	var navy := _material(Color(0.025, 0.060, 0.135))
	var mid_blue := _material(Color(0.070, 0.180, 0.305))
	var steel := _material(Color(0.30, 0.37, 0.44))
	var floor_mat := _material(Color(0.18, 0.24, 0.29))
	var gold := _material(Color(0.92, 0.66, 0.11), true)
	var sky := _material(Color(0.33, 0.55, 0.74))
	var runway := _material(Color(0.14, 0.20, 0.24))
	var seat := _material(Color(0.12, 0.20, 0.32))

	_box("TerminalFloor", Vector3(0, -3.84, 0), Vector3(17.75, 0.09, 17.75), floor_mat)
	_box("FrontWall", Vector3(0, 0.25, -8.88), Vector3(18, 8.2, 0.30), mid_blue)
	_box("LeftWall", Vector3(-8.88, 0.25, 0), Vector3(0.30, 8.2, 18), navy)
	_box("RightWall", Vector3(8.88, 0.25, 0), Vector3(0.30, 8.2, 18), navy)
	_box("BackWall", Vector3(0, 0.25, 8.88), Vector3(18, 8.2, 0.30), navy)
	_box("Ceiling", Vector3(0, 4.32, 0), Vector3(18, 0.25, 18), steel)
	_box("MainSign", Vector3(0, 2.40, -8.58), Vector3(12.8, 1.55, 0.14), navy)
	_box("SignTopAccent", Vector3(0, 3.19, -8.45), Vector3(12.9, 0.09, 0.10), gold)
	_label("AirlineName", "ANTSY AIRLINES", Vector3(0, 2.42, -8.35), 76, Color(1.0, 0.84, 0.47))
	_label("GateStatus", "CREW ASSEMBLY  /  GATE A1", Vector3(0, 1.25, -8.35), 36, Color(0.90, 0.96, 1.0))

	# Windows are opaque sky-colored panels: inexpensive, consistent, and safe in Forward+.
	for side in [-1, 1]:
		var x := float(side) * 6.35
		_box("Window", Vector3(x, 0.10, -8.43), Vector3(4.2, 2.6, 0.06), sky)
		_box("WindowFrameTop", Vector3(x, 1.47, -8.32), Vector3(4.45, 0.14, 0.10), steel)
		_box("WindowFrameBottom", Vector3(x, -1.27, -8.32), Vector3(4.45, 0.14, 0.10), steel)
		_box("WindowMullion", Vector3(x, 0.10, -8.30), Vector3(0.12, 2.8, 0.11), steel)
		_box("BenchSeat", Vector3(x, -3.05, 0.0), Vector3(2.9, 0.22, 0.85), seat)
		_box("BenchBack", Vector3(x, -2.40, 0.44), Vector3(2.9, 1.1, 0.16), seat)
		for dx in [-1.1, 1.1]:
			_box("BenchLeg", Vector3(x + dx, -3.45, 0.0), Vector3(0.10, 0.70, 0.60), steel)

	# A departure-lounge floor layout and illuminated lane toward the status board.
	for x in [-7.5, -3.75, 0.0, 3.75, 7.5]:
		_box("FloorSeam", Vector3(x, -3.775, 0), Vector3(0.025, 0.015, 17.1), steel)
	for z in [-7.5, -3.75, 0.0, 3.75, 7.5]:
		_box("CrossSeam", Vector3(0, -3.772, z), Vector3(17.1, 0.015, 0.025), steel)
	_box("WelcomeLane", Vector3(0, -3.757, -1.1), Vector3(0.20, 0.02, 11.0), gold)
	_box("CeilingGoldStrip", Vector3(0, 4.15, -3.0), Vector3(7.0, 0.08, 0.11), gold)

	for z in [-5.0, 4.5]:
		for x in [-5.2, 5.2]:
			_box("OverheadLight", Vector3(x, 4.08, z), Vector3(2.2, 0.06, 0.28), gold)
			var light := OmniLight3D.new()
			light.position = Vector3(x, 3.6, z)
			light.light_color = Color(0.77, 0.87, 1.0)
			light.light_energy = 0.70
			light.omni_range = 10.0
			add_child(light)

	# A low-key runway vignette on the rear side of the lounge.
	_box("RunwayPoster", Vector3(0, 0.45, 8.56), Vector3(9.8, 3.2, 0.09), runway)
	_label("RunwayPosterTitle", "YOUR FLIGHT BEGINS HERE", Vector3(0, 1.0, 8.36), 45, Color(1.0, 0.87, 0.53))
	_label("RunwayPosterSub", "LOAD CARGO  -  TAKE OFF  -  FLY TOGETHER", Vector3(0, -0.0, 8.36), 27, Color(0.79, 0.88, 0.98))


func _material(color: Color, glow: bool = false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.72
	if glow:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 0.5
	return mat


func _box(item_name: String, place: Vector3, dimensions: Vector3, mat: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	mesh.material = mat
	var part := MeshInstance3D.new()
	part.name = item_name
	part.mesh = mesh
	part.position = place
	add_child(part)


func _label(item_name: String, words: String, place: Vector3, size: int, color: Color) -> void:
	var label := Label3D.new()
	label.name = item_name
	label.text = words
	label.position = place
	label.font_size = size
	label.pixel_size = 0.007
	label.modulate = color
	label.outline_size = 8
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(label)
