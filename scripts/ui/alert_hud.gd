extends CanvasLayer
## Alert list: every problem going on right now as a task card (task_card.gd) in the top right corner while the
## plane is flying: its icon in a countdown ring, what it is, where to go and how long is left. Crash threats (door,
## electrical box, turbulence...) are red and come first, passenger problems (requests, passengers out of their
## seats) are amber. Cards slide in with a cabin chime, go red as their time runs out, and slide out with a
## two-note chime once fixed.
## Every challenge keeps its state on every computer, so each player builds the list on their own.
## It also shows the plane diagram in the top left (plane_diagram.gd), which pulses where each problem is, and
## arrows at the screen edge to problems you can't see (edge_arrows.gd).

# Declaring Default/Const variables
const HudStyle := preload("res://scripts/ui/hud_style.gd") # the HUD look
const PlaneDiagram := preload("res://scripts/ui/plane_diagram.gd") # the drawing of the plane
const EdgeArrows := preload("res://scripts/ui/edge_arrows.gd") # arrows to problems off screen
const DANGER_COLOR := Color(1.0, 0.42, 0.36) # crash threats
const PASSENGER_COLOR := Color(0.98, 0.66, 0.22) # passenger problems, like the HUD amber
const DETAIL_COLOR := Color(0.78, 0.81, 0.88) # where to go and what to do
const TaskCard := preload("res://scripts/ui/task_card.gd") # one card per problem
const CARD_IN := preload("res://assets/Sounds/ui/card_in.wav") # a new problem
const CARD_OUT := preload("res://assets/Sounds/ui/card_out.wav") # a problem fixed
const CARD_URGENT := preload("res://assets/Sounds/ui/card_urgent.wav") # a countdown in its last third
const SLIDE_IN_TIME := 0.4 # seconds for a card to slide in
const SLIDE_OUT_TIME := 0.35 # seconds for a card to slide out
const QUIET_KINDS: Array[String] = ["requests"] # problems that already chime on their own (chaos_audio.gd)
const LIST_TOP := 116.0 # pixels: the list starts below the lobby code panel (16 to 104)
const LIST_BOTTOM_GAP := 210.0 # pixels kept free at the bottom of the screen for the hint sign and the E prompt
const CARD_GAP := 6 # pixels between cards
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
var _panel: VBoxContainer # the card list
var cards: Dictionary = {} # problem kind -> its Slot in the list (cards sliding out are no longer in here)
var _sound_in: AudioStreamPlayer # plays CARD_IN
var _sound_out: AudioStreamPlayer # plays CARD_OUT
var _sound_urgent: AudioStreamPlayer # plays CARD_URGENT


class Slot extends Control:
	## One place in the card list: holds a card and slides it in from the right edge (and back out), growing and
	## shrinking its height so the cards under it move smoothly
	var card: PanelContainer # the card
	var open: float = 0.0 # 0 = out of sight, 1 = fully in
	var was_urgent: bool = false # the card was urgent last frame (for the tick)

	func _init(the_card: PanelContainer) -> void:
		card = the_card
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(card)
		_layout()

	func _process(_delta: float) -> void:
		_layout()

	func _layout() -> void:
		var want = card.get_combined_minimum_size()
		card.size = want
		custom_minimum_size = Vector2(want.x, want.y * clampf(open * 2.0, 0.0, 1.0)) # height first, then the slide
		card.position.x = (1.0 - clampf(open * 2.0 - 1.0, 0.0, 1.0)) * (want.x + 40.0)
		card.modulate.a = clampf(open * 2.0 - 0.6, 0.0, 1.0)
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
	_show_cards(problems() if flying and not _cutscene_playing() else [])


func _show_cards(list: Array) -> void:
	## This function keeps one card per problem, in order: new ones slide in, fixed ones slide out
	# list: the problems right now (see problems())
	var seen = {}
	for i in list.size():
		var problem = list[i]
		seen[problem.kind] = true
		var slot: Slot = cards.get(problem.kind)
		if slot == null:
			slot = _add_card(problem)
		slot.card.show_problem(problem)
		if slot.card.urgent and not slot.was_urgent and problem.danger:
			_sound_urgent.play()
		slot.was_urgent = slot.card.urgent
		_panel.move_child(slot, i)
	for kind in cards.keys():
		if not seen.has(kind):
			_remove_card(kind)
	_fit_cards()
	_panel.visible = _panel.get_child_count() > 0


func _fit_cards() -> void:
	## This function keeps the list clear of the hint sign and E prompt at the bottom: if the cards would reach
	## them, the least urgent cards (at the bottom) drop their detail line until the list fits
	var room = get_viewport().get_visible_rect().size.y - LIST_TOP - LIST_BOTTOM_GAP
	var slots = _panel.get_children()
	var total = 0.0
	for slot in slots:
		total += slot.card.height(true) + CARD_GAP
	for i in range(slots.size() - 1, -1, -1):
		var card = slots[i].card
		var squeeze = total > room
		if squeeze:
			total -= card.height(true) - card.height(false)
		if card.compact != squeeze:
			card.compact = squeeze


func _add_card(problem: Dictionary) -> Slot:
	## This function slides a new problem's card in, with a cabin chime
	# problem: the new problem
	var slot = Slot.new(TaskCard.new())
	slot.card.show_problem(problem)
	_panel.add_child(slot)
	cards[problem.kind] = slot
	var tween = slot.create_tween()
	tween.tween_property(slot, "open", 1.0, SLIDE_IN_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if not QUIET_KINDS.has(problem.kind):
		_sound_in.play()
	return slot


func _remove_card(kind: String) -> void:
	## This function slides a fixed problem's card out, with a two-note chime, then frees it
	# kind: which problem was fixed
	var slot: Slot = cards[kind]
	cards.erase(kind)
	var tween = slot.create_tween()
	tween.tween_property(slot, "open", 0.0, SLIDE_OUT_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tween.tween_callback(slot.queue_free)
	if _flying():
		_sound_out.play() # fixed, not just the flight ending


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
	var passenger_hazards: Array[Dictionary] = []
	for hazard in hazards:
		if not is_instance_valid(hazard):
			continue
		var alert: Array = hazard.alert()
		if alert.is_empty():
			continue
		var danger := bool(alert[0])
		var icon := "turbulence" if danger else "crate"
		var entry := _problem(str(hazard.name), icon, str(alert[1]), str(alert[2]), danger, -1.0, 0.0, -1.0, [])
		if danger:
			list.append(entry)
		else:
			passenger_hazards.append(entry)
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
	list.append_array(passenger_hazards)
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
	_panel = VBoxContainer.new()
	_panel.add_theme_constant_override("separation", CARD_GAP)
	_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_panel.offset_left = -TaskCard.WIDTH - 16.0
	_panel.offset_right = -16.0
	_panel.offset_top = LIST_TOP
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.visible = false
	_panel.add_to_group("hud_panel") # edge arrows keep clear of it
	add_child(_panel)

	_sound_in = _sound(CARD_IN, -6.0)
	_sound_out = _sound(CARD_OUT, -6.0)
	_sound_urgent = _sound(CARD_URGENT, -8.0)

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


func _sound(stream: AudioStream, db: float) -> AudioStreamPlayer:
	## This function adds a flat (not 3D) player on the SFX bus, so the volume setting turns it down
	# stream: what it plays
	# db: how loud
	var player = AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = db
	if AudioServer.get_bus_index("SFX") != -1:
		player.bus = &"SFX"
	add_child(player)
	return player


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

