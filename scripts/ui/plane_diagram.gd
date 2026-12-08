extends Control
## Plane diagram: a small top-down drawing of the plane, nose up, like the seat map on a boarding pass. Every
## problem going on right now pulses on it where it is, in its alert colour with its icon, and a white arrow shows
## where our own player is. Drawn by hand each frame from the alert list's problems(), so it needs no art.
## The alert HUD builds it, top left, and shows it while the plane is flying.

# Declaring Default/Const variables
const HudStyle := preload("res://scripts/ui/hud_style.gd") # the HUD look
const SIZE := Vector2(190, 232) # pixels
const AISLE_X := -1.3 # plane space: x of the middle of the cabin
const HALF_WIDTH := 2.4 # plane space: metres from the aisle to the cabin wall
const NOSE_Z := 14.5 # plane space: z of the tip of the nose
const TAIL_Z := -15.0 # plane space: z of the end of the tail
const BODY_PX := 24.0 # pixels from the middle of the drawing to the fuselage side
const MARGIN := 10.0 # pixels kept free above the nose and below the tail
const BODY_COLOR := Color(0.78, 0.84, 0.95, 0.16) # fuselage and wings
const LINE_COLOR := Color(0.78, 0.84, 0.95, 0.55) # their outline
const SEAT_COLOR := Color(0.78, 0.84, 0.95, 0.3) # the seat rows
const PULSE_SPEED := 4.0 # radians per second of the pulse
const DOT_RADIUS := 10.0 # pixels: a problem's dot
const ICON_SIZE := 13.0 # pixels: the icon in the dot

var hud: Node # the alert HUD: problems() and the plane
var plane: Node3D # the plane, to put world positions into its own space
var seat_rows: PackedFloat32Array = PackedFloat32Array() # plane space: z of every seat row, drawn as little seats
var _time: float = 0.0 # seconds, for the pulse
var _icons: Dictionary = {} # icon name -> texture, loaded once


func _init() -> void:
	custom_minimum_size = SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	_time += delta
	if is_visible_in_tree():
		queue_redraw()


func to_map(world: Vector3) -> Vector2:
	## This function puts a world position on the drawing (nose up, the plane's right on the right)
	# world: where something is
	var local = plane.to_local(world) if plane != null else world
	var scale_z = (SIZE.y - MARGIN * 2.0) / (NOSE_Z - TAIL_Z)
	var x = SIZE.x / 2.0 - (local.x - AISLE_X) / HALF_WIDTH * BODY_PX # +x is the plane's left
	var y = MARGIN + (NOSE_Z - local.z) * scale_z
	return Vector2(x, y)


func _z(z: float) -> float:
	## This function gives the drawing's y for a z along the plane
	# z: plane space
	return to_map(plane.to_global(Vector3(AISLE_X, 0, z))).y if plane != null else 0.0


func _draw() -> void:
	# Guard case for nothing to draw on yet
	if plane == null:
		return
	_draw_plane()
	if hud != null:
		for problem in hud.problems():
			for spot in problem.spots:
				_draw_problem(to_map(spot), problem)
	_draw_me()


