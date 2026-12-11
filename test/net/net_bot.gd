extends SceneTree
## Test bot: one player in its own Godot process, driven by the network tests through files.
## The test writes "<io>/<bot>_<n>.cmd" with one command, the bot runs it and answers in "<io>/<bot>_<n>.out" with its state as JSON.
## Started by test/helpers/net_suite.gd like: godot --headless -s res://test/net/net_bot.gd --io=<folder> --bot=<name> --host=127.0.0.1

# Declaring Default/Const variables
const LOBBY_SCENE := "res://scenes/levels/lobby.tscn" # where a player waits and plays
const IDLE_LIMIT := 90.0 # seconds without a command before the bot closes itself (in case the test died)
const HEAVY_GAP := 1.5 # metres from a heavy crate to stand when grabbing it
const INSIDE_STAND := 1.5 # metres behind the cabin middle to stand when loading
const LIGHT_GAP := 1.0 # metres from a light crate to stand when picking it up

# Declaring tracking variables
var _net: Node # the HighLevelNetworkHandler autoload
var _desk: Node # the LobbyDirectory autoload
var _io: String = "" # folder the commands and answers go through
var _bot: String = "" # our name, used in the file names
var _next: int = 1 # number of the next command to run
var _time_idle: float = 0.0 # seconds since the last command
var _found: String = "" # lobby code the front desk sent us to
var _failed: String = "" # reason the front desk gave when it could not help
var _refused: String = "" # message the title screen showed after we were sent back
var _is_set_up: bool = false # true after the first frame


# Called every frame. Returning true closes the bot.
func _process(delta: float) -> bool:
	# setting up on the first frame, once the autoloads are in the tree
	if not _is_set_up:
		_set_up()

	# closing if the test stopped talking to us
	_time_idle += delta
	if _time_idle > IDLE_LIMIT:
		return true

	# remembering why the server sent us back to the title screen
	if current_scene != null and current_scene.name == "TitleScreen":
		var msg = current_scene.get_node("%Message").text
		if msg != "":
			_refused = msg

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
	## This function finds the autoloads and reads our launch options
	_is_set_up = true
	_net = root.get_node("HighLevelNetworkHandler")
	_desk = root.get_node("LobbyDirectory")
	_io = _net.get_arg("--io=")
	_bot = _net.get_arg("--bot=")
	_net.username = _bot

	# hearing back from the front desk the same way the title screen does
	_desk.lobby_found.connect(_on_lobby_found)
	_desk.lobby_failed.connect(func(reason): _failed = reason)


func _run(parts: PackedStringArray) -> bool:
	## This function runs one command from the test, and says if the bot should close
	# parts: the command and its arguments
	# Guard case for an empty command
	if parts.is_empty():
		return false

	# a new question to the front desk forgets the last answer
	if parts[0] in ["create", "join", "oldjoin"]:
		_found = ""
		_failed = ""

	match parts[0]:
		"state": # nothing to do, the answer is our state
			pass
		"user": # user <name with spaces>: the name we join with
			_net.username = " ".join(parts.slice(1))
		"connect": # connect <port>: join a room directly, without the front desk
			_net.room_port = parts[1].to_int()
			change_scene_to_file(LOBBY_SCENE)
		"create": # ask the front desk for a new lobby
			_desk.create_lobby()
		"join": # join <code>: ask the front desk for a lobby
			_desk.join_lobby(parts[1] if parts.size() > 1 else "")
		"oldjoin": # oldjoin <code>: ask like an out of date game would
			_join_as_old_version(parts[1] if parts.size() > 1 else "")
		"start": # ask the server to start (only the host is allowed)
			_net.request_start()
		"tp": # tp <x> <y> <z> <yaw>: move our player
			_tp(Vector3(parts[1].to_float(), parts[2].to_float(), parts[3].to_float()), parts[4].to_float())
		"near": # near <crate> <side>: stand beside a crate facing it, side -1 is its -x side
			_stand_near(parts[1], parts[2].to_float())
		"inside": # inside: stand just behind the cabin middle in the plane, facing +x so a drop lands inside
			_stand_inside()
		"galley": # galley <food|water>: stand in front of that galley counter by the cockpit
			_stand_at_counter(parts[1])
		"toolkit": # toolkit: stand beside the toolkit at the front of the cabin
			_stand_at_toolkit()
		"press": # press E
			_press_interact()
		"pick": # click the first cell of the open item picker (it is mouse only)
			_pick_first()
		"drag": # press and keep holding the left mouse button (carrying a passenger)
			_hold_drag(true)
		"release": # let go of the left mouse button
			_hold_drag(false)
		"seat": # every passenger sits down at once on this computer (boarding done)
			current_scene.get_node("Airport/Plane/Passengers").seat_everyone()
		"nearout": # stand in the aisle just beside the first passenger out of their seat
			_stand_near_out()
		"torow": # stand in the aisle by the row of the passenger we carry (letting go there sits them down)
			_stand_at_row()
		"leave": # leave the lobby on purpose
			_net.leave_lobby()
		"rejoin": # leave to catch up like a hidden browser tab does, and join again through the title screen and front desk
			_net.rejoin()
		"drop": # drop: leave like rejoin does, but stay on the title screen (then "connect <port>" joins the room directly)
			_net.rejoin()
			_net.rejoin_code = ""
		"mute": # stop sending heartbeats (a frozen game: the server should drop us)
			_net.set_process(false)
		"gift": # press the debug panel's money button
			var me = _me()
			if me != null:
				me.get_node("Wallet")._request_debug_gift.rpc_id(1)
		"fall": # fall: drop far below the map (dies in flight)
			_tp(Vector3(0, -100, 0), 0.0)
		"skip": # press Space to vote to skip the cinematic
			_press_interact("skip_cutscene")
		"ready": # press Back to Lobby on the results screen
			var results = current_scene.get_node_or_null("Airport/FlightResults")
			if results != null:
				results.ready_up()
		"quit":
			return true
	return false


