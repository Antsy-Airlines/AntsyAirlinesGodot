extends Interactable
## Food and water requests: once the plane is flying, now and then a seated passenger wants food or water.
## A thought cloud with a countdown shows over their head. A player takes the item from the galley counters at
## the front of the cabin, against the cockpit wall (this node's children), carries it over (one item at a time, never with a crate) and
## gives it to them with E before the time runs out. If it runs out, they give up and complain.
## The server picks who asks and when, keeps the timers and decides who holds what. Every computer shows the result.
## This node sits under the plane with no offset, like the passengers.

signal request_closed(served: bool, time_left: float, time_limit: float) # server: a request was served or ran out
signal request_served(id: int) # server: a player handed a passenger what they asked for (for the crew stats)

# Declaring Default/Const variables
const ITEMS: Array[String] = ["food", "water"]
const GIVE_RANGE := 2.2 # metres a player can hand an item to a seated passenger from (they sit beside the aisle)
const HAND_OFF := Vector3(0, 1.05, 0.45) # where a held item's bottom sits from the player's feet (up, in front)
const THANKS_LINES: Array[String] = [
	"Thank you so much!",
	"Finally!",
	"You're a lifesaver.",
	"Mmm, perfect.",
	"Best crew ever!",
]
const MISSED_LINES: Array[String] = [
	"Forget it then...",
	"Worst flight ever.",
	"I'm leaving a bad review.",
	"Does anyone work here?",
	"Never flying Antsy again.",
]

@export var passengers: Node3D # the boarding manager: who is on the plane
@export var takeoff: Node # requests only come while the plane is flying
@export var cargo: Node3D # the cargo manager: a player carrying a crate can't take an item
@export var time_limit: float = 35.0 # seconds a passenger waits before giving up
@export var first_delay: float = 20.0 # seconds of flying before the first request
@export var gap_start: float = 25.0 # seconds between requests at the start of the flight
@export var gap_end: float = 12.0 # seconds between requests once the flight has gone on a while
@export var ramp_time: float = 480.0 # seconds of flying until requests come every gap_end
@export var max_open: int = 3 # most requests waiting at once

# Declaring tracking variables
var requests: Dictionary = {} # seat name -> {"item": "food" or "water", "time_left": seconds}, on every computer
var held: Dictionary = {} # peer id -> "food" or "water", on every computer
var time_flying: float = 0.0 # server: seconds the plane has been flying
var _next_in: float = 0.0 # server: seconds until the next request
var _shown: Dictionary = {} # peer id -> the item shown in that player's hands


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	interact_range = GIVE_RANGE
	_next_in = first_delay

	# the server empties the hands of players who leave; everyone else asks what is going on
	if multiplayer.is_server():
		HighLevelNetworkHandler.player_left.connect(_on_player_left)
	else:
		_request_state.rpc_id(1)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	# counting every request down (the server's count is the one that matters)
	for seat_name in requests:
		requests[seat_name].time_left -= delta
	_show_requests()
	_place_items()

	# Guard case for clients: the server decides when requests open and run out
	if not multiplayer.is_server():
		return
	_check_timeouts()
	_spawn(delta)


# ---------------- giving (E near a passenger who asked) ----------------

func get_distance(player: Node3D) -> float:
	## This function measures to the nearest passenger waiting for something (see Interactable)
	# player: the player asking
	var p = _nearest_request(player)
	if p == null:
		return INF
	return _floor_distance(p.global_position, player.global_position)


func get_prompt(player: Node3D) -> String:
	## This function says what pressing E would do for the nearest passenger who asked (see Interactable)
	# player: the player asking
	var p = _nearest_request(player)

	# Guard case for nobody waiting, or a seated player
	if p == null or player.get("seat") != null:
		return ""

	# the right item gives it; otherwise saying what they want
	var want = requests[p.seat.name].item
	var have = held.get(player.name.to_int(), "")
	if have == want:
		return "Press E to give the %s" % want
	if have == "":
		return "They want %s" % want
	return "They want %s, not %s" % [want, have]


