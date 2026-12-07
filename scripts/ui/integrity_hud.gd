extends CanvasLayer
## Integrity bar: "Plane Integrity 100%" over a bar that goes green -> yellow -> red, under the rating bar.
## Sits under the integrity and listens to it. Shows from takeoff on, flashes red when the plane takes damage,
## and says so when the plane crashes.

# Declaring Default/Const variables
const FLASH_COLOR := UiPalette.BAD # the panel's tint right after damage
const FLASH_TIME := 0.8 # seconds for the flash to fade

# Getting References for everyone in the scene
@onready var _integrity: Node = get_parent() # the integrity
@onready var _panel: Control = %IntegrityPanel # the whole bar, hidden while parked
@onready var _label: Label = %IntegrityLabel # "Plane Integrity 100%"
@onready var _bar: PixelMeter = %IntegrityBar # fills up to the integrity

# Declaring tracking variables
var _flash: Tween # the red flash, if one is playing


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# the server has no screen, so it doesn't need the bar
	if HighLevelNetworkHandler.is_server_launch():
		queue_free()
		return

	_integrity.integrity_changed.connect(_show_integrity)
	_integrity.crashed.connect(_on_crashed)
	_show_integrity(_integrity.integrity, 0.0)

	# showing the bar only once the plane is taking off or flying
	var takeoff = _integrity.takeoff
	if takeoff != null:
		takeoff.phase_changed.connect(_on_phase_changed)
		_on_phase_changed(takeoff.phase)


func _show_integrity(value: float, dif: float) -> void:
	## This function updates the text, the bar (it colours itself), and flashes on damage
	# value: the integrity
	# dif: how much it just moved
	_label.text = "Plane Integrity %d%%" % int(value)
	_bar.value = value

	# Guard case for no damage
	if dif >= 0.0:
		return

	# flashing red, then fading back
	if _flash != null:
		_flash.kill()
	_panel.modulate = FLASH_COLOR
	_flash = create_tween()
	_flash.tween_property(_panel, "modulate", Color.WHITE, FLASH_TIME)


func _on_crashed() -> void:
	## This function says the plane is down
	_label.text = "The plane crashed!"


func _on_phase_changed(phase: int) -> void:
	## This function shows the bar from the takeoff on
	# phase: the takeoff's phase
	_panel.visible = phase != Takeoff.Phase.PARKED
