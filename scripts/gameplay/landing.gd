extends Node3D
## Landing: the crew flies the final approach. Once the flight has gone on long enough the game loop calls
## begin_approach(): new challenges stop, the clouds clear, and a runway comes up out of the haze ahead.
## Two things to do before the wheels touch:
##   lower the landing gear with the gear lever on the cockpit console (E), and
##   line the plane up with the runway from the pilot seats: a seated pilot steers with A/D (move_left/move_right)
##   against a gusty crosswind. One pilot can do it; two pilots steer twice as hard, which beats the strong gusts
##   (a crew of one gets gentler gusts).
## At touchdown:
##   lined up (within tolerance) with the gear down: a clean landing, the game loop's finish_flight(true)
##   lined up with the gear up: a belly landing, the plane takes belly_cost then lands if it survives
##   not lined up: a go-around, the plane takes go_around_cost and flies a shorter approach again
## The server keeps the approach (time left, offset, wind) and sends it to everyone a few times a second; each
## pilot's computer sends its own A/D to the server. Every computer draws the runway and the approach panel itself.
## This node sits under the plane with no offset, like the emergency door.

signal approach_started # everyone: the final approach began (or began again after a go-around)
signal touched_down(result: String) # everyone: "landed", "belly" or "go_around"

enum State { CRUISE, APPROACH, DONE }

# Declaring Default/Const variables
const SYNC_EVERY := 0.1 # seconds between the server's approach updates
const STEER_EVERY := 0.1 # seconds between a pilot's A/D updates (sent sooner when it changes)
const GLIDE_DEG := 3.0 # glide slope: how steeply the plane comes down
const GEAR_HEIGHT := 3.4 # metres from the plane's origin down to its wheels on the ground
const RUNWAY_SIZE := Vector3(30.0, 0.2, 1400.0) # metres
const RUNWAY_COLOR := Color(0.16, 0.18, 0.21)
const STRIPE_COLOR := Color(0.95, 0.95, 0.89)
const LAND_COLOR := Color(0.30, 0.45, 0.29)
const LIGHT_COLOR := Color(1.0, 0.85, 0.35)
const PANEL_STYLE := preload("res://scenes/ui/hud_panel_style.tres") # like the other HUD panels
const GOOD_COLOR := Color(0.55, 0.9, 0.55)
const BAD_COLOR := Color(1.0, 0.42, 0.36)

@export var plane: Airplane # the plane: its landing gear
@export var integrity: Node # takes the belly landing and go-around hits
@export var director: Node # holds new challenges during the approach
@export var flight_loop: Node3D # the scenery: the runway slides in with it, and the clouds clear
@export var pilot_seats: Array[Node] = [] # the seats a pilot steers from (PilotL, PilotR)
@export var approach_time: float = 75.0 # seconds from the start of the approach to touchdown
@export var go_around_time: float = 45.0 # seconds of a second (or later) approach
@export var speed: float = 45.0 # metres per second the runway comes closer (the plane's speed)
@export var start_offset: float = 35.0 # metres off the centreline the approach starts (left or right)
@export var tolerance: float = 8.0 # metres off the centreline that still counts as lined up
@export var steer_rate: float = 4.0 # metres per second one pilot moves the plane sideways at full A/D
@export var wind_max: float = 5.0 # metres per second the strongest crosswind gust pushes
@export var gust_every: float = 3.0 # seconds between wind changes
@export var belly_cost: float = 50.0 # integrity lost landing with the gear up
@export var go_around_cost: float = 15.0 # integrity lost going around

