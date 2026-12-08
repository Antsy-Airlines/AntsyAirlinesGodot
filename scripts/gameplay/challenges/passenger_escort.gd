class_name PassengerEscort
extends Challenge
## Passenger escort: now and then in flight (when the challenge director says) a seated passenger gets up and
## wanders up and down the aisle, and the plane takes damage while they do (Integrity drains).
## A player holds E on them to lead them: they follow close behind at the player's pace (always on the
## side away from their row, so they are pulled toward it), and once the player reaches the row they sit back down
## by themselves. Letting go of E lets go of them, and they wander on.
## Turbulence can also throw passengers out of their seats (knock_out). They land a few rows away in the aisle and
## stay there dazed instead of wandering, and while nobody helps them the scared passengers lower the rating
## instead of the plane taking damage. Putting them back is the same: lead them to their row.
## While leading, the player's hands are full (their Carry holds the passenger: no crates, food or toolkit), and a
## red marker over the passenger's seat, seen through everything, shows the leader where to take them (only on the
## leader's own computer).
## What passengers say when they get up, are thrown out or sit back down fits their mood (DialogueBank).
## The server decides who gets up, where they walk, who leads them and when they are back; every computer moves
## the passenger itself from what the server said (passengers aren't networked, see passenger.gd), and the
## leaders are players, who are synced already.
## This node sits under the plane with no offset, like the passengers, so every spot is in the plane's own space.


# Declaring Default/Const variables
const HELD_ITEM := "passenger" # what a leader's hands hold (see Carry)
const GRAB_RANGE := 1.8 # metres from a passenger a player can take them by the hand from
const LEAD_GAP := 0.9 # metres a led passenger keeps behind their leader, along the aisle
const ROW_REACH := 0.6 # metres along the aisle from the passenger's row the leader must get to, to sit them back down
const IN_AISLE := 0.05 # metres off the middle of the aisle that still counts as in it
const PAUSE_MIN := 1.0 # shortest stop (seconds) between two walks while wandering
const PAUSE_MAX := 3.0 # longest stop
const WANDER_MIN := 1.5 # shortest walk (metres) up or down the aisle
const WANDER_MAX := 5.0 # longest walk
const THROW_MIN := 1.5 # shortest distance (metres) along the aisle from their row a knocked-out passenger lands
const THROW_MAX := 3.0 # longest
const RATING_STEP := 0.05 # the rating is lowered in steps this big, since it only keeps two decimals
const SEAT_MARKER_HEIGHT := 1.3 # metres over a seat's floor marker that the seat marker's arrow points (over the backrest)

@export var passengers: Boarding # the boarding manager: who is on the plane, and where the aisle is
@export var integrity: Integrity # the integrity it drains while someone wanders
@export var rating: PassengerRating # the passenger rating it lowers while someone is knocked out
@export var max_out: int = 2 # most passengers out of their seats for the director to send another one (turbulence can knock out more)
@export var drain_per_sec: float = 0.75 # integrity lost every second for each passenger wandering (not while led)
@export var scare_per_sec: float = 0.05 # rating lost every second for each passenger knocked out (not while led)

# Declaring tracking variables
var out: Dictionary = {} # seat name -> {"leader": peer id (0 = nobody), "target": where they walk to, "time": seconds out, "knocked": thrown out by turbulence}, on every computer
var _walk_in: Dictionary = {} # server: seat name -> seconds until they walk somewhere new (knocked-out passengers walk once, to where they land)
var _rating_owed: float = 0.0 # server: rating lost so far that is still under one RATING_STEP
var _ends: Vector2 = Vector2.ZERO # the back and front rows' z along the aisle (worked out once)
var seat_marker: WorldMarker = null # over the seat of the passenger we lead (our own computer only; null on a dedicated server)


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	interact_range = GRAB_RANGE
	hold_to_use = true # held E leads them, letting go lets go

	# the marker over the seat to take a led passenger to (nobody watches a dedicated server)
	if not HighLevelNetworkHandler.is_server_launch():
		seat_marker = WorldMarker.new()
		seat_marker.name = "SeatMarker"
		seat_marker.kind = WorldLabel.Kind.DANGER # red, apart from the yellow E marker and the amber task marker
		seat_marker.see_through = true # seats hide behind each other
		add_child(seat_marker)

	# everyone but the server asks who is already out of their seat
	if not multiplayer.is_server():
		_request_state.rpc_id(1)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	# leading on every computer: each led passenger follows their leader (the server's view is the one that matters)
	for seat_name in out:
		out[seat_name].time += delta
		_lead(seat_name)
	_place_seat_marker()

	# Guard case for clients: the server decides the rest
	if not multiplayer.is_server():
		return
	_while_out(delta)


