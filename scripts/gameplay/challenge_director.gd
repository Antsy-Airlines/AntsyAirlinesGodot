extends Node
## Challenge director: decides when the next challenge starts during the flight and which one. Challenges come
## more often and more of them can be going at once as the flight goes on, so the end of a flight is the hardest.
## Each challenge (food and water, emergency door, electrical box, turbulence) has can_start(), start() and
## active_count(); the director only calls those and picks among the ones that can start, by weight.
## The crew size scales it (see Crew): a small crew gets longer gaps and never more challenges at once than players.
## The server alone runs it; the challenges themselves tell every computer what happened.

# Declaring Default/Const variables
const MIN_GAP := 2.0 # seconds to wait before trying again when nothing could start

@export var takeoff: Node # challenges only come while the plane is flying
@export var integrity: Node # no more challenges once the plane crashed
@export var challenges: Array[Node] = [] # every challenge it can start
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
var held: bool = false # true during the final approach: no new challenges, the ones going stay


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	_next_in = first_delay


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	# Guard case for clients, the plane not flying, or a plane already down
	if not multiplayer.is_server() or takeoff == null or takeoff.phase != takeoff.Phase.FLYING:
		return
	if stopped or held or (integrity != null and integrity.has_crashed):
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


func hold(on: bool) -> void:
	## This function holds new challenges back (or lets them come again), e.g. while the crew flies the approach
	# on: true to hold
	held = on


func difficulty(flying: float) -> float:
	## This function says how hard the flight is after flying a while, 0 at takeoff to 1 at ramp_time and after
	# flying: seconds the plane has been flying
	return clampf(flying / ramp_time, 0.0, 1.0)


func gap_at(flying: float) -> float:
	## This function gives the wait between challenges after flying a while (shorter as the flight goes on)
	# flying: seconds the plane has been flying
	return lerpf(gap_start, gap_end, difficulty(flying)) * Crew.gap_scale(Crew.size(self))


func busy_at(flying: float) -> int:
	## This function gives how many challenges may go at once after flying a while (more as the flight goes on)
	# flying: seconds the plane has been flying
	var busy = roundi(lerpf(busy_start, busy_end, difficulty(flying)))
	# a small crew never gets more at once than it has players (a full crew has no such cap)
	var crew = Crew.size(self)
	return mini(busy, crew) if crew < Crew.FULL else busy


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
