@tool
extends AirportBuilder
## The terminal: a tall main hall with a curved timber-and-aluminium roof held up by tree columns, a glass front
## facing the apron, a lower glass concourse to the south and a control tower to the north.
## The gameplay spots inside are kept where they were: the floor is at y = 0.42, the sliding door stays at
## x = -75.46 (z -28.86) and the spawn points and crates stay clear.

# Declaring Default/Const variables
const FLOOR_Y := 0.42 # top of the terminal floor (spawns, crates and furniture stand on it)
const HALL_WEST := -112.0 # back wall of the main hall
const HALL_EAST := -75.5 # glass front (the sliding door is set into it)
const HALL_NORTH := -62.0
const HALL_SOUTH := 4.0
const ROOF_WEST := -114.0 # the roof overhangs the walls
const ROOF_EAST := -70.0 # deep canopy over the entrance ramp
const ROOF_NORTH := -64.0
const ROOF_SOUTH := 6.0
const DOOR_Z := -28.86 # the sliding door's middle
const DOOR_HALF := 3.8 # half the sliding door's width (with its fixed side panels)
const DOOR_TOP := 4.67 # top of the sliding door
const PIER_Z := -15.0 # middle of the opening to the glass pier (the jet bridge corridor)
const PIER_HALF := 2.4 # half the pier opening's width
const PIER_TOP := 3.6 # top of the pier opening
const CONCOURSE_EAST := -78.0
const CONCOURSE_SOUTH := 88.0
const CONCOURSE_ROOF := 6.8 # height of the concourse's flat roof
const TOWER := Vector3(-94.6, 0.0, -91.4) # control tower foot (where the old one stood)
const MULLION := 3.0 # glass panel width

# Exported variables
@export var with_pier_opening: bool = false # leaves a doorway in the glass front for the jet bridge pier


static func roof_y(x: float) -> float:
	## This function gives the height of the underside of the curved hall roof at a point along x
	# x: map x between ROOF_WEST and ROOF_EAST
	return 9.0 + 4.0 * sin(PI * (x - ROOF_WEST) / (ROOF_EAST - ROOF_WEST))


func _build() -> void:
	## This function builds the hall, the concourse and the tower
	_hall_floor()
	_hall_walls()
	_hall_roof()
	_tree_columns()
	_hall_inside()
	_concourse()
	_tower()


func _hall_floor() -> void:
	## This function builds the hall floor, with the covered landing outside the door
	var west = HALL_WEST - 0.6
	var east = -72.4 # where the entrance ramp starts
	box("HallFloor", Vector3((west + east) / 2.0, FLOOR_Y / 2.0, (HALL_NORTH + HALL_SOUTH) / 2.0),
		Vector3(east - west, FLOOR_Y, HALL_SOUTH - HALL_NORTH + 0.6), "floor", true)
	# dark stone bands across the floor every few metres, and a blue line from the spawn area to the door
	var band := BoxMesh.new()
	band.size = Vector3(HALL_EAST - HALL_WEST, 0.01, 0.35)
	var spots := []
	var z = HALL_NORTH + 5.5
	while z < HALL_SOUTH:
		spots.append(Transform3D(Basis(), Vector3((HALL_WEST + HALL_EAST) / 2.0, FLOOR_Y + 0.003, z)))
		z += 11.0
	many("FloorBands", band, "floor_inlay", spots)
	box("WayfindingLine", Vector3(-82.0, FLOOR_Y + 0.004, DOOR_Z), Vector3(13.0, 0.01, 0.25), "brand_blue")
	# a curb edge along the landing
	box("Curb", Vector3(-72.55, FLOOR_Y / 2.0, (HALL_NORTH + HALL_SOUTH) / 2.0), Vector3(0.3, FLOOR_Y + 0.02, HALL_SOUTH - HALL_NORTH), "concrete")


