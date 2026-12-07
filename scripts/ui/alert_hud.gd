extends CanvasLayer
## Alert list: every problem going on right now, what it is, where to go and how long is left, in the top right
## corner while the plane is flying. Crash threats (door, electrical box, turbulence) are red and come first,
## passenger problems (requests, passengers out of their seats) are amber.
## Every challenge keeps its state on every computer, so each player builds the list on their own.
## It also shows the plane diagram in the top left (plane_diagram.gd), which pulses where each problem is, and
## arrows at the screen edge to problems you can't see (edge_arrows.gd).

# Declaring Default/Const variables
const PANEL_STYLE := preload("res://scenes/ui/hud_panel_style.tres") # like the other HUD panels
const HudStyle := preload("res://scripts/ui/hud_style.gd") # the HUD look
const PlaneDiagram := preload("res://scripts/ui/plane_diagram.gd") # the drawing of the plane
const EdgeArrows := preload("res://scripts/ui/edge_arrows.gd") # arrows to problems off screen
const DANGER_COLOR := Color(1.0, 0.42, 0.36) # crash threats
const PASSENGER_COLOR := Color(0.98, 0.66, 0.22) # passenger problems, like the HUD amber
const DETAIL_COLOR := Color(0.78, 0.81, 0.88) # where to go and what to do
const FLYING := 3 # GameLoopManager.Phase.FLYING

@export var takeoff: Node # alerts only show while flying
@export var door: Node # the emergency door
@export var box: Node # the electrical box
@export var turbulence: Node # the turbulence
@export var food: Node # the food and water requests
@export var escort: Node # the passengers out of their seats
@export var landing: Node # the final approach
@export var route: Node # the route change
@export var engine: Node # the engine failure

# Declaring tracking variables
var _panel: PanelContainer # the whole list
var _rows: VBoxContainer # one label per alert
var diagram: Control # the plane diagram (plane_diagram.gd)
var _map_panel: PanelContainer # the panel around it
var edge_arrows: Control # arrows to problems off screen (edge_arrows.gd)


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# the server has no screen
	if HighLevelNetworkHandler.is_server_launch():
		set_process(false) # _process would still run once before the free, with nothing built
		queue_free()
		return
	layer = 5
	_build()


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(_delta: float) -> void:
	var flying = _flying()
	_map_panel.visible = flying and not _cutscene_playing()
	edge_arrows.visible = _map_panel.visible
	var lines = alerts() if flying else []
	_panel.visible = not lines.is_empty()
	if lines.is_empty():
		return

	# reusing labels, adding or hiding them as the list grows and shrinks
	while _rows.get_child_count() < lines.size():
		_rows.add_child(_make_row())
	for i in _rows.get_child_count():
		var row: RichTextLabel = _rows.get_child(i)
		row.visible = i < lines.size()
		if row.visible:
			row.text = lines[i]


func alerts() -> Array:
	## This function lists what is going wrong right now, most dangerous first, as BBCode lines
	var lines = []
	for problem in problems():
		var title = problem.title
		if problem.time_left >= 0.0:
			title += "  %ds" % ceili(problem.time_left)
		lines.append(_line(problem.color, title, problem.detail))
	return lines