func interact(id: int) -> void:
	## This function hands the held item to the nearest passenger who asked, if it is what they want (server only)
	# id: the player who pressed E
	var player = _player(id)
	var p = _nearest_request(player) if player != null else null

	# Guard case for nobody to give to, or the wrong item (or nothing) in hand
	if p == null or held.get(id, "") != requests[p.seat.name].item:
		return

	_set_held.rpc(id, "")
	request_served.emit(id)
	_finish(p.seat.name, true)


# ---------------- the galley counters ----------------

func counter_prompt(player: Node3D, item: String) -> String:
	## This function says what pressing Q at a galley counter would do for a player ("" if nothing)
	# player: the player asking
	# item: what that counter gives
	var id = player.name.to_int()

	# Guard case for a seated player or hands full with a crate
	if player.get("seat") != null or (cargo != null and cargo.holds_crate(id)):
		return ""

	# Guard case for hands full with something that isn't ours (the toolkit)
	var have = held.get(id, "")
	if have == "" and player.get("held_item"):
		return ""

	# empty hands take one; the same item goes back; the other item can't be swapped here
	if have == "":
		return "Press Q to take %s" % item
	if have == item:
		return "Press Q to put the %s back" % item
	return ""


func use_counter(id: int, item: String) -> void:
	## This function takes an item from a counter or puts it back (server only; the Interactor checked the prompt)
	# id: the player who pressed Q
	# item: what that counter gives
	if held.get(id, "") == item:
		_set_held.rpc(id, "")
	else:
		_set_held.rpc(id, item)


# ---------------- opening and closing requests (server) ----------------

func gap_at(flying: float) -> float:
	## This function gives the wait between requests after flying a while (shorter as the flight goes on)
	# flying: seconds the plane has been flying
	return lerpf(gap_start, gap_end, clampf(flying / ramp_time, 0.0, 1.0))


func open_request(seat_name: String = "", item: String = "") -> String:
	## This function has a seated passenger ask for food or water, at random unless told (server only)
	# seat_name: whose seat, or "" for a random passenger who isn't already waiting
	# item: "food", "water", or "" for either
	# returns: the seat name of who asked, or "" if nobody could
	if seat_name == "":
		var free = []
		for p in passengers.passengers:
			if p.state == Passenger.State.SEATED and not requests.has(p.seat.name):
				free.append(p.seat.name)
		# Guard case for nobody free to ask
		if free.is_empty():
			return ""
		seat_name = free.pick_random()
	if item == "":
		item = ITEMS.pick_random()

	_open.rpc(seat_name, item, time_limit)
	return seat_name


func _spawn(delta: float) -> void:
	## This function opens a new request every so often while the plane is flying (server only)
	# delta: seconds since the last frame
	# Guard case for the plane not flying yet
	if takeoff == null or takeoff.phase != takeoff.Phase.FLYING:
		return

	time_flying += delta
	_next_in -= delta
	if _next_in > 0.0:
		return
	_next_in = gap_at(time_flying)

	# only so many at once, so it doesn't pile up past what the crew can do
	if requests.size() < max_open:
		open_request()


func _check_timeouts() -> void:
	## This function closes every request whose time ran out (server only)
	var late = []
	for seat_name in requests:
		if requests[seat_name].time_left <= 0.0:
			late.append(seat_name)
	for seat_name in late:
		_finish(seat_name, false)


func _finish(seat_name: String, served: bool) -> void:
	## This function closes a request for everyone, with a thank you or a complaint (server only)
	# seat_name: whose request
	# served: true if they got what they wanted, false if the time ran out
	var req = requests[seat_name]
	request_closed.emit(served, maxf(req.time_left, 0.0), time_limit)
	var line = THANKS_LINES.pick_random() if served else MISSED_LINES.pick_random()
	_close.rpc(seat_name, line)


@rpc("authority", "call_local", "reliable")
func _open(seat_name: String, item: String, time_left: float) -> void:
	## This function runs on everyone when a passenger asks for something
	# seat_name: whose seat
	# item: "food" or "water"
	# time_left: seconds before they give up
	requests[seat_name] = {"item": item, "time_left": time_left}


