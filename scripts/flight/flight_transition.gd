extends Node
## Flight transition: clouds sweep in over the view while the plane is still climbing, the screen stays covered
## (black with clouds drifting down it) for about three seconds, then the clouds part once it is flying, so the
## switch from the runway and airport to the flight scenery happens behind them. The covered time is placed so the
## swap falls inside it.
## A skipped takeoff (Takeoff.skip_started) gets a quick cover instead: the clouds come in over
## Takeoff.SKIP_COVER_SECONDS, the plane jumps to FLYING behind them (while the cinematic camera hands back), and
## they part skip_black_seconds later. Only one cover plays per takeoff, so the timed one never follows a skip.
## Uses the SceneTransition autoload. Part of airport.tscn. Local to each computer; it runs on top of the
## cutscene runtime's camera, so it never moves cameras or players. Headless servers have no screen, so it frees itself there.

@export var cover_seconds := 2.0 # seconds the clouds take to sweep in and cover the screen
@export var black_seconds := 3.0 # seconds the screen stays fully covered
@export var after_swap_seconds := 0.5 # of the covered time, how much comes after the scenery swap
@export var reveal_seconds := 2.0 # seconds the clouds take to part
@export var skip_black_seconds := 1.0 # seconds the screen stays covered after a skipped takeoff's jump (outlasts the cinematic's fade back)

# Getting References for everyone in the scene
@onready var airport: Node3D = get_parent() # the airport this sits under
@onready var takeoff: Takeoff = airport.get_node("Takeoff") # the takeoff whose swap the clouds hide

# Declaring tracking variables
var _covering := false # true once the clouds came in for this takeoff (timed or skipped)
var _covered_at := 0.0 # seconds (engine clock) when the screen is fully covered
var _hold_seconds := 0.0 # seconds the screen stays covered in all (black_seconds, or skip_black_seconds after a skip)


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# Guard case for a headless computer: nobody watches
	if DisplayServer.get_name() == "headless":
		queue_free()
		return
	_hold_seconds = black_seconds
	takeoff.phase_changed.connect(_on_takeoff_phase_changed)
	takeoff.skip_started.connect(_on_takeoff_skip_started)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(_delta: float) -> void:
	# Guard case for clouds already coming in, or a plane that isn't climbing
	if _covering or takeoff.phase != Takeoff.Phase.TAKEOFF:
		return

	# the takeoff swaps the scenery when its clock reaches roll_time + climb_time
	var swap_at := takeoff.roll_time + takeoff.climb_time # seconds into the takeoff
	if takeoff.time_in >= swap_at - lead_seconds():
		_cover(cover_seconds, black_seconds)


func _on_takeoff_skip_started() -> void:
	## This function covers the view quickly when the crew skipped the takeoff, before the plane jumps to FLYING
	# Guard case for the timed clouds already coming in (their reveal follows FLYING as usual)
	if _covering:
		return
	_cover(Takeoff.SKIP_COVER_SECONDS, skip_black_seconds)


func _cover(seconds: float, hold: float) -> void:
	## This function brings the clouds in, once per takeoff
	# seconds: how long they take to cover the screen
	# hold: how long the screen then stays covered in all
	_covering = true
	_covered_at = _now() + seconds
	_hold_seconds = hold
	SceneTransition.cover(seconds)


func _on_takeoff_phase_changed(phase: int) -> void:
	## This function parts the clouds once the plane is flying (after the rest of the covered time)
	# phase: the takeoff's new Phase
	# Guard case for anything but flying, or no clouds to part
	if phase != Takeoff.Phase.FLYING or not _covering:
		return
	# the rest of the covered time; reveal() itself waits for a cover still coming in
	var hold := _hold_seconds - maxf(_now() - _covered_at, 0.0) # seconds
	SceneTransition.reveal(maxf(hold, 0.0), reveal_seconds)


func lead_seconds() -> float:
	## This function gives how many seconds before the takeoff swaps in the flight scenery the clouds start coming in
	return cover_seconds + black_seconds - after_swap_seconds


func _now() -> float:
	## This function gives the engine clock in seconds
	return Time.get_ticks_msec() / 1000.0
