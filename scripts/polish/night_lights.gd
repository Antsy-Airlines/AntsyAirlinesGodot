extends Node3D
## The lights that only come on for a night flight (the Weather node makes this when the forecast says night):
## - the plane's navigation lights: red on the left wingtip, green on the right, white on the tail, a red beacon
##   on top that pulses, and white wingtip strobes that double-flash once the plane is rolling
## - floodlights on poles around the parked plane, so the crew can see the crates while loading
## - edge lights down both sides of the runways for the takeoff
## The floodlights stand on the ground and the runway lights on the runways, so they slide away and hide with
## the rest of the airport on takeoff. The plane's lights ride with the plane. Local visuals only.

# Declaring Default/Const variables
const AISLE_X := -1.32 # plane space: the middle of the cabin
const PORT_TIP := Vector3(19.95, -0.9, -3.0) # plane space: left wingtip (the plane faces +z, so left is +x)
const STARBOARD_TIP := Vector3(-22.6, -0.9, -3.0) # plane space: right wingtip
const TAIL := Vector3(-1.32, 3.0, -20.4) # plane space: top of the tail
const BEACON := Vector3(-1.32, 2.95, -1.0) # plane space: on the roof
const NAV_RED := Color(1.0, 0.08, 0.05)
const NAV_GREEN := Color(0.1, 1.0, 0.3)
const NAV_WHITE := Color(1.0, 0.97, 0.92)
const SODIUM := Color(1.0, 0.78, 0.5) # floodlight orange-white
const RUNWAY_EDGE := Color(1.0, 0.92, 0.7)
const FLOOD_SPOTS := [Vector3(-16.0, 0.0, -12.0), Vector3(16.0, 0.0, 6.0), Vector3(-14.0, 0.0, 18.0)] # plane space, on the ground
const FLOOD_HEIGHT := 13.0 # metres up the pole
const RUNWAY_LIGHT_GAP := 30.0 # metres between edge lights

# Declaring tracking variables
var strobes: Array[OmniLight3D] = [] # wingtip strobes, for tests
var beacon: OmniLight3D
var floodlights: Array[SpotLight3D] = []
var runway_lights: Array[MultiMeshInstance3D] = []
var _plane: Node3D
var _takeoff: Node
var _time: float = 0.0
var _glow_cache: Dictionary = {} # color -> glowing bulb material
var _placed: Array[Node3D] = [] # every light we put on the plane, ground and runways (they live outside this node)


func setup(plane: Node3D, runways: Node3D, ground: Node3D, takeoff: Node) -> void:
	## This function builds every light (called once, before this is added to the tree)
	# plane: gets the navigation lights
	# runways: edge lights go along each runway piece in it
	# ground: the floodlight poles stand on it, around where the plane is parked now
	# takeoff: its .phase turns the strobes on once the plane is rolling
	_plane = plane
	_takeoff = takeoff
	if plane != null:
		_make_nav_lights()
	if ground != null and plane != null:
		_make_floodlights(ground)
	if runways != null:
		_make_runway_lights(runways)


func set_on(on: bool) -> void:
	## This function shows or hides every night light
	visible = on
	for node in _placed:
		node.visible = on
	set_process(on)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	_time += delta
	# the beacon pulses about once a second
	if beacon != null:
		beacon.light_energy = 2.2 * pow(maxf(sin(_time * TAU * 0.9), 0.0), 6.0)
		_bulb_of(beacon).visible = beacon.light_energy > 0.2

	# the strobes double-flash every 1.2 s once the plane is rolling
	var rolling = _takeoff != null and int(_takeoff.get("phase")) > 0
	var beat := fmod(_time, 1.2)
	var flash := rolling and (beat < 0.05 or (beat > 0.12 and beat < 0.17))
	for strobe in strobes:
		strobe.visible = flash
		_bulb_of(strobe).visible = flash


func _add(parent: Node, node: Node3D) -> void:
	## This function puts one of our lights somewhere in the airport and remembers it
	parent.add_child(node)
	_placed.append(node)


func _bulb_of(light: Node3D) -> Node3D:
	return light.get_child(0) as Node3D


func _glow(color: Color, strength: float = 5.0) -> StandardMaterial3D:
	## This function gives a bright, unlit bulb material (glows with the scene's bloom)
	var key := [color, strength]
	if not _glow_cache.has(key):
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(color.r * strength, color.g * strength, color.b * strength)
		_glow_cache[key] = mat
	return _glow_cache[key]


func _bulb(radius: float, mat: Material) -> MeshInstance3D:
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = 8
	sphere.rings = 4
	var bulb := MeshInstance3D.new()
	bulb.mesh = sphere
	bulb.material_override = mat
	bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return bulb