# Declaring tracking variables
var state: int = State.CRUISE # on every computer
var time_left: float = 0.0 # seconds until touchdown, on every computer
var offset: float = 0.0 # metres the plane is right of the centreline (negative = left), on every computer
var wind: float = 0.0 # metres per second the wind pushes the plane right, on every computer
var attempts: int = 0 # approaches flown so far, on every computer
var pilots: Dictionary = {} # server: peer id -> A/D input (-1 to 1) of the pilots who sent one
var _wind_goal: float = 0.0 # server: where the wind is heading
var _gust_in: float = 0.0 # server: seconds until the wind changes
var _sync_in: float = 0.0 # server: seconds until the next update
var _steer_in: float = 0.0 # pilot: seconds until the next A/D update
var _last_steer: float = 0.0 # pilot: the A/D last sent
var _runway: Node3D # the runway out ahead (null on the server)
var _panel: PanelContainer # the approach panel (null on the server)
var _text: RichTextLabel
var _scope: Control # the little runway picture in the panel


class ApproachScope extends Control:
	## A small picture of the runway ahead, drawn from the approach: it slides sideways with the offset and grows
	## as the runway gets closer. The plane is the yellow mark in the middle; the green lines are how far off still lands.
	var landing: Node

	func _process(_delta: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var w = size.x
		var h = size.y
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.08, 0.12, 0.85))
		var horizon = h * 0.3
		draw_rect(Rect2(0, horizon, w, h - horizon), Color(0.16, 0.28, 0.18, 0.9))
		if landing == null:
			return
		var px_per_m = w / 100.0 # the picture is 100 metres across at the threshold
		var near = 1.0 - clampf(landing.time_left / maxf(landing.approach_time, 1.0), 0.0, 1.0) # 0 far .. 1 at the runway
		var half_near = lerpf(4.0, 15.0 * px_per_m, near) # runway half width at the bottom of the picture
		var half_far = lerpf(1.0, 4.0, near)
		# the runway is to the left when the plane is right of the centreline
		var cx = w / 2.0 - landing.offset * px_per_m * lerpf(0.3, 1.0, near)
		var runway = PackedVector2Array([
			Vector2(cx - half_far, horizon), Vector2(cx + half_far, horizon),
			Vector2(cx + half_near, h), Vector2(cx - half_near, h)])
		draw_colored_polygon(runway, Color(0.55, 0.57, 0.6))
		draw_line(Vector2(cx, horizon), Vector2(cx, h), Color(1, 1, 1, 0.9), 2.0)
		# the window that still counts as lined up, and the plane in the middle
		var tol = landing.tolerance * px_per_m
		var ok = landing.lined_up()
		var zone = Color(0.55, 0.9, 0.55) if ok else Color(1.0, 0.42, 0.36)
		draw_line(Vector2(w / 2.0 - tol, h - 18), Vector2(w / 2.0 - tol, h), zone, 2.0)
		draw_line(Vector2(w / 2.0 + tol, h - 18), Vector2(w / 2.0 + tol, h), zone, 2.0)
		var mark = PackedVector2Array([Vector2(w / 2.0, h - 26), Vector2(w / 2.0 - 12, h - 8), Vector2(w / 2.0 + 12, h - 8)])
		draw_colored_polygon(mark, Color(1.0, 0.85, 0.3))


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	if not HighLevelNetworkHandler.is_server_launch():
		_build_runway()
		_build_panel()

	# a computer that joins late asks if the approach is on
	if not multiplayer.is_server():
		_request_state.rpc_id(1)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	if state == State.APPROACH:
		time_left = maxf(time_left - delta, 0.0)
		_send_my_steer(delta)
		if multiplayer.is_server():
			_fly(delta)
	_show()


# ---------------- the approach (server) ----------------

func begin_approach() -> void:
	## This function starts the final approach (server only; the game loop calls it when the flight is long enough)
	# Guard case for clients, or an approach already on or done
	if not multiplayer.is_server() or state != State.CRUISE:
		return
	if director != null and director.has_method("hold"):
		director.hold(true)
	_start_approach(approach_time)


func is_flying_approach() -> bool:
	## This function says if the crew is flying the approach right now
	return state == State.APPROACH


