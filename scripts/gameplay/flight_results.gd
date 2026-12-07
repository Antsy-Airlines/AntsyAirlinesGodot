extends Node
## Flight results: when the flight ends (landed, or crashed when Integrity hit 0) the server adds up the payout and
## the crew stats, and every computer shows the results screen (the ResultsScreen under this node).
## The game loop decides when the flight ends: end_flight() freezes the numbers the moment it ends, and
## show_results() shows them once the landing or crash cinematic is over. finish_flight() does both at once.
## Payout = (cargo value x (passenger rating / 5) + bonuses for fast fixes - damage taken) x the route's pay.
## A crash pays nothing. The payout is banked into the airline (see airline.gd), which lasts between rounds.
## Everyone presses Back to Lobby to ready up; once all are ready, or READY_TIME runs out, the server sends the
## whole crew back to the waiting room together.
## The server keeps the crew stats (crates loaded, requests served, fixes) and sends them with the results.

signal results_shown(results: Dictionary) # everyone: the flight ended, this is what to show
signal ready_changed(ready_count: int) # everyone: someone pressed Back to Lobby

# Declaring Default/Const variables
const READY_TIME := 15.0 # seconds before the crew goes back to the lobby, even if not everyone is ready
const FAST_FIX_TIME := 15.0 # a door or box fixed within this many seconds of going wrong is a fast fix
const FAST_FIX_BONUS := 25 # money for each fast fix
const DAMAGE_COST := 2 # money lost for each point of integrity lost
const CRATE_VALUE := 100 # PLACEHOLDER: what one loaded crate is worth until crates have their own value (PR #42)

@export var cargo: Node3D # the cargo manager: what was loaded and who loaded it
@export var food: Node # the food service: who served requests
@export var rating: Node # the passenger rating
@export var integrity: Node # the integrity: damage taken
@export var fixables: Array[Node] = [] # crash challenges with a fixed signal (the emergency door, the electrical box)

# Declaring tracking variables
var results: Dictionary = {} # what the results screen shows, on every computer (empty until it is shown)
var final: Dictionary = {} # server: the numbers frozen when the flight ended (empty while still flying)
var ready_ids: Array[int] = [] # players who pressed Back to Lobby, on every computer
var time_left: float = 0.0 # seconds until the crew goes back anyway, on every computer
var loaders: Dictionary = {} # server: crate name -> peer ids who last put it inside the plane
var served: Dictionary = {} # server: peer id -> requests served
var fixes: Dictionary = {} # server: peer id -> crash challenges fixed
var fast_fixes: int = 0 # server: fixes done within FAST_FIX_TIME
var _sent_home: bool = false # server: true once the crew was sent back to the lobby


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# the server listens to what the crew does; everyone else asks if the flight already ended
	if multiplayer.is_server():
		cargo.crate_loaded.connect(_on_crate_loaded)
		food.request_served.connect(_on_request_served)
		for node in fixables:
			node.fixed.connect(_on_fixed)
	else:
		_request_state.rpc_id(1)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	# counting the ready-up down on every computer (the server's count is the one that matters)
	if not results.is_empty():
		time_left = maxf(time_left - delta, 0.0)

	# Guard case for clients: the server decides when the flight ends and when the crew goes back
	if not multiplayer.is_server():
		return

	if not results.is_empty() and should_go_home(ready_ids.size(), _crew_ids().size(), time_left):
		_send_home()


static func payout_for(cargo_value: int, passenger_rating: float, fast_fix_count: int, damage: float, landed: bool) -> int:
	## This function works out the crew payout: cargo value x (rating / 5) + fast fix bonus - damage cost, never below 0
	# cargo_value: what the loaded cargo is worth
	# passenger_rating: the passenger rating, 0 to 5
	# fast_fix_count: fixes done within FAST_FIX_TIME
	# damage: integrity points lost
	# landed: false for a crash
	# Guard case for a crash, which pays nothing
	if not landed:
		return 0
	var pay = cargo_value * passenger_rating / 5.0 + fast_fix_count * FAST_FIX_BONUS - damage * DAMAGE_COST
	return maxi(roundi(pay), 0)


static func should_go_home(ready_count: int, crew_count: int, seconds_left: float) -> bool:
	## This function says if the crew goes back to the lobby: everyone is ready, or the countdown ran out
	# ready_count: players who pressed Back to Lobby
	# crew_count: players still in the game
	# seconds_left: seconds left on the countdown
	return ready_count >= crew_count or seconds_left <= 0.0


func cargo_value() -> int:
	## This function says what the cargo loaded in the plane is worth
	## HOOK (PR #42): once crates have a value, the cargo manager's loaded_value() is used. Until then every
	## loaded crate is worth CRATE_VALUE.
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
	# success: true for a landing, false for a crash
	# Guard case for clients, or a flight that already ended
	if not multiplayer.is_server() or not final.is_empty():
		return

	var damage = integrity.MAX_INTEGRITY - integrity.integrity
	var value = cargo_value()
	var airline = _airline()
	var route_pay = airline.pay_multiplier() if airline != null else 1.0
	var payout = roundi(payout_for(value, rating.rating, fast_fixes, damage, success) * route_pay)
	final = {
		"landed": success,
		"cargo_value": value,
		"rating": rating.rating,
		"fix_bonus": fast_fixes * FAST_FIX_BONUS,
		"damage_cost": roundi(damage * DAMAGE_COST),
		"payout": payout,
		"crew": _crew_stats(),
		"route": Airline.route_info(airline.route).name if airline != null else "",
		"route_pay": route_pay,
		"bank": 0,
		"unlocked": [],
	}
	if airline != null:
		var banked = airline.bank_payout(payout)
		final.bank = banked.bank
		final.unlocked = banked.unlocked