# ---------------- leading (hold E near a passenger out of their seat) ----------------

func get_distance(player: Node3D) -> float:
	## This function measures to the passenger this player leads, or else the nearest one nobody leads (see Interactable)
	# player: the player asking
	var p = _passenger_at(_led_by(player.name.to_int()))
	if p == null:
		p = _nearest_free(player)
	if p == null:
		return INF
	return _floor_distance(p.global_position, player.global_position)


func get_marker_position(player: Node3D) -> Vector3:
	## This function floats the marker over the passenger E would take, and shows none while we lead one
	## (see Interactable)
	# player: the player asking
	# Guard case for leading someone already, or nobody in reach
	var p = _nearest_free(player) if _led_by(player.name.to_int()) == "" else null
	if p == null:
		return NO_MARKER
	return p.marker_spot()


func get_prompt(player: Node3D) -> String:
	## This function says what holding E would do here (see Interactable)
	# player: the player asking
	var id = player.name.to_int()
	if _led_by(id) != "":
		return "Leading them back to their seat"

	# Guard case for nobody to lead, a seated player, or full hands
	if _nearest_free(player) == null or not _can_take(player):
		return ""
	return "Hold E to lead them back"


func interact(id: int) -> void:
	## This function has a player take the nearest wandering passenger by the hand (server only)
	# id: the player who pressed E
	var player = _player(id)

	# Guard case for a player who is gone, already leads someone, or can't take anyone
	if player == null or _led_by(id) != "" or not _can_take(player):
		return
	var p = _nearest_free(player)
	if p == null:
		return

	# a knocked-out passenger caught before they landed doesn't get thrown again after
	if out[p.seat.name].knocked:
		_walk_in.erase(p.seat.name)
	_set_leader.rpc(p.seat.name, id, p.position)
	Carry.of(player).pick_up(HELD_ITEM, self)


func release(id: int) -> void:
	## This function has a player let go of the passenger they lead, who wanders on from there (server only)
	# id: the player who let go of E
	var seat_name = _led_by(id)

	# Guard case for nobody led by them
	if seat_name == "":
		return
	_let_go(seat_name)


func drop_held(id: int) -> void:
	## This function makes a player let go of the passenger they lead (server only, for Carry.drop)
	# id: the player
	# Guard case for nobody led by them: just emptying the hands
	if _led_by(id) == "":
		var hands = Carry.of(_player(id))
		if hands != null:
			hands.release(self)
		return
	release(id)


static func lead_spot(row: Vector3, leader: Vector3, aisle_x: float, floor_y: float, ends: Vector2) -> Vector3:
	## This function gives where a led passenger should be: in the aisle, LEAD_GAP from the leader on the side away
	## from their row (pulled toward it). It only depends on the leader and the row, so every computer agrees.
	# row: the passenger's spot in the aisle by their row (plane space)
	# leader: where the leader is (plane space)
	# aisle_x: the middle of the aisle
	# floor_y: the cabin floor
	# ends: the lowest and highest z the passenger may go to
	# returns: the spot, in plane space
	var z = leader.z - signf(row.z - leader.z) * LEAD_GAP
	return Vector3(aisle_x, floor_y, clampf(z, ends.x, ends.y))


func _lead(seat_name: String) -> void:
	## This function moves a led passenger after their leader (every computer)
	# seat_name: whose seat
	var leader_id = out[seat_name].leader

	# Guard case for nobody leading, or someone this computer doesn't have yet
	if leader_id == 0:
		return
	var p = _passenger_at(seat_name)
	var leader = _player(leader_id)
	if p == null or leader == null:
		return

	var at = passengers.to_local(leader.global_position)
	var ends = _aisle_ends()
	p.follow(lead_spot(p.row_spot(), at, passengers.aisle_x, passengers.floor_y, Vector2(ends.x - 0.5, passengers.door_spot.z)), at)


# ---------------- sending them out (server, for the director) ----------------

func can_start() -> bool:
	## This function says if a passenger could get up now: not too many out, and someone free to (for the director)
	return out.size() < max_out and not _free_seats().is_empty()


func start() -> bool:
	## This function has a random seated passenger get up and wander (server only, for the director)
	# returns: true if someone got up
	return send_out() != ""


