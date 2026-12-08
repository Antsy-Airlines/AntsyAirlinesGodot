class_name ChallengeDirector
extends Node
## Challenge director: decides when the next challenge starts during the flight and which one. Challenges come
## more often and more of them can be going at once as the flight goes on, so the end of a flight is the hardest.
## Each challenge (food and water, emergency door, electrical box, turbulence, passenger escort) extends Challenge
## (challenge.gd); the director only calls can_start(), start() and active_count() and picks among the ones
## that can start, by weight.
## The server alone runs it; the challenges themselves tell every computer what happened.
## It also puts a "Start <challenge>" button for each challenge on the debug panel (F9), for the host while flying.

# Declaring Default/Const variables
const MIN_GAP := 2.0 # seconds to wait before trying again when nothing could start

@export var takeoff: Takeoff # challenges only come while the plane is flying
@export var integrity: Integrity # no more challenges once the plane crashed
@export var challenges: Array[Challenge] = [] # every challenge it can start
@export var weights: Array[float] = [] # how likely each challenge is picked (same order; missing = 1)
@export var first_delay: float = 15.0 # seconds of flying before the first challenge
@export var gap_start: float = 30.0 # seconds between challenges at the start of the flight
@export var gap_end: float = 10.0 # seconds between challenges once the flight has gone on a while
@export var busy_start: int = 1 # most challenges going at once at the start of the flight
@export var busy_end: int = 4 # most challenges going at once at the end
@export var ramp_time: float = 480.0 # seconds of flying until it is as hard as it gets

# Declaring tracking variables
var time_flying: float = 0.0 # seconds the plane has been flying
var _next_in: float = 0.0 # seconds until the next challenge
var stopped: bool = false # true once the flight is over (landed or crashed): no more challenges


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	_next_in = first_delay
	for i in challenges.size():
		var label = "Start " + str(challenges[i].name).capitalize() # e.g. "Start Emergency Door"
		DebugPanel.add_action(self, label, func() -> void: _request_debug_start.rpc_id(1, i), _can_debug_start.bind(i))


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	# Guard case for clients, the plane not flying, or a plane already down
	if not multiplayer.is_server() or takeoff == null or takeoff.phase != Takeoff.Phase.FLYING:
		return
	if stopped or (integrity != null and integrity.has_crashed):
		return

	time_flying += delta
	_next_in -= delta
	if _next_in > 0.0:
		return

	# trying to start one; if nothing could, trying again soon instead of waiting a whole gap
	_next_in = gap_at(time_flying) if start_one() else MIN_GAP


func stop() -> void:
	## This function stops new challenges for good, once the flight is over (the game loop calls it)
	stopped = true


func _can_debug_start(index: int) -> bool:
	## This function says if a debug panel "Start ..." button can be used: only the host, while flying, if it can start
	# index: the challenge's place in challenges
	# Guard case for someone other than the host
	if not HighLevelNetworkHandler.is_host():
		return false
	return _can_start_now(index)


func _can_start_now(index: int) -> bool:
	## This function says if the challenge at index could start now: the plane flying, not down or over, and it can start
	# index: the challenge's place in challenges
	# Guard case for a bad index, the plane not flying, or a flight already over
	if index < 0 or index >= challenges.size():
		return false
	if takeoff == null or takeoff.phase != Takeoff.Phase.FLYING:
		return false
	if stopped or (integrity != null and integrity.has_crashed):
		return false
	return challenges[index].can_start()


@rpc("any_peer", "call_local", "reliable") # call_local: in singleplayer the host is the server
func _request_debug_start(index: int) -> void:
	## This function runs on the server when the host presses a "Start ..." button on the debug panel; it skips the
	## busy limit on purpose (a debug tool)
	# index: the challenge's place in challenges
	# Guard case for not being the server, someone other than the host asking, or a challenge that can't start now
	if not multiplayer.is_server():
		return
	if multiplayer.get_remote_sender_id() != HighLevelNetworkHandler.host_id:
		return
	if not _can_start_now(index):
		return
	challenges[index].start()


func difficulty(flying: float) -> float:
	## This function says how hard the flight is after flying a while, 0 at takeoff to 1 at ramp_time and after
	# flying: seconds the plane has been flying
	return clampf(flying / ramp_time, 0.0, 1.0)


func gap_at(flying: float) -> float:
	## This function gives the wait between challenges after flying a while (shorter as the flight goes on)
	# flying: seconds the plane has been flying
	return lerpf(gap_start, gap_end, difficulty(flying))


func busy_at(flying: float) -> int:
	## This function gives how many challenges may go at once after flying a while (more as the flight goes on)
	# flying: seconds the plane has been flying
	return roundi(lerpf(busy_start, busy_end, difficulty(flying)))


func active_count() -> int:
	## This function counts the challenges going right now (every open food request counts)
	var count = 0
	for c in challenges:
		count += c.active_count()
	return count


func start_one() -> bool:
	## This function starts one challenge picked by weight among those that can start (server only)
	# returns: true if one started
	# Guard case for the crew already being busy enough
	if active_count() >= busy_at(time_flying):
		return false

	# the challenges that could start, with their weights
	var open = []
	var total = 0.0
	for i in challenges.size():
		if challenges[i].can_start():
			var w = weights[i] if i < weights.size() else 1.0
			if w > 0.0:
				open.append([challenges[i], w])
				total += w

	# Guard case for nothing that could start
	if open.is_empty():
		return false

	# picking by weight: a random point along all the weights, and whichever weight it lands in
	var roll = randf() * total
	for pair in open:
		roll -= pair[1]
		if roll <= 0.0:
			return pair[0].start()
	return open.back()[0].start()
