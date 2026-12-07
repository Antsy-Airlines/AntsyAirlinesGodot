@tool
extends AirportBuilder
## The gate: a glass pier walks out of the terminal's front, rising gently to cabin height on slim columns, to a
## round rotunda; from there a telescoping jet bridge reaches across to the plane's front right door, its cab
## sealed against the fuselage with a rubber canopy. All of it can be walked, so the crew can board like passengers.
## The plane leaves by jumping to the runway behind a fade, so the bridge never has to pull back.

# Declaring Default/Const variables
const FLOOR_Y := 0.42 # terminal floor, where the pier starts
const CABIN_Y := 2.82 # the plane's door sill (its cabin floor is 2.80)
const PIER_START := -75.5 # the terminal's glass front
const PIER_LEVEL := -52.0 # where the pier's ramp reaches cabin height
const PIER_Z := -15.0 # middle of the pier
const PIER_WIDTH := 4.0 # inside width of the pier
const PIER_HEIGHT := 3.0 # inside height of the pier
const ROTUNDA := Vector3(-31.45, 0.0, -15.0) # the round room the bridge turns on (x lines up with the door)
const ROTUNDA_RADIUS := 3.4
const DOOR_FACE_Z := -39.87 # outside face of the plane's front right door
const BRIDGE_WIDTH := 2.8 # inside width of the bridge tunnel
const BRIDGE_HEIGHT := 2.7


func floor_at(x: float) -> float:
	## This function gives the height of the pier floor at a point along it
	# x: map x between PIER_START and the rotunda
	return lerpf(FLOOR_Y, CABIN_Y, clampf((x - PIER_START) / (PIER_LEVEL - PIER_START), 0.0, 1.0))


func _build() -> void:
	## This function builds the pier, the rotunda and the bridge
	_pier()
	_rotunda()
	_bridge()
	_signs()


func _pier() -> void:
	## This function builds the glass pier: a ramp up to cabin height, then level to the rotunda
	var end_x = ROTUNDA.x - ROTUNDA_RADIUS + 0.2
	var stretches = [[PIER_START, PIER_LEVEL], [PIER_LEVEL, end_x]]
	var half = PIER_WIDTH / 2.0
	for s in stretches:
		var a = Vector3(s[0], floor_at(s[0]), PIER_Z)
		var b = Vector3(s[1], floor_at(s[1]), PIER_Z)
		# the floor (carpet on a concrete deck), solid
		between("PierDeck", a + Vector3.DOWN * 0.25, b + Vector3.DOWN * 0.25, PIER_WIDTH + 0.6, 0.5, "concrete", true)
		between("PierCarpet", a + Vector3.UP * 0.01, b + Vector3.UP * 0.01, PIER_WIDTH, 0.02, "brand_blue")
		for side in [-1.0, 1.0]:
			var off = Vector3(0, 0, side * (half + 0.1))
			# glass walls with a steel kerb and handrail, solid to stop players and crates
			between("PierGlass", a + off + Vector3.UP * (PIER_HEIGHT / 2.0 + 0.3), b + off + Vector3.UP * (PIER_HEIGHT / 2.0 + 0.3), 0.06, PIER_HEIGHT - 0.6, "glass", true)
			between("PierKerb", a + off + Vector3.UP * 0.15, b + off + Vector3.UP * 0.15, 0.2, 0.3, "white_metal")
			between("PierRail", a + off + Vector3(0, 1.0, -side * 0.1), b + off + Vector3(0, 1.0, -side * 0.1), 0.06, 0.06, "steel")
			between("PierHeader", a + off + Vector3.UP * (PIER_HEIGHT - 0.1), b + off + Vector3.UP * (PIER_HEIGHT - 0.1), 0.2, 0.25, "white_metal")
		# the roof: aluminium over a timber ceiling, with a strip light
		between("PierRoof", a + Vector3.UP * (PIER_HEIGHT + 0.15), b + Vector3.UP * (PIER_HEIGHT + 0.15), PIER_WIDTH + 1.0, 0.3, "white_metal")
		between("PierCeiling", a + Vector3.UP * (PIER_HEIGHT - 0.02), b + Vector3.UP * (PIER_HEIGHT - 0.02), PIER_WIDTH, 0.04, "wood")
		between("PierStrip", a + Vector3.UP * (PIER_HEIGHT - 0.06), b + Vector3.UP * (PIER_HEIGHT - 0.06), 0.2, 0.03, "light_warm")
	# frames across the pier every few metres (the glass panes' joints)
	var frame := BoxMesh.new()
	frame.size = Vector3(0.12, 1.0, 0.14)
	var frames := []
	var x = PIER_START + 3.0
	while x < end_x:
		var y = floor_at(x)
		for side in [-1.0, 1.0]:
			frames.append(Transform3D(Basis.from_scale(Vector3(1, PIER_HEIGHT, 1)), Vector3(x, y + PIER_HEIGHT / 2.0, PIER_Z + side * (half + 0.1))))
		x += 3.0
	many("PierFrames", frame, "steel", frames)
	# slim concrete columns under the raised part, with steel caps
	x = -64.0
	while x < end_x - 2.0:
		var top = floor_at(x) - 0.5
		if top > 0.6:
			cylinder("PierColumn", Vector3(x, top / 2.0, PIER_Z), 0.35, top, "concrete", true)
			box("PierColumnCap", Vector3(x, top - 0.1, PIER_Z), Vector3(0.9, 0.2, PIER_WIDTH - 0.5), "dark_steel")
		x += 7.0