func active_count() -> int:
	## This function says how many passengers are out of their seats (for the director)
	return out.size()


func send_out(seat_name: String = "") -> String:
	## This function has a seated passenger get up and start wandering, at random unless told (server only)
	# seat_name: whose seat, or "" for a random passenger who is free
	# returns: the seat name of who got up, or "" if nobody could
	if seat_name == "":
		var free = _free_seats()
		# Guard case for nobody free to get up
		if free.is_empty():
			return ""
		seat_name = free.pick_random()

	# Guard case for a passenger already out
	if out.has(seat_name):
		return ""
	_get_up.rpc(seat_name, _line_for(seat_name, "escort_up"), false)
	_walk_in[seat_name] = Passenger.SIT_TIME + randf_range(PAUSE_MIN, PAUSE_MAX) / 2.0
	return seat_name


func knock_out(count: int) -> Array:
	## This function throws random seated passengers out of their seats into the aisle (server only, for the turbulence)
	# count: how many at most
	# returns: the seat names of who was thrown out
	var free = _free_seats()
	free.shuffle()
	var knocked = free.slice(0, maxi(count, 0))
	for seat_name in knocked:
		_get_up.rpc(seat_name, _line_for(seat_name, "escort_knocked"), true)
		_walk_in[seat_name] = Passenger.SIT_TIME
	return knocked


func _free_seats() -> Array:
	## This function gives the seats of seated passengers who could get up (not waiting for food or water)
	var free = []
	# Guard case for no boarding manager (a level without passengers)
	if passengers == null:
		return free
	for p in passengers.passengers:
		if p.state == Passenger.State.SEATED and not p.is_out() and not p.has_request() and not out.has(p.seat.name):
			free.append(p.seat.name)
	return free


# ---------------- while they are out (server) ----------------

func _while_out(delta: float) -> void:
	## This function drains integrity for everyone wandering and the rating for everyone knocked out, walks them
	## about, lets go when a leader is gone, and sits a led passenger down once their leader reaches their row (server only)
	# delta: seconds since the last frame
	var scared = 0 # knocked-out passengers nobody helps yet
	for seat_name in out.keys():
		var p = _passenger_at(seat_name)
		# Guard case for a passenger that isn't there (should not happen on the server)
		if p == null:
			continue

		var leader_id = out[seat_name].leader
		if leader_id != 0:
			# a leader who left, or sat down, lets go
			var leader = _player(leader_id)
			if leader == null or leader.get("seat") != null:
				_let_go(seat_name)
				continue
			# the leader got them to their row: sitting down by themselves
			var at = passengers.to_local(leader.global_position)
			if p.is_led() and absf(at.z - p.row_spot().z) <= ROW_REACH:
				_put_back(seat_name)
			continue

		# knocked out: the scared passengers lower the rating; wandering: the plane takes damage
		var knocked = out[seat_name].knocked
		if knocked:
			scared += 1
		elif integrity != null:
			integrity.damage(drain_per_sec * delta)

		# Guard case for nowhere to walk (a knocked-out passenger who already landed)
		if not _walk_in.has(seat_name):
			continue
		_walk_in[seat_name] -= delta
		if _walk_in[seat_name] > 0.0:
			continue

		# landing a few rows away once, or walking somewhere new now and then
		var to = _throw_spot(p) if knocked else _wander_spot(p)
		if knocked:
			_walk_in.erase(seat_name)
		else:
			_walk_in[seat_name] = p.position.distance_to(to) / Passenger.WALK_SPEED + randf_range(PAUSE_MIN, PAUSE_MAX)
		_walk_to.rpc(seat_name, p.position, to)

	_scare(scared, delta)


func _scare(scared: int, delta: float) -> void:
	## This function lowers the rating for the knocked-out passengers, in RATING_STEP steps (server only)
	# scared: how many are knocked out with nobody helping them
	# delta: seconds since the last frame
	_rating_owed += scare_per_sec * scared * delta
	# Guard case for less than a step owed so far
	if _rating_owed < RATING_STEP:
		return
	if rating != null:
		rating.change(-_rating_owed)
	_rating_owed = 0.0


func _throw_spot(p: Passenger) -> Vector3:
	## This function picks where a knocked-out passenger lands: in the aisle a few rows from their own, inside the cabin
	# p: the passenger
	# returns: the spot, in plane space
	var ends = _aisle_ends()
	var row = p.row_spot().z
	var dist = randf_range(THROW_MIN, THROW_MAX) * (1.0 if randf() < 0.5 else -1.0)

	# the other way if that would be past an end of the aisle
	var z = row + dist
	if z < ends.x or z > ends.y:
		z = row - dist
	return Vector3(passengers.aisle_x, passengers.floor_y, clampf(z, ends.x, ends.y))