func _start_approach(seconds: float) -> void:
	## This function starts an approach for everyone, a little off the centreline on a random side (server only)
	# seconds: how long until touchdown
	var side = 1.0 if randf() < 0.5 else -1.0
	_wind_goal = randf_range(-wind_max, wind_max)
	_gust_in = gust_every
	_sync_in = SYNC_EVERY
	_begin.rpc(seconds, side * start_offset, 0.0, attempts + 1)


func _fly(delta: float) -> void:
	## This function moves the plane with the wind and the pilots, and lands it when time runs out (server only)
	# delta: seconds since the last frame
	_gust_in -= delta
	if _gust_in <= 0.0:
		_gust_in = gust_every
		_wind_goal = randf_range(-wind_max, wind_max) * wind_scale()
	wind = move_toward(wind, _wind_goal, wind_max * delta)

	offset = clampf(offset + (wind + steer() * steer_rate) * delta, -80.0, 80.0)

	if time_left <= 0.0:
		touch_down()
		return

	_sync_in -= delta
	if _sync_in <= 0.0:
		_sync_in = SYNC_EVERY
		_sync.rpc(offset, time_left, wind)


func wind_scale() -> float:
	## This function softens the gusts for a crew of one, who can only ever have one pilot
	return 0.7 if Crew.size(self) <= 1 else 1.0


func steer() -> float:
	## This function adds up the A/D of every pilot still in a pilot seat (server only): -2 to 2 with two pilots
	var total = 0.0
	for id in pilots.keys():
		if is_pilot(id):
			total += clampf(pilots[id], -1.0, 1.0)
		else:
			pilots.erase(id)
	return total


func is_pilot(id: int) -> bool:
	## This function says if a player sits in a pilot seat
	# id: the player
	for seat in pilot_seats:
		if seat != null and int(seat.get("occupant")) == id:
			return true
	return false


func pilot_count() -> int:
	## This function counts the players sitting in the pilot seats
	var count = 0
	for seat in pilot_seats:
		if seat != null and int(seat.get("occupant")) != 0:
			count += 1
	return count


func lined_up() -> bool:
	## This function says if the plane is close enough to the centreline to land
	return absf(offset) <= tolerance


func gear_down() -> bool:
	## This function says if the landing gear is down
	return plane != null and plane.landing_gear.is_down


func lower_gear() -> void:
	## This function lowers the landing gear for everyone (server only; the gear lever calls it)
	if plane != null:
		plane.set_gear_down(true)


func touch_down() -> void:
	## This function decides how the wheels meet the runway (server only)
	# Guard case for no approach going
	if not multiplayer.is_server() or state != State.APPROACH:
		return

	if not lined_up():
		if integrity != null:
			integrity.damage(go_around_cost)
		_touched.rpc("go_around")
		if integrity != null and integrity.has_crashed:
			return
		_start_approach(go_around_time)
		return

	var result = "landed"
	if not gear_down():
		result = "belly"
		if integrity != null:
			integrity.damage(belly_cost)
	_touched.rpc(result)
	# a belly landing that broke the plane already ended the flight as a crash
	if integrity != null and integrity.has_crashed:
		return
	_tell_game_loop(true)


func _tell_game_loop(success: bool) -> void:
	## This function tells the game loop the flight is over, if there is one next to the airport (server only)
	# success: true for a landing
	var scene = get_tree().current_scene
	# Guard case for no current scene (the map loaded by a tool or test)
	if scene == null:
		return
	for node in scene.get_children():
		if node.has_method("finish_flight"):
			node.finish_flight(success)
			return


@rpc("authority", "call_local", "reliable")
func _begin(seconds: float, start: float, start_wind: float, attempt: int) -> void:
	## This function runs on everyone when an approach starts
	# seconds: until touchdown
	# start: metres off the centreline
	# start_wind: the crosswind now
	# attempt: which approach this is (1 = the first)
	state = State.APPROACH
	time_left = seconds
	offset = start
	wind = start_wind
	attempts = attempt
	if flight_loop != null and flight_loop.has_method("clear_clouds"):
		flight_loop.clear_clouds()
	approach_started.emit()


