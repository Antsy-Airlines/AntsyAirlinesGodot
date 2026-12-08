@tool
class_name AirportBuilder
extends Node3D
## Base for the code-built airport pieces (terminal, jet bridge, runway, props). A piece builds its meshes and
## collision when it enters the tree, in the editor too, so it shows up while editing the map. Nothing it builds is
## saved into the scene file (the built nodes have no owner), so the .tscn stays small and easy to merge.
## Coordinates are in the piece's own space; the pieces sit at the airport origin, so these are map coordinates.

# Declaring tracking variables
var _body: StaticBody3D # one static body for every solid part of this piece


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	rebuild()


func rebuild() -> void:
	## This function clears what was built before and builds the piece again
	for child in get_children():
		if child.owner == null: # only what we built (nodes from the scene file have an owner)
			remove_child(child)
			child.free()
	_body = StaticBody3D.new()
	_body.name = "Solid"
	add_child(_body)
	_build()


func _build() -> void:
	## This function is filled in by each piece: it adds the meshes and collision
	pass


func mat(key: String) -> Material:
	## This function gives a shared airport material by name (see AirportStyle)
	return AirportStyle.get_material(key)


func box(item_name: String, center: Vector3, size: Vector3, material: String, solid: bool = false, basis: Basis = Basis()) -> MeshInstance3D:
	## This function adds a box, optionally solid (players and crates bump into it)
	# item_name: node name
	# center: middle of the box
	# size: full width, height and depth
	# material: AirportStyle material name
	# solid: true to give it collision
	# basis: rotation (and no scale) of the box
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := _mesh(item_name, mesh, material, Transform3D(basis, center))
	if solid:
		var shape := BoxShape3D.new()
		shape.size = size
		add_shape(shape, Transform3D(basis, center))
	return node


func between(item_name: String, from: Vector3, to: Vector3, width: float, height: float, material: String, solid: bool = false) -> MeshInstance3D:
	## This function adds a box stretched from one point to another (beams, slopes, braces)
	# from, to: middles of the two ends
	# width: across (sideways, kept level)
	# height: thickness (up from the length)
	var along := to - from
	var forward := along.normalized()
	var side := forward.cross(Vector3.UP)
	if side.length() < 0.01: # a vertical beam
		side = Vector3.RIGHT
	side = side.normalized()
	var up := side.cross(forward).normalized()
	var basis := Basis(side, up, -forward)
	return box(item_name, (from + to) / 2.0, Vector3(width, height, along.length()), material, solid, basis)


func cylinder(item_name: String, center: Vector3, radius: float, height: float, material: String, solid: bool = false, top_radius: float = -1.0, sides: int = 32, basis: Basis = Basis()) -> MeshInstance3D:
	## This function adds an upright cylinder (or a cone, with a different top radius)
	# center: middle of the cylinder
	# top_radius: radius at the top (negative = same as radius)
	# sides: how round it is
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = radius
	mesh.top_radius = radius if top_radius < 0.0 else top_radius
	mesh.height = height
	mesh.radial_segments = sides
	mesh.rings = 1
	var node := _mesh(item_name, mesh, material, Transform3D(basis, center))
	if solid:
		var shape := CylinderShape3D.new()
		shape.radius = maxf(radius, mesh.top_radius)
		shape.height = height
		add_shape(shape, Transform3D(basis, center))
	return node


func post(item_name: String, from: Vector3, to: Vector3, radius: float, material: String, solid: bool = false) -> MeshInstance3D:
	## This function adds a round bar from one point to another (columns, branches, masts)
	var along := to - from
	var up := along.normalized()
	var side := up.cross(Vector3.FORWARD)
	if side.length() < 0.01:
		side = up.cross(Vector3.RIGHT)
	side = side.normalized()
	var basis := Basis(side, up, side.cross(up))
	return cylinder(item_name, (from + to) / 2.0, radius, along.length(), material, solid, -1.0, 16, basis)


func sphere(item_name: String, center: Vector3, radius: float, material: String, squash: float = 1.0) -> MeshInstance3D:
	## This function adds a sphere (lamps, beacons), squashed flat if squash < 1
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0 * squash
	mesh.radial_segments = 24
	mesh.rings = 12
	return _mesh(item_name, mesh, material, Transform3D(Basis(), center))


func many(item_name: String, mesh: Mesh, material: String, spots: Array) -> MultiMeshInstance3D:
	## This function draws one mesh at many spots in one go (lights, mullions, stripes)
	# spots: Array of Transform3D
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = spots.size()
	for i in spots.size():
		multi.set_instance_transform(i, spots[i])
	var node := MultiMeshInstance3D.new()
	node.name = item_name
	node.multimesh = multi
	node.material_override = mat(material)
	add_child(node)
	return node


func label(item_name: String, text: String, center: Vector3, size: float, color: Color, basis: Basis = Basis(), glow: bool = true) -> Label3D:
	## This function adds flat text in the world (signs, runway numbers)
	# size: letter height in metres
	var node := Label3D.new()
	node.name = item_name
	node.text = text
	node.pixel_size = size / 64.0
	node.font_size = 64
	node.outline_size = 0
	node.modulate = color
	node.shaded = not glow
	node.double_sided = false
	node.transform = Transform3D(basis, center)
	add_child(node)
	return node


func lamp(item_name: String, center: Vector3, color: Color, energy: float, reach: float, shadows: bool = false) -> OmniLight3D:
	## This function adds a real light (keep these few: each one costs)
	var light := OmniLight3D.new()
	light.name = item_name
	light.position = center
	light.light_color = color
	light.light_energy = energy
	light.omni_range = reach
	light.omni_attenuation = 1.2
	light.shadow_enabled = shadows
	light.distance_fade_enabled = true
	light.distance_fade_begin = 120.0
	light.distance_fade_length = 40.0
	add_child(light)
	return light


func add_shape(shape: Shape3D, where: Transform3D) -> void:
	## This function adds collision to the piece's static body
	var col := CollisionShape3D.new()
	col.shape = shape
	col.transform = where
	_body.add_child(col)


func _mesh(item_name: String, mesh: Mesh, material: String, where: Transform3D) -> MeshInstance3D:
	## This function adds a mesh node with a shared material
	var node := MeshInstance3D.new()
	node.name = item_name
	node.mesh = mesh
	node.material_override = mat(material)
	node.transform = where
	if material.begins_with("glass"):
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF # light comes in through windows
	add_child(node)
	return node