func problems() -> Array:
	## This function lists what is going wrong right now, most dangerous first. Each problem is a Dictionary:
	##   kind, icon: what it is ("door", "box", ...) and its icon in assets/ui/icons
	##   title, detail: what it is, and where to go and what to do
	##   danger: true for crash threats; color: red for those, amber for passenger problems
	##   time_left, time_limit: its countdown in seconds (time_left -1 if it has none)
	##   progress: how far the fix has got, 0 to 1 (-1 if it can't be part-fixed)
	##   spots: where it is in the world (Vector3s; several for passengers)
	var list = []
	if landing != null and landing.is_flying_approach():
		var todo = []
		if not landing.gear_down():
			todo.append("lower the gear")
		if not landing.lined_up():
			todo.append("line up (A/D in a pilot seat)")
		var detail = "Cockpit: " + (", ".join(todo) if not todo.is_empty() else "hold it steady")
		var limit = landing.approach_time if landing.attempts <= 1 else landing.go_around_time
		var cockpit = landing.pilot_seats[0].global_position if not landing.pilot_seats.is_empty() else landing.global_position
		list.append(_problem("landing", "landing", "FINAL APPROACH", detail, true, landing.time_left, limit, -1.0, [cockpit]))
	if door != null and door.active:
		var need = door.pushers_needed()
		var help = "push it shut (%d/%d)" % [door.pushers.size(), need] if need > 1 else "push it shut"
		var doorway = door.get_parent().to_global(door.doorway) if door.get_parent() is Node3D else door.global_position
		list.append(_problem("door", "door", "DOOR OPEN", "Left wing door: " + help, true, maxf(door.time_left, 0.0), door.time_limit, -1.0, [doorway]))
	if box != null and box.broken:
		var doing = "repairing..." if box.repairer_id != 0 else "bring the toolkit from the front"
		list.append(_problem("box", "bolt", "ELECTRICAL BOX", "Back of the cabin: " + doing, true, -1.0, 0.0, box.progress / box.repair_time, [box.global_position]))
	if engine != null and engine.active:
		var doing = "cranking %d%%" % engine.percent() if engine.cranker_id != 0 else "hold left click at the engine panel"
		list.append(_problem("engine", "engine", "ENGINE FAILURE", "Right wing door: " + doing, true, -1.0, 0.0, engine.progress / engine.crank_time, [engine.global_position]))
	if route != null and route.active:
		var detail = "Cockpit dial: set heading %03d (now %03d)" % [route.target, route.heading]
		list.append(_problem("route", "compass", "ROUTE CHANGE", detail, true, maxf(route.time_left, 0.0), route.time_limit, -1.0, [route.global_position]))
	if turbulence != null and turbulence.active:
		var doing = "climbing %d%%" % turbulence.percent() if turbulence.pilot_id != 0 else "climb at the cockpit control"
		list.append(_problem("turbulence", "turbulence", "TURBULENCE", "Cockpit: " + doing, true, -1.0, 0.0, turbulence.progress / turbulence.climb_time, [turbulence.global_position]))
	if food != null and not food.requests.is_empty():
		list.append(_requests_problem())
	if escort != null and not escort.out.is_empty():
		var count = escort.out.size()
		var who = "1 passenger" if count == 1 else "%d passengers" % count
		var spots = []
		for seat_name in escort.out:
			var p = escort._passenger_at(seat_name)
			if p != null:
				spots.append(p.global_position)
		list.append(_problem("escort", "passenger", "OUT OF SEAT", "%s: hold left click to lead them back" % who, false, -1.0, 0.0, -1.0, spots))
	return list


func _problem(kind: String, icon: String, title: String, detail: String, danger: bool, time_left: float, time_limit: float, progress: float, spots: Array) -> Dictionary:
	## This function packs one problem (see problems())
	return {
		"kind": kind, "icon": icon, "title": title, "detail": detail, "danger": danger,
		"color": DANGER_COLOR if danger else PASSENGER_COLOR,
		"time_left": time_left, "time_limit": time_limit, "progress": clampf(progress, -1.0, 1.0), "spots": spots,
	}


