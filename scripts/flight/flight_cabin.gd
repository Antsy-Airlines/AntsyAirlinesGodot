extends Node

# Quiet pressurized cabin in flight. Once the plane is flying the engine sound is paused,
# and it plays on again if the plane leaves the flying phase (landing comes later).
# Part of airport.tscn. Harmless on a headless server: the engine sound players never play there.

@onready var airport: Node3D = get_parent()
@onready var takeoff: Node = airport.get_node("Takeoff")
@onready var plane: Node3D = airport.get_node("Plane")


func _ready() -> void:
	takeoff.phase_changed.connect(_on_takeoff_phase_changed)


func _on_takeoff_phase_changed(phase: int) -> void:
	# Takeoff.PARKED = 0; Takeoff.TAKEOFF = 1; Takeoff.FLYING = 2.
	# Pausing instead of changing the volume, since the flight loop already sets the engine volume every frame.
	var quiet := phase == 2
	for sound: AudioStreamPlayer3D in plane.propellers.audio_players:
		sound.stream_paused = quiet
