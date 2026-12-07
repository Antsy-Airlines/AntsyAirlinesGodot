@tool
extends AirportBuilder
## The runway, its taxiway and the apron paint, laid out like a real (if small) airfield: threshold "piano keys",
## runway numbers, a dashed centreline, touchdown and aiming-point bars, edge lines and edge lights, an approach
## light row, a parallel taxiway with yellow centreline and blue edge lights, hold-short bars, and a yellow lead-in
## line with a stop bar and a red safety box at our plane's stand. A windsock sways by the runway.
## All of it is paint a few centimetres thick on the ground (no collision needed: the ground is already solid).
## Our plane lines up at RunwayStart (x 130, z 250) and rolls towards -z, so the south end is runway 36.

# Declaring Default/Const variables
const CENTER_X := 130.0 # runway centreline
const WIDTH := 45.0
const SOUTH_END := 270.0 # paved ends (the thresholds are a little in from these)
const NORTH_END := -540.0
const THRESHOLD_IN := 8.0 # metres from the paved end to the threshold
const PAVE_Y := 0.04 # top of the runway asphalt (the apron is at 0.01)
const PAINT_Y := 0.046 # paint sits just on top
const TAXI_X := 85.0 # parallel taxiway centreline
const TAXI_WIDTH := 18.0
const TAXI_SOUTH := 270.0
const TAXI_NORTH := -170.0
const LINKS := [250.0, -140.0] # taxiway to runway links (z of their centrelines)
const STAND_NOSE := Vector3(-27.6, 0.0, -42.52) # where our parked plane's nose wheel stops
const STAND_Z := -42.52 # our plane's centreline on the apron
const WINDSOCK := Vector3(172.0, 0.0, 215.0)

# Declaring tracking variables
var _sock: Node3D # the windsock's swinging part (null until built)
var _time: float = 0.0 # seconds, for the windsock's sway


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	# the windsock swings a little in the breeze (looks only)
	if _sock == null:
		return
	_time += delta
	_sock.rotation = Vector3(sin(_time * 1.3) * 0.05, 0.6 + sin(_time * 0.4) * 0.25, -0.12 + sin(_time * 2.1) * 0.04)


func _build() -> void:
	## This function lays out the runway, the taxiway, the stand and the windsock
	_runway()
	_taxiway()
	_stand()
	_lights()
	_windsock()


func _stripe(spots: Array, center: Vector3, size: Vector2, yaw: float = 0.0) -> void:
	## This function adds one painted rectangle to a list of paint spots
	# center: middle of the stripe on the ground
	# size: width (x) and length (z) before turning
	# yaw: turn around up, in radians
	spots.append(Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(size.x, 1.0, size.y)), Vector3(center.x, PAINT_Y, center.z)))


func _paint(item_name: String, spots: Array, color: String) -> void:
	## This function draws a list of painted rectangles in one go
	var mesh := BoxMesh.new()
	mesh.size = Vector3(1.0, 0.008, 1.0)
	var node = many(item_name, mesh, color, spots)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _runway() -> void:
	## This function paves the runway and paints it
	var length = SOUTH_END - NORTH_END
	var mid_z = (SOUTH_END + NORTH_END) / 2.0
	var asphalt = box("RunwayAsphalt", Vector3(CENTER_X, PAVE_Y / 2.0, mid_z), Vector3(WIDTH, PAVE_Y, length), "asphalt")
	asphalt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# shoulders and blast pads, a lighter, rougher surface
	for side in [-1.0, 1.0]:
		box("Shoulder", Vector3(CENTER_X + side * (WIDTH / 2.0 + 3.5), PAVE_Y / 2.0 - 0.005, mid_z), Vector3(7.0, PAVE_Y - 0.01, length), "concrete_dark").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for end in [[SOUTH_END, 1.0], [NORTH_END, -1.0]]:
		box("BlastPad", Vector3(CENTER_X, PAVE_Y / 2.0 - 0.005, end[0] + end[1] * 15.0), Vector3(WIDTH, PAVE_Y - 0.01, 30.0), "concrete_dark").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var white := []
	var yellow := []
	var south_t = SOUTH_END - THRESHOLD_IN # runway 36 threshold (planes roll towards -z)
	var north_t = NORTH_END + THRESHOLD_IN # runway 18 threshold
	# edge lines, the whole way
	for side in [-1.0, 1.0]:
		_stripe(white, Vector3(CENTER_X + side * (WIDTH / 2.0 - 0.6), 0, (south_t + north_t) / 2.0), Vector2(0.9, south_t - north_t))
	for t in [[south_t, -1.0], [north_t, 1.0]]: # t[1]: which way is "into the runway" from this threshold
		var z0 = t[0]
		var into = t[1]
		# threshold bar and piano keys (six each side of the centreline)
		_stripe(white, Vector3(CENTER_X, 0, z0), Vector2(WIDTH - 1.2, 1.8))
		for i in 6:
			for side in [-1.0, 1.0]:
				var x = CENTER_X + side * (3.0 + i * 3.4)
				_stripe(white, Vector3(x, 0, z0 + into * 21.0), Vector2(1.8, 30.0))
		# touchdown zone pairs and the aiming point blocks
		for d in [75.0, 225.0]:
			for side in [-1.0, 1.0]:
				for k in 2:
					_stripe(white, Vector3(CENTER_X + side * (6.0 + k * 3.0), 0, z0 + into * (d + 11.0)), Vector2(1.8, 22.0))
		for side in [-1.0, 1.0]:
			_stripe(white, Vector3(CENTER_X + side * 8.5, 0, z0 + into * 165.0), Vector2(9.0, 45.0))
		# chevrons on the blast pad, beyond the paved end
		for k in 3:
			var cz = z0 - into * (THRESHOLD_IN + 8.0 + k * 8.0)
			for side in [-1.0, 1.0]:
				_stripe(yellow, Vector3(CENTER_X + side * 9.0, 0, cz + into * 4.0), Vector2(1.2, 22.0), -side * into * 1.1)
	# the dashed centreline, between the numbers
	var z = south_t - 60.0
	while z > north_t + 60.0:
		_stripe(white, Vector3(CENTER_X, 0, z - 15.0), Vector2(0.9, 30.0))
		z -= 50.0
	_paint("RunwayPaint", white, "paint_white")
	_paint("BlastPadPaint", yellow, "paint_yellow")
	# runway numbers: read by a pilot rolling in from each end
	var flat_36 = Basis(Vector3.RIGHT, -PI / 2.0) # lying on the ground, top of the text towards -z
	var flat_18 = Basis(Vector3.UP, PI) * flat_36
	label("Number36", "36", Vector3(CENTER_X, PAINT_Y + 0.01, south_t - 47.0), 12.0, Color(0.95, 0.95, 0.92), flat_36, false)
	label("Number18", "18", Vector3(CENTER_X, PAINT_Y + 0.01, north_t + 47.0), 12.0, Color(0.95, 0.95, 0.92), flat_18, false)