func _glass_run(item_name: String, from: Vector3, to: Vector3, top_at: Callable, gaps: Array = []) -> void:
	## This function builds a glass curtain wall along a straight line on the floor, with mullions, and solid
	# from, to: the wall's ends on the floor
	# top_at: Callable(point) -> height of the wall's top there (it follows the roof)
	# gaps: Array of [start distance, end distance, gap top] for doorways (no glass below gap top)
	var length = from.distance_to(to)
	var dir = (to - from).normalized()
	var across = dir.cross(Vector3.UP).normalized()
	var count = maxi(1, roundi(length / MULLION))
	var step = length / count
	var mullions := []
	var glass := []
	var post_mesh := BoxMesh.new()
	post_mesh.size = Vector3(0.14, 1.0, 0.22)
	var basis = Basis.looking_at(across, Vector3.UP)
	for i in count:
		var a = i * step
		var mid = from + dir * (a + step / 2.0)
		var top = float(top_at.call(mid))
		var bottom = FLOOR_Y
		for gap in gaps:
			if a + step / 2.0 > gap[0] and a + step / 2.0 < gap[1]:
				bottom = gap[2]
		var height = top - bottom
		var pane_mid = Vector3(mid.x, bottom + height / 2.0, mid.z)
		glass.append(Transform3D(basis * Basis.from_scale(Vector3(step - 0.05, height, 1.0)), pane_mid))
		var edge = from + dir * a
		var edge_top = float(top_at.call(edge))
		mullions.append(Transform3D(basis * Basis.from_scale(Vector3(1.0, edge_top - FLOOR_Y, 1.0)), Vector3(edge.x, (edge_top + FLOOR_Y) / 2.0, edge.z)))
		# a transom bar across each pane at door height and again higher up
		for bar_y in [DOOR_TOP, 7.8]:
			if bar_y > bottom and bar_y < top:
				mullions.append(Transform3D(basis * Basis.from_scale(Vector3(step / 0.14, 0.12, 1.0)), Vector3(mid.x, bar_y, mid.z)))
		if bottom > FLOOR_Y: # the lintel over a doorway
			mullions.append(Transform3D(basis * Basis.from_scale(Vector3(step / 0.14, 0.3, 1.2)), Vector3(mid.x, bottom, mid.z)))
	var last_top = float(top_at.call(to))
	mullions.append(Transform3D(basis * Basis.from_scale(Vector3(1.0, last_top - FLOOR_Y, 1.0)), Vector3(to.x, (last_top + FLOOR_Y) / 2.0, to.z)))
	var pane := QuadMesh.new()
	pane.size = Vector2(1, 1)
	var glass_node = many(item_name + "Glass", pane, "glass", glass)
	glass_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	many(item_name + "Mullions", post_mesh, "steel", mullions)

	# collision: one slab per stretch between doorways, as tall as a player can jump
	var cuts := [0.0]
	for gap in gaps:
		cuts.append(gap[0])
		cuts.append(gap[1])
	cuts.append(length)
	for i in range(0, cuts.size(), 2):
		var s = cuts[i]
		var e = cuts[i + 1]
		if e - s < 0.05:
			continue
		var shape := BoxShape3D.new()
		shape.size = Vector3(e - s, 6.0, 0.3)
		add_shape(shape, Transform3D(basis, from + dir * ((s + e) / 2.0) + Vector3.UP * (FLOOR_Y + 3.0)))
	# above doorways, so nothing can be thrown over
	for gap in gaps:
		var shape := BoxShape3D.new()
		shape.size = Vector3(gap[1] - gap[0], 3.0, 0.3)
		add_shape(shape, Transform3D(basis, from + dir * ((gap[0] + gap[1]) / 2.0) + Vector3.UP * (gap[2] + 1.5)))


func _hall_walls() -> void:
	## This function builds the back wall and the three glass walls of the hall
	var roof_top = func(p: Vector3) -> float: return roof_y(p.x)
	# the back wall: board-marked concrete with a timber lining inside
	var west_h = roof_y(HALL_WEST) + 0.3
	box("BackWall", Vector3(HALL_WEST - 0.3, west_h / 2.0, (HALL_NORTH + HALL_SOUTH) / 2.0), Vector3(0.6, west_h, HALL_SOUTH - HALL_NORTH + 0.6), "concrete", true)
	box("BackWallTimber", Vector3(HALL_WEST + 0.05, (FLOOR_Y + 3.4 + west_h) / 2.0, (HALL_NORTH + HALL_SOUTH) / 2.0), Vector3(0.1, west_h - 3.4 - FLOOR_Y, HALL_SOUTH - HALL_NORTH), "wood")
	# the front, facing the apron: openings for the sliding door and the pier to the jet bridge
	var front_from = Vector3(HALL_EAST, 0, HALL_NORTH)
	var gaps = [[DOOR_Z - DOOR_HALF - HALL_NORTH, DOOR_Z + DOOR_HALF - HALL_NORTH, DOOR_TOP]]
	if with_pier_opening:
		gaps.append([PIER_Z - PIER_HALF - HALL_NORTH, PIER_Z + PIER_HALF - HALL_NORTH, PIER_TOP])
	_glass_run("Front", front_from, Vector3(HALL_EAST, 0, HALL_SOUTH), roof_top, gaps)
	# the ends: glass, with a low concrete plinth
	_glass_run("NorthEnd", Vector3(HALL_WEST, 0, HALL_NORTH), Vector3(HALL_EAST, 0, HALL_NORTH), roof_top)
	_glass_run("SouthEnd", Vector3(HALL_WEST, 0, HALL_SOUTH), Vector3(HALL_EAST, 0, HALL_SOUTH), roof_top)


