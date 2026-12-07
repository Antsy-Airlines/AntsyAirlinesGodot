extends CanvasLayer
## Cargo overlay: how many crates are in the plane and what they are worth, and how long is left to load them.
## Sits under the cargo manager and listens to it. The countdown hides once the plane leaves.
## (The "Press E" hint is the shared InteractionPrompt on our own player.)

# Declaring Default/Const variables
const HURRY_TIME := 30.0 # seconds left when the countdown turns red
const CLOCK_LOOK := &"" # the countdown normally: a plain label
const HURRY_LOOK := &"DangerLabel" # the countdown near the end: red

@export var loading_timer: LoadingTimer # the countdown to show (optional)

# Getting References for everyone in the scene
@onready var _cargo: Node = get_parent() # the cargo manager
@onready var _counter: Label = %Counter # "Cargo 2/6 loaded"
@onready var _value: Label = %Value # "Value $450"
@onready var _clock: Label = %Clock # "Takeoff in 3:42"


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# the server has no screen, so it doesn't need the overlay
	if HighLevelNetworkHandler.is_server_launch():
		set_process(false) # _process would still run once before the free, with nothing built
		queue_free()
		return

	_cargo.cargo_changed.connect(_show_count)
	_clock.visible = loading_timer != null


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(_delta: float) -> void:
	# Guard case for no countdown
	if loading_timer == null:
		return

	# once the plane leaves, the crate count means nothing anymore: just what the cargo is worth
	_counter.visible = loading_timer.running()
	_clock.visible = loading_timer.running()
	_clock.text = "Takeoff in " + LoadingTimer.clock(loading_timer.time_left)
	_clock.theme_type_variation = HURRY_LOOK if loading_timer.time_left <= HURRY_TIME else CLOCK_LOOK


func _show_count(loaded: int, total: int) -> void:
	## This function updates the loaded counter and the value of what is loaded
	# loaded: crates in the hold
	# total: crates in the level
	_counter.text = "Cargo %d/%d loaded" % [loaded, total]
	_value.text = "Value $%d" % _cargo.loaded_value()
