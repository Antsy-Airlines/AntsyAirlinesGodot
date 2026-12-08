extends Node3D
## Lobby environment: a decorative terminal waiting room around the pre-game lobby (walls, sign, windows,
## benches, floor seams, lights and a runway poster), built from plain boxes and labels in code.
## Every solid box gets a matching box collider on one StaticBody3D, on every computer (headless too), so the
## room feels the same everywhere; the meshes, lights and signs are only built where someone can see them.
## Flush floor decals (seams, the lit lane) stay walk-through so nobody snags on them.

# Declaring Default/Const variables
const LIGHT_COLOR := Color(0.77, 0.87, 1.0) # cool overhead light
const LIGHT_ENERGY := 0.70 # overhead light brightness
const LIGHT_RANGE := 10.0 # metres each overhead light reaches
const LABEL_PIXEL := 0.007 # metres per font pixel for the signs
const ROUGHNESS := 0.72 # every surface's roughness
const GLOW_ENERGY := 0.5 # how bright glowing (gold) surfaces are
const FLOOR_TOP := -3.795 # metres: top of the terminal floor, where the bench blocks start

# Declaring tracking variables
var _show: bool = true # false on a headless computer: colliders only, nothing to see
var _body: StaticBody3D # holds every collider of the room


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	_show = DisplayServer.get_name() != "headless"
	_body = StaticBody3D.new()
	_body.name = "Collision"
	add_child(_body)

	var navy := _material(Color(0.025, 0.060, 0.135)) # side and back walls, sign board
	var mid_blue := _material(Color(0.070, 0.180, 0.305)) # front wall
	var steel := _material(Color(0.30, 0.37, 0.44)) # ceiling, frames, legs, seams
	var floor_mat := _material(Color(0.18, 0.24, 0.29)) # terminal floor
	var gold := _material(Color(0.92, 0.66, 0.11), true) # glowing accents and light strips
	var sky := _material(Color(0.33, 0.55, 0.74)) # window panes
	var runway := _material(Color(0.14, 0.20, 0.24)) # runway poster
	var seat := _material(Color(0.12, 0.20, 0.32)) # bench seats and backs

	_box("TerminalFloor", Vector3(0, -3.84, 0), Vector3(17.75, 0.09, 17.75), floor_mat)
	_box("FrontWall", Vector3(0, 0.25, -8.88), Vector3(18, 8.2, 0.30), mid_blue)
	_box("LeftWall", Vector3(-8.88, 0.25, 0), Vector3(0.30, 8.2, 18), navy)
	_box("RightWall", Vector3(8.88, 0.25, 0), Vector3(0.30, 8.2, 18), navy)
	_box("BackWall", Vector3(0, 0.25, 8.88), Vector3(18, 8.2, 0.30), navy)
	_box("Ceiling", Vector3(0, 4.32, 0), Vector3(18, 0.25, 18), steel)
	_box("MainSign", Vector3(0, 2.40, -8.58), Vector3(12.8, 1.55, 0.14), navy)
	_box("SignTopAccent", Vector3(0, 3.19, -8.45), Vector3(12.9, 0.09, 0.10), gold)
	# the airline sign over the windows (a label only shows on a computer with a screen)
	_label("AirlineName", "ANTSY AIRLINES", Vector3(0, 2.42, -8.35), 72, WorldLabel.Kind.SIGN)
	_label("GateStatus", "CREW ASSEMBLY  /  GATE A1", Vector3(0, 1.25, -8.35), 32, WorldLabel.Kind.LABEL)

	# windows (opaque sky-coloured panels: cheap, consistent and safe in Forward+), with a bench under each
	for side in [-1, 1]:
		var x := float(side) * 6.35 # metres: window centre, left or right of the sign
		_box("Window", Vector3(x, 0.10, -8.43), Vector3(4.2, 2.6, 0.06), sky)
		_box("WindowFrameTop", Vector3(x, 1.47, -8.32), Vector3(4.45, 0.14, 0.10), steel)
		_box("WindowFrameBottom", Vector3(x, -1.27, -8.32), Vector3(4.45, 0.14, 0.10), steel)
		_box("WindowMullion", Vector3(x, 0.10, -8.30), Vector3(0.12, 2.8, 0.11), steel)
		_box("BenchSeat", Vector3(x, -3.05, 0.0), Vector3(2.9, 0.22, 0.85), seat, false)
		_box("BenchBack", Vector3(x, -2.40, 0.44), Vector3(2.9, 1.1, 0.16), seat)
		for dx in [-1.1, 1.1]:
			_box("BenchLeg", Vector3(x + dx, -3.45, 0.0), Vector3(0.10, 0.70, 0.60), steel, false)
		# one solid block from the floor to the seat top, so nobody gets caught between the legs
		var seat_top := -3.05 + 0.11 # metres
		_solid("BenchBlock", Vector3(x, (FLOOR_TOP + seat_top) * 0.5, 0.0), Vector3(2.9, seat_top - FLOOR_TOP, 0.85))

	# floor seams like a departure lounge, and a lit lane toward the status board
	for x in [-7.5, -3.75, 0.0, 3.75, 7.5]:
		_box("FloorSeam", Vector3(x, -3.775, 0), Vector3(0.025, 0.015, 17.1), steel, false)
	for z in [-7.5, -3.75, 0.0, 3.75, 7.5]:
		_box("CrossSeam", Vector3(0, -3.772, z), Vector3(17.1, 0.015, 0.025), steel, false)
	_box("WelcomeLane", Vector3(0, -3.757, -1.1), Vector3(0.20, 0.02, 11.0), gold, false)
	_box("CeilingGoldStrip", Vector3(0, 4.15, -3.0), Vector3(7.0, 0.08, 0.11), gold)

	# overhead light strips, each with a real light under it
	for z in [-5.0, 4.5]:
		for x in [-5.2, 5.2]:
			_box("OverheadLight", Vector3(x, 4.08, z), Vector3(2.2, 0.06, 0.28), gold)
			# Guard case for a headless computer: no lights needed
			if not _show:
				continue
			var light := OmniLight3D.new()
			light.position = Vector3(x, 3.6, z)
			light.light_color = LIGHT_COLOR
			light.light_energy = LIGHT_ENERGY
			light.omni_range = LIGHT_RANGE
			add_child(light)

	# a runway poster on the back wall
	_box("RunwayPoster", Vector3(0, 0.45, 8.56), Vector3(9.8, 3.2, 0.09), runway)
	_label("RunwayPosterTitle", "YOUR FLIGHT BEGINS HERE", Vector3(0, 1.0, 8.36), 40, WorldLabel.Kind.SIGN)
	_label("RunwayPosterSub", "LOAD CARGO  -  TAKE OFF  -  FLY TOGETHER", Vector3(0, -0.0, 8.36), 24, WorldLabel.Kind.LABEL)


