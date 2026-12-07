extends Node
## Makes the cabin feel like it is moving in rough air: seated passengers' bodies rock with the plane (each a
## little out of step) and the ceiling lights jiggle in their fittings. It eases in when turbulence starts and
## settles when it ends. Only turns the passengers' borrowed body meshes (CharacterMesh), never the passengers
## themselves, so their seats, walking and networking are untouched.
## Local visuals only: does nothing on a headless server.

# Declaring Default/Const variables
const ROCK_DEGREES := Vector2(2.5, 4.0) # pitch, roll at full sway
const LIGHT_JIGGLE := 0.035 # metres the ceiling lights move at full sway
const EASE_TIME := 1.2 # seconds to sway in or settle

@export var turbulence: Node # .active
@export var passengers: Node3D # the passengers, each with a CharacterMesh child
@export var cabin_lights: Node3D # .cabin_lights (Array of OmniLight3D)

# Declaring tracking variables
var sway: float = 0.0 # 0 = still, 1 = full sway; eased toward the target
var _time: float = 0.0
var _rest: Dictionary = {} # node -> its rotation or position before we moved it


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		set_process(false)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	_time += delta
	var rough = turbulence != null and turbulence.get("active") == true
	sway = move_toward(sway, 1.0 if rough else 0.0, delta / EASE_TIME)
	apply()


func apply() -> void:
	## This function rocks the bodies and jiggles the lights for the current sway (puts them back at 0)
	if passengers != null:
		var i := 0
		for passenger in passengers.get_children():
			var body = passenger.get_node_or_null("CharacterMesh")
			if body is Node3D:
				_rock(body, i)
			i += 1
	if cabin_lights != null and cabin_lights.get("cabin_lights") != null:
		var j := 0
		for light in cabin_lights.cabin_lights:
			if is_instance_valid(light):
				_jiggle(light, j)
			j += 1


func _rock(body: Node3D, i: int) -> void:
	if not _rest.has(body):
		_rest[body] = body.rotation
	var rest: Vector3 = _rest[body]
	if sway <= 0.0:
		body.rotation = rest
		_rest.erase(body)
		return
	var phase := i * 0.9
	# two waves at odd speeds so it reads as bumps, not a metronome
	var pitch := sin(_time * 5.3 + phase) * 0.6 + sin(_time * 11.7 + phase * 2.0) * 0.4
	var roll := sin(_time * 3.1 + phase) * 0.7 + sin(_time * 8.9 + phase * 1.3) * 0.3
	body.rotation = rest + Vector3(deg_to_rad(ROCK_DEGREES.x * pitch), 0.0, deg_to_rad(ROCK_DEGREES.y * roll)) * sway


func _jiggle(light: Node3D, j: int) -> void:
	if not _rest.has(light):
		_rest[light] = light.position
	var rest: Vector3 = _rest[light]
	if sway <= 0.0:
		light.position = rest
		_rest.erase(light)
		return
	var phase := j * 1.7
	light.position = rest + Vector3(sin(_time * 9.0 + phase), sin(_time * 13.0 + phase) * 0.5, 0.0) * LIGHT_JIGGLE * sway
