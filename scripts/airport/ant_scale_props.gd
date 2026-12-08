@tool
extends AirportBuilder
## The human world around the airport, at an ant's scale: a player is about 2 m tall in game units, so everyday
## things are 400 times their size. A soda can stands taller than the control tower behind the terminal, a paper
## coffee cup and sugar cubes sit by the apron, a pencil lies past the runway, coins are helipads, a bottle cap is a
## pond, a paper plane has "landed" on the grass, crumbs lie about like boulders, and the hangar is an opened tin can.
## They are all outside the paved areas, so nothing here gets in the way of the crew.

# Declaring Default/Const variables
const SCALE := 400.0 # game metres per real metre at an ant's eye (a 5 mm ant is a 2 m player)
const SODA_CAN := Vector3(-175.0, 0.0, -35.0) # behind the terminal, rising over its roof
const COFFEE_CUP := Vector3(-165.0, 0.0, -160.0)
const SUGAR := Vector3(-128.0, 0.0, -150.0) # cubes spilled by the cup
const PENCIL := Vector3(205.0, 0.0, -120.0) # out past the runway's east shoulder
const COINS := Vector3(-10.0, 0.0, 215.0) # south of the apron: a helipad and a small stack
const BOTTLE_CAP := Vector3(45.0, 0.0, 235.0)
const PAPER_PLANE := Vector3(30.0, 0.0, -255.0) # north of the apron
const TIN_CAN := Vector3(-100.0, 0.0, 127.0) # the hangar, where the kit hangar stood (open end faces the apron)


func _build() -> void:
	## This function places every giant thing
	_soda_can()
	_coffee_cup()
	_sugar_cubes()
	_pencil()
	_coins()
	_bottle_cap()
	_paper_plane()
	_tin_can_hangar()
	_crumbs()


func real(metres: float) -> float:
	## This function turns a real-world size into game metres at ant scale
	# metres: real size (e.g. 0.122 for a soda can's height)
	return metres * SCALE


func _soda_can() -> void:
	## This function builds a standing soda can (12.2 cm x 6.6 cm, so 49 m x 26 m here)
	var r = real(0.033)
	var h = real(0.122)
	var c = SODA_CAN
	cylinder("CanBody", c + Vector3(0, h / 2.0, 0), r, h - 4.0, "can_red", true, -1.0, 48)
	cylinder("CanBottom", c + Vector3(0, 1.0, 0), r - 2.0, 2.0, "can_metal", false, r, 48)
	cylinder("CanShoulder", c + Vector3(0, h - 1.5, 0), r, 3.0, "can_metal", false, r - 2.6, 48)
	cylinder("CanLid", c + Vector3(0, h + 0.1, 0), r - 2.6, 0.4, "can_metal", false, -1.0, 48)
	# the pull tab, lying on the lid
	box("CanTab", c + Vector3(3.5, h + 0.45, 0), Vector3(7.0, 0.3, 3.4), "can_metal")
	cylinder("CanTabRivet", c + Vector3(0.6, h + 0.5, 0), 0.8, 0.4, "can_metal")
	# a white wave band and the brand, facing the apron (+x)
	cylinder("CanBand", c + Vector3(0, h * 0.42, 0), r + 0.05, 7.0, "paint_white", false, -1.0, 48)
	label("CanBrand", "ANTSY COLA", c + Vector3(r + 0.15, h * 0.62, 0), 6.0, Color(1, 1, 1), Basis(Vector3.UP, PI / 2.0), false)
	label("CanTag", "the fizz that lifts", c + Vector3(r + 0.1, h * 0.42, 0), 2.2, Color(0.75, 0.08, 0.08), Basis(Vector3.UP, PI / 2.0), false)


func _coffee_cup() -> void:
	## This function builds a takeaway coffee cup with a lid and a card sleeve (about 11 cm tall: 44 m here)
	var c = COFFEE_CUP
	var h = real(0.11)
	var rb = real(0.028)
	var rt = real(0.042)
	cylinder("CupBody", c + Vector3(0, h / 2.0, 0), rb, h, "paper_white", true, rt, 48)
	cylinder("CupSleeve", c + Vector3(0, h * 0.45, 0), lerpf(rb, rt, 0.33) + 0.25, h * 0.32, "cardboard", false, lerpf(rb, rt, 0.65) + 0.25, 48)
	cylinder("CupLidRim", c + Vector3(0, h + 0.8, 0), rt + 0.6, 1.6, "lid_brown", false, -1.0, 48)
	cylinder("CupLidTop", c + Vector3(0, h + 2.4, 0), rt - 1.0, 1.6, "lid_brown", false, rt - 3.0, 48)
	box("CupLidSpout", c + Vector3(rt - 5.0, h + 3.3, 0), Vector3(3.0, 0.3, 1.2), "rubber")
	label("CupBrand", "BEAN THERE", c + Vector3(lerpf(rb, rt, 0.5) + 0.6, h * 0.45, 0), 3.2, Color(0.95, 0.9, 0.8), Basis(Vector3.UP, PI / 2.0) * Basis(Vector3.RIGHT, -0.12), false)