func _material(color: Color, glow: bool = false) -> StandardMaterial3D:
	## This function makes a plain material, optionally glowing in its own colour
	# color: the albedo colour
	# glow: true to make it emit light
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = ROUGHNESS
	if glow:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = GLOW_ENERGY
	return mat


func _box(item_name: String, place: Vector3, dimensions: Vector3, mat: Material, solid: bool = true) -> void:
	## This function adds a box mesh (where someone can see it) and, if it's solid, a collider the same size
	# item_name: the node's name
	# place: its centre, in this node's space
	# dimensions: its size in metres
	# mat: its material
	# solid: false for walk-through decor (floor decals, parts covered by a bigger collider)
	if solid:
		_solid(item_name, place, dimensions)
	# Guard case for a headless computer: nobody sees the mesh
	if not _show:
		return

	var mesh := BoxMesh.new()
	mesh.size = dimensions
	mesh.material = mat
	var part := MeshInstance3D.new()
	part.name = item_name
	part.mesh = mesh
	part.position = place
	add_child(part)


func _solid(item_name: String, place: Vector3, dimensions: Vector3) -> void:
	## This function adds a box collider to the room's static body
	# item_name: the collider's name
	# place: its centre, in this node's space
	# dimensions: its size in metres
	var shape := BoxShape3D.new()
	shape.size = dimensions
	var collider := CollisionShape3D.new()
	collider.name = item_name + "Collider"
	collider.shape = shape
	collider.position = place
	_body.add_child(collider)


func _label(item_name: String, words: String, place: Vector3, size: int, kind: WorldLabel.Kind) -> void:
	## This function adds a billboard sign
	# item_name: the node's name
	# words: what it says
	# place: where it floats, in this node's space
	# size: font size (px, a multiple of 8 so the pixel font stays crisp)
	# kind: the sign's colour (amber titles, off-white lines under them)
	# Guard case for a headless computer: nobody reads it
	if not _show:
		return

	var label := WorldLabel.new()
	label.kind = kind
	label.name = item_name
	label.text = words
	label.position = place
	label.font_size = size
	label.pixel_size = LABEL_PIXEL
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.sharp = true # drawn crisp over the pixelated view
	add_child(label)
