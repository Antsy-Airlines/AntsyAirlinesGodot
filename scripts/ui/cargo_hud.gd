extends CanvasLayer
## Cargo overlay: how many crates are in the plane and what they are worth, and how long is left to load them.
## Sits under the cargo manager and listens to it. The countdown hides once the plane leaves.
## (The "Press E" hint is the shared InteractionPrompt on our own player.)

# Declaring Default/Const variables
const LoadingTimer := preload("res://scripts/gameplay/loading_timer.gd") # for the clock text
const HURRY_TIME := 30.0 # seconds left when the countdown turns red
const CLOCK_COLOR := Color(0.92, 0.94, 0.98) # the countdown normally
const HURRY_COLOR := Color(1.0, 0.35, 0.3) # the countdown near the end

@export var loading_timer: Node # the countdown to show (optional)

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
	_clock.add_theme_color_override("font_color", HURRY_COLOR if loading_timer.time_left <= HURRY_TIME else CLOCK_COLOR)


func _show_count(loaded: int, total: int) -> void:
	## This function updates the loaded counter and the value of what is loaded
	# loaded: crates in the hold
	# total: crates in the level
	_counter.text = "Cargo %d/%d loaded" % [loaded, total]
	_value.text = "Value $%d" % _cargo.loaded_value()
