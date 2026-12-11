class_name FlightResults
extends Node
## The game loop decides when the flight ends: end_flight() freezes the numbers the moment it ends, and
## show_results() shows them once the landing or crash cinematic is over. finish_flight() does both at once.
## When the flight ends every player is paid into their own Wallet: the whole crew payout after a landing, or pity
## money after a crash (PITY_PER_MINUTE for each full minute they stayed alive since the plane left), so a crew that
## keeps losing can still save up for upgrades.
## A player who leaves and rejoins during the flight (a hidden browser tab) gets a new peer id; the server carries
## their stats over (survival time, crates loaded, requests served, fixes) through HighLevelNetworkHandler.remember.

signal results_shown(results: Dictionary)
signal ready_changed(ready_count: int)

const READY_TIME := 15.0
const FAST_FIX_TIME := 15.0
const FAST_FIX_BONUS := 25
const DAMAGE_COST := 2
const CRATE_VALUE := 100
const PITY_PER_MINUTE := 30 # dollars a crashed flight pays each player per full minute they survived on the plane

@export var cargo: CargoManager
@export var food: FoodService
@export var rating: PassengerRating
@export var integrity: Integrity # the integrity: damage taken
@export var fixables: Array[Challenge] = []
@export var takeoff: Takeoff # survival time counts once the plane has left (none: it never counts)

var results: Dictionary = {} # what the results screen shows, on every computer (empty until it is shown)
var final: Dictionary = {} # server: the numbers frozen when the flight ended (empty while still flying)
var ready_ids: Array[int] = []
var time_left: float = 0.0
var loaders: Dictionary = {}
var served: Dictionary = {}
var fixes: Dictionary = {}
var fast_fixes: int = 0
var survived: Dictionary = {} # server: peer id -> seconds alive on the plane since it left, until the flight ended
var _sent_home: bool = false


func _ready() -> void:
	if multiplayer.is_server():
		cargo.crate_loaded.connect(_on_crate_loaded)
		food.request_served.connect(_on_request_served)
		for node in fixables:
			node.fixed.connect(_on_fixed)
		HighLevelNetworkHandler.player_left.connect(_on_player_left)
		HighLevelNetworkHandler.player_joined.connect(_on_player_joined)
	else:
		_request_state.rpc_id(1)


func _process(delta: float) -> void:
	if not results.is_empty():
		time_left = maxf(time_left - delta, 0.0)

	if not multiplayer.is_server():
		return

	_count_survival(delta)
	if not results.is_empty() and should_go_home(ready_ids.size(), _crew_ids().size(), time_left):
		_send_home()


static func payout_for(cargo_value: int, passenger_rating: float, fast_fix_count: int, damage: float, landed: bool) -> int:
	if not landed:
		return 0
	var pay = cargo_value * passenger_rating / 5.0 + fast_fix_count * FAST_FIX_BONUS - damage * DAMAGE_COST
	return maxi(roundi(pay), 0)


static func pity_for(seconds: float) -> int:
	## This function gives the pity money for surviving a crashed flight this long: PITY_PER_MINUTE per full minute
	# seconds: how long the player stayed alive on the plane
	return floori(maxf(seconds, 0.0) / 60.0) * PITY_PER_MINUTE


static func earned_for(payout: int, seconds: float, landed: bool) -> int:
	## This function gives what one player earns from a flight: the crew payout after a landing, pity money after a crash
	# payout: the crew payout (0 after a crash)
	# seconds: how long the player stayed alive on the plane
	# landed: true for a landing
	return payout if landed else pity_for(seconds)


static func should_go_home(ready_count: int, crew_count: int, seconds_left: float) -> bool:
	return ready_count >= crew_count or seconds_left <= 0.0


func cargo_value() -> int:
	if cargo.has_method("loaded_value"):
		return cargo.loaded_value()
	return _loaded_crates().size() * CRATE_VALUE


func finish_flight(success: bool) -> void:
	## This function ends the flight and shows everyone the results straight away (server only)
	# success: true for a landing, false for a crash
	end_flight(success)
	show_results()


func end_flight(success: bool) -> void:
	## This function freezes the payout and the crew stats the moment the flight ends, so nothing that happens
	## during the landing or crash cinematic changes them (server only)
	if not multiplayer.is_server() or not final.is_empty():
		return

	var damage = integrity.MAX_INTEGRITY - integrity.integrity
	var value = cargo_value()
	var payout = payout_for(value, rating.rating, fast_fixes, damage, success) # the crew payout
	final = {
		"landed": success,
		"cargo_value": value,
		"rating": rating.rating,
		"fix_bonus": fast_fixes * FAST_FIX_BONUS,
		"damage_cost": roundi(damage * DAMAGE_COST),
		"payout": payout,
		"crew": _crew_stats(payout, success),
	}
	_pay_crew(final.crew)


func show_results() -> void:
	## This function shows everyone the frozen results (server only)
	# Guard case for clients, a flight still going, or results already showing
	if not multiplayer.is_server() or final.is_empty() or not results.is_empty():
		return
	_show_results.rpc(final)


func ready_up() -> void:
	_request_ready_up.rpc_id(1)


func _send_home() -> void:
	if _sent_home:
		return
	_sent_home = true
	HighLevelNetworkHandler.end_game()

func _on_crate_loaded(crate_name: String, ids: Array) -> void:
	loaders[crate_name] = ids


