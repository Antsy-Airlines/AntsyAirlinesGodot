class_name FlightResults
extends Node
## The game loop decides when the flight ends: end_flight() freezes the numbers the moment it ends, and
## show_results() shows them once the landing or crash cinematic is over. finish_flight() does both at once.

signal results_shown(results: Dictionary)
signal ready_changed(ready_count: int)

const READY_TIME := 15.0
const FAST_FIX_TIME := 15.0
const FAST_FIX_BONUS := 25
const DAMAGE_COST := 2
const CRATE_VALUE := 100

@export var cargo: CargoManager
@export var food: FoodService
@export var rating: PassengerRating
@export var integrity: Integrity # the integrity: damage taken
@export var fixables: Array[Challenge] = []

var results: Dictionary = {} # what the results screen shows, on every computer (empty until it is shown)
var final: Dictionary = {} # server: the numbers frozen when the flight ended (empty while still flying)
var ready_ids: Array[int] = []
var time_left: float = 0.0
var loaders: Dictionary = {}
var served: Dictionary = {}
var fixes: Dictionary = {}
var fast_fixes: int = 0
var _sent_home: bool = false


func _ready() -> void:
	if multiplayer.is_server():
		cargo.crate_loaded.connect(_on_crate_loaded)
		food.request_served.connect(_on_request_served)
		for node in fixables:
			node.fixed.connect(_on_fixed)
	else:
		_request_state.rpc_id(1)


func _process(delta: float) -> void:
	if not results.is_empty():
		time_left = maxf(time_left - delta, 0.0)

	if not multiplayer.is_server():
		return

	if not results.is_empty() and should_go_home(ready_ids.size(), _crew_ids().size(), time_left):
		_send_home()


static func payout_for(cargo_value: int, passenger_rating: float, fast_fix_count: int, damage: float, landed: bool) -> int:
	if not landed:
		return 0
	var pay = cargo_value * passenger_rating / 5.0 + fast_fix_count * FAST_FIX_BONUS - damage * DAMAGE_COST
	return maxi(roundi(pay), 0)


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
	final = {
		"landed": success,
		"cargo_value": value,
		"rating": rating.rating,
		"fix_bonus": fast_fixes * FAST_FIX_BONUS,
		"damage_cost": roundi(damage * DAMAGE_COST),
		"payout": payout_for(value, rating.rating, fast_fixes, damage, success),
		"crew": _crew_stats(),
	}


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


func _on_request_served(id: int) -> void:
	served[id] = served.get(id, 0) + 1


func _on_fixed(ids: Array, seconds: float) -> void:
	for id in ids:
		fixes[id] = fixes.get(id, 0) + 1
	if seconds <= FAST_FIX_TIME:
		fast_fixes += 1


func _crew_stats() -> Array:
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
