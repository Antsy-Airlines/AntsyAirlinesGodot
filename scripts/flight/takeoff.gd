class_name Takeoff
extends Node
## The takeoff: starting the engines in the cockpit (the shift handle) moves every player into the cockpit, lines
## the plane up on the runway, rolls down the runway, lifts off and climbs. Then the flight loop slides Kushagra's
## scenery past underneath for the rest of the flight.
## After it jumps onto the runway the plane itself holds still and the airport moves around it instead (back,
## down and tilting for the climb), so players can keep standing and walking inside without sliding around.
## Once it starts, the engines and doors stay locked until the plane lands (landing comes later).
## The server decides when it starts; every computer plays the same path itself from that moment,
## so only the start goes over the network (like the doors and propellers).
## The crew can vote to skip the takeoff (CinematicSkipVote): the server's game loop then calls skip_to_flying(), and
## every computer covers the view with clouds, jumps the plane to the end of the climb (gear up) and flies on, so the
## round goes straight to FLYING (the clouds part the usual way, see FlightTransition).

signal phase_changed(phase: int) # everyone: the plane went from parked to taking off, or to flying
signal skip_started # everyone: the crew skipped the takeoff; the plane jumps to the end of the climb SKIP_COVER_SECONDS later

enum Phase { PARKED, TAKEOFF, FLYING }

# Declaring Default/Const variables
const FADE_TIME := 0.6 # seconds for the screen to go black and come back
const SKIP_COVER_SECONDS := 0.5 # seconds from a skip to the jump: the clouds cover the view (and the cinematic fades out) first
const ROAR_SLOT := &"takeoff" # the takeoff roar's sound slot (flat: the chase camera sits far from the plane)
const PATH_SPEED := 1.5 # how much faster the plane runs its takeoff path than its first tuning (14 s roll, 14 s climb, 45 m/s): same path, less time

@export var plane: Airplane # the plane that takes off
@export var cargo: CargoManager # the cargo manager (loaded crates go along, the rest stay at the airport)
@export var runway_start: Node3D # where the plane lines up, facing down the runway (+z): Airplane.WHEEL_DROP above the tarmac
@export var cockpit_spots: Node3D # one Marker3D per player slot, where players stand in the cockpit
@export var flight_loop: FlightLoop # the scenery that slides past in flight
@export var airport_parts: Array[Node3D] = [] # everything outside the plane that slides past (and hides in flight)
@export var sun: Node3D # the light, turned with the airport so shadows stay right
@export var roll_time: float = 14.0 / PATH_SPEED # seconds rolling down the runway before liftoff
@export var lift_speed: float = 45.0 * PATH_SPEED # metres per second at liftoff and through the climb
@export var climb_time: float = 14.0 / PATH_SPEED # seconds climbing after liftoff, until the plane levels off
@export var climb_angle_deg: float = 12.0 # steepest nose-up angle in the climb
@export var gear_delay: float = 2.0 / PATH_SPEED # seconds after liftoff before the wheels go up
@export var flight_speed: float = 45.0 # metres per second the scenery slides past once flying (the swap hides behind the clouds)

# Declaring tracking variables
var phase: int = Phase.PARKED # what the plane is doing
var time_in: float = 0.0 # seconds since the takeoff started
var is_skipped := false # every computer: true once the crew skipped this takeoff (the jump to FLYING is on its way)
var _rest: Dictionary = {} # airport part (or crate left behind) -> where it was before the takeoff
var _fade: ColorRect # black screen cover for the jumps (null on the server)
var _roar: AudioStreamPlayer # the flat player the takeoff roar plays on, kept to fade it on a skip (null when none)


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# only the server listens to the shift handle; it then tells everyone
	if multiplayer.is_server():
		plane.shift_handle.toggled.connect(_on_handle_toggled)
		# the cargo ramp starts lowered, so loading is just carry in and press E (the takeoff closes it)
		var ramp: PlaneDoor = plane.get_door("CargoDoor")
		if ramp != null:
			ramp.set_open(true)
	else:
		_request_state.rpc_id(1)

	# the fade only matters where there is a screen
	if DisplayServer.get_name() != "headless":
		_make_fade()


# Called when the node leaves the scene tree.
func _exit_tree() -> void:
	# the roar plays on a shared player, so it would go on after the airport goes away mid-takeoff
	Sfx.stop_if_playing(_roar, ROAR_SLOT)
	_roar = null