func _requests_problem() -> Dictionary:
	## This function sums up the food and water requests: how many of each, the shortest time left, and the seats
	var meals = 0
	var drinks = 0
	var soonest = INF
	var spots = []
	for seat_name in food.requests:
		var req = food.requests[seat_name]
		if req.item == "food":
			meals += 1
		else:
			drinks += 1
		soonest = minf(soonest, req.time_left)
		var seat = food.passengers.seats.get_node_or_null(NodePath(seat_name)) if food.passengers != null else null
		if seat != null:
			spots.append(seat.global_position)
	var wants = []
	if meals > 0:
		wants.append("%d food" % meals)
	if drinks > 0:
		wants.append("%d water" % drinks)
	var icon = "food" if meals >= drinks else "water"
	return _problem("requests", icon, "REQUESTS", "%s: Q at the galley, E to serve" % ", ".join(wants), false, maxf(soonest, 0.0), food.time_limit, -1.0, spots)


func _line(color: Color, title: String, detail: String) -> String:
	## This function writes one alert: a coloured title and a grey line under it
	# color: red for crash threats, amber for passengers
	# title: what it is
	# detail: where to go and what to do
	return "[color=#%s][b]%s[/b][/color]\n[color=#%s]%s[/color]" % [color.to_html(false), title, DETAIL_COLOR.to_html(false), detail]


func _cutscene_playing() -> bool:
	## This function says if a cinematic has the screen right now
	var director = get_parent().get_node_or_null("CutsceneRuntime/CutsceneDirector") if get_parent() != null else null
	return director != null and director.playing


func _flying() -> bool:
	## This function says if the plane is flying and the flight hasn't ended yet
	var loop = get_tree().current_scene.get_node_or_null("GameLoop") if get_tree().current_scene != null else null
	if loop != null:
		return loop.phase == FLYING
	return takeoff != null and takeoff.phase == takeoff.Phase.FLYING


func _build() -> void:
	## This function builds the panel in the top right corner
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", PANEL_STYLE)
	_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_panel.offset_left = -360.0
	_panel.offset_right = -16.0
	_panel.offset_top = 116.0 # below the lobby code panel (16 to 104)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.visible = false
	_panel.add_to_group("hud_panel") # edge arrows keep clear of it
	add_child(_panel)

	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 8)
	_panel.add_child(_rows)

	# the plane diagram, top left (the landing scope sits under it)
	_map_panel = PanelContainer.new()
	_map_panel.add_theme_stylebox_override("panel", HudStyle.board_panel())
	_map_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_map_panel.offset_left = 16.0
	_map_panel.offset_top = 10.0
	_map_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map_panel.visible = false
	_map_panel.add_to_group("hud_panel")
	add_child(_map_panel)
	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map_panel.add_child(box)
	var caption = HudStyle.label("CABIN MAP", 10, HudStyle.AMBER)
	caption.add_theme_font_override("font", HudStyle.BOLD_FONT)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(caption)
	diagram = PlaneDiagram.new()
	diagram.hud = self
	diagram.plane = door.get_parent() if door != null and door.get_parent() is Node3D else null
	diagram.seat_rows = _seat_rows(diagram.plane)
	box.add_child(diagram)

	# arrows to problems off screen (they keep clear of the panels)
	edge_arrows = EdgeArrows.new()
	edge_arrows.hud = self
	edge_arrows.visible = false
	add_child(edge_arrows)


func _make_row() -> RichTextLabel:
	## This function makes one alert label
	var row = RichTextLabel.new()
	row.bbcode_enabled = true
	row.fit_content = true
	row.scroll_active = false
	row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.custom_minimum_size = Vector2(320, 0)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_font_size_override("normal_font_size", 15)
	row.add_theme_font_size_override("bold_font_size", 17)
	return row


func _seat_rows(plane: Node3D) -> PackedFloat32Array:
	## This function finds the z (in plane space) of every passenger seat row, for the diagram
	# plane: the plane
	var rows = PackedFloat32Array()
	var seats = escort.passengers.seats if escort != null and escort.passengers != null else null
	if plane == null or seats == null:
		return rows
	for seat in seats.get_children():
		if seat is Node3D and not seat.name.begins_with("Pilot"):
			var z = snappedf(plane.to_local(seat.global_position).z, 0.1)
			if not rows.has(z):
				rows.append(z)
	return rows