func _rotunda() -> void:
	## This function builds the rotunda: a round glass room on a column, open towards the pier and the bridge
	var c = ROTUNDA
	cylinder("RotundaColumn", c + Vector3(0, (CABIN_Y - 0.5) / 2.0, 0), 0.9, CABIN_Y - 0.5, "concrete", true)
	cylinder("RotundaFloor", c + Vector3(0, CABIN_Y - 0.25, 0), ROTUNDA_RADIUS, 0.5, "concrete", true)
	cylinder("RotundaCarpet", c + Vector3(0, CABIN_Y + 0.01, 0), ROTUNDA_RADIUS - 0.2, 0.02, "brand_blue")
	cylinder("RotundaRoof", c + Vector3(0, CABIN_Y + PIER_HEIGHT + 0.15, 0), ROTUNDA_RADIUS + 0.4, 0.3, "white_metal")
	cylinder("RotundaLight", c + Vector3(0, CABIN_Y + PIER_HEIGHT - 0.05, 0), 1.0, 0.04, "light_warm")
	# the wall: glass panes all round, leaving gaps west (to the pier) and north (to the bridge)
	var panes := 16
	for i in panes:
		var angle = TAU * (float(i) + 0.5) / panes
		var dir = Vector3(cos(angle), 0, sin(angle))
		if dir.x < -0.75 or dir.z < -0.75: # west: the pier, north (-z): the bridge
			continue
		var width = TAU * ROTUNDA_RADIUS / panes
		var basis = Basis.looking_at(dir, Vector3.UP)
		var spot = c + dir * (ROTUNDA_RADIUS - 0.1) + Vector3.UP * (CABIN_Y + PIER_HEIGHT / 2.0)
		box("RotundaPane", spot, Vector3(width, PIER_HEIGHT, 0.06), "glass", true, basis)
		box("RotundaMullion", c + dir.rotated(Vector3.UP, PI / panes) * (ROTUNDA_RADIUS - 0.1) + Vector3.UP * (CABIN_Y + PIER_HEIGHT / 2.0), Vector3(0.12, PIER_HEIGHT, 0.14), "steel", false, basis)


