extends CanvasLayer
## Alert list: every problem going on right now, what it is, where to go and how long is left, in the top right
## corner while the plane is flying. Crash threats (door, electrical box, turbulence) are red and come first,
## passenger problems (requests, passengers out of their seats) are amber.
## Every challenge keeps its state on every computer, so each player builds the list on their own.

# Declaring Default/Const variables
const PANEL_STYLE := preload("res://scenes/ui/hud_panel_style.tres") # like the other HUD panels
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
@export var hazards: Array[Node] = [] # anything else with alert() -> [crash threat?, title, detail] or [] (loose luggage...)

# Declaring tracking variables
var _panel: PanelContainer # the whole list
var _rows: VBoxContainer # one label per alert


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
	var lines = alerts() if _flying() else []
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
	if landing != null and landing.is_flying_approach():
		var todo = []
		if not landing.gear_down():
			todo.append("lower the gear")
		if not landing.lined_up():
			todo.append("line up (A/D in a pilot seat)")
		var detail = "Cockpit: " + (", ".join(todo) if not todo.is_empty() else "hold it steady")
		lines.append(_line(DANGER_COLOR, "FINAL APPROACH  %ds" % ceili(landing.time_left), detail))
	if door != null and door.active:
		var need = door.pushers_needed()
		var help = "push it shut (%d/%d)" % [door.pushers.size(), need] if need > 1 else "push it shut"
		lines.append(_line(DANGER_COLOR, "DOOR OPEN  %ds" % ceili(maxf(door.time_left, 0.0)), "Left wing door: " + help))
	if box != null and box.broken:
		var doing = "repairing..." if box.repairer_id != 0 else "bring the toolkit from the front"
		lines.append(_line(DANGER_COLOR, "ELECTRICAL BOX", "Back of the cabin: " + doing))
	if engine != null and engine.active:
		var doing = "cranking %d%%" % engine.percent() if engine.cranker_id != 0 else "hold left click at the engine panel"
		lines.append(_line(DANGER_COLOR, "ENGINE FAILURE", "Right wing door: " + doing))
	if route != null and route.active:
		var detail = "Cockpit dial: set heading %03d (now %03d)" % [route.target, route.heading]
		lines.append(_line(DANGER_COLOR, "ROUTE CHANGE  %ds" % ceili(maxf(route.time_left, 0.0)), detail))
	if turbulence != null and turbulence.active:
		var doing = "climbing %d%%" % turbulence.percent() if turbulence.pilot_id != 0 else "climb at the cockpit control"
		lines.append(_line(DANGER_COLOR, "TURBULENCE", "Cockpit: " + doing))
	# the other hazards: crash threats join the red ones here, passenger problems go with the amber ones below
	var amber = []
	for hazard in hazards:
		var a = hazard.alert() if hazard != null else []
		if a.is_empty():
			continue
		if a[0]:
			lines.append(_line(DANGER_COLOR, a[1], a[2]))
		else:
			amber.append(_line(PASSENGER_COLOR, a[1], a[2]))
	if food != null and not food.requests.is_empty():
		lines.append(_requests_line())
	if escort != null and not escort.out.is_empty():
		var count = escort.out.size()
		var who = "1 passenger" if count == 1 else "%d passengers" % count
		lines.append(_line(PASSENGER_COLOR, "OUT OF SEAT", "%s: hold left click to lead them back" % who))
	lines.append_array(amber)
	return lines


func _requests_line() -> String:
	## This function sums up the food and water requests: how many of each, and the shortest time left
	var meals = 0
	var drinks = 0
	var soonest = INF
	for seat_name in food.requests:
		var req = food.requests[seat_name]
		if req.item == "food":
			meals += 1
		else:
			drinks += 1
		soonest = minf(soonest, req.time_left)
	var wants = []
	if meals > 0:
		wants.append("%d food" % meals)
	if drinks > 0:
		wants.append("%d water" % drinks)
	return _line(PASSENGER_COLOR, "REQUESTS  %ds" % ceili(maxf(soonest, 0.0)), "%s: Q at the galley, E to serve" % ", ".join(wants))


func _line(color: Color, title: String, detail: String) -> String:
	## This function writes one alert: a coloured title and a grey line under it
	# color: red for crash threats, amber for passengers
	# title: what it is
	# detail: where to go and what to do
	return "[color=#%s][b]%s[/b][/color]\n[color=#%s]%s[/color]" % [color.to_html(false), title, DETAIL_COLOR.to_html(false), detail]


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
	add_child(_panel)

	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 8)
	_panel.add_child(_rows)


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