func _hall_roof() -> void:
	## This function builds the curved roof: aluminium on top, timber slats underneath, and skylight strips
	var parts := 18
	var width = ROOF_SOUTH - ROOF_NORTH
	var mid_z = (ROOF_NORTH + ROOF_SOUTH) / 2.0
	for i in parts:
		var xa = lerpf(ROOF_WEST, ROOF_EAST, float(i) / parts)
		var xb = lerpf(ROOF_WEST, ROOF_EAST, float(i + 1) / parts)
		var a = Vector3(xa, roof_y(xa), mid_z)
		var b = Vector3(xb, roof_y(xb), mid_z)
		var skylight = i % 5 == 2
		if skylight:
			between("Skylight%d" % i, a + Vector3.UP * 0.35, b + Vector3.UP * 0.35, width - 4.0, 0.1, "glass")
			# the frame around the skylight
			between("SkyFrameN%d" % i, a + Vector3(0, 0.35, -width / 2.0 + 1.0), b + Vector3(0, 0.35, -width / 2.0 + 1.0), 2.0, 0.5, "white_metal")
			between("SkyFrameS%d" % i, a + Vector3(0, 0.35, width / 2.0 - 1.0), b + Vector3(0, 0.35, width / 2.0 - 1.0), 2.0, 0.5, "white_metal")
		else:
			between("Roof%d" % i, a + Vector3.UP * 0.4, b + Vector3.UP * 0.4, width, 0.45, "white_metal")
			between("Soffit%d" % i, a + Vector3.UP * 0.1, b + Vector3.UP * 0.1, width - 1.0, 0.15, "wood")
	# timber ribs under the roof, crossing the hall (they catch the light and show the curve)
	var rib := BoxMesh.new()
	rib.size = Vector3(1.0, 0.5, 0.25)
	var ribs := []
	for i in parts:
		var xa = lerpf(ROOF_WEST, ROOF_EAST, float(i) / parts)
		var xb = lerpf(ROOF_WEST, ROOF_EAST, float(i + 1) / parts)
		var a = Vector3(xa, roof_y(xa) - 0.2, 0)
		var b = Vector3(xb, roof_y(xb) - 0.2, 0)
		var dir = (b - a)
		var basis = Basis(Vector3.BACK, dir.angle_to(Vector3.RIGHT) * signf(dir.y)) * Basis.from_scale(Vector3(dir.length(), 1, 1))
		var z = ROOF_NORTH + 2.0
		while z < ROOF_SOUTH - 1.0:
			ribs.append(Transform3D(basis, Vector3((a.x + b.x) / 2.0, (a.y + b.y) / 2.0, z)))
			z += 4.0
	many("RoofRibs", rib, "wood", ribs)
	# the blue fascia band on the canopy edge, with the airline's name on it
	var eave = roof_y(ROOF_EAST)
	box("Fascia", Vector3(ROOF_EAST + 0.15, eave + 0.2, mid_z), Vector3(0.4, 1.4, width + 0.2), "brand_blue")
	box("FasciaTrim", Vector3(ROOF_EAST + 0.2, eave - 0.45, mid_z), Vector3(0.45, 0.12, width + 0.2), "brand_yellow")
	label("FasciaName", "ANTSY AIRLINES", Vector3(ROOF_EAST + 0.4, eave + 2.6, DOOR_Z), 3.2, Color(1.0, 0.84, 0.25), Basis(Vector3.UP, PI / 2.0))
	box("NameBar", Vector3(ROOF_EAST - 0.5, eave + 1.0, DOOR_Z), Vector3(0.3, 0.3, 30.0), "dark_steel")
	# slim posts holding up the canopy edge, kept clear of the ramp and the pier
	for z in [-58.0, -47.0, -38.0, -6.0, 2.5]:
		post("CanopyPost", Vector3(-71.0, 0.0, z), Vector3(-71.0, roof_y(-71.0), z), 0.18, "white_metal", true)


