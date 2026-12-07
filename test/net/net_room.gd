extends SceneTree
## Test room: a lobby room server in its own Godot process, driven by the network tests through files like the bots
## (see net_bot.gd), for what only the server can do, like sending a passenger out of their seat mid-flight.
## Started by test/helpers/net_suite.gd like:
## godot --headless -s res://test/net/net_room.gd --room --port=<n> --code=TESTS --io=<folder> --bot=room

# Declaring Default/Const variables
const LOBBY_SCENE := "res://scenes/levels/lobby.tscn" # the room runs the lobby, like a real room does
const IDLE_LIMIT := 90.0 # seconds without a command before the room closes itself (in case the test died)
const AWAY := 3.0 # metres along the aisle from their row that "away" walks a passenger to

# Declaring tracking variables
var _net: Node # the HighLevelNetworkHandler autoload
var _io: String = "" # folder the commands and answers go through
var _bot: String = "" # our name, used in the file names
var _next: int = 1 # number of the next command to run
var _time_idle: float = 0.0 # seconds since the last command
var _sent: String = "" # seat of the last passenger "sendout" sent out of their seat
var _is_set_up: bool = false # true after the first frame


# Called every frame. Returning true closes the room.
func _process(delta: float) -> bool:
	# setting up on the first frame, once the autoloads are in the tree
	if not _is_set_up:
		_set_up()

	# closing if the test stopped talking to us
	_time_idle += delta
	if _time_idle > IDLE_LIMIT:
		return true

	# Guard case for no new command yet
	var path = "%s/%s_%d.cmd" % [_io, _bot, _next]
	if not FileAccess.file_exists(path):
		return false

	# running the command and answering with our state
	var line = FileAccess.get_file_as_string(path).strip_edges()
	DirAccess.remove_absolute(path)
	_time_idle = 0.0
	var stop = _run(line.split(" ", false))
	_answer(_next)
	_next += 1
	return stop


func _set_up() -> void:
	## This function reads our launch options and opens the lobby, which starts the room server (--room)
	_is_set_up = true
	_net = root.get_node("HighLevelNetworkHandler")
	_io = _net.get_arg("--io=")
	_bot = _net.get_arg("--bot=")
	change_scene_to_file(LOBBY_SCENE)


func _run(parts: PackedStringArray) -> bool:
	## This function runs one command from the test, and says if the room should close
	# parts: the command and its arguments
	# Guard case for an empty command, or no airport yet
	if parts.is_empty() or (_plane() == null and parts[0] != "quit"):
		return false

	match parts[0]:
		"state": # nothing to do, the answer is our state
			pass
		"seat": # every passenger sits down at once (boarding done)
			_plane().get_node("Passengers").seat_everyone()
		"sendout": # sendout [seat]: a passenger gets up out of their seat
			_sent = _escort().send_out(parts[1] if parts.size() > 1 else "")
		"knock": # knock [count]: turbulence throws passengers out of their seats (the first one counts as sent)
			var seats = _escort().knock_out(parts[1].to_int() if parts.size() > 1 else 1)
			_sent = seats[0] if not seats.is_empty() else ""
		"away": # the last passenger sent out walks a few rows from their own along the aisle, and stays there
			_walk_away(_sent)
		"spill": # spill [count]: the overhead bins burst open and bags fall into the aisle
			_plane().get_node("LooseLuggage").spill(parts[1].to_int() if parts.size() > 1 else 1)
		"breach": # breach <window>: a cabin window blows out (index into Depressurization.WINDOWS)
			var hole = _plane().get_node("Depressurization")
			hole.start()
			hole._set_active.rpc(true, parts[1].to_int() if parts.size() > 1 else 0)
		"fire": # fire <spot> [spread]: a spot catches fire; it only spreads if "spread" is given
			var fire = _plane().get_node("CabinFire")
			if parts.size() < 3 or parts[2] != "spread":
				fire.spread_chance = 0.0
			fire.ignite(parts[1].to_int() if parts.size() > 1 else 0)
		"quick": # quick: a short loading countdown and takeoff, challenges every second, short cinematics
			_quick()
		"land": # land: the flight lands now (like the host's F8)
			_loop().finish_flight(true)
		"crash": # crash: Integrity drops to 0, which crashes the plane
			current_scene.get_node("Airport/Integrity").damage(1000.0)
		"quit":
			return true
	return false