func _bridge() -> void:
	## This function builds the telescoping tunnel and its cab, and the wheeled leg that carries it
	var start_z = ROTUNDA.z - ROTUNDA_RADIUS + 0.3
	var cab_z = DOOR_FACE_Z + 1.3 # where the cab starts
	var mid_z = lerpf(start_z, cab_z, 0.52)
	# two sections, the outer one a little bigger so the inner one could slide inside it
	_tunnel("BridgeOuter", start_z, mid_z - 0.4, BRIDGE_WIDTH + 0.3, BRIDGE_HEIGHT + 0.25)
	_tunnel("BridgeInner", mid_z, cab_z, BRIDGE_WIDTH, BRIDGE_HEIGHT)
	# the cab: wider, with a rubber canopy that folds against the fuselage around the door
	var x = ROTUNDA.x
	var cab_mid = (cab_z + DOOR_FACE_Z) / 2.0
	var cab_len = cab_z - DOOR_FACE_Z
	box("CabFloor", Vector3(x, CABIN_Y - 0.15, cab_mid - 0.05), Vector3(BRIDGE_WIDTH + 0.6, 0.3, cab_len + 0.1), "dark_steel", true)
	box("CabRoof", Vector3(x, CABIN_Y + BRIDGE_HEIGHT + 0.25, cab_mid), Vector3(BRIDGE_WIDTH + 0.8, 0.3, cab_len), "white_metal")
	for side in [-1.0, 1.0]:
		box("CabSide", Vector3(x + side * (BRIDGE_WIDTH / 2.0 + 0.35), CABIN_Y + BRIDGE_HEIGHT / 2.0, cab_mid), Vector3(0.15, BRIDGE_HEIGHT + 0.2, cab_len), "white_metal", true)
		# the canopy's folds
		for f in 4:
			var fz = DOOR_FACE_Z + 0.08 + f * 0.13
			box("Bellows", Vector3(x + side * (BRIDGE_WIDTH / 2.0 + 0.25), CABIN_Y + BRIDGE_HEIGHT / 2.0, fz), Vector3(0.3, BRIDGE_HEIGHT + 0.3, 0.09), "rubber")
	for f in 4:
		var fz = DOOR_FACE_Z + 0.08 + f * 0.13
		box("BellowsTop", Vector3(x, CABIN_Y + BRIDGE_HEIGHT + 0.15, fz), Vector3(BRIDGE_WIDTH + 0.8, 0.3, 0.09), "rubber")
	box("CabBumper", Vector3(x, CABIN_Y - 0.05, DOOR_FACE_Z + 0.1), Vector3(BRIDGE_WIDTH, 0.12, 0.2), "rubber")
	sphere("CabBeacon", Vector3(x + BRIDGE_WIDTH / 2.0, CABIN_Y + BRIDGE_HEIGHT + 0.5, cab_z - 0.3), 0.15, "light_amber")
	# the drive leg: two posts on a wheeled bogie, under the inner section
	var leg_z = mid_z - 2.5
	for side in [-1.0, 1.0]:
		post("LegPost", Vector3(x + side * 1.0, 0.7, leg_z), Vector3(x + side * 1.0, CABIN_Y - 0.4, leg_z), 0.16, "dark_steel")
		post("LegRam", Vector3(x + side * 1.0, 0.9, leg_z + 0.35), Vector3(x + side * 1.0, CABIN_Y - 0.6, leg_z + 0.35), 0.06, "steel")
		cylinder("Wheel", Vector3(x + side * 1.3, 0.45, leg_z), 0.45, 0.35, "rubber", false, -1.0, 24, Basis(Vector3.BACK, PI / 2.0))
		cylinder("Hub", Vector3(x + side * 1.3, 0.45, leg_z), 0.22, 0.38, "steel", false, -1.0, 16, Basis(Vector3.BACK, PI / 2.0))
	box("Bogie", Vector3(x, 0.55, leg_z), Vector3(2.4, 0.4, 0.8), "brand_yellow", true)
	box("LegBeam", Vector3(x, CABIN_Y - 0.45, leg_z), Vector3(BRIDGE_WIDTH + 0.6, 0.3, 0.5), "dark_steel")


