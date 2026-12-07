extends Node
## Chaos sounds and the flight music. Every computer listens to the challenges itself (they already keep their
## state on every computer, like the alert list does) and plays:
##   a two-tone klaxon at the emergency door while it is burst open
##   a buzz with sparks and beeps at the electrical box while it is broken
##   a deep rumble everywhere while the plane is in rough air
##   radio calls at the heading dial while a route change waits, and a sputtering engine at the engine panel
##   a cabin call chime when a passenger asks for food or water
##   a chime when the final approach starts, beeps at the gear lever while the gear is still up close to the runway,
##   and a jingle when the wheels touch down safely
##   the flight music from takeoff until the plane lands or crashes
## Loops at a place come from SoundCuePlayers parented to that place, so they sound from the right spot in the cabin.
## Everything goes on the SFX bus and the music on the Music bus (see default_bus_layout.tres), so the settings can
## turn them down. A dedicated server has nobody to hear it, so it frees itself there.
## The sounds are made by tools/generate_chaos_sounds.py.

# Declaring Default/Const variables
const FLYING := 3 # GameLoopManager.Phase.FLYING
const MUSIC_FADE := 2.0 # seconds the music takes to come in or go out
const GEAR_WARNING_FROM := 30.0 # seconds before touchdown the gear warning starts, if the gear is still up

@export var takeoff: Node # music and alarms only while flying
@export var door: Node # the emergency door
@export var box: Node # the electrical box
@export var turbulence: Node # the turbulence
@export var food: Node # the food and water requests
@export var landing: Node # the final approach (optional)
@export var gear_lever: Node3D # where the gear warning sounds from (optional)
@export var route: Node # the route change (optional)
@export var engine: Node3D # the engine failure (optional)
@export var door_alarm: AudioStream = preload("res://assets/Sounds/chaos/door_alarm.ogg")
@export var electrical_alarm: AudioStream = preload("res://assets/Sounds/chaos/electrical_alarm.ogg")
@export var turbulence_rumble: AudioStream = preload("res://assets/Sounds/chaos/turbulence_rumble.ogg")
@export var request_chime: AudioStream = preload("res://assets/Sounds/chaos/request_chime.ogg")
@export var approach_chime: AudioStream = preload("res://assets/Sounds/chaos/approach_chime.ogg")
@export var gear_warning: AudioStream = preload("res://assets/Sounds/chaos/gear_warning.ogg")
@export var landed_jingle: AudioStream = preload("res://assets/Sounds/chaos/landed_jingle.ogg")
@export var radio_call: AudioStream = preload("res://assets/Sounds/chaos/radio_call.ogg")
@export var engine_sputter: AudioStream = preload("res://assets/Sounds/chaos/engine_sputter.ogg")
@export var flight_music: AudioStream = preload("res://assets/Sounds/chaos/flight_music.ogg")
@export var music_db: float = -8.0 # how loud the music plays (under the Music bus)

# Declaring tracking variables
var on: Dictionary = {} # which looping sounds are playing now: "door", "box", "rumble", "gear", "music" -> bool
var _door_player: SoundCuePlayer # at the door frame
var _box_player: SoundCuePlayer # at the electrical box
var _gear_player: SoundCuePlayer # at the gear lever
var _route_player: SoundCuePlayer # at the heading dial
var _engine_player: SoundCuePlayer # at the engine panel
var _rumble: AudioStreamPlayer # everywhere
var _chimes: AudioStreamPlayer # everywhere: request and approach chimes, the landing jingle
var _music: AudioStreamPlayer # everywhere
var _music_tween: Tween
var _known_requests: Dictionary = {} # seat names that already chimed


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# the server has no speakers
	if HighLevelNetworkHandler.is_server_launch():
		set_process(false)
		queue_free()
		return

	if door != null:
		_door_player = _cue_player(door, door.get("doorway") if door.get("doorway") != null else Vector3.ZERO, 30.0)
	if box != null:
		_box_player = _cue_player(box, Vector3.ZERO, 25.0)
	if gear_lever != null:
		_gear_player = _cue_player(gear_lever, Vector3.ZERO, 15.0)
	if route != null:
		_route_player = _cue_player(route, Vector3.ZERO, 30.0)
	if engine != null:
		_engine_player = _cue_player(engine, Vector3.ZERO, 30.0)
	_rumble = _flat_player("SFX", -4.0)
	_chimes = _flat_player("SFX", -6.0)
	_music = _flat_player("Music", -80.0)

	if landing != null:
		landing.approach_started.connect(_on_approach_started)
		landing.touched_down.connect(_on_touched_down)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(_delta: float) -> void:
	var flying = _flying()
	_set_loop("door", _door_player, door_alarm, flying and door != null and door.active)
	_set_loop("box", _box_player, electrical_alarm, flying and box != null and box.broken)
	_set_flat_loop("rumble", _rumble, turbulence_rumble, flying and turbulence != null and turbulence.active)
	_set_loop("gear", _gear_player, gear_warning, flying and _gear_warning_wanted())
	_set_loop("route", _route_player, radio_call, flying and route != null and route.active)
	_set_loop("engine", _engine_player, engine_sputter, flying and engine != null and engine.active)
	_set_music(flying or _taking_off())
	_chime_new_requests(flying)