@rpc("authority", "call_local", "unreliable_ordered")
func _sync(now_offset: float, now_left: float, now_wind: float) -> void:
	## This function runs on everyone a few times a second with the server's approach
	# Guard case for the server, which already has these
	if multiplayer.is_server() or state != State.APPROACH:
		return
	offset = now_offset
	time_left = now_left
	wind = now_wind


@rpc("authority", "call_local", "reliable")
func _touched(result: String) -> void:
	## This function runs on everyone when the wheels reach the runway
	# result: "landed", "belly" or "go_around"
	if result != "go_around":
		state = State.DONE
	time_left = 0.0
	touched_down.emit(result)


# ---------------- steering (each pilot's own computer) ----------------

func _send_my_steer(delta: float) -> void:
	## This function sends our A/D to the server while we sit in a pilot seat
	# delta: seconds since the last frame
	var my_id = multiplayer.get_unique_id()
	# Guard case for a computer whose player isn't flying (or the room server)
	if HighLevelNetworkHandler.is_server_launch() or not is_pilot(my_id):
		return
	var input = Input.get_axis("move_left", "move_right")
	_steer_in -= delta
	if input == _last_steer and _steer_in > 0.0:
		return
	_last_steer = input
	_steer_in = STEER_EVERY
	if multiplayer.is_server():
		set_steer(my_id, input)
	else:
		_send_steer.rpc_id(1, input)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _send_steer(input: float) -> void:
	## This function runs on the server with a pilot's A/D
	# input: -1 (full left) to 1 (full right)
	set_steer(multiplayer.get_remote_sender_id(), input)


func set_steer(id: int, input: float) -> void:
	## This function sets one pilot's A/D (server only; ignored for players not in a pilot seat)
	# id: the pilot
	# input: -1 (full left) to 1 (full right)
	if state != State.APPROACH or not is_pilot(id):
		return
	pilots[id] = clampf(input, -1.0, 1.0)


# ---------------- showing it ----------------

func glide_height() -> float:
	## This function gives how high above the runway the wheels are right now
	return time_left * speed * tan(deg_to_rad(GLIDE_DEG))


func _show() -> void:
	## This function puts the runway where it is for this moment, and fills in the approach panel
	if _runway != null:
		_runway.visible = state == State.APPROACH
		if _runway.visible and flight_loop != null:
			# in the flight loop's space (it sits where the plane is, facing the way it flies): the runway's near end
			# is time_left * speed ahead, below by the glide height, and off to the side opposite our offset
			# (+x is the plane's left, so a plane right of the centreline sees the runway to its left)
			_runway.position = Vector3(offset, -(glide_height() + GEAR_HEIGHT), time_left * speed)

	if _panel == null:
		return
	_panel.visible = state == State.APPROACH and _in_flight()
	if _panel.visible:
		_text.text = panel_text()


func panel_text() -> String:
	## This function writes the approach panel: time to touchdown, the gear, and how far off the centreline
	var lines = []
	var title = "FINAL APPROACH" if attempts <= 1 else "GO-AROUND: APPROACH %d" % attempts
	lines.append("[b]%s  %ds[/b]" % [title, ceili(time_left)])
	if gear_down():
		lines.append(_coloured(GOOD_COLOR, "Gear DOWN"))
	else:
		lines.append(_coloured(BAD_COLOR, "Gear UP: pull the GEAR lever by the pilot seats (E)"))
	var side = "right" if offset > 0.0 else "left"
	var where = "On the centreline" if lined_up() else "%d m %s of the runway: steer %s" % [roundi(absf(offset)), side, "left (A)" if offset > 0.0 else "right (D)"]
	lines.append(_coloured(GOOD_COLOR if lined_up() else BAD_COLOR, where))
	var count = pilot_count()
	lines.append("Pilots: %d/2 (sit in a pilot seat, A/D to steer)" % count)
	return "\n".join(lines)


func _coloured(color: Color, text: String) -> String:
	return "[color=#%s]%s[/color]" % [color.to_html(false), text]


