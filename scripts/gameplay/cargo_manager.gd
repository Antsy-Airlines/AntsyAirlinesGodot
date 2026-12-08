class_name CargoManager
extends Interactable
## Cargo loading: players press E to pick up a crate, carry it into the plane and put it down anywhere inside.
## A crate counts as loaded while it sits inside the plane; picking it back up takes it out of the count.
## Heavy crates need two players: each presses E on it, then they carry it together, slower. A player with the
## 405 Benchpress upgrade (Upgrade.BENCHPRESS) lifts one on their own: they are both its holder and its helper.
## The server decides who holds what and what counts as loaded. Every computer just shows the result.
## E presses and the prompt come through each player's Interactor, like every other Interactable.
## A player's Carry says what their hands hold: a crate fills them (no sprinting), and a lifted heavy one slows them.

signal cargo_changed(loaded: int, total: int) # everyone: how many crates are inside the plane
signal crate_loaded(crate_name: String, ids: Array)

# Declaring Default/Const variables
const PICK_RANGE := 2.5 # metres a player can reach a crate from
const DROP_AHEAD := 1.3 # metres in front of the player a crate is put down
const HEAVY_BREAK := 3.5 # metres two carriers can drift apart before a heavy crate falls
const HEAVY_SPEED := 0.6 # walk speed while carrying a heavy crate (1 = normal)
const ITEM := "crate" # what a carrier's hands hold (see Carry)

@export var inside_size: Vector3 = Vector3(4.8, 2.5, 28.8) # width (x), height (y) and length (z) of the cabin, in metres
@export var takeoff: Takeoff # crates can only be picked up while the plane is parked (none: always parked)

# Getting References for everyone in the scene
@onready var _crates: Node3D = $Crates # every crate in this level
@onready var _inside: Node3D = $"../Plane/InsideZone" # middle of the cabin floor, moves with the plane


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	interact_range = PICK_RANGE


	# showing the counter from the start (deferred so the HUD is connected first)
	_emit_count.call_deferred()

	# the server drops crates for players who leave; everyone else asks where the crates are
	if multiplayer.is_server():
		HighLevelNetworkHandler.player_left.connect(_on_player_left)
	else:
		_request_state.rpc_id(1)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(_delta: float) -> void:
	# the server drops heavy crates whose carriers walked too far apart
	if multiplayer.is_server():
		_check_heavy()


func get_marker_position(player: Node3D) -> Vector3:
	## This function floats the marker over the crate E would pick up, and shows none while one is in our hands
	## (see Interactable)
	# player: the player asking
	# Guard case for a crate in hand (E puts it down where we stand), or none in reach
	var id: int = player.name.to_int()
	var crate = _nearest_free(player.global_position, id) if _held_by(id) == null else null
	if crate == null:
		return NO_MARKER
	return marker_over(crate)


func get_prompt(player: Node3D) -> String:
	## This function says what pressing E would do for a player right now (see Interactable)
	# player: the player asking
	return _hint_for(player)


func get_distance(player: Node3D) -> float:
	## This function says how far a player is from the crate E would use (see Interactable)
	# player: the player asking
	# carrying or holding a crate always wins, so E never opens a door with a crate in hand
	if _held_by(player.name.to_int()) != null:
		return 0.0

	# Guard case for no crate in reach
	var crate = _nearest_free(player.global_position, player.name.to_int())
	if crate == null:
		return INF
	return _floor_distance(crate.global_position, player.global_position)


func _hint_for(me: Node3D) -> String:
	## This function says what pressing E would do for a player right now ("" if nothing)
	# me: our own player, or null
	# Guard case for no player
	if me == null:
		return ""

	var id = me.name.to_int()

	# holding one side of a heavy crate: waiting for someone to take the other side
	var held = _held_by(id)
	if held != null and not held.is_lifted():
		return "Waiting for a second player (E to let go)"

	# carrying: E drops it (or loads it if it is inside the plane)
	if held != null:
		return "Press E to load the crate" if is_in_plane(_spot_for(held, me)) else "Press E to drop the crate"

	# Guard case for hands full with something else (food, water, the toolkit, a passenger), or a seated player
	var hands = Carry.of(me)
	if hands != null and not hands.can_pick_up():
		return ""

	# Guard case for no crate in reach
	var crate = _nearest_free(me.global_position, id)
	if crate == null:
		return ""

	# heavy crate in reach: grab a side, or help someone already holding it
	if crate.heavy:
		if crate.holder_id != 0:
			return "Press E to help lift"
		return "Press E to lift" if can_lift_alone(me) else "Press E to grab (needs 2 players)"
	return "Press E to pick up"


