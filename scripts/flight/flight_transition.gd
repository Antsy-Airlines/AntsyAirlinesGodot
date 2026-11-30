extends Node

# Clouds sweep in over the view while the plane is still climbing, the screen stays covered (black with clouds
# drifting down it) for about three seconds, then the clouds part once it is flying, so the switch from the runway
# and airport to the flight scenery happens behind them. The covered time is placed so the swap falls inside it.
# Uses the SceneTransition autoload. Part of airport.tscn. Local to each computer; it runs on top of the
# cutscene runtime's camera, so it never moves cameras or players. Headless servers have no screen, so it frees itself there.

@export var cover_seconds := 2.0 # seconds the clouds take to sweep in and cover the screen
@export var black_seconds := 3.0 # seconds the screen stays fully covered
@export var after_swap_seconds := 0.5 # of the covered time, how much comes after the scenery swap
@export var reveal_seconds := 2.0 # seconds the clouds take to part

@onready var airport: Node3D = get_parent()
@onready var takeoff: Node = airport.get_node("Takeoff")

var _covering := false
var _covered_at := 0.0 # seconds (engine clock) when the screen is fully covered


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		queue_free()
		return
	takeoff.phase_changed.connect(_on_takeoff_phase_changed)


func _process(_delta: float) -> void:
	# Takeoff.PARKED = 0; Takeoff.TAKEOFF = 1; Takeoff.FLYING = 2.
	if _covering or int(takeoff.get("phase")) != 1:
		return
	# The takeoff swaps the scenery when its clock reaches roll_time + climb_time.
	var swap_at: float = float(takeoff.get("roll_time")) + float(takeoff.get("climb_time"))
	if float(takeoff.get("time_in")) >= swap_at - lead_seconds():
		_covering = true
		_covered_at = _now() + cover_seconds
		SceneTransition.cover(cover_seconds)


func _on_takeoff_phase_changed(phase: int) -> void:
	if phase != 2 or not _covering:
		return
	# the rest of the black time; reveal() itself waits for a cover still coming in
	var hold := black_seconds - maxf(_now() - _covered_at, 0.0)
	SceneTransition.reveal(maxf(hold, 0.0), reveal_seconds)


func lead_seconds() -> float:
	## This function gives how many seconds before the takeoff swaps in the flight scenery the clouds start coming in
	return cover_seconds + black_seconds - after_swap_seconds


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0