func _wander_spot(p: Passenger) -> Vector3:
	## This function picks where a wandering passenger walks next: out of their row first, then up or down the aisle
	# p: the passenger
	# returns: the spot, in plane space
	# still in their row: stepping out into the aisle first
	if absf(p.position.x - passengers.aisle_x) > IN_AISLE:
		return p.row_spot()

	var ends = _aisle_ends()
	var z = p.position.z + randf_range(WANDER_MIN, WANDER_MAX) * (1.0 if randf() < 0.5 else -1.0)
	return Vector3(passengers.aisle_x, passengers.floor_y, clampf(z, ends.x, ends.y))


func _let_go(seat_name: String) -> void:
	## This function lets go of a led passenger where they stand; they wander on after a short stop, or stay
	## there if they were knocked out (server only)
	# seat_name: whose seat
	var p = _passenger_at(seat_name)
	var leader_id = out[seat_name].leader
	if not out[seat_name].knocked:
		_walk_in[seat_name] = randf_range(PAUSE_MIN, PAUSE_MAX)
	_set_leader.rpc(seat_name, 0, p.position if p != null else Vector3.ZERO)
	_free_hands(leader_id)


func _put_back(seat_name: String) -> void:
	## This function sits a passenger back down for everyone and counts it as fixed (server only)
	# seat_name: whose seat
	var info = out[seat_name]
	fixed.emit([info.leader] if info.leader != 0 else [], info.time)
	_walk_in.erase(seat_name)
	_sit_back.rpc(seat_name, _line_for(seat_name, "escort_thanks"))
	_free_hands(info.leader)


func _free_hands(id: int) -> void:
	## This function empties the hands of a player who no longer leads anyone (server only)
	# id: the old leader (0 = nobody)
	var hands = Carry.of(_player(id))
	if hands != null:
		hands.release(self)


# ---------------- telling everyone ----------------

@rpc("authority", "call_local", "reliable")
func _get_up(seat_name: String, line: String, knocked: bool) -> void:
	## This function runs on everyone when a passenger gets up out of their seat, or is thrown out of it
	# seat_name: whose seat
	# line: what they say about it ("" for nothing)
	# knocked: true if turbulence threw them out (they stay where they land)
	out[seat_name] = {"leader": 0, "target": Vector3.ZERO, "time": 0.0, "knocked": knocked}
	var p = _passenger_at(seat_name)
	# Guard case for a passenger this computer doesn't have yet
	if p == null:
		return
	p.get_up()
	if line != "":
		p.say(line)
	# a passenger getting up on their own starts the escort (thrown-out ones have the turbulence sound)
	if not knocked:
		Sfx.play(&"passenger_up", p.global_position)


@rpc("authority", "call_local", "reliable")
func _walk_to(seat_name: String, from: Vector3, to: Vector3) -> void:
	## This function runs on everyone when a wandering passenger walks somewhere new
	# seat_name: whose seat
	# from: where they are on the server
	# to: where they walk to
	# Guard case for a passenger who is no longer out
	if not out.has(seat_name):
		return
	out[seat_name].target = to
	var p = _passenger_at(seat_name)
	if p != null:
		p.walk_to(from, to)


@rpc("authority", "call_local", "reliable")
func _set_leader(seat_name: String, id: int, pos: Vector3) -> void:
	## This function runs on everyone when someone takes a passenger by the hand or lets go
	# seat_name: whose seat
	# id: who leads them now (0 = nobody)
	# pos: where the passenger is on the server
	# Guard case for a passenger who is no longer out
	if not out.has(seat_name):
		return

	out[seat_name].leader = id
	out[seat_name].target = pos
	var p = _passenger_at(seat_name)
	if p != null:
		p.stand_at(pos)
	# following right away, so the warning goes this frame
	_lead(seat_name)


@rpc("authority", "call_local", "reliable")
func _sit_back(seat_name: String, line: String) -> void:
	## This function runs on everyone when a passenger is back at their row and sits down
	# seat_name: whose seat
	# line: what they say about it
	# Guard case for a passenger who is no longer out
	if not out.has(seat_name):
		return
	out.erase(seat_name)

	var p = _passenger_at(seat_name)
	if p != null:
		p.sit_back()
		if line != "":
			p.say(line)
		Sfx.play(&"passenger_seated", p.global_position)