func _on_lobby_found(code: String, port: int) -> void:
	## This function goes to the lobby the front desk gave, like the title screen does
	# code: the lobby code
	# port: the room port
	_found = code
	# Guard case for the title screen asking (a rejoin): it goes to the lobby itself
	if current_scene != null and current_scene.name == "TitleScreen":
		return
	_net.room_port = port
	change_scene_to_file(LOBBY_SCENE)


func _join_as_old_version(code: String) -> void:
	## This function asks the front desk for a lobby with a game version that is too old
	# code: the lobby code
	# swapping the normal question for one with version 0
	_desk._api.connected_to_server.disconnect(_desk._on_desk_connected)
	_desk._api.connected_to_server.connect(func(): _desk._ask.rpc_id(1, "join", code, 0))
	_desk.join_lobby(code)


func _me() -> Node3D:
	## This function gives our own player (or null)
	if current_scene == null:
		return null
	return current_scene.get_node_or_null(str(root.multiplayer.get_unique_id()))


func _tp(pos: Vector3, yaw_deg: float) -> void:
	## This function moves our player somewhere, facing a direction
	# pos: where its feet go
	# yaw_deg: 90 faces +x, -90 faces -x
	var me = _me()
	if me == null:
		return
	me.global_transform = Transform3D(Basis(Vector3.UP, deg_to_rad(yaw_deg)), pos)
	me.velocity = Vector3.ZERO


func _stand_near(crate_name: String, side: float) -> void:
	## This function moves our player beside a crate, facing it
	# crate_name: like "Crate1"
	# side: -1 for the crate -x side (facing +x), 1 for its +x side (facing -x)
	var crate = _cargo().get_node("Crates/" + crate_name)
	var gap = HEAVY_GAP if crate.heavy else LIGHT_GAP
	_tp(crate.global_position + Vector3(gap * side, 0.05, 0), -90.0 * side)


func _stand_inside() -> void:
	## This function moves our player just behind the cabin middle in the plane, facing +x (read from the level)
	var middle = current_scene.get_node("Airport/Plane/InsideZone").global_position
	_tp(Vector3(middle.x - INSIDE_STAND, middle.y + 0.05, middle.z), 90.0)


func _stand_at_counter(item: String) -> void:
	## This function moves our player in front of a galley counter, facing it (read from the level)
	# item: "food" or "water"
	var counter = current_scene.get_node("Airport/Plane/FoodService/%sCounter" % item.capitalize())
	var spot = counter.global_transform * Vector3(0, 0.05, 0.6)
	var look = -counter.global_basis.z # the counter's front faces the aisle, so we face back into it
	_tp(spot, rad_to_deg(atan2(look.x, look.z)))