# Called every physics frame. 'delta' is the elapsed time since the previous frame.
func _physics_process(delta: float) -> void:
	# Guard case for a plane that isn't taking off
	if phase != Phase.TAKEOFF:
		return

	time_in += delta
	_move_airport()

	# the server puts the wheels up a little after liftoff (the gear syncs itself)
	if multiplayer.is_server() and time_in >= roll_time + gear_delay:
		plane.set_gear_down(false)

	# levelled off: the airport is far behind, the scenery takes over
	if time_in >= roll_time + climb_time:
		_fly()


func path_at(time: float) -> Transform3D:
	## This function gives where the plane would be on its takeoff path, measured from the runway start
	# time: seconds since the takeoff started
	var accel = lift_speed / roll_time # speeding up evenly until liftoff

	# rolling down the runway, wheels on the ground
	if time <= roll_time:
		return Transform3D(Basis(), Vector3(0, 0, 0.5 * accel * time * time))

	# climbing: the nose goes up and comes back level by the end (rad = the angle in radians)
	var time_up = minf(time - roll_time, climb_time)
	var rad = deg_to_rad(climb_angle_deg)
	var pitch = rad * sin(PI * time_up / climb_time)
	var height = lift_speed * rad * climb_time / PI * (1.0 - cos(PI * time_up / climb_time))
	var dist = 0.5 * accel * roll_time * roll_time + lift_speed * time_up
	return Transform3D(Basis(Vector3.RIGHT, -pitch), Vector3(0, height, dist)) # -pitch around x lifts the nose (+z)


func end_height() -> float:
	## This function gives how high above the runway the plane levels off
	return path_at(roll_time + climb_time).origin.y


func airport_move() -> Transform3D:
	## This function gives how the airport is moved right now, so the plane seems to travel along its path
	# the plane going forward and up is the same as the airport going back and down around it
	var start = runway_start.global_transform
	return start * path_at(time_in).affine_inverse() * start.affine_inverse()


func _on_handle_toggled(on: bool) -> void:
	## This function starts the takeoff when the engines are started (server only)
	# on: true when the handle was pushed forward (engines on)
	# Guard case for the engines going off, or a takeoff that already started
	if not on or phase != Phase.PARKED:
		return

	# nobody may still carry a crate or sit, and every door shuts
	cargo.drop_all()
	for seat in plane.get_node("Seats").get_children():
		seat.stand_up()
	plane.set_all_doors_open(false)
	_start.rpc(0.0)


@rpc("authority", "call_local", "reliable")
func _start(at_time: float) -> void:
	## This function runs on everyone when the takeoff starts, or on a late joiner to catch up
	# at_time: seconds into the takeoff (0 at the start)
	# locking the engines and doors, so nobody can turn the engines off until we land
	plane.set_controls_locked(true)

	# remembering where everything outside the plane was, including crates left behind
	for part in airport_parts + [sun]:
		_rest[part] = part.global_transform
	var loaded = []
	for crate in cargo.get_node("Crates").get_children():
		if crate.loaded:
			loaded.append([crate, plane.global_transform.affine_inverse() * crate.global_transform])
		else:
			_rest[crate] = crate.global_transform

	# jumping onto the runway behind the fade, the loaded crates with the plane
	plane.global_transform = runway_start.global_transform
	for pair in loaded:
		pair[0].global_transform = plane.global_transform * pair[1]
	_move_my_player()

	phase = Phase.TAKEOFF
	time_in = at_time
	_move_airport()
	_play_fade()
	phase_changed.emit(phase)

	# the roar of the takeoff, only for a takeoff starting now (not a late joiner catching up); flat, not at the
	# plane, since the chase camera watches from tens of metres away
	if at_time == 0.0:
		_roar = Sfx.play_ui(ROAR_SLOT)


func _move_my_player() -> void:
	## This function moves our own player to their spot in the cockpit (only we move our player)
	var scene = get_tree().current_scene
	# Guard case for no current scene (the map loaded by a tool or test)
	if scene == null:
		return

	# Guard case for a computer without a player (the server)
	var me = scene.get_node_or_null(str(multiplayer.get_unique_id()))
	if me == null:
		return

	# standing at our slot's spot, facing the nose
	me.global_transform = cockpit_spot(HighLevelNetworkHandler.my_slot)
	me.velocity = Vector3.ZERO


