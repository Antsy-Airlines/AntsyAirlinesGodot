class_name Airline
extends Node
## The airline: what carries over from one round to the next in a lobby. Every landed flight's payout goes into
## the airline's bank, and the bank unlocks harder routes. The host picks the route in the lobby's Esc menu before
## starting; a harder route runs the challenge director harder and blows a stronger crosswind on the landing, and
## pays more.
## Lives in the lobby (next to the game loop), so it lasts as long as the room. The server keeps the numbers and
## sends them to everyone; a late joiner asks for them.

signal changed # everyone: the bank, the route or the unlocked routes changed

# Declaring Default/Const variables
## Each route: its name, the bank it needs, how much it pays (x the payout), and how it changes the flight:
## gaps (x the director's waits), busy (+ challenges at once), ramp (x the time it takes to get as hard as it gets),
## wind (x the landing crosswind), storm (the flight always flies into a storm, if the airport has weather).
const ROUTES := [
	{"name": "Island Hop", "unlock": 0, "pay": 1.0, "gaps": 1.0, "busy": 0, "ramp": 1.0, "wind": 1.0, "storm": false},
	{"name": "Coastal Run", "unlock": 1500, "pay": 1.5, "gaps": 0.8, "busy": 1, "ramp": 0.85, "wind": 1.25, "storm": false},
	{"name": "Storm Front", "unlock": 4000, "pay": 2.0, "gaps": 0.65, "busy": 1, "ramp": 0.7, "wind": 1.5, "storm": true},
]

# Declaring tracking variables
var bank: int = 0 # money banked from every landed flight, on every computer
var route: int = 0 # the route the next (or current) flight flies, on every computer
var flights: int = 0 # flights flown in this lobby, on every computer


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# a client asks for the airline once it is connected (the lobby can load before the connection is up)
	if multiplayer.is_server():
		return
	var peer = multiplayer.multiplayer_peer
	if peer != null and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		_request_state.rpc_id(1)
	else:
		multiplayer.connected_to_server.connect(func(): _request_state.rpc_id(1), CONNECT_ONE_SHOT)


static func route_info(index: int) -> Dictionary:
	## This function gives one route's settings (the first route for a bad index)
	return ROUTES[index] if index >= 0 and index < ROUTES.size() else ROUTES[0]


func is_unlocked(index: int) -> bool:
	## This function says if the bank has unlocked a route
	return index >= 0 and index < ROUTES.size() and bank >= int(ROUTES[index].unlock)


func pay_multiplier() -> float:
	return float(route_info(route).pay)


# ---------------- picking the route (host, in the lobby) ----------------

func choose_route(index: int) -> void:
	## This function asks the server to fly a route next (the host's lobby menu calls it)
	if multiplayer.is_server():
		_set_route(index, multiplayer.get_unique_id())
	else:
		_request_route.rpc_id(1, index)


@rpc("any_peer", "call_remote", "reliable")
func _request_route(index: int) -> void:
	_set_route(index, multiplayer.get_remote_sender_id())


func _set_route(index: int, sender: int) -> void:
	## This function changes the route if the host asked, it is unlocked and no flight is going (server only)
	var host = HighLevelNetworkHandler.host_id
	if host != 0 and sender != host:
		return
	if HighLevelNetworkHandler.is_started or not is_unlocked(index):
		return
	_sync.rpc(bank, index, flights)


# ---------------- the round (server) ----------------

func apply_route(airport: Node) -> void:
	## This function makes this round's flight as hard as the route says (server only; the game loop calls it)
	# airport: the round's airport
	if airport == null:
		return
	var info = route_info(route)
	var director = airport.get_node_or_null("ChallengeDirector")
	if director != null:
		director.gap_start *= float(info.gaps)
		director.gap_end *= float(info.gaps)
		director.busy_start += int(info.busy)
		director.busy_end += int(info.busy)
		director.ramp_time *= float(info.ramp)
	var landing = airport.get_node_or_null("Plane/Landing")
	if landing != null:
		landing.wind_max *= float(info.wind)
	# the Storm Front lives up to its name: the airport's weather (if it has any) forecasts a storm for everyone
	var weather = airport.get_node_or_null("Weather")
	if weather != null and weather.has_method("set_forecast") and bool(info.get("storm", false)):
		weather.call("set_forecast", true)


func bank_payout(payout: int) -> Dictionary:
	## This function banks a flight's payout and says what it means for the airline (server only)
	# payout: what the flight paid (already with the route's pay), 0 for a crash
	# returns: {"bank": new total, "unlocked": names of routes this payout unlocked}
	var before = bank
	var new_bank = bank + maxi(payout, 0)
	var unlocked = []
	for info in ROUTES:
		if before < int(info.unlock) and new_bank >= int(info.unlock):
			unlocked.append(info.name)
	_sync.rpc(new_bank, route, flights + 1)
	return {"bank": new_bank, "unlocked": unlocked}


@rpc("authority", "call_local", "reliable")
func _sync(now_bank: int, now_route: int, now_flights: int) -> void:
	## This function runs on everyone when the airline changes
	bank = now_bank
	route = now_route
	flights = now_flights
	changed.emit()


@rpc("any_peer", "call_remote", "reliable")
func _request_state() -> void:
	_sync.rpc_id(multiplayer.get_remote_sender_id(), bank, route, flights)
