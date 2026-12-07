class_name LoadingTimer
extends Node
## Loading timer: the crew has a few minutes at the airport to load the cargo. The countdown runs while the plane
## is parked; when it runs out the server starts the engines itself (like pushing the shift handle), so the
## takeoff goes with whatever is loaded by then. Taking off early stops it.
## The server keeps the count; every computer counts down by itself and shows it in the cargo overlay.
## The count waits while any player is watching a cutscene (the intro), so it starts when the cutscenes are over.

signal time_up # everyone: the countdown ran out and the plane is leaving

# Declaring Default/Const variables
const RESYNC_EVERY := 5.0 # seconds between the server sending its count, so clients don't drift
const BEEP_FROM := 10.0 # seconds left from which every computer beeps once a second

@export var plane: Airplane # its shift handle starts the takeoff
@export var takeoff: Takeoff # the countdown only runs while the plane is parked
@export var loading_time: float = 240.0 # seconds to load the cargo (the plan says 3 to 5 minutes)

# Declaring tracking variables
var time_left: float = 0.0 # seconds until the plane leaves, on every computer
var _resync_in: float = RESYNC_EVERY # server: seconds until the next count goes out
var _done: bool = false # server: true once the engines were started
var _paused: bool = false # on every computer: true while a player is in a cutscene, so the count waits
var _watching: Array[int] = [] # server: the players who are in a cutscene right now


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	time_left = loading_time

	# everyone but the server asks how long is left
	if not multiplayer.is_server():
		_request_state.rpc_id(1)
	else:
		multiplayer.peer_disconnected.connect(_on_peer_disconnected)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	# Guard case for a plane that already left
	if not running() or _paused:
		return
	var before = time_left # seconds left last frame
	time_left = maxf(time_left - delta, 0.0)
	_beep(before, time_left)

	# Guard case for clients: the server decides when time is up
	if not multiplayer.is_server():
		return

	# sending our count now and then, so a slow client catches up
	_resync_in -= delta
	if _resync_in <= 0.0:
		_resync_in = RESYNC_EVERY
		_apply_state.rpc(time_left)

	if time_left <= 0.0 and not _done:
		_done = true
		_time_up.rpc()
		plane.shift_handle.set_open(true) # the takeoff and the propellers listen to the handle


func _beep(before: float, after: float) -> void:
	## This function beeps once a second in the last few seconds, as the shown clock ticks over (every computer)
	# before: seconds left last frame
	# after: seconds left now
	# Guard case for time not nearly up yet, or the clock still on the same second
	if after > BEEP_FROM or ceilf(after) == ceilf(before):
		return
	Sfx.play_ui(&"countdown_beep")


func set_watching_cutscene(watching: bool) -> void:
	## This function tells the server that our player started or stopped watching a cutscene (runs on our computer)
	# watching: true while a cutscene is playing for us
	if multiplayer.is_server():
		_set_watching(multiplayer.get_unique_id(), watching)
	else:
		_report_watching.rpc_id(1, watching)


func running() -> bool:
	## This function says if the countdown is running (the plane is still parked)
	return takeoff == null or takeoff.phase == Takeoff.Phase.PARKED


static func clock(seconds: float) -> String:
	## This function writes seconds like a clock, "3:05"
	# seconds: how many (rounded up, so 0:00 only shows at a real 0)
	var whole = ceili(maxf(seconds, 0.0))
	return "%d:%02d" % [whole / 60, whole % 60]


@rpc("authority", "call_local", "reliable")
func _time_up() -> void:
	## This function runs on everyone when the countdown runs out
	time_left = 0.0
	time_up.emit()


@rpc("any_peer", "call_remote", "reliable")
func _request_state() -> void:
	## This function runs on the server when a computer loads the airport and asks how long is left
	_apply_state.rpc_id(multiplayer.get_remote_sender_id(), time_left)
	_apply_paused.rpc_id(multiplayer.get_remote_sender_id(), _paused)


@rpc("authority", "call_remote", "reliable")
func _apply_state(seconds: float) -> void:
	## This function runs on a client with the server's count
	# seconds: how long is left
	time_left = seconds


@rpc("authority", "call_remote", "reliable")
func _apply_paused(paused: bool) -> void:
	## This function runs on a client when the server holds or releases the count
	# paused: true while the count waits for a cutscene
	_paused = paused


@rpc("any_peer", "call_remote", "reliable")
func _report_watching(watching: bool) -> void:
	## This function runs on the server when a player starts or stops watching a cutscene
	# watching: true while a cutscene is playing for them
	_set_watching(multiplayer.get_remote_sender_id(), watching)


func _set_watching(id: int, watching: bool) -> void:
	## This function keeps the list of players in a cutscene, and holds the count while the list isn't empty (server only)
	# id: the player
	# watching: true when they started watching
	_watching.erase(id)
	if watching:
		_watching.append(id)
	_paused = not _watching.is_empty()
	_apply_paused.rpc(_paused)


func _on_peer_disconnected(id: int) -> void:
	## This function lets the count go on when a player leaves in the middle of a cutscene (server only)
	# id: the player who left
	if _watching.has(id):
		_set_watching(id, false)