func _gear_warning_wanted() -> bool:
	## This function says if the gear warning should sound: the approach is on, the gear is up and the runway is close
	return landing != null and landing.is_flying_approach() and not landing.gear_down() and landing.time_left <= GEAR_WARNING_FROM


func _set_loop(key: String, player: SoundCuePlayer, stream: AudioStream, wanted: bool) -> void:
	## This function starts or stops a looping sound at a place, only when it changes
	if player == null or bool(on.get(key, false)) == wanted:
		return
	on[key] = wanted
	if wanted:
		player.play_cue(stream)
	else:
		player.cancel()


func _set_flat_loop(key: String, player: AudioStreamPlayer, stream: AudioStream, wanted: bool) -> void:
	## This function starts or stops a looping sound heard everywhere, only when it changes
	if player == null or bool(on.get(key, false)) == wanted:
		return
	on[key] = wanted
	if wanted:
		player.stream = stream
		player.play()
	else:
		player.stop()


func _set_music(wanted: bool) -> void:
	## This function fades the flight music in or out, only when it changes
	if _music == null or bool(on.get("music", false)) == wanted:
		return
	on["music"] = wanted
	if _music_tween != null:
		_music_tween.kill()
	_music_tween = create_tween()
	if wanted:
		_music.stream = flight_music
		_music.volume_db = -40.0
		_music.play()
		_music_tween.tween_property(_music, "volume_db", music_db, MUSIC_FADE)
	else:
		_music_tween.tween_property(_music, "volume_db", -40.0, MUSIC_FADE)
		_music_tween.tween_callback(_music.stop)


func _chime_new_requests(flying: bool) -> void:
	## This function chimes once for every new food or water request
	if food == null:
		return
	var fresh = false
	for seat_name in food.requests:
		if not _known_requests.has(seat_name):
			fresh = true
	_known_requests = food.requests.duplicate()
	if fresh and flying:
		play_chime(request_chime)


func play_chime(stream: AudioStream) -> void:
	## This function plays a one-off sound heard everywhere (a newer chime cuts off an older one)
	if _chimes == null:
		return
	_chimes.stream = stream
	_chimes.play()


func _on_approach_started() -> void:
	play_chime(approach_chime)


func _on_touched_down(result: String) -> void:
	if result != "go_around":
		play_chime(landed_jingle)


func _flying() -> bool:
	## This function says if the plane is flying and the flight hasn't ended yet
	var scene = get_tree().current_scene
	var loop = scene.get_node_or_null("GameLoop") if scene != null else null
	if loop != null:
		return int(loop.get("phase")) == FLYING
	return takeoff != null and takeoff.phase == takeoff.Phase.FLYING


func _taking_off() -> bool:
	## This function says if the plane is rolling down the runway or climbing (the music starts with the takeoff)
	return takeoff != null and takeoff.phase == takeoff.Phase.TAKEOFF


func _cue_player(at: Node3D, spot: Vector3, reach: float) -> SoundCuePlayer:
	## This function puts a 3D sound player at a place
	# at: the node it hangs under
	# spot: where, in that node's space
	# reach: metres it can be heard from
	var player = SoundCuePlayer.new()
	player.name = "ChaosSound"
	player.position = spot
	player.max_distance = reach
	player.unit_size = 4.0
	player.bus = _bus("SFX")
	at.add_child(player)
	return player


func _flat_player(bus_name: String, db: float) -> AudioStreamPlayer:
	## This function makes a sound player heard the same everywhere
	var player = AudioStreamPlayer.new()
	player.bus = _bus(bus_name)
	player.volume_db = db
	add_child(player)
	return player


static func _bus(bus_name: String) -> StringName:
	## This function gives a bus by name, or Master when the layout doesn't have it
	return StringName(bus_name) if AudioServer.get_bus_index(bus_name) != -1 else &"Master"
