class_name Boarding
extends Node3D
## Boarding: NPC passengers come in through the front door one after another, back rows first, walk down the
## aisle and sit in their seats. Seated passengers chat now and then in speech bubbles, in their own mood
## (lines from DialogueBank), and look at players who come close (PassengerGaze, made here as our child "Gaze").
## The server picks which cabin seats get a passenger (pilot seats never do), each passenger's mood, and keeps the
## boarding clock; every computer builds the same passengers and poses them from that clock itself, so only the
## seat names, moods, the clock and the lines they say go over the network (like the takeoff).
## A passenger's seat is theirs from the start, so players can't take it. When the takeoff starts, anyone
## still walking is sat down at once.
## This node sits under the plane with no offset, so routes are in the plane's own space and ride along with it.

# Declaring Default/Const variables
const PASSENGER_SCENE := preload("res://scenes/npc/passenger.tscn")
const TINTS: Array[Color] = [
	Color(1, 1, 1), Color(0.75, 0.85, 1), Color(1, 0.8, 0.75), Color(0.8, 1, 0.8),
	Color(1, 0.95, 0.7), Color(0.85, 0.75, 1), Color(0.7, 0.95, 0.95), Color(1, 0.8, 0.95),
]

@export var seats: Node3D # the plane's Seats node: every Seat under it that isn't a pilot seat can get a passenger
@export var takeoff: Takeoff # the takeoff (passengers still walking sit down when it starts)
@export var passenger_count: int = 8 # how many cabin seats get a passenger
@export var first_delay: float = 2.0 # seconds after the airport loads before the first passenger comes in
@export var board_gap: float = 4.0 # seconds between passengers coming in
@export var door_spot: Vector3 = Vector3(0.4, -0.594, 8.56) # plane space: where passengers appear, just inside the front-left door
@export var aisle_x: float = -1.315 # plane space: the middle of the aisle
@export var floor_y: float = -0.594 # plane space: the cabin floor
@export var talk_gap_min: float = 4.0 # shortest wait (seconds) between two lines from anyone
@export var talk_gap_max: float = 9.0 # longest wait between two lines

# Declaring tracking variables
var time: float = 0.0 # the boarding clock: seconds since boarding started (the server's clock is the real one)
var passengers: Array[Passenger] = [] # everyone boarding, in boarding order
var flying: bool = false # true once the plane is in the air (passengers talk about the flight)
var _talk_in: float = 0.0 # server only: seconds until someone says something
var gaze: PassengerGaze # who the passengers look at (our child, made in _ready)


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	if takeoff != null:
		takeoff.phase_changed.connect(_on_phase_changed)

	gaze = PassengerGaze.new()
	gaze.name = "Gaze"
	gaze.boarding = self
	add_child(gaze)

	# the server picks the seats and moods; everyone else asks which ones it picked and how far along boarding is
	if multiplayer.is_server():
		var seat_names = pick_seats()
		build(seat_names, pick_moods(seat_names.size()))
		_talk_in = randf_range(talk_gap_min, talk_gap_max)
	else:
		_request_state.rpc_id(1)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	time += delta
	for p in passengers:
		p.update(time)

	# Guard case for clients: the server decides who talks and tells everyone
	if not multiplayer.is_server():
		return
	_talk_in -= delta
	if _talk_in <= 0.0:
		_talk_in = randf_range(talk_gap_min, talk_gap_max)
		_someone_talks()


func cabin_seats() -> Array[Seat]:
	## This function gives every seat a passenger may take (the cabin seats, not the pilots')
	var out: Array[Seat] = []
	for node in seats.get_children():
		if node is Seat and not node.name.begins_with("Pilot"):
			out.append(node)
	return out


func pick_seats() -> PackedStringArray:
	## This function picks which cabin seats get passengers, at random, back rows first (server only)
	var free = cabin_seats().filter(func(s): return s.occupant == 0)
	free.shuffle()
	free = free.slice(0, mini(passenger_count, free.size()))

	# the back of the cabin is -z, so the furthest seats board first and nobody waits behind someone sitting down
	free.sort_custom(func(a, b): return a.position.z < b.position.z)
	var names = PackedStringArray()
	for s in free:
		names.append(s.name)
	return names


func pick_moods(count: int) -> PackedStringArray:
	## This function picks a mood for each of a number of passengers (server only, see DialogueBank)
	# count: how many passengers
	var moods = PackedStringArray()
	for i in count:
		moods.append(DialogueBank.pick_mood())
	return moods