func _tree_columns() -> void:
	## This function builds the columns down the middle of the hall: a trunk that branches into four arms
	for z in [-54.0, -40.0, -20.0, -3.0]:
		var foot = Vector3(-95.0, FLOOR_Y, z)
		var fork = Vector3(-95.0, 6.5, z)
		cylinder("ColumnBase", foot + Vector3.UP * 0.3, 0.75, 0.6, "concrete_dark", true)
		post("Trunk", foot, fork, 0.42, "white_metal", true)
		sphere("Knuckle", fork, 0.55, "white_metal")
		for dx in [-5.0, 5.0]:
			for dz in [-5.0, 5.0]:
				var tip = Vector3(-95.0 + dx, roof_y(-95.0 + dx) - 0.05, z + dz)
				post("Branch", fork, tip, 0.2, "white_metal")


func _hall_inside() -> void:
	## This function adds the signs, the departure board and the lights inside the hall
	var face_east = Basis(Vector3.UP, PI / 2.0)
	# the airline's name on the timber back wall, over the check-in desks
	label("BackWallName", "ANTSY AIRLINES", Vector3(HALL_WEST + 0.2, 7.6, -29.0), 2.6, Color(0.1, 0.2, 0.62), face_east, false)
	label("BackWallTag", "tiny crew  -  big skies", Vector3(HALL_WEST + 0.2, 6.3, -29.0), 0.9, Color(0.35, 0.25, 0.15), face_east, false)
	# a departure board hanging from the roof facing the door
	var board = Vector3(-84.0, 6.2, -29.0)
	box("BoardFrame", board, Vector3(0.35, 2.6, 7.6), "dark_steel")
	box("BoardScreen", board + Vector3(0.19, 0, 0), Vector3(0.02, 2.3, 7.3), "screen")
	for side in [-1.0, 1.0]:
		post("BoardHanger", board + Vector3(0, 1.3, side * 3.2), Vector3(board.x, roof_y(board.x), board.z + side * 3.2), 0.03, "steel")
	var rows = [["DEPARTURES", Color(1, 0.84, 0.3)], ["AA 101  CRUMBVILLE      BOARDING", Color(0.9, 0.95, 1)],
		["AA 207  PICNIC BAY       ON TIME", Color(0.9, 0.95, 1)], ["AA 316  SUGAR HILL      DELAYED", Color(1, 0.55, 0.35)]]
	for i in rows.size():
		label("BoardRow%d" % i, rows[i][0], board + Vector3(0.22, 0.8 - i * 0.55, 0), 0.38, rows[i][1], face_east)
	# warm pendants under the roof and a few real lights (shadowless, cheap)
	var disc := CylinderMesh.new()
	disc.top_radius = 0.9
	disc.bottom_radius = 0.9
	disc.height = 0.12
	var pendants := []
	for x in [-104.0, -86.0]:
		for z in [-52.0, -38.0, -24.0, -10.0]:
			pendants.append(Transform3D(Basis(), Vector3(x, roof_y(x) - 2.5, z)))
			post("PendantCord", Vector3(x, roof_y(x) - 2.45, z), Vector3(x, roof_y(x), z), 0.02, "dark_steel")
	many("Pendants", disc, "light_warm", pendants)
	for z in [-48.0, -28.0, -8.0]:
		lamp("HallLight", Vector3(-94.0, 8.0, z), Color(1.0, 0.88, 0.7), 1.6, 24.0)