func _taxiway() -> void:
	## This function paves the parallel taxiway and its links to the runway, with yellow paint
	var yellow := []
	var length = TAXI_SOUTH - TAXI_NORTH
	var mid_z = (TAXI_SOUTH + TAXI_NORTH) / 2.0
	box("TaxiwayAsphalt", Vector3(TAXI_X, PAVE_Y / 2.0 - 0.003, mid_z), Vector3(TAXI_WIDTH, PAVE_Y - 0.006, length), "asphalt").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_stripe(yellow, Vector3(TAXI_X, 0, mid_z), Vector2(0.3, length))
	var link_len = CENTER_X - WIDTH / 2.0 - (TAXI_X + TAXI_WIDTH / 2.0)
	var link_x = TAXI_X + TAXI_WIDTH / 2.0 + link_len / 2.0
	for lz in LINKS:
		box("LinkAsphalt", Vector3(link_x, PAVE_Y / 2.0 - 0.003, lz), Vector3(link_len + 1.0, PAVE_Y - 0.006, TAXI_WIDTH), "asphalt").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_stripe(yellow, Vector3((TAXI_X + CENTER_X) / 2.0, 0, lz), Vector2(CENTER_X - TAXI_X, 0.3), PI / 2.0)
		# hold-short: two solid lines on the taxiway side, two dashed on the runway side
		var hx = CENTER_X - WIDTH / 2.0 - 8.0
		for k in 2:
			_stripe(yellow, Vector3(hx - 2.0 - k * 0.6, 0, lz), Vector2(0.3, TAXI_WIDTH - 1.0))
			var dz = lz - TAXI_WIDTH / 2.0 + 1.5
			while dz < lz + TAXI_WIDTH / 2.0 - 1.0:
				_stripe(yellow, Vector3(hx + k * 0.6, 0, dz), Vector2(0.3, 1.0))
				dz += 2.0
	_paint("TaxiwayPaint", yellow, "paint_yellow")


