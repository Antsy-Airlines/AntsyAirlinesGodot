extends Node

# Proper sky outside the plane windows in flight. The existing flight loop fogs the sky white for its
# placeholder clouds; once the plane is flying this puts in a clear blue sky and keeps the fog off it.
# Part of airport.tscn. Harmless on a headless server: it only edits environment settings nothing renders there.

@export var flight_sky: Sky
@export var fog_color := Color(0.72, 0.8, 0.88)

@onready var airport: Node3D = get_parent()
@onready var takeoff: Node = airport.get_node("Takeoff")
@onready var world_environment: WorldEnvironment = airport.get_node("WorldEnvironment")


func _ready() -> void:
	takeoff.phase_changed.connect(_on_takeoff_phase_changed)


func _on_takeoff_phase_changed(phase: int) -> void:
	# Takeoff.PARKED = 0; Takeoff.TAKEOFF = 1; Takeoff.FLYING = 2.
	if phase != 2:
		return
	# The flight loop has already swapped in its own copy of the environment (and keeps thickening its fog),
	# so this edits that copy in place and the airport's own sky stays clear for the next game.
	var environment := world_environment.environment
	environment.sky = flight_sky
	environment.fog_sky_affect = 0.0
	environment.fog_light_color = fog_color # matches the sky's horizon, so distant haze blends into it