func _stand_at_toolkit() -> void:
	## This function moves our player beside the toolkit, facing it (read from the level)
	var kit = current_scene.get_node("Airport/Plane/Toolkit")
	var spot = kit.global_transform * Vector3(-0.55, 0.05, 0)
	var look = kit.global_basis.x # the toolkit is on our +x side, so we face it
	_tp(spot, rad_to_deg(atan2(look.x, look.z)))


func _press_interact(action: String = "interact") -> void:
	## This function presses and lets go of E (or Space), through the normal input path
	# action: "interact" for E, "skip_cutscene" for Space
	for down in [true, false]:
		var ev = InputEventAction.new()
		ev.action = action
		ev.pressed = down
		Input.parse_input_event(ev)


func _pick_first() -> void:
	## This function clicks the first cell of the item picker, if it is open (the picker ignores E)
	var picker = current_scene.get_node_or_null("Airport/ItemPicker")
	# Guard case for no picker, or a closed one
	if picker == null or not picker.is_open() or picker.cells().is_empty():
		return
	picker.cells()[0].pressed.emit()


func _hold_drag(down: bool) -> void:
	## This function presses or lets go of the left mouse button (held), through the normal input path
	# down: true to press (and keep holding), false to let go
	var ev = InputEventAction.new()
	ev.action = &"carry" # Interactable.CLICK (named here so this script loads no game classes before the autoloads)
	ev.pressed = down
	Input.parse_input_event(ev)


func _stand_near_out() -> void:
	## This function moves our player into the aisle just beside the first passenger out of their seat, facing them
	var escort = current_scene.get_node("Airport/Plane/PassengerEscort")
	# Guard case for nobody out
	if escort.out.is_empty():
		return
	var p = escort._passenger_at(escort.out.keys()[0])
	var ends = escort._aisle_ends()
	var side = 1.0 if p.position.z + LIGHT_GAP <= ends.y else -1.0
	var spot = Vector3(p.position.x, p.position.y + 0.05, p.position.z + LIGHT_GAP * side)
	_tp(p.get_parent().to_global(spot), 180.0 if side > 0.0 else 0.0)


func _stand_at_row() -> void:
	## This function moves our player into the aisle by the row of the passenger we carry
	var escort = current_scene.get_node("Airport/Plane/PassengerEscort")
	var p = escort._passenger_at(escort._carried_by(root.multiplayer.get_unique_id()))
	# Guard case for carrying nobody
	if p == null:
		return
	var row = p.row_spot()
	_tp(p.get_parent().to_global(Vector3(row.x, row.y + 0.05, row.z)), 0.0)


func _cargo() -> Node:
	## This function gives the cargo manager once the airport is loaded (or null)
	if current_scene == null:
		return null
	return current_scene.get_node_or_null("Airport/Cargo")


func _answer(num: int) -> void:
	## This function writes our state for the test (to a temp file first, so it is never read half written)
	# num: the command number we answer
	var tmp = "%s/%s_%d.tmp" % [_io, _bot, num]
	var file = FileAccess.open(tmp, FileAccess.WRITE)
	file.store_string(JSON.stringify(_state()))
	file.close()
	DirAccess.rename_absolute(tmp, "%s/%s_%d.out" % [_io, _bot, num])