@rpc("authority", "call_local", "reliable")
func _close(seat_name: String, line: String) -> void:
	## This function runs on everyone when a request is served or runs out
	# seat_name: whose request
	# line: what the passenger says about it
	requests.erase(seat_name)
	var p = _passenger_at(seat_name)
	if p != null:
		p.clear_request()
		p.say(line)


# ---------------- showing it ----------------

func _show_requests() -> void:
	## This function keeps every waiting passenger's thought cloud and countdown up to date
	for seat_name in requests:
		var p = _passenger_at(seat_name)
		# Guard case for a passenger this computer doesn't have yet
		if p == null:
			continue
		var req = requests[seat_name]
		p.show_request(req.item, maxf(req.time_left, 0.0), time_limit)


func _place_items() -> void:
	## This function keeps every held item in front of the player holding it
	for id in _shown:
		var player = _player(id)
		var shown: Node3D = _shown[id]

		# Guard case for a holder that isn't on this computer yet (or just left)
		if player == null:
			shown.visible = false
			continue
		shown.visible = true
		shown.global_transform = Transform3D(player.global_basis, player.global_transform * HAND_OFF)
		player.set("held_item", held[id]) # a late joiner's players may arrive after the item


@rpc("authority", "call_local", "reliable")
func _set_held(id: int, item: String) -> void:
	## This function runs on everyone when a player takes an item or gives it away ("" = empty hands)
	# id: the player
	# item: "food", "water" or ""
	# throwing away the old item in their hands
	if _shown.has(id):
		_shown[id].queue_free()
		_shown.erase(id)

	# empty hands: nothing more to show
	var player = _player(id)
	if item == "":
		held.erase(id)
		if player != null:
			player.set("held_item", "")
		return

	held[id] = item
	_shown[id] = GalleyCounter.make_item(item)
	add_child(_shown[id])
	_place_items()


# ---------------- players leaving and joining late ----------------

func _on_player_left(id: int) -> void:
	## This function empties the hands of a player who left (server only)
	# id: the player who left
	if held.has(id):
		_set_held.rpc(id, "")


@rpc("any_peer", "call_remote", "reliable")
func _request_state() -> void:
	## This function runs on the server when a computer loads the airport and asks who wants what and who holds what
	var asks = []
	for seat_name in requests:
		asks.append([seat_name, requests[seat_name].item, requests[seat_name].time_left])
	var hands = []
	for id in held:
		hands.append([id, held[id]])
	_apply_state.rpc_id(multiplayer.get_remote_sender_id(), asks, hands)


@rpc("authority", "call_remote", "reliable")
func _apply_state(asks: Array, hands: Array) -> void:
	## This function runs on a client with the server's open requests and what everyone holds
	# asks: [seat name, item, seconds left] for each open request
	# hands: [peer id, item] pairs
	for ask in asks:
		_open(ask[0], ask[1], ask[2])
	for pair in hands:
		_set_held(pair[0], pair[1])


# ---------------- helpers ----------------

func _nearest_request(player: Node3D) -> Node3D:
	## This function finds the closest passenger waiting for something (or null)
	# player: who is looking
	var best = null
	var best_dist = INF
	for seat_name in requests:
		var p = _passenger_at(seat_name)
		if p == null:
			continue
		var dist = _floor_distance(p.global_position, player.global_position)
		if dist < best_dist:
			best = p
			best_dist = dist
	return best


func _passenger_at(seat_name: String) -> Node3D:
	## This function finds the passenger sitting in a seat (or null)
	# seat_name: the seat's node name
	# Guard case for no boarding manager (a level without passengers)
	if passengers == null:
		return null
	for p in passengers.passengers:
		if p.seat.name == seat_name:
			return p
	return null


func _floor_distance(a: Vector3, b: Vector3) -> float:
	## This function measures between two points on the floor only, so height doesn't matter
	# a: one point
	# b: the other point
	return Vector2(a.x - b.x, a.z - b.z).length()


func _player(id: int) -> Node3D:
	## This function finds a player by peer id (players are named by their id)
	# id: the peer
	# Guard case for no current scene (the map loaded by a tool or test, not by the game)
	var scene = get_tree().current_scene
	if scene == null:
		return null
	return scene.get_node_or_null(str(id))