func interact(id: int) -> void:
	## This function does what pressing E means for one player: pick up, grab, help lift, let go or put down (server only)
	# id: the player who pressed E
	var player = _player(id)

	# Guard case for a player the server doesn't know
	if player == null:
		return

	# holding one side of a heavy crate nobody else took: letting go
	var held = _held_by(id)
	if held != null and not held.is_lifted():
		_hold(held, 0, 0)
		return

	# carrying a crate: putting it down
	if held != null:
		_drop(held, player)
		return

	# Guard case for hands full with something else, or a seated player
	var hands = Carry.of(player)
	if hands == null or not hands.can_pick_up():
		return

	# Guard case for no crate in reach
	var crate = _nearest_free(player.global_position, id)
	if crate == null:
		return

	# a heavy crate someone already holds: we take the other side and it lifts
	if crate.heavy and crate.holder_id != 0:
		_hold(crate, crate.holder_id, id)
		return

	# a free heavy crate and the 405 Benchpress: we take both sides and it lifts
	if crate.heavy and can_lift_alone(player):
		_hold(crate, id, id)
		return

	# otherwise we pick it up (or grab the first side of a heavy one)
	_hold(crate, id, 0)


static func can_lift_alone(player: Node) -> bool:
	## This function says if a player lifts heavy crates on their own (the 405 Benchpress upgrade)
	# player: the player
	return Wallet.has_upgrade(player, Upgrade.BENCHPRESS)


func drop_held(id: int) -> void:
	## This function makes a player put their crate down like E does: a light one in front of them, a heavy one
	## straight down for both carriers (server only, for Carry.drop)
	# id: the player
	var held = _held_by(id)

	# Guard case for no crate: just emptying the hands
	if held == null:
		var hands = _hands(id)
		if hands != null:
			hands.release(self)
		return

	# one side of a heavy crate still on the ground: letting go
	if not held.is_lifted():
		_hold(held, 0, 0)
		return

	# a carrier the server can't find any more: it falls where it is; otherwise it lands where E would put it
	var player = _player(id)
	if player == null:
		_put_down(held)
	else:
		_drop(held, player)


func _hold(crate: Node3D, id: int, help_id: int) -> void:
	## This function changes who holds a crate for everyone, and fills or empties their hands (server only)
	# crate: the crate
	# id: who carries it, or the first to grab a heavy one (0 = nobody)
	# help_id: second player on a heavy crate (0 = nobody)
	var before = [crate.holder_id, crate.helper_id]
	_set_holders.rpc(crate.name, id, help_id)
	_update_hands(before, crate)


func _update_hands(before: Array, crate: Node3D) -> void:
	## This function empties the hands of players who no longer hold a crate and fills the hands of those who do (server only)
	# before: the holder and helper ids before the change
	# crate: the crate (its holders already changed)
	var now = [crate.holder_id, crate.helper_id]

	# letting go: their hands are free again
	for old_id in before:
		var hands = _hands(old_id)
		if old_id != 0 and not now.has(old_id) and hands != null:
			hands.release(self)

	# holding: hands full, no sprinting, slower once a heavy crate is up
	var speed = HEAVY_SPEED if crate.heavy and crate.is_lifted() else 1.0
	for new_id in now:
		var hands = _hands(new_id)
		if new_id != 0 and hands != null:
			hands.pick_up(ITEM, self, speed, false)


func _drop(crate: Node3D, player: Node3D) -> void:
	## This function puts a carried crate down on the floor (it counts as loaded if that is inside the plane)
	# crate: the crate being carried
	# player: who pressed E
	var spot = _spot_for(crate, player)

	# heavy crates go straight down where they are; light ones in front of the player
	var yaw = crate.global_rotation.y if crate.heavy else player.rotation.y
	_place_at(crate, Transform3D(Basis(Vector3.UP, yaw), _ground_at(spot, crate)))


func _place_at(crate: Node3D, spot: Transform3D) -> void:
	## This function tells everyone where a crate was put down and if that is inside the plane (server only)
	# crate: the crate being put down
	# spot: where it sits (origin is the crate's bottom)
	var in_plane: bool = is_in_plane(spot.origin) # true if it lands inside the cabin

	var before = [crate.holder_id, crate.helper_id]
	if in_plane:
		var loaders: Array = [] # who carried it in, once each (a solo carrier is both holder and helper)
		for id in before:
			if id != 0 and not loaders.has(id):
				loaders.append(id)
		crate_loaded.emit(crate.name, loaders)
	_set_placed.rpc(crate.name, spot, in_plane)
	_update_hands(before, crate)


