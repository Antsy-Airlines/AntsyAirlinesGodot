extends Node
## Pressurized cabin in flight: once the plane is flying the cabin white-noise loop (the cabin_noise sound slot)
## plays; leaving the flying phase stops it.
## Part of airport.tscn. Harmless on a headless server, where Sfx is silent.

# Getting References for everyone in the scene
@onready var airport: Node3D = get_parent() # the airport this sits under
@onready var takeoff: Takeoff = airport.get_node("Takeoff") # says when the plane is flying
@onready var plane: Node3D = airport.get_node("Plane") # the plane, where the cabin noise comes from

# Declaring tracking variables
var _noise: AudioStreamPlayer3D = null # the cabin white-noise loop while flying (null otherwise, or no file yet)


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	takeoff.phase_changed.connect(_on_takeoff_phase_changed)


func _on_takeoff_phase_changed(phase: int) -> void:
	## This function starts the cabin noise once the plane is flying, and stops it after
	# phase: the takeoff's new Takeoff.Phase
	var flying := phase == Takeoff.Phase.FLYING # true while the cabin noise should play
	if flying and _noise == null:
		_noise = Sfx.loop(&"cabin_noise", plane)
	elif not flying:
		Sfx.stop(_noise)
		_noise = null