func _draw_plane() -> void:
	## This function draws the plane: wings, tail, fuselage with a rounded nose, cockpit windows and seat rows
	var mid = SIZE.x / 2.0
	var wing_front = _z(1.5)
	var wing_back = _z(-5.5)
	var wing_tip = _z(-8.0)
	var tail_front = _z(-11.5)
	var tail_end = _z(TAIL_Z + 0.5)
	var nose = _z(NOSE_Z)
	var back = _z(TAIL_Z + 1.5)

	# wings and tail fins behind the body
	var wings = PackedVector2Array([
		Vector2(mid - BODY_PX, wing_front), Vector2(8, wing_tip - 4), Vector2(8, wing_tip + 6),
		Vector2(mid - BODY_PX, wing_back), Vector2(mid + BODY_PX, wing_back), Vector2(SIZE.x - 8, wing_tip + 6),
		Vector2(SIZE.x - 8, wing_tip - 4), Vector2(mid + BODY_PX, wing_front)])
	draw_colored_polygon(wings, BODY_COLOR)
	draw_polyline(wings + PackedVector2Array([wings[0]]), LINE_COLOR, 1.5, true)
	var tail = PackedVector2Array([
		Vector2(mid - BODY_PX * 0.6, tail_front), Vector2(mid - 46, tail_end), Vector2(mid - 46, tail_end + 6),
		Vector2(mid + 46, tail_end + 6), Vector2(mid + 46, tail_end), Vector2(mid + BODY_PX * 0.6, tail_front)])
	draw_colored_polygon(tail, BODY_COLOR)
	draw_polyline(tail + PackedVector2Array([tail[0]]), LINE_COLOR, 1.5, true)

	# fuselage: a long rounded body, rounder at the nose
	var body = PackedVector2Array()
	for i in 13:
		var a = PI + PI * i / 12.0
		body.append(Vector2(mid + cos(a) * BODY_PX, nose + BODY_PX * 1.6 + sin(a) * BODY_PX * 1.6))
	body.append(Vector2(mid + BODY_PX, back - 18))
	body.append(Vector2(mid + BODY_PX * 0.35, back))
	body.append(Vector2(mid - BODY_PX * 0.35, back))
	body.append(Vector2(mid - BODY_PX, back - 18))
	draw_colored_polygon(body, Color(0.07, 0.1, 0.2, 0.95))
	draw_colored_polygon(body, BODY_COLOR)
	draw_polyline(body + PackedVector2Array([body[0]]), LINE_COLOR, 2.0, true)

	# cockpit windows and the seat rows (two seats each side of the aisle)
	draw_line(Vector2(mid - 10, nose + 14), Vector2(mid + 10, nose + 14), Color(HudStyle.INFO, 0.7), 3.0)
	for z in seat_rows:
		var y = _z(z)
		for x in [-17.0, -10.0, 10.0, 17.0]:
			draw_rect(Rect2(mid + x - 2.5, y - 2.5, 5, 5), SEAT_COLOR)


func _draw_problem(at: Vector2, problem: Dictionary) -> void:
	## This function draws one problem: a dot in its colour with its icon, and a ring that pulses out of it
	# at: where on the drawing
	# problem: see the alert HUD's problems()
	var color: Color = problem.color
	var urgent = problem.time_left >= 0.0 and problem.time_limit > 0.0 and problem.time_left / problem.time_limit < 0.34
	var speed = PULSE_SPEED * (2.0 if urgent else 1.0)
	var wave = fmod(_time * speed / TAU, 1.0)
	draw_circle(at, DOT_RADIUS + wave * 10.0, Color(color, 0.55 * (1.0 - wave)), false, 2.0, true)
	draw_circle(at, DOT_RADIUS, Color(color, 0.95), true, -1.0, true)
	draw_circle(at, DOT_RADIUS, Color(0, 0, 0, 0.45), false, 1.5, true)
	var tex = _icon(problem.icon)
	if tex != null:
		draw_texture_rect(tex, Rect2(at - Vector2(ICON_SIZE, ICON_SIZE) / 2.0, Vector2(ICON_SIZE, ICON_SIZE)), false, Color(0.05, 0.06, 0.1))


func _draw_me() -> void:
	## This function draws our own player as a white arrow pointing where they face
	var scene = get_tree().current_scene if is_inside_tree() else null
	var me = scene.get_node_or_null(str(multiplayer.get_unique_id())) if scene != null else null
	if me == null or not me is Node3D:
		return
	var at = to_map(me.global_position)
	if not Rect2(Vector2.ZERO, SIZE).has_point(at):
		return
	# facing: the player's forward (-z) in plane space, turned into the drawing
	var ahead = to_map(me.global_position - me.global_basis.z) - at
	var dir = ahead.normalized() if ahead.length() > 0.001 else Vector2.UP
	var side = Vector2(-dir.y, dir.x)
	var arrow = PackedVector2Array([at + dir * 8.0, at - dir * 5.0 + side * 5.0, at - dir * 2.0, at - dir * 5.0 - side * 5.0])
	draw_colored_polygon(arrow, Color(1, 1, 1))
	draw_polyline(arrow + PackedVector2Array([arrow[0]]), Color(0, 0, 0, 0.6), 1.0, true)


func _icon(icon_name: String) -> Texture2D:
	## This function loads an icon once and keeps it
	# icon_name: see HudStyle.icon()
	if not _icons.has(icon_name):
		_icons[icon_name] = HudStyle.icon(icon_name)
	return _icons[icon_name]