func _spot_for(crate: Node3D, player: Node3D) -> Vector3:
	## This function says where a carried crate would land if it was put down now
	# crate: the crate being carried
	# player: who would put it down
	# a heavy crate is between its two carriers, so it lands right under itself
	if crate.heavy:
		return crate.global_position
	return _drop_spot(player)


func _drop_spot(player: Node3D) -> Vector3:
	## This function finds where a crate would land in front of a player (stopping short of walls)
	# player: who is dropping
	var forward = player.global_basis.z # the player rig faces +z
	var from = player.global_position + Vector3.UP
	var to = from + forward * DROP_AHEAD

	# checking for a wall between the player and the drop spot
	var query = PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [player.get_rid()]
	var hit = get_world_3d().direct_space_state.intersect_ray(query)
	if hit:
		to = hit.position - forward * 0.5 # backing off so the crate isn't inside the wall
	return to


func _ground_at(spot: Vector3, crate: Node3D) -> Vector3:
	## This function finds the floor under a spot, so crates sit on it
	# spot: point above the floor
	# crate: the crate being put down (skipped, so the ray doesn't hit its own top)
	var query = PhysicsRayQueryParameters3D.create(spot + Vector3.UP, spot + Vector3.DOWN * 5.0)
	query.exclude = [crate.get_rid()]

	# skipping the carriers too, so the crate doesn't land on a player's head
	for id in [crate.holder_id, crate.helper_id]:
		var p = _player(id)
		if p != null:
			query.exclude.append(p.get_rid())

	var hit = get_world_3d().direct_space_state.intersect_ray(query)
	if hit:
		return hit.position
	return spot


@rpc("authority", "call_local", "reliable")
func _set_holders(crate_name: String, id: int, help_id: int) -> void:
	## This function runs on everyone when a player picks up, grabs or lets go of a crate
	# crate_name: which crate
	# id: who picked it up (or grabbed the first side of a heavy one), 0 to let go
	# help_id: second player on a heavy crate (0 = nobody)
	var crate = _crates.get_node(crate_name)
	var was_lifted: bool = crate.is_lifted() # true if it was already off the ground
	var was_held: bool = crate.holder_id != 0 # true if someone already had it (or one side of it)
	crate.set_holders(id, help_id)

	# a light crate sounds when it is picked up, a heavy one when the second player lifts it
	if crate.is_lifted() and not was_lifted:
		Sfx.play(&"heavy_crate_pickup" if crate.heavy else &"crate_pickup", crate.global_position)
	elif crate.heavy and id != 0 and not was_held:
		Sfx.play(&"heavy_crate_grab", crate.global_position)

	# a crate lifted out of the plane stops counting as loaded
	if crate.loaded and crate.is_lifted():
		crate.loaded = false
		_emit_count()


@rpc("authority", "call_local", "reliable")
func _set_placed(crate_name: String, spot: Transform3D, in_plane: bool) -> void:
	## This function runs on everyone when a crate is put down
	# crate_name: which crate
	# spot: where it now sits
	# in_plane: true if that is inside the plane (the server checked)
	var crate = _crates.get_node(crate_name)
	crate.place(spot)
	crate.loaded = in_plane
	_emit_count()
	Sfx.play(&"heavy_crate_drop" if crate.heavy else &"crate_drop", spot.origin)
	if in_plane:
		Sfx.play(&"crate_loaded", spot.origin)


@rpc("any_peer", "call_remote", "reliable")
func _request_state() -> void:
	## This function runs on the server when a computer loads the airport and asks where every crate is
	var states = []
	for crate in _crates.get_children():
		states.append([crate.name, crate.holder_id, crate.helper_id, crate.loaded, crate.global_transform])
	_apply_state.rpc_id(_sender_id(), states)


@rpc("authority", "call_remote", "reliable")
func _apply_state(states: Array) -> void:
	## This function runs on a client with the server's view of every crate
	# states: [name, holder, helper, loaded, transform] for each crate
	for state in states:
		var crate = _crates.get_node(String(state[0]))
		crate.loaded = state[3]
		crate.place(state[4])
		crate.set_holders(state[1], state[2])
	_emit_count()


func drop_all() -> void:
	## This function puts down every crate someone carries or holds, right where it is (server only)
	for crate in _crates.get_children():
		if crate.holder_id != 0:
			_put_down(crate)