func _tunnel(item_name: String, from_z: float, to_z: float, width: float, height: float) -> void:
	## This function builds one section of the bridge: a boxy steel tunnel with a band of windows
	# from_z, to_z: the section's ends (it runs along -z towards the plane)
	# width, height: inside size
	var x = ROTUNDA.x
	var mid = (from_z + to_z) / 2.0
	var length = absf(from_z - to_z)
	box(item_name + "Floor", Vector3(x, CABIN_Y - 0.2, mid), Vector3(width + 0.3, 0.4, length), "dark_steel", true)
	box(item_name + "Carpet", Vector3(x, CABIN_Y + 0.005, mid), Vector3(width - 0.1, 0.02, length), "brand_blue")
	box(item_name + "Roof", Vector3(x, CABIN_Y + height + 0.1, mid), Vector3(width + 0.3, 0.2, length), "white_metal")
	box(item_name + "Ceiling", Vector3(x, CABIN_Y + height - 0.03, mid), Vector3(width - 0.1, 0.04, length), "white_metal")
	box(item_name + "Lights", Vector3(x, CABIN_Y + height - 0.06, mid), Vector3(0.25, 0.03, length - 0.6), "light_white")
	for side in [-1.0, 1.0]:
		var wx = x + side * (width / 2.0 + 0.08)
		box(item_name + "WallLow", Vector3(wx, CABIN_Y + 0.6, mid), Vector3(0.16, 1.2, length), "white_metal", true)
		box(item_name + "Window", Vector3(wx, CABIN_Y + 1.2 + (height - 1.6) / 2.0, mid), Vector3(0.05, height - 1.6, length), "glass_tinted", true)
		box(item_name + "WallHigh", Vector3(wx, CABIN_Y + height - 0.2, mid), Vector3(0.16, 0.4, length), "white_metal")
		box(item_name + "Stripe", Vector3(wx + side * 0.09, CABIN_Y + 1.0, mid), Vector3(0.02, 0.25, length), "brand_blue")
	# ribs on the outside, like the corrugated panels of a real bridge (a frame round the sides and over the top)
	var side_rib := BoxMesh.new()
	side_rib.size = Vector3(0.1, height + 0.5, 0.1)
	var top_rib := BoxMesh.new()
	top_rib.size = Vector3(width + 0.5, 0.1, 0.1)
	var sides := []
	var tops := []
	var z = from_z - 0.6
	while z > to_z + 0.3:
		for side in [-1.0, 1.0]:
			sides.append(Transform3D(Basis(), Vector3(x + side * (width / 2.0 + 0.2), CABIN_Y + height / 2.0, z)))
		tops.append(Transform3D(Basis(), Vector3(x, CABIN_Y + height + 0.22, z)))
		z -= 1.6
	many(item_name + "SideRibs", side_rib, "white_metal", sides)
	many(item_name + "TopRibs", top_rib, "white_metal", tops)


func _signs() -> void:
	## This function adds the gate signs: over the pier's door in the hall, and on the rotunda
	var face_west = Basis(Vector3.UP, -PI / 2.0)
	box("GateSignBack", Vector3(PIER_START - 0.4, 4.3, PIER_Z), Vector3(0.12, 0.9, 3.6), "brand_blue")
	label("GateSign", "GATE A1  >  BOARDING", Vector3(PIER_START - 0.48, 4.3, PIER_Z), 0.42, Color(1.0, 0.86, 0.3), face_west)
	label("RotundaSign", "A1", ROTUNDA + Vector3(ROTUNDA_RADIUS + 0.45, CABIN_Y + PIER_HEIGHT + 0.15, 0), 1.0, Color(1.0, 0.86, 0.3), Basis(Vector3.UP, PI / 2.0))