func _stand() -> void:
	## This function paints our plane's stand: the lead-in line from the taxiway, the stop bar and the safety box
	var yellow := []
	var red := []
	var start_x = TAXI_X - TAXI_WIDTH / 2.0
	_stripe(yellow, Vector3((start_x + STAND_NOSE.x) / 2.0, 0, STAND_Z), Vector2(start_x - STAND_NOSE.x, 0.3), PI / 2.0)
	# a curve joining the lead-in line to the taxiway centreline
	for i in 8:
		var a0 = PI / 2.0 * i / 8.0
		var a1 = PI / 2.0 * (i + 1) / 8.0
		var r = TAXI_WIDTH / 2.0
		var p0 = Vector3(start_x + r * sin(a0), 0, STAND_Z - r + r * cos(a0))
		var p1 = Vector3(start_x + r * sin(a1), 0, STAND_Z - r + r * cos(a1))
		_stripe(yellow, (p0 + p1) / 2.0, Vector2(0.3, p0.distance_to(p1) + 0.1), atan2(p1.x - p0.x, p1.z - p0.z))
	_stripe(yellow, Vector3(STAND_NOSE.x, 0, STAND_Z), Vector2(0.5, 4.0)) # the stop bar
	# the red safety box around the plane (ground equipment waits outside it)
	var box_east = -20.0
	var box_west = -62.0
	var box_n = -62.0
	var box_s = -23.0
	var dash_z = box_n
	while dash_z < box_s:
		for x in [box_east, box_west]:
			_stripe(red, Vector3(x, 0, dash_z + 1.0), Vector2(0.25, 2.0))
		dash_z += 4.0
	var dash_x = box_west
	while dash_x < box_east:
		for bz in [box_n, box_s]:
			_stripe(red, Vector3(dash_x + 1.0, 0, bz), Vector2(2.0, 0.25))
		dash_x += 4.0
	_paint("StandLine", yellow, "paint_yellow")
	_paint("StandSafety", red, "paint_red")
	label("StandNumber", "A1", Vector3(STAND_NOSE.x + 6.0, PAINT_Y + 0.01, STAND_Z), 3.5, Color(0.96, 0.75, 0.1), Basis(Vector3.UP, PI / 2.0) * Basis(Vector3.RIGHT, -PI / 2.0), false)


func _lights() -> void:
	## This function adds the runway, threshold, approach and taxiway lights (glowing caps on short posts)
	var cap := SphereMesh.new()
	cap.radius = 0.22
	cap.height = 0.3
	var stalk := CylinderMesh.new()
	stalk.top_radius = 0.06
	stalk.bottom_radius = 0.08
	stalk.height = 0.35
	var white := []
	var green := []
	var red := []
	var blue := []
	var posts := []
	var add = func(list: Array, p: Vector3) -> void:
		list.append(Transform3D(Basis(), p + Vector3.UP * 0.4))
		posts.append(Transform3D(Basis(), p + Vector3.UP * 0.18))
	var z = SOUTH_END - THRESHOLD_IN
	while z > NORTH_END + THRESHOLD_IN:
		for side in [-1.0, 1.0]:
			add.call(white, Vector3(CENTER_X + side * (WIDTH / 2.0 + 1.5), 0, z))
		z -= 30.0
	for x in range(-20, 21, 3):
		add.call(green, Vector3(CENTER_X + x, 0, SOUTH_END - THRESHOLD_IN + 1.0)) # 36's threshold
		add.call(red, Vector3(CENTER_X + x, 0, NORTH_END + THRESHOLD_IN - 1.0)) # 36's far end
	# approach lights: crossbars beyond the south end, leading in to runway 36
	for k in 6:
		var az = SOUTH_END + 25.0 + k * 15.0
		for x in [-6.0, -3.0, 0.0, 3.0, 6.0]:
			add.call(white, Vector3(CENTER_X + x, 0, az))
	# taxiway edge lights
	z = TAXI_SOUTH
	while z > TAXI_NORTH:
		for side in [-1.0, 1.0]:
			var tx = TAXI_X + side * (TAXI_WIDTH / 2.0 + 0.8)
			var at_link = LINKS.any(func(lz): return absf(z - lz) < TAXI_WIDTH / 2.0 + 1.0)
			if not (side > 0.0 and at_link):
				add.call(blue, Vector3(tx, 0, z))
		z -= 20.0
	many("EdgeLights", cap, "light_white", white).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	many("ThresholdLights", cap, "light_green", green).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	many("EndLights", cap, "light_red", red).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	many("TaxiLights", cap, "light_blue", blue).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	many("LightPosts", stalk, "brand_yellow", posts).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _windsock() -> void:
	## This function builds the windsock: a striped orange-and-white cone on a pole, swaying in the breeze
	post("WindsockPole", WINDSOCK, WINDSOCK + Vector3.UP * 8.0, 0.12, "white_metal")
	cylinder("WindsockBase", WINDSOCK + Vector3.UP * 0.2, 1.2, 0.4, "concrete_dark", true)
	_sock = Node3D.new()
	_sock.name = "WindsockSock"
	_sock.position = WINDSOCK + Vector3.UP * 7.8
	add_child(_sock)
	var stripes := 5
	for i in stripes:
		var r0 = lerpf(0.55, 0.3, float(i) / stripes)
		var r1 = lerpf(0.55, 0.3, float(i + 1) / stripes)
		var piece := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = r0
		cone.bottom_radius = r1
		cone.height = 0.75
		cone.cap_top = false
		cone.cap_bottom = false
		piece.mesh = cone
		piece.material_override = mat("paint_red" if i % 2 == 0 else "paint_white")
		piece.transform = Transform3D(Basis(Vector3.BACK, -PI / 2.0), Vector3(0.4 + i * 0.75, 0, 0))
		_sock.add_child(piece)