func _concourse() -> void:
	## This function builds the lower glass concourse to the south of the hall (the gate lounges)
	var mid_z = (HALL_SOUTH + CONCOURSE_SOUTH) / 2.0
	var length = CONCOURSE_SOUTH - HALL_SOUTH
	box("ConcourseFloor", Vector3((HALL_WEST + CONCOURSE_EAST) / 2.0 - 0.3, FLOOR_Y / 2.0, mid_z), Vector3(CONCOURSE_EAST - HALL_WEST + 0.6, FLOOR_Y, length), "floor", true)
	box("ConcourseBack", Vector3(HALL_WEST - 0.3, CONCOURSE_ROOF / 2.0, mid_z), Vector3(0.6, CONCOURSE_ROOF, length), "concrete", true)
	var flat = func(_p: Vector3) -> float: return CONCOURSE_ROOF
	_glass_run("ConcourseFront", Vector3(CONCOURSE_EAST, 0, HALL_SOUTH), Vector3(CONCOURSE_EAST, 0, CONCOURSE_SOUTH), flat)
	_glass_run("ConcourseEnd", Vector3(HALL_WEST, 0, CONCOURSE_SOUTH), Vector3(CONCOURSE_EAST, 0, CONCOURSE_SOUTH), flat)
	# flat roof with a deep timber-lined overhang and a long skylight
	var roof_w = CONCOURSE_EAST + 4.0 - (HALL_WEST - 1.5)
	var roof_x = (CONCOURSE_EAST + 4.0 + HALL_WEST - 1.5) / 2.0
	box("ConcourseRoofW", Vector3(roof_x - roof_w * 0.3, CONCOURSE_ROOF + 0.3, mid_z + 1.0), Vector3(roof_w * 0.4, 0.6, length + 3.0), "white_metal")
	box("ConcourseRoofE", Vector3(roof_x + roof_w * 0.3, CONCOURSE_ROOF + 0.3, mid_z + 1.0), Vector3(roof_w * 0.4, 0.6, length + 3.0), "white_metal")
	box("ConcourseSkylight", Vector3(roof_x, CONCOURSE_ROOF + 0.5, mid_z + 1.0), Vector3(roof_w * 0.2, 0.08, length + 3.0), "glass")
	box("ConcourseSoffit", Vector3(roof_x, CONCOURSE_ROOF - 0.05, mid_z + 1.0), Vector3(roof_w - 0.5, 0.1, length + 2.5), "wood")
	box("ConcourseFascia", Vector3(CONCOURSE_EAST + 4.1, CONCOURSE_ROOF + 0.3, mid_z + 1.0), Vector3(0.3, 0.9, length + 3.2), "brand_blue")
	label("GatesSign", "GATES  A1 - A6", Vector3(CONCOURSE_EAST + 4.3, CONCOURSE_ROOF + 0.3, 46.0), 0.8, Color(1.0, 0.84, 0.25), Basis(Vector3.UP, PI / 2.0))
	for z in [24.0, 58.0]:
		lamp("ConcourseLight", Vector3(-95.0, CONCOURSE_ROOF - 1.0, z), Color(1.0, 0.88, 0.7), 1.2, 20.0)


func _tower() -> void:
	## This function builds the control tower: a tapered concrete shaft with a glass cab and a beacon mast
	var c = TOWER
	box("TowerBase", c + Vector3(0, 2.5, 0), Vector3(14.0, 5.0, 14.0), "concrete", true)
	box("TowerBaseGlass", c + Vector3(0, 2.2, 0), Vector3(14.2, 2.6, 14.2), "glass_tinted")
	box("TowerBaseRoof", c + Vector3(0, 5.15, 0), Vector3(15.0, 0.3, 15.0), "white_metal")
	cylinder("TowerShaft", c + Vector3(0, 20.5, 0), 2.6, 31.0, "concrete", true, 1.9)
	for y in [12.0, 20.0, 28.0]:
		cylinder("TowerBand", c + Vector3(0, y, 0), 2.45 - (y - 5.0) * 0.022, 0.25, "brand_blue", false, -1.0)
	cylinder("TowerBalcony", c + Vector3(0, 36.2, 0), 6.0, 0.5, "white_metal")
	cylinder("TowerCab", c + Vector3(0, 38.45, 0), 5.0, 4.0, "glass_tinted", false, 5.8, 8)
	cylinder("TowerCabCore", c + Vector3(0, 38.45, 0), 3.0, 4.0, "dark_steel", false, -1.0, 8)
	cylinder("TowerRoof", c + Vector3(0, 40.85, 0), 6.3, 0.8, "white_metal", false, 4.6, 8)
	post("TowerMast", c + Vector3(0, 41.2, 0), c + Vector3(0, 48.0, 0), 0.12, "steel")
	sphere("TowerBeacon", c + Vector3(0, 48.2, 0), 0.4, "light_red")
	# radar dish on an arm
	post("RadarArm", c + Vector3(0, 41.3, 0), c + Vector3(2.5, 43.0, 0), 0.08, "steel")
	box("RadarDish", c + Vector3(2.5, 43.2, 0), Vector3(0.2, 0.7, 3.2), "white_metal")
