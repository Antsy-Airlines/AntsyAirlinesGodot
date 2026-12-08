class_name FoodService
extends Challenge
## Food and water requests: once the plane is flying, the challenge director now and then has a seated passenger
## want food or water.
## They ask for it out loud, in their mood, with the item named in its colour, and the line stays up over their head
## with a countdown under it until they are served or give up. A player takes the item from the galley counters at
## the front of the cabin, against the cockpit wall (this node's children), carries it over (one item at a time, never with a crate) and
## gives it to them with E before the time runs out. If it runs out, they give up and complain.
## The server picks who asks, when, and what they say, keeps the timers and decides who holds what. Every computer
## shows the result.
## What a player holds goes through their Carry, so full hands (a crate, the toolkit, a passenger) can't take an item.
## This node sits under the plane with no offset, like the passengers.

signal request_closed(served: bool, time_left: float, time_limit: float) # server: a request was served or ran out
signal request_served(id: int)

# Declaring Default/Const variables
const ITEMS: Array[String] = ["food", "water"]
const GIVE_RANGE := 2.2 # metres a player can hand an item to a seated passenger from (they sit beside the aisle)
const HAND_OFF := Vector3(0, 1.05, 0.45) # where a held item's bottom sits from the player's feet (up, in front)
const TICK_FROM := 5.0 # seconds left on a request from which its countdown ticks every second

@export var passengers: Boarding # the boarding manager: who is on the plane
@export var takeoff: Takeoff # requests only come while the plane is flying
@export var time_limit: float = 35.0 # seconds a passenger waits before giving up
@export var max_open: int = 3 # most requests waiting at once

# Declaring tracking variables
var requests: Dictionary = {} # seat name -> {"item": "food" or "water", "time_left": seconds, "line": what they asked}, on every computer
var held: Dictionary = {} # peer id -> "food" or "water", on every computer
var _shown: Dictionary = {} # peer id -> the item shown in that player's hands


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	interact_range = GIVE_RANGE

	# the server empties the hands of players who leave; everyone else asks what is going on
	if multiplayer.is_server():
		HighLevelNetworkHandler.player_left.connect(_on_player_left)
	else:
		_request_state.rpc_id(1)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	# counting every request down (the server's count is the one that matters), ticking near the end
	for seat_name in requests:
		var before: float = requests[seat_name].time_left # seconds left last frame
		requests[seat_name].time_left -= delta
		_tick(seat_name, before, requests[seat_name].time_left)
	_show_requests()
	_place_items()

	# Guard case for clients: the server decides when requests run out
	if not multiplayer.is_server():
		return
	_check_timeouts()


# ---------------- giving (E near a passenger who asked) ----------------

func get_distance(player: Node3D) -> float:
	## This function measures to the nearest passenger waiting for something (see Interactable)
	# player: the player asking
	var p = _nearest_request(player)
	if p == null:
		return INF
	return _floor_distance(p.global_position, player.global_position)


func get_marker_position(player: Node3D) -> Vector3:
	## This function floats the marker over the passenger E would serve (see Interactable)
	# player: the player asking
	var p = _nearest_request(player)
	if p == null:
		return NO_MARKER
	return p.marker_spot()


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

	_hand(id, "", true)
	request_served.emit(id)
	_finish(p.seat.name, true)


# ---------------- the galley counters ----------------

func counter_prompt(player: Node3D, item: String) -> String:
	## This function says what pressing E at a galley counter would do for a player ("" if nothing)
	# player: the player asking
	# item: what that counter gives
	var hands = Carry.of(player)

	# Guard case for a seated player, or a node without hands
	if hands == null or player.get("seat") != null:
		return ""

	# empty hands take one; the same item goes back; anything else (the other item, a crate...) can't be swapped here
	if hands.can_pick_up():
		return "Press E to take %s" % item
	if held.get(player.name.to_int(), "") == item:
		return "Press E to put the %s back" % item
	return ""


func use_counter(id: int, item: String) -> void:
	## This function takes an item from a counter or puts it back (server only; the Interactor checked the prompt)
	# id: the player who pressed E
	# item: what that counter gives
	if held.get(id, "") == item:
		_hand(id, "")
		return

	# Guard case for hands that can't take it (checked again here: the prompt may be a frame old)
	var hands = Carry.of(_player(id))
	if hands == null or not hands.can_pick_up():
		return
	_hand(id, item)


func drop_held(id: int) -> void:
	## This function sends a player's food or water back to the galley (server only, for Carry.drop)
	# id: the player
	_hand(id, "")


func _hand(id: int, item: String, served: bool = false) -> void:
	## This function puts an item in a player's hands or empties them, for everyone (server only)
	# id: the player
	# item: "food", "water" or "" for empty hands
	# served: true when the hands empty because the item went to a passenger
	_set_held.rpc(id, item, served)

	# Guard case for a player who is gone (left the game)
	var hands = Carry.of(_player(id))
	if hands == null:
		return
	if item == "":
		hands.release(self)
	else:
		hands.pick_up(item, self)


# ---------------- opening and closing requests (server) ----------------

func can_start() -> bool:
	## This function says if a new request could open now: not too many waiting, and someone free to ask (for the director)
	return requests.size() < max_open and not _free_seats().is_empty()


func start() -> bool:
	## This function opens a request for a random passenger (server only, for the director)
	# returns: true if someone asked
	return open_request() != ""


func active_count() -> int:
	## This function says how many requests are waiting (for the director)
	return requests.size()


