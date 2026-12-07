extends CanvasLayer
## Flight time: "LANDING IN 3:12" over a bar that fills up as the flight goes, under the integrity bar.
## Shows only while the game loop says the plane is flying, and hides during cinematics.
## Needs no networking: every computer runs the flight clock (late joiners catch it up through the takeoff),
## and the flight length is the game loop's flight_seconds.

# Declaring Default/Const variables
const LANDING_TEXT := "LANDING IN %s" # the countdown line, with the time left as m:ss

@export var flight_loop: FlightLoop # the flight clock: how long the plane has been flying

# Getting References for everyone in the scene
@onready var _panel: Control = %FlightTimePanel # the whole panel, hidden unless flying
@onready var _label: Label = %FlightTimeLabel # "LANDING IN 3:12"
@onready var _bar: PixelMeter = %FlightTimeBar # fills up as the flight goes (seconds flown of flight_seconds)


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# the server has no screen
	if HighLevelNetworkHandler.is_server_launch():
		set_process(false) # _process would still run once before the free
		queue_free()
		return
	_panel.visible = false


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(_delta: float) -> void:
	var loop := _game_loop()
	var shown: bool = loop != null and flight_loop != null and loop.phase == GameLoopManager.Phase.FLYING and not _cutscene_playing()
	_panel.visible = shown
	# Guard case for nothing to show (not flying, no game loop, or a cinematic playing)
	if not shown:
		return

	_bar.max_value = loop.flight_seconds
	_bar.value = minf(flight_loop.time_flying, loop.flight_seconds)
	_label.text = LANDING_TEXT % LoadingTimer.clock(time_left())


func time_left() -> float:
	## This function gives the seconds until the plane lands (0 without a game loop or flight clock)
	var loop := _game_loop()
	# Guard case for no game loop or flight clock to ask
	if loop == null or flight_loop == null:
		return 0.0
	return maxf(loop.flight_seconds - flight_loop.time_flying, 0.0)


func _game_loop() -> GameLoopManager:
	## This function finds the game loop (it lives in the lobby scene, so it is found by group)
	return get_tree().get_first_node_in_group(GameLoopManager.GROUP) as GameLoopManager


func _cutscene_playing() -> bool:
	## This function says if a cinematic has the screen right now
	var director: Node = get_parent().get_node_or_null("CutsceneRuntime/CutsceneDirector")
	return director != null and director.playing