func build(seat_names: PackedStringArray, moods: PackedStringArray = PackedStringArray()) -> void:
	## This function makes the passengers for these seats, in boarding order (throws away any made before)
	# seat_names: seat node names, the first one boards first
	# moods: each passenger's mood, in the same order (missing ones get the shared lines only)
	for p in passengers:
		p.seat.passenger = null
		p.queue_free()
	passengers.clear()

	for i in seat_names.size():
		var seat = seats.get_node_or_null(NodePath(seat_names[i])) as Seat
		# Guard case for a seat name this computer doesn't have
		if seat == null:
			continue

		var p: Passenger = PASSENGER_SCENE.instantiate()
		p.name = "Passenger_%s" % seat.name
		var mood = moods[i] if i < moods.size() else DialogueBank.ANY
		p.setup(seat, route_to(seat), to_local_transform(seat.sit_transform()), first_delay + i * board_gap,
				TINTS[i % TINTS.size()], mood)
		add_child(p)
		seat.passenger = p
		passengers.append(p)
		p.update(time)


func route_to(seat: Seat) -> PackedVector3Array:
	## This function gives the walk from the front door to standing in the seat's row, in this node's space
	# seat: where the passenger is going
	var seat_spot = to_local(seat.global_position)
	var row_z = to_local(seat.exit_transform().origin).z # in front of the seat, where players stand up too
	return PackedVector3Array([
		door_spot,
		Vector3(aisle_x, floor_y, door_spot.z), # into the aisle
		Vector3(aisle_x, floor_y, row_z), # down the aisle to the row
		Vector3(seat_spot.x, floor_y, row_z), # into the row, in front of the seat
	])


func to_local_transform(global: Transform3D) -> Transform3D:
	## This function turns a world transform into this node's space
	# global: the world transform
	return global_transform.affine_inverse() * global


func done_at() -> float:
	## This function gives the boarding-clock time when the last passenger is seated (0 with nobody boarding)
	var last = 0.0
	for p in passengers:
		last = maxf(last, p.done_at())
	return last


func seat_everyone() -> void:
	## This function moves the boarding clock to the end, so every passenger is in their seat (runs on every computer)
	time = maxf(time, done_at())
	for p in passengers:
		p.update(time)


func situation_for(p: Passenger) -> String:
	## This function says which lines fit what a passenger is doing (a DialogueBank situation)
	# p: the passenger talking
	if p.state == Passenger.State.WALKING:
		return "boarding"
	if flying:
		return "flight"
	return "seated"


func line_for(p: Passenger) -> String:
	## This function picks something for a passenger to say, fitting what they are doing and their mood
	# p: the passenger talking
	return DialogueBank.pick(situation_for(p), p.mood)


func say(p: Passenger, text: String) -> void:
	## This function has a passenger say something on every computer (server only)
	# p: the passenger
	# text: what they say
	# Guard case for nothing to say (no lines for that situation)
	if text == "":
		return
	_say.rpc(passengers.find(p), text)


func _someone_talks() -> void:
	## This function has one random passenger who is on the plane and quiet say something (server only)
	# someone waiting for food or water keeps quiet, so the speech bubble doesn't cover their thought cloud
	var ready_to_talk = passengers.filter(func(p): return p.visible and not p.is_talking() and not p.has_request())
	# Guard case for nobody on board yet, or everyone already talking
	if ready_to_talk.is_empty():
		return
	var p: Passenger = ready_to_talk.pick_random()
	say(p, line_for(p))


@rpc("authority", "call_local", "reliable")
func _say(index: int, text: String) -> void:
	## This function runs on everyone when a passenger says something
	# index: which passenger, in boarding order
	# text: what they say
	# Guard case for a passenger this computer doesn't have (still waiting for the server's seats)
	if index < 0 or index >= passengers.size():
		return
	passengers[index].say(text)


func _on_phase_changed(phase: int) -> void:
	## This function sits everyone down when the takeoff starts, and switches to flight talk once airborne
	# phase: the takeoff's new phase
	if phase == Takeoff.Phase.TAKEOFF:
		seat_everyone()
	flying = phase == Takeoff.Phase.FLYING


@rpc("any_peer", "call_remote", "reliable")
func _request_state() -> void:
	## This function runs on the server when a computer loads the airport and asks who is boarding and how far along
	var names = PackedStringArray()
	var moods = PackedStringArray()
	for p in passengers:
		names.append(p.seat.name)
		moods.append(p.mood)
	_apply_state.rpc_id(multiplayer.get_remote_sender_id(), names, time, moods)


@rpc("authority", "call_remote", "reliable")
func _apply_state(seat_names: PackedStringArray, server_time: float, moods: PackedStringArray = PackedStringArray()) -> void:
	## This function runs on a client with the server's passengers, their moods and the boarding clock
	# seat_names: seats with passengers, in boarding order
	# server_time: the server's boarding clock
	# moods: each passenger's mood, in the same order
	time = server_time
	build(seat_names, moods)

	# a takeoff that already started here (its catch-up can arrive first) keeps everyone seated
	if takeoff != null and takeoff.phase != Takeoff.Phase.PARKED:
		seat_everyone()