func open_request(seat_name: String = "", item: String = "") -> String:
	## This function has a seated passenger ask for food or water, at random unless told (server only)
	# seat_name: whose seat, or "" for a random passenger who isn't already waiting
	# item: "food", "water", or "" for either
	# returns: the seat name of who asked, or "" if nobody could
	if seat_name == "":
		var free = _free_seats()
		# Guard case for nobody free to ask
		if free.is_empty():
			return ""
		seat_name = free.pick_random()
	if item == "":
		item = ITEMS.pick_random()

	var p = _passenger_at(seat_name)
	var mood = p.mood if p != null else DialogueBank.ANY
	_open.rpc(seat_name, item, time_limit, DialogueBank.item_line(DialogueBank.pick("request", mood), item))
	return seat_name


func _free_seats() -> Array:
	## This function gives the seats of seated passengers who aren't already waiting for something
	var free = []
	# Guard case for no boarding manager (a level without passengers)
	if passengers == null:
		return free
	for p in passengers.passengers:
		if p.state == Passenger.State.SEATED and not requests.has(p.seat.name):
			free.append(p.seat.name)
	return free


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
	var p = _passenger_at(seat_name)
	var mood = p.mood if p != null else DialogueBank.ANY
	_close.rpc(seat_name, DialogueBank.pick("request_thanks" if served else "request_missed", mood), served)


@rpc("authority", "call_local", "reliable")
func _open(seat_name: String, item: String, time_left: float, line: String = "") -> void:
	## This function runs on everyone when a passenger asks for something
	# seat_name: whose seat
	# item: "food" or "water"
	# time_left: seconds before they give up
	# line: what they say to ask, BBCode naming the item ("" for the plain item name)
	if line == "":
		line = DialogueBank.item_tag(item) + "?"
	requests[seat_name] = {"item": item, "time_left": time_left, "line": line}
	var p = _passenger_at(seat_name)
	if p != null:
		p.ask(line)
		p.show_request(time_left, time_limit)


@rpc("authority", "call_local", "reliable")
func _close(seat_name: String, line: String, served: bool = true) -> void:
	## This function runs on everyone when a request is served or runs out
	# seat_name: whose request
	# line: what the passenger says about it
	# served: false when the time ran out (the passenger sounds let down)
	requests.erase(seat_name)
	var p = _passenger_at(seat_name)
	if p != null:
		p.clear_request()
		if line != "":
			p.say(line)
		if not served:
			Sfx.play(&"request_failed", p.global_position)


# ---------------- showing it ----------------

func _show_requests() -> void:
	## This function keeps every waiting passenger's countdown up to date
	for seat_name in requests:
		var p = _passenger_at(seat_name)
		# Guard case for a passenger this computer doesn't have yet
		if p == null:
			continue
		# a passenger who arrived after their request (a late joiner's boarding) asks now
		if not p.has_request():
			p.ask(requests[seat_name].line)
		p.show_request(maxf(requests[seat_name].time_left, 0.0), time_limit)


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


@rpc("authority", "call_local", "reliable")
func _set_held(id: int, item: String, served: bool = false) -> void:
	## This function runs on everyone when a player takes an item, puts it back or gives it away ("" = empty hands)
	# id: the player
	# item: "food", "water" or ""
	# served: true when it went to a passenger (a serve sound, not a put-back one)
	var old: String = held.get(id, "") # what they held before
	var player = _player(id)
	var at: Vector3 = player.global_position if player != null else global_position # where the sound comes from
	if item != "":
		Sfx.play(StringName(item + "_pickup"), at)
	elif served and old != "":
		Sfx.play(StringName(old + "_serve"), at)
	elif old != "":
		Sfx.play(StringName(old + "_dropoff"), at)
	_show_held(id, item)


func _show_held(id: int, item: String) -> void:
	## This function shows an item in a player's hands, or empty hands, without a sound (late joiners snap to it)
	# id: the player
	# item: "food", "water" or ""
	# throwing away the old item in their hands
	if _shown.has(id):
		_shown[id].queue_free()
		_shown.erase(id)

	# empty hands: nothing more to show
	if item == "":
		held.erase(id)
		return

	held[id] = item
	_shown[id] = GalleyCounter.make_item(item)
	add_child(_shown[id])
	_place_items()


func _tick(seat_name: String, before: float, after: float) -> void:
	## This function ticks once a second from the passenger who asked, in a request's last few seconds
	# seat_name: whose request
	# before: seconds left last frame
	# after: seconds left now
	# Guard case for a request not near its end yet, or still in the same whole second
	if after > TICK_FROM or after <= 0.0 or ceilf(after) == ceilf(before):
		return
	var p = _passenger_at(seat_name)
	if p != null:
		Sfx.play(&"request_tick", p.global_position)


# ---------------- players leaving and joining late ----------------

func _on_player_left(id: int) -> void:
	## This function empties the hands of a player who left (server only)
	# id: the player who left
	if held.has(id):
		_hand(id, "")


@rpc("any_peer", "call_remote", "reliable")
func _request_state() -> void:
	## This function runs on the server when a computer loads the airport and asks who wants what and who holds what
	var asks = []
	for seat_name in requests:
		var req = requests[seat_name]
		asks.append([seat_name, req.item, req.time_left, req.line])
	var hands = []
	for id in held:
		hands.append([id, held[id]])
	_apply_state.rpc_id(multiplayer.get_remote_sender_id(), asks, hands)


@rpc("authority", "call_remote", "reliable")
func _apply_state(asks: Array, hands: Array) -> void:
	## This function runs on a client with the server's open requests and what everyone holds
	# asks: [seat name, item, seconds left, what they asked] for each open request
	# hands: [peer id, item] pairs
	for ask in asks:
		_open(ask[0], ask[1], ask[2], ask[3])
	for pair in hands:
		_show_held(pair[0], pair[1])


# ---------------- helpers ----------------

func _nearest_request(player: Node3D) -> Passenger:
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


func _passenger_at(seat_name: String) -> Passenger:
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