func _sugar_cubes() -> void:
	## This function scatters three sugar cubes (1.6 cm: 6.4 m here), slightly tumbled
	var s = real(0.016)
	var spots = [[Vector3(0, 0, 0), 0.3, 0.0], [Vector3(9.0, 0, 5.0), 1.1, 0.0], [Vector3(4.0, 0, -9.0), 0.7, 0.35]]
	for i in spots.size():
		var basis = Basis(Vector3.UP, spots[i][1]) * Basis(Vector3.RIGHT, spots[i][2])
		box("SugarCube%d" % i, SUGAR + spots[i][0] + Vector3(0, s / 2.0 - (0.9 if spots[i][2] > 0.0 else 0.0), 0), Vector3(s, s, s), "sugar", true, basis)


func _pencil() -> void:
	## This function lays down a yellow pencil (19 cm: 76 m here), hexagonal, with eraser and sharpened point
	var r = real(0.0037)
	var length = real(0.17)
	var c = PENCIL + Vector3(0, r * 0.87, 0)
	var along = Basis(Vector3.RIGHT, PI / 2.0) # cylinders run along z
	cylinder("PencilBody", c, r, length, "pencil_yellow", true, -1.0, 6, along)
	var back = c + Vector3(0, 0, length / 2.0)
	cylinder("PencilFerrule", back + Vector3(0, 0, 3.0), r + 0.1, 6.0, "can_metal", false, -1.0, 24, along)
	cylinder("PencilEraser", back + Vector3(0, 0, 9.0), r - 0.1, 6.0, "eraser_pink", false, -1.0, 24, along)
	var front = c - Vector3(0, 0, length / 2.0)
	cylinder("PencilWood", front - Vector3(0, 0, 6.0), 0.9, 12.0, "wood", false, r, 6, along)
	cylinder("PencilLead", front - Vector3(0, 0, 13.5), 0.0, 3.0, "graphite", false, 0.9, 12, along)
	label("PencilBrand", "No. 2  ANTSY", c + Vector3(r * 0.87 + 0.05, 0, 10.0), 1.6, Color(0.1, 0.25, 0.1), Basis(Vector3.UP, PI / 2.0) * Basis(Vector3.BACK, 0.0), false)


func _coins() -> void:
	## This function lays out coins (24 mm: 9.6 m across here): one flat helipad and a small stack
	var r = real(0.012)
	var t = real(0.00175)
	# the helipad: a silver coin with a painted H
	cylinder("CoinPad", COINS + Vector3(0, t / 2.0, 0), r, t, "coin_silver", true, -1.0, 64)
	var flat = Basis(Vector3.RIGHT, -PI / 2.0)
	label("CoinPadH", "H", COINS + Vector3(0, t + 0.02, 0), 5.0, Color(0.96, 0.75, 0.1), flat, false)
	# a leaning stack of copper coins
	for i in 4:
		var off = Vector3(16.0 + i * 0.35, t * (i + 0.5), 4.0 - i * 0.25)
		cylinder("CoinStack%d" % i, COINS + off, r, t - 0.02, "coin_copper", true, -1.0, 64)


func _bottle_cap() -> void:
	## This function sets down a crown bottle cap upside down, holding a little pond (3 cm: 12 m here)
	var r = real(0.0145)
	var h = real(0.006)
	var c = BOTTLE_CAP
	cylinder("CapWall", c + Vector3(0, h / 2.0, 0), r, h, "can_red", true, r + 0.8, 21)
	cylinder("CapWater", c + Vector3(0, h - 0.6, 0), r - 0.4, 0.1, "water_still")


func _paper_plane() -> void:
	## This function builds a folded paper plane resting on its keel (a 12 cm dart: 48 m long here)
	var length = real(0.12)
	var span = real(0.05)
	var keel = real(0.016)
	var nose = Vector3(length / 2.0, 0, 0)
	var tail = Vector3(-length / 2.0, 0, 0)
	var left = Vector3(-length / 2.0, span * 0.18, -span)
	var right = Vector3(-length / 2.0, span * 0.18, span)
	var bottom = Vector3(-length / 2.0, -keel, 0)
	var tris = [nose, tail, left, nose, right, tail, nose, bottom, tail]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in tris:
		st.add_vertex(p)
	st.generate_normals()
	var node := MeshInstance3D.new()
	node.name = "PaperPlane"
	node.mesh = st.commit()
	node.material_override = mat("paper_white")
	node.transform = Transform3D(Basis(Vector3.UP, 0.5) * Basis(Vector3.RIGHT, 0.08), PAPER_PLANE + Vector3(0, keel, 0))
	add_child(node)
	# a fold line along the middle, and the brand on the wing
	label("PaperPlaneName", "AA 000", PAPER_PLANE + Vector3(-4.0, keel + span * 0.12, -10.0), 4.0, Color(0.1, 0.2, 0.62), Basis(Vector3.UP, 0.5 + PI / 2.0) * Basis(Vector3.RIGHT, -PI / 2.0 + 0.1), false)


