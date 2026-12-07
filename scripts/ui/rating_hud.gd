extends CanvasLayer
## Passenger Rating bar: "Passenger Rating 4.5 / 5" over a bar that goes green -> yellow -> red.
## Sits under the passenger rating and listens to it. Shows from takeoff on, and flashes red when the rating drops.

# Declaring Default/Const variables
const FLASH_COLOR := UiPalette.BAD # the panel's tint right after a drop
const FLASH_TIME := 0.8 # seconds for the flash to fade

# Getting References for everyone in the scene
@onready var _rating: Node = get_parent() # the passenger rating
@onready var _panel: Control = %RatingPanel # the whole bar, hidden while parked
@onready var _label: Label = %RatingLabel # "Passenger Rating 4.5 / 5"
@onready var _bar: PixelMeter = %RatingBar # fills up to the rating

# Declaring tracking variables
var _flash: Tween # the red flash, if one is playing


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# the server has no screen, so it doesn't need the bar
	if HighLevelNetworkHandler.is_server_launch():
		queue_free()
		return

	_rating.rating_changed.connect(_show_rating)
	_show_rating(_rating.rating, 0.0)

	# showing the bar only once the plane is taking off or flying
	var takeoff = _rating.takeoff
	if takeoff != null:
		takeoff.phase_changed.connect(_on_phase_changed)
		_on_phase_changed(takeoff.phase)


func _show_rating(value: float, dif: float) -> void:
	## This function updates the text, the bar (it colours itself), and flashes on a drop
	# value: the rating
	# dif: how much it just moved
	_label.text = "Passenger Rating %.1f / 5" % value
	_bar.value = value

	# Guard case for no drop
	if dif >= 0.0:
		return

	# flashing red, then fading back
	if _flash != null:
		_flash.kill()
	_panel.modulate = FLASH_COLOR
	_flash = create_tween()
	_flash.tween_property(_panel, "modulate", Color.WHITE, FLASH_TIME)


func _on_phase_changed(phase: int) -> void:
	## This function shows the bar from the takeoff on
	# phase: the takeoff's phase
	_panel.visible = phase != Takeoff.Phase.PARKED