func _in_flight() -> bool:
	## This function says if the game loop still has the plane in the air (the cinematic hides the panel)
	var scene = get_tree().current_scene
	var loop = scene.get_node_or_null("GameLoop") if scene != null else null
	return loop == null or int(loop.get("phase")) == 3 # GameLoopManager.Phase.FLYING


func _build_runway() -> void:
	## This function builds the runway with its stripes and lights and the land around it, hidden until the approach
	# Guard case for no scenery to put it in
	if flight_loop == null:
		return
	_runway = Node3D.new()
	_runway.name = "ApproachRunway"
	_runway.visible = false
	flight_loop.add_child(_runway)

	var half = RUNWAY_SIZE.z / 2.0
	_box(Vector3(500.0, 0.4, RUNWAY_SIZE.z + 600.0), Vector3(0, -0.35, half), LAND_COLOR)
	_box(RUNWAY_SIZE, Vector3(0, 0, half), RUNWAY_COLOR)
	for i in range(0, int(RUNWAY_SIZE.z / 60.0)):
		_box(Vector3(0.9, 0.05, 24.0), Vector3(0, 0.12, 30.0 + i * 60.0), STRIPE_COLOR) # centreline dashes
	for side in [-1.0, 1.0]:
		_box(Vector3(0.5, 0.05, RUNWAY_SIZE.z - 10.0), Vector3(side * (RUNWAY_SIZE.x / 2.0 - 1.0), 0.12, half), STRIPE_COLOR)
		for i in 8: # threshold piano keys
			_box(Vector3(1.4, 0.05, 30.0), Vector3(side * (2.5 + i * 1.6), 0.12, 20.0), STRIPE_COLOR)
	for i in 10: # approach lights leading in to the threshold
		_box(Vector3(2.0, 0.6, 2.0), Vector3(0, 0.3, -30.0 - i * 30.0), LIGHT_COLOR, true)


func _box(size: Vector3, pos: Vector3, color: Color, glow: bool = false) -> void:
	var mesh = MeshInstance3D.new()
	var box = BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.position = pos
	var mat = StandardMaterial3D.new()
	mat.albedo_color = color
	if glow:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 3.0
	mesh.material_override = mat
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_runway.add_child(mesh)


func _build_panel() -> void:
	## This function builds the approach panel on the left under the integrity bar, hidden until the approach
	var layer = CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", PANEL_STYLE)
	_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_panel.offset_left = 16.0
	_panel.offset_top = 276.0 # under the plane diagram (10 to 266)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.visible = false
	_panel.add_to_group("hud_panel") # edge arrows keep clear of it
	layer.add_child(_panel)
	var rows = VBoxContainer.new()
	rows.add_theme_constant_override("separation", 6)
	_panel.add_child(rows)
	_text = RichTextLabel.new()
	_text.bbcode_enabled = true
	_text.fit_content = true
	_text.scroll_active = false
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(300, 0)
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.add_theme_font_size_override("normal_font_size", 14)
	_text.add_theme_font_size_override("bold_font_size", 17)
	rows.add_child(_text)
	_scope = ApproachScope.new()
	_scope.landing = self
	_scope.custom_minimum_size = Vector2(300, 110)
	_scope.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_child(_scope)


# ---------------- joining late ----------------

@rpc("any_peer", "call_remote", "reliable")
func _request_state() -> void:
	## This function runs on the server when a computer loads the airport and asks about the approach
	_apply_state.rpc_id(multiplayer.get_remote_sender_id(), state, time_left, offset, wind, attempts)


@rpc("authority", "call_remote", "reliable")
func _apply_state(now_state: int, now_left: float, now_offset: float, now_wind: float, now_attempts: int) -> void:
	## This function runs on a client with the server's view of the approach
	state = now_state
	time_left = now_left
	offset = now_offset
	wind = now_wind
	attempts = now_attempts
	if state == State.APPROACH and flight_loop != null and flight_loop.has_method("clear_clouds"):
		flight_loop.clear_clouds()
