extends Node
## Loading timer: the crew has a few minutes at the airport to load the cargo. The countdown runs while the plane
## is parked; when it runs out the server starts the engines itself (like pushing the shift handle), so the
## takeoff goes with whatever is loaded by then. Taking off early stops it.
## The server keeps the count; every computer counts down by itself and shows it in the cargo overlay.

signal time_up # everyone: the countdown ran out and the plane is leaving

# Declaring Default/Const variables
const RESYNC_EVERY := 5.0 # seconds between the server sending its count, so clients don't drift

@export var plane: Airplane # its shift handle starts the takeoff
@export var takeoff: Node # the countdown only runs while the plane is parked
@export var loading_time: float = 240.0 # seconds to load the cargo (the plan says 3 to 5 minutes)
@export var start_delay: float = 16.0 # seconds the countdown waits at the start, while the loading intro cinematic plays

# Declaring tracking variables
var time_left: float = 0.0 # seconds until the plane leaves, on every computer
var _resync_in: float = RESYNC_EVERY # server: seconds until the next count goes out
var _done: bool = false # server: true once the engines were started
var _delay_left: float = 0.0 # seconds until the countdown starts (the intro cinematic is playing)


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	time_left = loading_time
	_delay_left = start_delay

	# everyone but the server asks how long is left
	if not multiplayer.is_server():
		_request_state.rpc_id(1)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	# Guard case for a plane that already left
	if not running():
		return

	# holding the full time while the intro cinematic shows the crew what to do
	if _delay_left > 0.0:
		_delay_left -= delta
		return
	time_left = maxf(time_left - delta, 0.0)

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


func running() -> bool:
	## This function says if the countdown is running (the plane is still parked)
	return takeoff == null or takeoff.phase == takeoff.Phase.PARKED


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


@rpc("authority", "call_remote", "reliable")
func _apply_state(seconds: float) -> void:
	## This function runs on a client with the server's count
	# seconds: how long is left
	time_left = seconds
	# the server's countdown already started: so does ours (a late joiner has no intro to wait for)
	if seconds < loading_time:
		_delay_left = 0.0