func _state() -> Dictionary:
	## This function collects everything the tests look at on this computer
	var s = {
		"id": root.multiplayer.get_unique_id(),
		"scene": str(current_scene.name) if current_scene != null else "",
		"code": _net.room_code,
		"host": _net.host_id,
		"count": _net.player_count,
		"started": _net.is_started,
		"slot": _net.my_slot,
		"found": _found,
		"failed": _failed,
		"refused": _refused,
		"players": {},
		"crates": {},
		"loaded": -1,
		"prompt": "",
		"speed": 1.0,
	}

	# where the round is, and whether the results are showing
	var loop = current_scene.get_node_or_null("GameLoop") if current_scene != null else null
	s["phase"] = loop.phase if loop != null else -1
	s["round"] = loop.round_number if loop != null else 0
	var flight = current_scene.get_node_or_null("Airport/FlightResults") if current_scene != null else null
	s["results"] = flight.results if flight != null else {}
	var vote = loop.get_node_or_null("SkipVote") if loop != null else null
	s["skip_votes"] = [vote.votes, vote.total] if vote != null else [0, 0]
	s["skipped"] = vote.is_skipped if vote != null else false

	# every player we can see: name, where they stand, and whether they are dead (and hidden)
	if current_scene != null:
		for node in current_scene.get_children():
			if node is CharacterBody3D:
				s["players"][str(node.name)] = {
					"name": node.username,
					"pos": _vec(node.global_position),
					"dead": node.get_node_or_null("Life") != null and node.get_node("Life").dead, # read by node, not the Life class: naming it compiles it before the autoloads exist
					"hidden": not node.get_node("CharacterMesh").visible,
				}

	# our own player's money, life and spot (the waiting room too)
	var own = _me()
	if own != null:
		s["money"] = own.get_node("Wallet").money
		s["dead"] = own.get_node("Life").dead
		s["pos"] = _vec(own.global_position)

	# Guard case for no airport yet
	var cargo = _cargo()
	if cargo == null:
		return s

	# every crate as this computer sees it
	for crate in cargo.get_node("Crates").get_children():
		s["crates"][str(crate.name)] = {
			"holder": crate.holder_id,
			"helper": crate.helper_id,
			"lifted": crate.is_lifted(),
			"loaded": crate.loaded,
			"pos": _vec(crate.global_position),
		}
	s["loaded"] = cargo.loaded_count()

	# who holds food or water, and who is asking for it
	var food = current_scene.get_node_or_null("Airport/Plane/FoodService")
	if food != null:
		s["held"] = {}
		for id in food.held:
			s["held"][str(id)] = food.held[id]
		s["asks"] = {}
		var picker = current_scene.get_node_or_null("Airport/ItemPicker")
		s["picker"] = picker != null and picker.visible # the item picker is open on this computer
		for seat_name in food.requests:
			s["asks"][str(seat_name)] = food.requests[seat_name].item
	# who holds the toolkit (0 = on its spot)
	var kit = current_scene.get_node_or_null("Airport/Plane/Toolkit")
	if kit != null:
		s["toolkit"] = kit.holder_id
	# who is out of their seat and who carries them, and who sits
	var escort = current_scene.get_node_or_null("Airport/Plane/PassengerEscort")
	if escort != null:
		s["out"] = {}
		for seat_name in escort.out:
			var p = escort._passenger_at(seat_name)
			s["out"][str(seat_name)] = {
				"carrier": escort.out[seat_name].carrier,
				"pos": _vec(p.position) if p != null else [0, 0, 0],
				"wandering": p != null and p.is_wandering(),
				"knocked": escort.out[seat_name].knocked,
			}
		s["seated"] = []
		for p in escort.passengers.passengers:
			# the enum is read through the instance: naming the Passenger class here would compile passenger.gd
			# when this script loads, before the autoloads it uses exist, and the bot would fail to start
			if p.state == p.State.SEATED:
				s["seated"].append(str(p.seat.name))
	var me = _me()
	if me != null:
		s["prompt"] = me.get_node("Interactor").prompt # the E hint our screen shows
		s["speed"] = me.carry.speed_mul
		s["held_item"] = me.carry.item
		var spectator = me.get_node_or_null("Spectator")
		s["spectating"] = spectator.target_name() if spectator != null and spectator.spectating else "" # who our dead player watches

	_add_passengers(s, me)
	return s


func _add_passengers(s: Dictionary, me: Node3D) -> void:
	## This function adds the NPC passengers as this computer sees them, and which seats would let our player sit
	# s: the state being collected
	# me: our own player (or null)
	var boarding = current_scene.get_node_or_null("Airport/Plane/Passengers")
	# Guard case for no passengers in this airport
	if boarding == null:
		return

	s["boarding_time"] = boarding.time
	s["passengers"] = {}
	s["order"] = [] # seat names in boarding order
	for p in boarding.passengers:
		s["order"].append(str(p.seat.name))
		s["passengers"][str(p.seat.name)] = {
			"state": p.state,
			"pos": _vec(p.global_position),
			"talking": p.is_talking(),
			"text": p.line,
			"mood": p.mood,
			"look": p.look_target.name.to_int() if is_instance_valid(p.look_target) else 0,
			"front": _vec(boarding.to_global(p.row_spot()) + p.global_basis.z * 0.8 + Vector3.UP * 0.05),
		}

	# Guard case for no player of our own to ask the seats about
	if me == null:
		return
	s["can_sit"] = {}
	for seat in boarding.seats.get_children():
		s["can_sit"][str(seat.name)] = seat.get_prompt(me) != ""


func _vec(v: Vector3) -> Array:
	## This function turns a position into a JSON friendly list
	# v: the position
	return [snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.01)]
