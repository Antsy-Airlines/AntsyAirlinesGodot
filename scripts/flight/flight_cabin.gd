extends Node
## Quiet pressurized cabin in flight: once the plane is flying the engine sound is paused and the cabin
## white-noise loop (the cabin_noise sound slot) plays instead; leaving the flying phase undoes both.
## Part of airport.tscn. Harmless on a headless server: the engine sound players never play there, and Sfx is silent.

# Getting References for everyone in the scene
@onready var airport: Node3D = get_parent() # the airport this sits under
@onready var takeoff: Takeoff = airport.get_node("Takeoff") # says when the plane is flying
@onready var plane: Node3D = airport.get_node("Plane") # the plane: its engines, and where the cabin noise comes from

# Declaring tracking variables
var _noise: AudioStreamPlayer3D = null # the cabin white-noise loop while flying (null otherwise, or no file yet)


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	takeoff.phase_changed.connect(_on_takeoff_phase_changed)


func _on_takeoff_phase_changed(phase: int) -> void:
	## This function quiets the engines and starts the cabin noise once the plane is flying, and undoes it after
	# phase: the takeoff's new Takeoff.Phase
	# Pausing instead of changing the volume, since the flight loop already sets the engine volume every frame.
	var quiet := phase == Takeoff.Phase.FLYING
	for sound: AudioStreamPlayer3D in plane.propellers.audio_players:
		sound.stream_paused = quiet

	if quiet and _noise == null:
		_noise = Sfx.loop(&"cabin_noise", plane)
	elif not quiet:
		Sfx.stop(_noise)
		_noise = null