func _airline() -> Node:
	## This function finds the airline next to the airport, if there is one (not in tests or tools)
	var scene = get_tree().current_scene
	return scene.get_node_or_null("Airline") if scene != null else null


func show_results() -> void:
	## This function shows everyone the frozen results (server only)
	# Guard case for clients, a flight still going, or results already showing
	if not multiplayer.is_server() or final.is_empty() or not results.is_empty():
		return
	_show_results.rpc(final)


func ready_up() -> void:
	## This function asks the server to count us as ready to go back to the lobby (Back to Lobby on the results screen)
	_request_ready_up.rpc_id(1)


func _send_home() -> void:
	## This function sends the whole crew back to the lobby, once (server only)
	# Guard case for a crew already sent
	if _sent_home:
		return
	_sent_home = true
	HighLevelNetworkHandler.end_game()


# ---------------- crew stats (server) ----------------

func _on_crate_loaded(crate_name: String, ids: Array) -> void:
	## This function remembers who put a crate inside the plane (the last ones to load it get it)
	# crate_name: which crate
	# ids: the players who carried it in
	loaders[crate_name] = ids


func _on_request_served(id: int) -> void:
	## This function counts a food or water request a player served
	# id: the player
	served[id] = served.get(id, 0) + 1


func _on_fixed(ids: Array, seconds: float) -> void:
	## This function counts a fix for every player who did it, and a fast fix for the crew if it was quick
	# ids: the players who fixed it
	# seconds: how long it was broken
	for id in ids:
		fixes[id] = fixes.get(id, 0) + 1
	if seconds <= FAST_FIX_TIME:
		fast_fixes += 1


func _crew_stats() -> Array:
	## This function lists every player in the game with what they did: {name, cargo, served, fixes}
	# counting only crates that are still inside the plane
	var crates = {}
	for crate in _loaded_crates():
		for id in loaders.get(String(crate.name), []):
			crates[id] = crates.get(id, 0) + 1

	var crew = []
	for id in _crew_ids():
		crew.append({
			"name": _player(id).username,
			"cargo": crates.get(id, 0),
			"served": served.get(id, 0),
			"fixes": fixes.get(id, 0),
		})
	return crew


func _loaded_crates() -> Array:
	## This function lists the crates sitting inside the plane
	return cargo.get_node("Crates").get_children().filter(func(crate): return crate.loaded)


func _crew_ids() -> Array:
	## This function lists the peer ids of the players in the game, lowest first (players are named by their id)
	var scene = get_tree().current_scene
	# Guard case for no current scene (the map loaded by a tool or test)
	if scene == null:
		return []

	var ids = []
	for node in scene.get_children():
		if node is CharacterBody3D:
			ids.append(node.name.to_int())
	ids.sort()
	return ids


# ---------------- network ----------------

@rpc("authority", "call_local", "reliable")
func _show_results(result: Dictionary) -> void:
	## This function runs on everyone when the flight ends
	# result: what to show (see finish_flight)
	results = result
	ready_ids = []
	time_left = READY_TIME
	results_shown.emit(results)


@rpc("any_peer", "call_local", "reliable")
func _request_ready_up() -> void:
	## This function runs on the server when a player presses Back to Lobby
	var id = _sender_id()
	# Guard case for a flight still going, or a player already ready
	if results.is_empty() or ready_ids.has(id):
		return
	var ids = ready_ids.duplicate()
	ids.append(id)
	_set_ready.rpc(ids)


@rpc("authority", "call_local", "reliable")
func _set_ready(ids: Array) -> void:
	## This function runs on everyone when a player readies up
	# ids: every player ready now
	ready_ids.assign(ids)
	ready_changed.emit(ready_ids.size())


@rpc("any_peer", "call_remote", "reliable")
func _request_state() -> void:
	## This function runs on the server when a computer loads the airport and asks if the flight already ended
	# Guard case for a flight still going: nothing to show
	if results.is_empty():
		return
	_apply_state.rpc_id(multiplayer.get_remote_sender_id(), results, ready_ids, time_left)


@rpc("authority", "call_remote", "reliable")
func _apply_state(result: Dictionary, ids: Array, seconds: float) -> void:
	## This function runs on a client that joined after the flight ended, with the server's results
	# result: what to show
	# ids: every player ready now
	# seconds: seconds left on the countdown
	results = result
	ready_ids.assign(ids)
	time_left = seconds
	results_shown.emit(results)


func _player(id: int) -> Node3D:
	## This function finds a player by peer id (players are named by their id)
	# id: the peer
	return get_tree().current_scene.get_node_or_null(str(id))


func _sender_id() -> int:
	## This function gives the peer that sent the current message (ourselves when it was a local call)
	var id = multiplayer.get_remote_sender_id()
	return id if id != 0 else multiplayer.get_unique_id()