func _on_player_left(id: int) -> void:
	## This function drops the crate of a player who left, right where it is
	# id: the player who left
	var held = _held_by(id)
	if held != null:
		_put_down(held)


func _check_heavy() -> void:
	## This function drops any heavy crate whose two carriers got too far apart
	for crate in _crates.get_children():
		# Guard case for crates that aren't heavy ones in the air
		if not crate.heavy or not crate.is_lifted():
			continue

		# Guard case for a carrier the server can't see right now
		var holder = _player(crate.holder_id)
		var helper = _player(crate.helper_id)
		if holder == null or helper == null:
			continue

		if holder.global_position.distance_to(helper.global_position) > HEAVY_BREAK:
			_put_down(crate)


func _put_down(crate: Node3D) -> void:
	## This function drops a crate straight down onto the floor where it is
	# crate: the crate to drop
	_place_at(crate, Transform3D(Basis(Vector3.UP, crate.global_rotation.y), _ground_at(crate.global_position, crate)))


func _nearest_free(pos: Vector3, id: int) -> Node3D:
	## This function finds the closest crate in reach a player can take, loaded ones too (or null)
	# pos: where the player stands
	# id: the player (a heavy crate they already hold doesn't count)
	# Guard case for a plane that already left: the cargo stays where it is until the flight is over
	if not parked():
		return null

	var best = null
	var best_dist = PICK_RANGE
	for crate in _crates.get_children():
		# skipping taken crates, except a heavy one that still has a free side
		var open_side = crate.heavy and crate.helper_id == 0 and crate.holder_id != id
		if crate.holder_id != 0 and not open_side:
			continue

		var dist = _floor_distance(crate.global_position, pos)
		if dist < best_dist:
			best = crate
			best_dist = dist
	return best


func parked() -> bool:
	## This function says if the plane is still at the airport, where crates can be picked up and moved
	return takeoff == null or takeoff.phase == Takeoff.Phase.PARKED


func _floor_distance(a: Vector3, b: Vector3) -> float:
	## This function measures between two points on the floor only, so height doesn't matter
	# a: one point
	# b: the other point
	return Vector2(a.x - b.x, a.z - b.z).length()


func holds_crate(id: int) -> bool:
	## This function says if a player carries a crate or holds one side of a heavy one
	# id: the player
	return _held_by(id) != null


func _held_by(id: int) -> Node3D:
	## This function finds the crate a player carries or has grabbed (or null)
	# id: the player
	for crate in _crates.get_children():
		if crate.holder_id == id or crate.helper_id == id:
			return crate
	return null


func is_in_plane(spot: Vector3) -> bool:
	## This function says if a spot is inside the plane's cabin (not on the ground under it)
	# spot: where a crate would land
	var local = _inside.to_local(spot)

	# checking the sides and ends of the cabin
	var in_box = absf(local.x) <= inside_size.x / 2.0 and absf(local.z) <= inside_size.z / 2.0

	# checking the height: from just under the cabin floor up to the ceiling
	return in_box and local.y >= -0.5 and local.y <= inside_size.y


func crate_count() -> int:
	## This function counts every crate in this level, loaded or not
	return _crates.get_child_count()


func loaded_count() -> int:
	## This function counts the crates sitting inside the plane
	var count = 0
	for crate in _crates.get_children():
		if crate.loaded:
			count += 1
	return count


func loaded_value() -> int:
	## This function adds up what the crates inside the plane are worth (for the overlay and the payout)
	var total = 0
	for crate in _crates.get_children():
		if crate.loaded:
			total += crate.value
	return total


func _emit_count() -> void:
	## This function tells the HUD how many crates are loaded
	cargo_changed.emit(loaded_count(), crate_count())


func _hands(id: int) -> Carry:
	## This function finds a player's hands by peer id (or null)
	# id: the peer (0 = nobody)
	# Guard case for nobody
	if id == 0:
		return null
	return Carry.of(_player(id))


func _player(id: int) -> Node3D:
	## This function finds a player by peer id (players are named by their id)
	# id: the peer
	# Guard case for no current scene (the map loaded by a tool or test, not by the game)
	var scene = get_tree().current_scene
	if scene == null:
		return null
	return scene.get_node_or_null(str(id))


func _sender_id() -> int:
	## This function gives the peer that sent the current message (ourselves when it was a local call)
	var id = multiplayer.get_remote_sender_id()
	return id if id != 0 else multiplayer.get_unique_id()