func _nav_light(light_name: String, spot: Vector3, color: Color, energy: float, reach: float) -> OmniLight3D:
	## This function puts a small light with a glowing bulb on the plane
	var light := OmniLight3D.new()
	light.name = light_name
	light.position = spot
	light.light_color = color
	light.light_energy = energy
	light.omni_range = reach
	light.add_child(_bulb(0.12, _glow(color)))
	_add(_plane, light)
	return light


func _make_nav_lights() -> void:
	_nav_light("NavLeft", PORT_TIP, NAV_RED, 1.2, 4.0)
	_nav_light("NavRight", STARBOARD_TIP, NAV_GREEN, 1.2, 4.0)
	_nav_light("NavTail", TAIL, NAV_WHITE, 0.8, 3.0)
	beacon = _nav_light("Beacon", BEACON, NAV_RED, 2.2, 7.0)
	for tip in [PORT_TIP, STARBOARD_TIP]:
		var strobe := _nav_light("Strobe", tip + Vector3(0, 0, -0.35), NAV_WHITE, 6.0, 14.0)
		strobe.visible = false
		strobes.append(strobe)


func _make_floodlights(ground: Node3D) -> void:
	## This function stands floodlight poles around the parked plane, each lamp aimed at the plane
	var parked := _plane.global_transform
	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.32, 0.33, 0.35)
	pole_mat.metallic = 0.5
	pole_mat.roughness = 0.5
	for spot in FLOOD_SPOTS:
		var foot: Vector3 = parked * spot
		foot.y = ground.global_position.y
		var lamp_at := foot + Vector3(0, FLOOD_HEIGHT, 0)

		var pole := MeshInstance3D.new()
		pole.name = "FloodPole"
		var cylinder := CylinderMesh.new()
		cylinder.top_radius = 0.12
		cylinder.bottom_radius = 0.18
		cylinder.height = FLOOD_HEIGHT
		cylinder.material = pole_mat
		pole.mesh = cylinder
		_add(ground, pole)
		pole.global_position = foot + Vector3(0, FLOOD_HEIGHT * 0.5, 0)

		var light := SpotLight3D.new()
		light.name = "Floodlight"
		light.light_color = SODIUM
		light.light_energy = 6.0
		light.spot_range = 45.0
		light.spot_angle = 48.0
		light.spot_attenuation = 0.8
		light.shadow_enabled = floodlights.is_empty() # one shadow caster is enough for the mood
		var head := _bulb(0.35, _glow(SODIUM, 4.0))
		light.add_child(head)
		_add(ground, light)
		var aim := parked.origin
		aim.y = foot.y
		light.global_transform = Transform3D(Basis.looking_at(aim - lamp_at), lamp_at)
		floodlights.append(light)


func _make_runway_lights(runways: Node3D) -> void:
	## This function lines both edges of every runway piece with small glowing lights (one MultiMesh per piece)
	var bulb := SphereMesh.new()
	bulb.radius = 0.25
	bulb.height = 0.5
	bulb.radial_segments = 6
	bulb.rings = 3
	bulb.material = _glow(RUNWAY_EDGE, 6.0)
	for piece in runways.get_children():
		if not piece is Node3D:
			continue
		var box := _bounds(piece)
		if box.size == Vector3.ZERO:
			continue
		# the long side is the runway's length
		var along_x := box.size.x > box.size.z
		var length := box.size.x if along_x else box.size.z
		var count := int(length / RUNWAY_LIGHT_GAP) + 1
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = bulb
		multi.instance_count = count * 2
		var lights := MultiMeshInstance3D.new()
		lights.name = "RunwayEdgeLights"
		lights.multimesh = multi
		lights.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_add(runways, lights)
		lights.global_transform = Transform3D.IDENTITY
		var top := box.position.y + box.size.y + 0.2
		for i in count:
			var t := box.position + (Vector3(i * RUNWAY_LIGHT_GAP, 0, 0) if along_x else Vector3(0, 0, i * RUNWAY_LIGHT_GAP))
			var edge_a := Vector3(t.x, top, t.z) if along_x else Vector3(box.position.x, top, t.z)
			var edge_b := Vector3(t.x, top, box.end.z) if along_x else Vector3(box.end.x, top, t.z)
			if along_x:
				edge_a.z = box.position.z
			multi.set_instance_transform(i * 2, Transform3D(Basis(), lights.to_local(edge_a)))
			multi.set_instance_transform(i * 2 + 1, Transform3D(Basis(), lights.to_local(edge_b)))
		runway_lights.append(lights)


func _bounds(node: Node3D) -> AABB:
	## This function gives the world box around every mesh under a node
	var box := AABB()
	var first := true
	for mesh in node.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = mesh.global_transform * mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	if node is MeshInstance3D:
		var own: AABB = node.global_transform * node.get_aabb()
		box = own if first else box.merge(own)
	return box
