extends CanvasLayer
## Passenger Rating bar: "Passenger Rating 4.5 / 5" over a bar that goes green -> yellow -> red.
## Sits under the passenger rating and listens to it. Shows from takeoff on, and flashes red when the rating drops.

# Declaring Default/Const variables
const GOOD_COLOR := Color(0.35, 0.85, 0.4) # full rating
const OK_COLOR := Color(0.98, 0.8, 0.25) # half
const BAD_COLOR := Color(0.95, 0.3, 0.25) # near 0
const FLASH_COLOR := Color(1.0, 0.4, 0.35) # the panel's tint right after a drop
const FLASH_TIME := 0.8 # seconds for the flash to fade

# Getting References for everyone in the scene
@onready var _rating: Node = get_parent() # the passenger rating
@onready var _panel: Control = %RatingPanel # the whole bar, hidden while parked
@onready var _label: Label = %RatingLabel # "Passenger Rating 4.5 / 5"
@onready var _bar: ProgressBar = %RatingBar # fills up to the rating

# Declaring tracking variables
var _fill: StyleBoxFlat # the bar's fill, recoloured with the rating
var _flash: Tween # the red flash, if one is playing


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# the server has no screen, so it doesn't need the bar
	if HighLevelNetworkHandler.is_server_launch():
		queue_free()
		return

	# our own fill, so the colour can change
	_fill = StyleBoxFlat.new()
	_fill.set_corner_radius_all(4)
	_bar.add_theme_stylebox_override("fill", _fill)

	_rating.rating_changed.connect(_show_rating)
	_show_rating(_rating.rating, 0.0)

	# showing the bar only once the plane is taking off or flying
	var takeoff = _rating.takeoff
	if takeoff != null:
		takeoff.phase_changed.connect(_on_phase_changed)
		_on_phase_changed(takeoff.phase)


static func bar_color(value: float) -> Color:
	## This function gives the bar colour for a rating: green at 5, yellow at 2.5, red at 0
	# value: the rating
	var amount = clampf(value / 5.0, 0.0, 1.0)
	if amount > 0.5:
		return OK_COLOR.lerp(GOOD_COLOR, (amount - 0.5) * 2.0)
	return BAD_COLOR.lerp(OK_COLOR, amount * 2.0)


func _show_rating(value: float, dif: float) -> void:
	## This function updates the text, the bar and its colour, and flashes on a drop
	# value: the rating
	# dif: how much it just moved
	_label.text = "Passenger Rating %.1f / 5" % value
	_bar.value = value
	_fill.bg_color = bar_color(value)

	# Guard case for no drop
	if dif >= 0.0:
		return

	# flashing red, then fading back
	if _flash != null:
		_flash.kill()
	_panel.modulate = FLASH_COLOR
	_flash = create_tween()
	_flash.tween_property(_panel, "modulate", Color(1, 1, 1), FLASH_TIME)


func _on_phase_changed(phase: int) -> void:
	## This function shows the bar from the takeoff on
	# phase: the takeoff's phase
	_panel.visible = phase != _rating.takeoff.Phase.PARKED