func _tin_can_hangar() -> void:
	## This function builds the hangar: a big tin can (10 cm x 11 cm: 40 m x 44 m) on its side, lid peeled back
	var r = real(0.05)
	var length = real(0.11)
	var sink = 4.0 # sunk into the ground a little so it sits flat, with a level floor inside
	var c = TIN_CAN + Vector3(0, r - sink, 0)
	var along_x = Basis(Vector3.BACK, PI / 2.0)
	# the shell: curved panels, solid, leaving the open end
	var panels := 28
	for i in panels:
		var a = TAU * (float(i) + 0.5) / panels
		var dir = Vector3(0, cos(a), sin(a))
		var spot = c + dir * r
		if spot.y < 0.0:
			continue
		var basis = Basis(Vector3.RIGHT, a)
		box("CanShell", spot, Vector3(length, 0.5, TAU * r / panels + 0.2), "can_metal", true, basis)
	# the beads (ribs) round the can and the paper label in the middle
	for k in 7:
		var x = c.x - length / 2.0 + length * (k + 0.5) / 7.0
		var ring := TorusMesh.new()
		ring.inner_radius = r - 0.1
		ring.outer_radius = r + 0.45
		ring.rings = 48
		var node := _mesh_node("CanBead", ring, "can_metal", Transform3D(along_x, Vector3(x, c.y, c.z)))
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var wrap = cylinder("CanLabel", c, r + 0.6, length * 0.55, "label_peach", false, -1.0, 48, along_x)
	wrap.mesh.cap_top = false # a paper band, open at both ends so the hangar stays open
	wrap.mesh.cap_bottom = false
	label("CanLabelName", "ANTSY HANGAR", c + Vector3(-10.0, 4.0, r + 0.7), 4.5, Color(0.1, 0.2, 0.62), Basis(), false)
	# the closed end (west) and the peeled lid, folded up at the open end (east)
	cylinder("CanEnd", c - Vector3(length / 2.0, 0, 0), r, 0.4, "can_metal", true, -1.0, 48, along_x)
	# the lid, taken off and dropped on the grass beside the can, propped up a little on a crumb
	cylinder("TinLid", Vector3(c.x + 6.0, 1.2, c.z + 2.0 * r + 6.0), r, 0.35, "can_metal", true, -1.0, 48, Basis(Vector3.RIGHT, deg_to_rad(5.0)))
	sphere("LidCrumb", Vector3(c.x + 6.0, 0.6, c.z + r + 8.0), 1.4, "crumb", 0.7)
	# a concrete floor inside, level with the apron
	box("HangarFloor", Vector3(c.x, 0.03, c.z), Vector3(length, 0.06, 2.0 * sqrt(r * r - (r - sink) * (r - sink)) - 1.0), "concrete")


func _crumbs() -> void:
	## This function scatters bread and biscuit crumbs (2-5 mm: 1-2 m boulders) on the grass around the giant things
	var rng := RandomNumberGenerator.new()
	rng.seed = 179
	var lump := SphereMesh.new()
	lump.radius = 0.5
	lump.height = 1.0
	lump.radial_segments = 7
	lump.rings = 4
	var spots := []
	for centre in [COFFEE_CUP, SODA_CAN, PAPER_PLANE, COINS, TIN_CAN + Vector3(-40, 0, 30)]:
		for i in 9:
			var a = rng.randf() * TAU
			var d = rng.randf_range(25.0, 45.0)
			var s = rng.randf_range(0.9, 2.2)
			var squash = Basis.from_scale(Vector3(s * rng.randf_range(0.8, 1.3), s * rng.randf_range(0.5, 0.8), s))
			var turn = Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.4, 0.4))
			spots.append(Transform3D(turn * squash, centre + Vector3(cos(a) * d, s * 0.25, sin(a) * d)))
	many("Crumbs", lump, "crumb", spots)


func _mesh_node(item_name: String, mesh: Mesh, material: String, where: Transform3D) -> MeshInstance3D:
	## This function adds any mesh with a shared material
	return _mesh(item_name, mesh, material, where)