func _quick() -> void:
	## This function speeds a round up for the tests: takeoff in a moment, a challenge every second
	var airport = current_scene.get_node("Airport")
	var takeoff = airport.get_node("Takeoff")
	takeoff.roll_time = 0.5
	takeoff.climb_time = 0.5
	airport.get_node("LoadingTimer").time_left = 0.5
	airport.get_node("LoadingTimer")._delay_left = 0.0
	var director = airport.get_node("ChallengeDirector")
	director.first_delay = 0.5
	director._next_in = 0.5
	director.gap_start = 1.0
	director.gap_end = 1.0
	var loop = _loop()
	loop.landing_seconds = 1.0
	loop.game_over_seconds = 1.0


func _loop() -> Node:
	## This function gives the game loop next to the airport
	return current_scene.get_node("GameLoop")


func _walk_away(seat_name: String) -> void:
	## This function walks a passenger out of their seat to the aisle a few rows from their own, and keeps them there
	# seat_name: whose seat
	var escort = _escort()
	var p = escort._passenger_at(seat_name)
	# Guard case for a passenger who isn't out
	if p == null or not escort.out.has(seat_name):
		return

	# a few rows toward the middle of the cabin, so they are never past either end
	var ends = escort._aisle_ends()
	var row = p.row_spot()
	var z = row.z + AWAY if row.z + AWAY <= ends.y else row.z - AWAY
	escort._walk_in[seat_name] = 999.0
	escort._walk_to.rpc(seat_name, p.position, Vector3(row.x, row.y, z))


func _plane() -> Node3D:
	## This function gives the plane once the airport is loaded (or null)
	if current_scene == null:
		return null
	return current_scene.get_node_or_null("Airport/Plane")


func _escort() -> Node:
	## This function gives the passenger escort
	return _plane().get_node("PassengerEscort")


func _answer(num: int) -> void:
	## This function writes our state for the test (to a temp file first, so it is never read half written)
	# num: the command number we answer
	var tmp = "%s/%s_%d.tmp" % [_io, _bot, num]
	var file = FileAccess.open(tmp, FileAccess.WRITE)
	file.store_string(JSON.stringify(_state()))
	file.close()
	DirAccess.rename_absolute(tmp, "%s/%s_%d.out" % [_io, _bot, num])


func _state() -> Dictionary:
	## This function collects what the tests look at on the server
	var s = {"started": _net.is_started, "sent": _sent, "out": {}}
	var loop = current_scene.get_node_or_null("GameLoop") if current_scene != null else null
	s["phase"] = loop.phase if loop != null else -1
	s["round"] = loop.round_number if loop != null else 0
	# Guard case for no airport yet
	if _plane() == null:
		return s
	var escort = _escort()
	for seat_name in escort.out:
		s["out"][seat_name] = {"leader": escort.out[seat_name].leader}
	s["bags"] = bags_state(_plane())
	s["breach"] = breach_state(_plane())
	s["fire"] = fire_state(_plane())
	return s


static func bags_state(plane: Node3D) -> Dictionary:
	## This function gives which bags are loose and where they are on the cabin floor (x, z in the plane's space)
	# plane: the plane
	var luggage = plane.get_node_or_null("LooseLuggage")
	if luggage == null:
		return {}
	var pos = []
	for bag in luggage.bags:
		pos.append([snappedf(bag.position.x, 0.01), snappedf(bag.position.z, 0.01)])
	return {"loose": luggage.loose.duplicate(), "pos": pos}


static func breach_state(plane: Node3D) -> Dictionary:
	## This function gives whether a window is blown, which one, who patches it and how far along
	# plane: the plane
	var hole = plane.get_node_or_null("Depressurization")
	if hole == null:
		return {}
	return {"active": hole.active, "window": hole.window, "patcher": hole.patcher_id, "percent": hole.percent()}


static func fire_state(plane: Node3D) -> Dictionary:
	## This function gives which spots burn, who sprays which, and who holds the extinguisher
	# plane: the plane
	var fire = plane.get_node_or_null("CabinFire")
	if fire == null:
		return {}
	var spraying = {}
	for id in fire.sprayers:
		spraying[str(id)] = fire.sprayers[id]
	return {"burning": fire.burning.duplicate(), "sprayers": spraying, "holder": plane.get_node("Extinguisher").holder_id}