func _on_player_left(id: int) -> void:
	## This function keeps a leaving player's stats for this flight, in case they rejoin it (server only)
	# id: the player who left
	var loads: Array = [] # crates they helped load
	for crate_name in loaders:
		if loaders[crate_name].has(id):
			loads.append(crate_name)
	HighLevelNetworkHandler.remember(id, "flight", {
		"flight": get_instance_id(), # stats only count for this airport's flight
		"survived": survived.get(id, 0.0),
		"served": served.get(id, 0),
		"fixes": fixes.get(id, 0),
		"loads": loads,
	})


func _on_player_joined(id: int, _user_name: String) -> void:
	## This function gives a player who rejoined this flight the stats they had, under their new peer id (server only)
	# id: the player who joined
	# _user_name: their name (unused)
	var saved = HighLevelNetworkHandler.recall(id, "flight") # the stats they left with, or null
	# Guard case for a new player, or stats from another flight, or a flight already frozen
	if saved == null or saved.flight != get_instance_id() or not final.is_empty():
		return
	if saved.survived > 0.0:
		survived[id] = saved.survived
	if saved.served > 0:
		served[id] = saved.served
	if saved.fixes > 0:
		fixes[id] = saved.fixes
	for crate_name in saved.loads:
		if loaders.has(crate_name) and not loaders[crate_name].has(id):
			loaders[crate_name] = loaders[crate_name] + [id] # a new list: the cargo may still hold the old one


func _on_request_served(id: int) -> void:
	served[id] = served.get(id, 0) + 1


func _on_fixed(ids: Array, seconds: float) -> void:
	for id in ids:
		fixes[id] = fixes.get(id, 0) + 1
	if seconds <= FAST_FIX_TIME:
		fast_fixes += 1


func _count_survival(delta: float) -> void:
	## This function adds the frame to every living player's time on the plane, from takeoff until the flight ends
	## (server only)
	# delta: seconds since the last frame
	# Guard case for a flight already over, or a plane still parked
	if not final.is_empty() or takeoff == null or takeoff.phase == Takeoff.Phase.PARKED:
		return
	for id in _crew_ids():
		if not Life.is_dead(_player(id)):
			survived[id] = survived.get(id, 0.0) + delta


func _pay_crew(crew: Array) -> void:
	## This function puts what each player earned into their wallet (server only)
	# crew: the frozen crew stats, with each player's id and earnings
	for member in crew:
		var wallet = Wallet.of(_player(member.id))
		if wallet != null:
			wallet.earn(member.earned)


func _crew_stats(payout: int, landed: bool) -> Array:
	## This function lists every player's stats and earnings for the results
	# payout: the crew payout
	# landed: true for a landing
	var crates = {}
	for crate in _loaded_crates():
		for id in loaders.get(String(crate.name), []):
			crates[id] = crates.get(id, 0) + 1

	var crew = []
	for id in _crew_ids():
		var seconds: float = survived.get(id, 0.0) # time alive on the plane
		crew.append({
			"id": id,
			"name": _player(id).username,
			"cargo": crates.get(id, 0),
			"served": served.get(id, 0),
			"fixes": fixes.get(id, 0),
			"survived": floori(seconds),
			"earned": earned_for(payout, seconds, landed),
		})
	return crew


func _loaded_crates() -> Array:
	return cargo.get_node("Crates").get_children().filter(func(crate): return crate.loaded)


func _crew_ids() -> Array:
	var scene = get_tree().current_scene
	if scene == null:
		return []

	var ids = []
	for node in scene.get_children():
		if node is CharacterBody3D:
			ids.append(node.name.to_int())
	ids.sort()
	return ids

@rpc("authority", "call_local", "reliable")
func _show_results(result: Dictionary) -> void:
	results = result
	ready_ids = []
	time_left = READY_TIME
	# stingers only here, not on late join (_apply_state doesn't play them)
	if result.landed:
		Sfx.play_ui(&"flight_success")
		Sfx.play_ui(&"applause") # the cabin cheers a safe landing
	else:
		Sfx.play_ui(&"flight_fail")
	results_shown.emit(results)


@rpc("any_peer", "call_local", "reliable")
func _request_ready_up() -> void:
	var id = _sender_id()
	if results.is_empty() or ready_ids.has(id):
		return
	var ids = ready_ids.duplicate()
	ids.append(id)
	_set_ready.rpc(ids)


@rpc("authority", "call_local", "reliable")
func _set_ready(ids: Array) -> void:
	if ids.size() > ready_ids.size():
		Sfx.play_ui(&"ready_up")
	ready_ids.assign(ids)
	ready_changed.emit(ready_ids.size())


@rpc("any_peer", "call_remote", "reliable")
func _request_state() -> void:
	if results.is_empty():
		return
	_apply_state.rpc_id(multiplayer.get_remote_sender_id(), results, ready_ids, time_left)


@rpc("authority", "call_remote", "reliable")
func _apply_state(result: Dictionary, ids: Array, seconds: float) -> void:
	results = result
	ready_ids.assign(ids)
	time_left = seconds
	results_shown.emit(results)


func _player(id: int) -> Node3D:
	return get_tree().current_scene.get_node_or_null(str(id))


func _sender_id() -> int:
	var id = multiplayer.get_remote_sender_id()
	return id if id != 0 else multiplayer.get_unique_id()
