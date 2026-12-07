extends CanvasLayer
## Loading tasks: while the plane is parked, a task list in the top right says what to do next, and a marker in
## the world (seen through walls, with the distance) points at where to go: the crates, the cargo ramp behind the
## tail, inside the plane, then the cockpit lever. Each player works out their own next step from what they carry.
## Hidden once the plane leaves (the alert list takes over) and during cinematics.

# Declaring Default/Const variables
const PANEL_STYLE := preload("res://scenes/ui/hud_panel_style.tres") # like the other HUD panels
const TITLE_COLOR := Color(0.98, 0.66, 0.22) # the HUD amber
const STEP_COLOR := Color(1.0, 0.95, 0.85) # the step to do now
const NOTE_COLOR := Color(0.72, 0.76, 0.84) # extra notes
const MARKER_COLOR := Color(1.0, 0.82, 0.3) # the marker in the world
const MARKER_HEIGHT := 1.6 # metres above the target the marker floats

@export var takeoff: Takeoff # tasks only show while parked
@export var cargo: CargoManager # the cargo manager: crates, and what counts as inside the plane
@export var plane: Airplane # the plane: its cargo ramp, cabin and cockpit lever

# Declaring tracking variables
var step: String = "" # the step shown right now (for tests)
var target: Vector3 = Vector3.ZERO # where the marker points right now
var _panel: PanelContainer # the task list
var _text: RichTextLabel # its text
var _marker: Label3D # the marker in the world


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
	var me: Node3D = _me()
	var shown: bool = me != null and takeoff != null and takeoff.phase == Takeoff.Phase.PARKED and not _cutscene_playing() and _marker.is_inside_tree()
	_panel.visible = shown
	_marker.visible = shown
	# Guard case for nothing to show (no player, plane gone, or a cinematic playing)
	if not shown:
		return

	_work_out_step(me)
	var dist: float = me.global_position.distance_to(target)
	_marker.global_position = target + Vector3.UP * MARKER_HEIGHT
	_marker.text = "%s\n%d m\nv" % [_marker_name(), roundi(dist)]
	_text.text = _task_text()


func _work_out_step(me: Node3D) -> void:
	## This function picks the next step for our player and where the marker points
	# me: our player
	var my_id: int = multiplayer.get_unique_id()
	var crates: Array[Node] = cargo.get_node("Crates").get_children()
	var ramp: PlaneDoor = plane.get_door("CargoDoor")
	var inside: Node3D = plane.get_node("InsideZone")
	var held: Node3D = null
	for crate in crates:
		if crate.holder_id == my_id or crate.helper_id == my_id:
			held = crate

	# carrying: to the ramp, up it, then load it
	if held != null:
		if held.heavy and held.helper_id == 0:
			step = "Heavy crate: someone else presses E on it to help lift"
			target = held.global_position
		elif cargo.is_in_plane(me.global_position + Vector3.UP * 0.1):
			step = "Press E to load the crate here"
			target = inside.global_position
		elif ramp != null and not ramp.is_open:
			step = "The cargo ramp is up: put the crate down (E), then press E behind the plane's tail to lower it"
			target = ramp.get_node("OutsideReach").global_position
		else:
			step = "Carry it up the ramp into the plane"
			target = inside.global_position
		return

	# empty hands: the nearest crate still waiting (light ones first, a heavy one needs a friend), or the lever
	var nearest: Node3D = null
	for crate in crates:
		if crate.loaded or (crate.holder_id != 0 and not (crate.heavy and crate.helper_id == 0)):
			continue
		if nearest == null or _better(crate, nearest, me.global_position):
			nearest = crate
	if nearest != null:
		var heavy: bool = nearest.heavy
		step = "Pick up a crate: look at it and press E" if not heavy else "Grab the heavy crate with a friend (E, both of you)"
		target = nearest.global_position
	else:
		step = "All cargo is in! Pull the lever in the cockpit to take off"
		var lever: PlaneDoor = plane.shift_handle
		target = lever.door.global_position if lever.door != null else lever.global_position # the lever itself, not its node


func _better(crate: Node3D, than: Node3D, from: Vector3) -> bool:
	## This function says if one crate is a better next pick than another: a light one, then the nearest
	# crate: the one to compare
	# than: the best one so far
	# from: where our player stands
	if crate.heavy != than.heavy:
		return not crate.heavy
	return from.distance_to(crate.global_position) < from.distance_to(than.global_position)


func _marker_name() -> String:
	## This function says what the marker points at, in one or two words
	if step.begins_with("Pick up") or step.begins_with("Grab") or step.begins_with("Heavy"):
		return "CRATE"
	if step.begins_with("The cargo ramp"):
		return "CARGO RAMP"
	if step.begins_with("All cargo"):
		return "COCKPIT LEVER"
	return "LOAD HERE"


func _task_text() -> String:
	## This function writes the task list: the cargo so far, the step to do now, and how the loading ends
	var crates: Array[Node] = cargo.get_node("Crates").get_children()
	var loaded: int = crates.filter(func(c): return c.loaded).size()
	return "[color=#%s][b]LOAD THE CARGO  %d/%d[/b][/color]\n[color=#%s]> %s[/color]\n[color=#%s]Follow the marker. The plane leaves when the timer ends or someone pulls the cockpit lever.[/color]" % [
		TITLE_COLOR.to_html(false), loaded, crates.size(),
		STEP_COLOR.to_html(false), step,
		NOTE_COLOR.to_html(false)]


func _me() -> Node3D:
	## This function finds our own player (players are named by their peer id)
	var scene: Node = get_tree().current_scene
	return scene.get_node_or_null(str(multiplayer.get_unique_id())) if scene != null else null


func _cutscene_playing() -> bool:
	## This function says if a cinematic has the screen right now
	var director: Node = get_parent().get_node_or_null("CutsceneRuntime/CutsceneDirector")
	return director != null and director.playing


func _build() -> void:
	## This function builds the task list in the top right and the marker in the world
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", PANEL_STYLE)
	_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_panel.offset_left = -380.0
	_panel.offset_right = -16.0
	_panel.offset_top = 116.0 # below the lobby code panel (16 to 104)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.visible = false
	add_child(_panel)

	_text = RichTextLabel.new()
	_text.bbcode_enabled = true
	_text.fit_content = true
	_text.scroll_active = false
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(340, 0)
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.add_theme_font_size_override("normal_font_size", 15)
	_text.add_theme_font_size_override("bold_font_size", 17)
	_panel.add_child(_text)

	# the marker lives in the airport, so it is in the 3D world
	_marker = Label3D.new()
	_marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_marker.no_depth_test = true # seen through walls
	_marker.fixed_size = true # the same size near or far
	_marker.pixel_size = 0.0011
	_marker.font_size = 44
	_marker.outline_size = 12
	_marker.modulate = MARKER_COLOR
	_marker.visible = false
	get_parent().add_child.call_deferred(_marker)