# ---------------- joining late ----------------

@rpc("any_peer", "call_remote", "reliable")
func _request_state() -> void:
	## This function runs on the server when a computer loads the airport and asks who is out of their seat
	var list = []
	for seat_name in out:
		var p = _passenger_at(seat_name)
		var pos = p.position if p != null else Vector3.ZERO
		var info = out[seat_name]
		list.append([seat_name, info.leader, pos, info.target, info.time, info.knocked])
	_apply_state.rpc_id(multiplayer.get_remote_sender_id(), list)


@rpc("authority", "call_remote", "reliable")
func _apply_state(list: Array) -> void:
	## This function runs on a client with everyone out of their seat as the server sees them
	# list: [seat name, leader id, position, walk target, seconds out, knocked out] for each
	for entry in list:
		var seat_name = entry[0]
		_get_up(seat_name, "", entry[5])
		out[seat_name].time = entry[4]
		_set_leader(seat_name, entry[1], entry[2])

		# still walking somewhere: carrying on from where the server has them
		if entry[1] == 0 and entry[3] != entry[2]:
			_walk_to(seat_name, entry[2], entry[3])


# ---------------- showing the leader the way ----------------

static func seat_label(seat_name: String) -> String:
	## This function gives the text over a seat's marker, like "SEAT 3L" for the seat "Row3L"
	# seat_name: the seat's node name
	return "SEAT %s" % seat_name.trim_prefix("Row")


func _place_seat_marker() -> void:
	## This function floats the red marker over the seat of the passenger our player leads, or hides it
	# Guard case for no marker on this computer
	if seat_marker == null:
		return
	var p = _passenger_at(_led_by(multiplayer.get_unique_id()))
	if p == null:
		seat_marker.hide_marker()
		return
	seat_marker.point_at(p.seat.global_position + p.seat.global_basis.y * SEAT_MARKER_HEIGHT, seat_label(p.seat.name))


# ---------------- helpers ----------------

func _line_for(seat_name: String, situation: String) -> String:
	## This function picks what a passenger says in a situation, in their mood (server only)
	# seat_name: whose seat
	# situation: a DialogueBank situation, like "escort_up"
	var p = _passenger_at(seat_name)
	return DialogueBank.pick(situation, p.mood if p != null else DialogueBank.ANY)


func _led_by(id: int) -> String:
	## This function gives the seat of the passenger a player leads ("" if none)
	# id: the player
	# Guard case for nobody (peer ids start at 1)
	if id == 0:
		return ""
	for seat_name in out:
		if out[seat_name].leader == id:
			return seat_name
	return ""


func _nearest_free(player: Node3D) -> Passenger:
	## This function finds the closest wandering passenger nobody leads, in reach of a player (or null)
	# player: who is looking
	var best = null
	var best_dist = interact_range
	for seat_name in out:
		var p = _passenger_at(seat_name)
		# Guard case for someone still getting up, already led, or not here yet
		if p == null or out[seat_name].leader != 0 or not p.is_wandering():
			continue
		var dist = _floor_distance(p.global_position, player.global_position)
		if dist <= best_dist:
			best = p
			best_dist = dist
	return best


func _can_take(player: Node3D) -> bool:
	## This function says if a player could take someone by the hand: standing, with nothing in their hands
	# player: their node
	var hands = Carry.of(player)
	return hands != null and hands.can_pick_up()


func _aisle_ends() -> Vector2:
	## This function gives the z of the back row and the front row along the aisle, in plane space (worked out once)
	# Guard case for having worked it out already
	if _ends != Vector2.ZERO:
		return _ends
	var low = INF
	var high = -INF
	for s in passengers.cabin_seats():
		var z = passengers.to_local(s.exit_transform().origin).z
		low = minf(low, z)
		high = maxf(high, z)
	_ends = Vector2(low, high)
	return _ends


func _passenger_at(seat_name: String) -> Passenger:
	## This function finds the passenger of a seat (or null)
	# seat_name: the seat's node name
	# Guard case for no boarding manager (a level without passengers), or no seat
	if passengers == null or seat_name == "":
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
	# Guard case for nobody, or no current scene (the map loaded by a tool or test, not by the game)
	var scene = get_tree().current_scene
	if id == 0 or scene == null:
		return null
	return scene.get_node_or_null(str(id))