func cockpit_spot(slot: int) -> Transform3D:
	## This function gives where a player slot stands in the cockpit, facing the nose (wraps around past the last spot)
	# slot: the player's slot, 0 for the first player
	var spots = cockpit_spots.get_children()
	return spots[slot % spots.size()].global_transform


func _move_airport() -> void:
	## This function puts everything outside the plane where it is for this moment of the takeoff
	var move = airport_move()
	for part in _rest:
		part.global_transform = move * _rest[part]


func skip_to_flying() -> void:
	## This function skips the rest of the takeoff once the crew voted to (server only): everyone jumps to FLYING
	# Guard case for clients, a plane that isn't taking off (parked, or flying already), or a skip already sent
	if not multiplayer.is_server() or phase != Phase.TAKEOFF or is_skipped:
		return
	_set_skip_takeoff.rpc()


@rpc("authority", "call_local", "reliable")
func _set_skip_takeoff() -> void:
	## This function runs on everyone when the crew skipped the takeoff: the clouds come in, then the plane jumps to
	## the end of the climb and flies on (the same on every computer, so nothing else goes over the network)
	# Guard case for a plane that isn't taking off here (a late joiner still parked, or flying already), or a second skip
	if phase != Phase.TAKEOFF or is_skipped:
		return
	is_skipped = true
	skip_started.emit()
	# the roar fades out under the clouds, with the cinematic
	Sfx.fade_out(_roar, ROAR_SLOT, SKIP_COVER_SECONDS)
	_roar = null

	# the jump waits for the clouds to cover the view
	await get_tree().create_timer(SKIP_COVER_SECONDS).timeout

	# Guard case for the airport going away meanwhile, or the climb having ended by itself
	if not is_inside_tree() or phase != Phase.TAKEOFF:
		return
	_finish_skip()


func _finish_skip() -> void:
	## This function jumps the takeoff to the end of the climb (where _physics_process would end it) and flies on
	time_in = roll_time + climb_time
	_move_airport()
	# the server puts the wheels up (the gear syncs itself); the slide plays behind the clouds
	if multiplayer.is_server():
		plane.set_gear_down(false)
	_fly()


func _fly() -> void:
	## This function switches from the climb to flying: the airport hides and the scenery slides past
	# Guard case for a plane already flying (a skip and the climb's own end in the same moment)
	if phase == Phase.FLYING:
		return

	phase = Phase.FLYING
	for part in _rest:
		part.visible = part == sun

	# the scenery goes under the plane, facing the way it flies
	flight_loop.speed = flight_speed
	flight_loop.quiet_sounds = plane.propellers.audio_players # the engines fade as the clouds come
	flight_loop.start(plane.global_transform)
	# a late joiner catches up: the clouds and the islands are where everyone else sees them
	flight_loop.skip_ahead(maxf(time_in - roll_time - climb_time, 0.0))
	_play_fade()
	phase_changed.emit(phase)


func _make_fade() -> void:
	## This function builds the black screen cover, hidden until a jump
	var layer = CanvasLayer.new()
	layer.layer = 50 # above the HUD
	add_child(layer)

	_fade = ColorRect.new()
	_fade.color = Color(Color.BLACK, 0.0)
	UiStyles.fade(_fade) # dithered steps in the pixel look
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_fade)


func _play_fade() -> void:
	## This function covers the screen in black and fades back in, hiding a jump
	# Guard case for the server, which has no screen
	if _fade == null:
		return
	_fade.color.a = 1.0
	create_tween().tween_property(_fade, "color:a", 0.0, FADE_TIME)


@rpc("any_peer", "call_remote", "reliable")
func _request_state() -> void:
	## This function runs on the server when a computer loads the airport and asks how far the takeoff is
	# Guard case for a plane still parked: nothing to catch up on
	if phase == Phase.PARKED:
		return
	# time_in stops once the plane levels off, so a flight already going adds the flight loop's own clock
	var at_time: float = time_in
	# a skip on its way: they start at the end of the climb, and fly on with their first frame
	if phase == Phase.TAKEOFF and is_skipped:
		at_time = maxf(time_in, roll_time + climb_time)
	if phase == Phase.FLYING:
		at_time = roll_time + climb_time + flight_loop.time_flying
	_start.rpc_id(multiplayer.get_remote_sender_id(), at_time)
