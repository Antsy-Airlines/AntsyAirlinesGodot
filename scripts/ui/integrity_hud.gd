extends CanvasLayer
## Integrity bar: "Plane Integrity 100%" over a bar that goes green -> yellow -> red, under the rating bar.
## Sits under the integrity and listens to it. Shows from takeoff on, flashes red when the plane takes damage,
## and says so when the plane crashes.

# Declaring Default/Const variables
const GOOD_COLOR := Color(0.35, 0.85, 0.4) # full integrity
const OK_COLOR := Color(0.98, 0.8, 0.25) # half
const BAD_COLOR := Color(0.95, 0.3, 0.25) # near 0
const FLASH_COLOR := Color(1.0, 0.4, 0.35) # the panel's tint right after damage
const FLASH_TIME := 0.8 # seconds for the flash to fade

# Getting References for everyone in the scene
@onready var _integrity: Node = get_parent() # the integrity
@onready var _panel: Control = %IntegrityPanel # the whole bar, hidden while parked
@onready var _label: Label = %IntegrityLabel # "Plane Integrity 100%"
@onready var _bar: ProgressBar = %IntegrityBar # fills up to the integrity

# Declaring tracking variables
var _fill: StyleBoxFlat # the bar's fill, recoloured with the integrity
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

	_integrity.integrity_changed.connect(_show_integrity)
	_integrity.crashed.connect(_on_crashed)
	_show_integrity(_integrity.integrity, 0.0)

	# showing the bar only once the plane is taking off or flying
	var takeoff = _integrity.takeoff
	if takeoff != null:
		takeoff.phase_changed.connect(_on_phase_changed)
		_on_phase_changed(takeoff.phase)


static func bar_color(value: float) -> Color:
	## This function gives the bar colour for an integrity: green at 100, yellow at 50, red at 0
	# value: the integrity
	var amount = clampf(value / 100.0, 0.0, 1.0)
	if amount > 0.5:
		return OK_COLOR.lerp(GOOD_COLOR, (amount - 0.5) * 2.0)
	return BAD_COLOR.lerp(OK_COLOR, amount * 2.0)


func _show_integrity(value: float, dif: float) -> void:
	## This function updates the text, the bar and its colour, and flashes on damage
	# value: the integrity
	# dif: how much it just moved
	_label.text = "Plane Integrity %d%%" % int(value)
	_bar.value = value
	_fill.bg_color = bar_color(value)

	# Guard case for no damage
	if dif >= 0.0:
		return

	# flashing red, then fading back
	if _flash != null:
		_flash.kill()
	_panel.modulate = FLASH_COLOR
	_flash = create_tween()
	_flash.tween_property(_panel, "modulate", Color(1, 1, 1), FLASH_TIME)


func _on_crashed() -> void:
	## This function says the plane is down
	_label.text = "The plane crashed!"


func _on_phase_changed(phase: int) -> void:
	## This function shows the bar from the takeoff on
	# phase: the takeoff's phase
	_panel.visible = phase != _integrity.takeoff.Phase.PARKED
