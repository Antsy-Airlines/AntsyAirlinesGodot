extends Node3D
## Airport loading decor: guide signs, a tinted crate zone and route marks that show players where the crates are
## and where they go (the plane's cargo ramp).
## Local visuals only: it adds no collision, leaves the cargo alone, and hides once the plane leaves the stand.
## Sits directly under the airport; skipped on a headless computer (the server and tests).

# Declaring Default/Const variables
const PAD_CENTER := Vector3(-95.0, 0.05, -12.5) # metres, airport space: middle of the crate zone
const PAD_SIZE := Vector2(10.0, 8.0) # metres: crate zone width (x) and length (z)
const EDGE_WIDTH := 0.12 # metres: how wide the gold zone edges are
const ROUTE_MARKS := 3 # how many arrow marks point from the zone toward the plane
const ROUTE_STEP := 0.7 # metres between two route marks
const CRATE_SIGN_HEIGHT := 3.7 # metres above the first crate the objective sign floats
const RAMP_SIGN_HEIGHT := 3.3 # metres above the ramp's reach point the second sign floats
const SUBTITLE_DROP := 0.75 # metres under a sign its hint line sits
const LABEL_PIXEL := 0.0065 # metres per font pixel for the signs
const ZONE_COLOR := Color(0.06, 0.33, 0.60, 0.20) # see-through blue crate zone
const EDGE_COLOR := Color(0.97, 0.69, 0.14, 0.92) # gold zone edges
const ROUTE_COLOR := Color(0.12, 0.73, 0.87, 0.78) # cyan route marks
const LIGHT_COLOR := Color(1.0, 0.80, 0.49) # warm light over the crates
const LIGHT_HEIGHT := 5.0 # metres above the first crate the light hangs
const LIGHT_ENERGY := 0.65 # light brightness
const LIGHT_RANGE := 13.0 # metres the light reaches


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# Guard case for a headless computer: nobody sees it
	if DisplayServer.get_name() == "headless":
		return

	# Guard case for not being under an airport with crates and a cargo ramp
	var airport := get_parent() as Node3D
	if airport == null:
		return
	var crate := airport.get_node_or_null("Cargo/Crates/Crate1") as Node3D
	var ramp := airport.get_node_or_null("Plane/Doors/CargoDoor/OutsideReach") as Node3D
	if crate == null or ramp == null:
		return

	_build_zone()
	_build_signs(crate, ramp)
	_build_light(crate)

	# showing it only while the plane is parked
	var takeoff := airport.get_node_or_null("Takeoff") as Takeoff
	if takeoff != null:
		takeoff.phase_changed.connect(_on_takeoff_changed)
		visible = takeoff.phase == Takeoff.Phase.PARKED


func _build_zone() -> void:
	## This function lays out the tinted crate zone, its gold edges and the route marks toward the plane
	var zone := _material(ZONE_COLOR)
	var edge := _material(EDGE_COLOR)
	var route := _material(ROUTE_COLOR)
	var half := PAD_SIZE / 2.0

	_box("CrateZoneTint", PAD_CENTER, Vector3(PAD_SIZE.x, 0.025, PAD_SIZE.y), zone)

	# the two edges along z, then the two along x
	for x in [PAD_CENTER.x - half.x, PAD_CENTER.x + half.x]:
		_box("CrateZoneEdge", Vector3(x, 0.08, PAD_CENTER.z), Vector3(EDGE_WIDTH, 0.025, PAD_SIZE.y), edge)
	for z in [PAD_CENTER.z - half.y, PAD_CENTER.z + half.y]:
		_box("CrateZoneEdge", Vector3(PAD_CENTER.x, 0.08, z), Vector3(PAD_SIZE.x, 0.025, EDGE_WIDTH), edge)

	# route marks leaving the zone's plane-side edge
	for i in range(ROUTE_MARKS):
		var at := Vector3(PAD_CENTER.x + half.x + float(i) * ROUTE_STEP, 0.13, PAD_CENTER.z)
		_box("RouteMark", at, Vector3(0.36, 0.025, 0.09), route)


func _build_signs(crate: Node3D, ramp: Node3D) -> void:
	## This function floats the two objective signs: one over the crates, one over the cargo ramp
	# crate: the first crate (the sign goes over it)
	# ramp: the ramp's outside reach point
	var crate_sign := crate.global_position + Vector3.UP * CRATE_SIGN_HEIGHT
	_label("CrateObjective", "01  PICK UP THE CARGO", to_local(crate_sign), 48, WorldLabel.Kind.SIGN)
	_label("CrateHint", "LIGHT: 1 PLAYER   /   HEAVY: 2 PLAYERS", to_local(crate_sign + Vector3.DOWN * SUBTITLE_DROP), 24, WorldLabel.Kind.LABEL)

	var door_sign := ramp.global_position + Vector3.UP * RAMP_SIGN_HEIGHT
	_label("RampObjective", "02  LOAD INTO THE AIRCRAFT", to_local(door_sign), 48, WorldLabel.Kind.SIGN)
	_label("RampHint", "CARRY THE CRATES TO THE REAR RAMP", to_local(door_sign + Vector3.DOWN * SUBTITLE_DROP), 24, WorldLabel.Kind.LABEL)


func _build_light(crate: Node3D) -> void:
	## This function hangs a warm light over the crates
	# crate: the first crate (the light goes over it)
	var light := OmniLight3D.new()
	light.position = to_local(crate.global_position + Vector3.UP * LIGHT_HEIGHT)
	light.light_color = LIGHT_COLOR
	light.light_energy = LIGHT_ENERGY
	light.omni_range = LIGHT_RANGE
	add_child(light)


func _on_takeoff_changed(new_phase: int) -> void:
	## This function hides the decor once the plane leaves the stand
	# new_phase: the takeoff's new Phase
	visible = new_phase == Takeoff.Phase.PARKED


func _material(color: Color) -> StandardMaterial3D:
	## This function makes a plain material, see-through if the colour is
	# color: the albedo colour (alpha under 1 turns on transparency)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.7
	if color.a < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return mat


func _box(item_name: String, place: Vector3, dimensions: Vector3, mat: Material) -> void:
	## This function adds a flat box mesh that casts no shadow
	# item_name: the node's name
	# place: its centre, in this node's space
	# dimensions: its size in metres
	# mat: its material
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	mesh.material = mat
	var part := MeshInstance3D.new()
	part.name = item_name
	part.mesh = mesh
	part.position = place
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)


func _label(item_name: String, words: String, place: Vector3, size: int, kind: WorldLabel.Kind) -> void:
	## This function adds a billboard sign
	# item_name: the node's name
	# words: what it says
	# place: where it floats, in this node's space
	# size: font size (px, a multiple of 8 so the pixel font stays crisp)
	# kind: the sign's colour (amber titles, off-white lines under them)
	var label := WorldLabel.new()
	label.kind = kind
	label.name = item_name
	label.text = words
	label.font_size = size
	label.pixel_size = LABEL_PIXEL
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.sharp = true # drawn crisp over the pixelated view
	label.position = place
	add_child(label)
