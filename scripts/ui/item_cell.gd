class_name ItemCell
extends Button
## One cell of the item picker (ItemPicker): a small live view of a PickerEntry's 3D model over its name and an
## optional detail line (a price, ...), like a Roblox ViewportFrame. A disabled entry shows greyed out.
## It is used with the mouse only (no keyboard focus): its border turns white under the mouse (theme variation
## PickerCell), green for a good entry or a choice that went through (mark_good), and flashes red for one that was
## refused (flash_bad).
## The model stands on a turntable in the cell's own little world (a SubViewport with own_world_3d), and the camera
## frames it from its size, so any model fits.
## To stay cheap the cell draws its picture once and then keeps it; only the cell under the mouse draws every frame,
## while its model turns.

# Declaring Default/Const variables
const SPIN_SPEED := 1.2 # radians per second the model turns while the cell is pointed at
const VIEW_DIRECTION := Vector3(0.0, 0.35, 1.0) # where the camera looks from, seen from the model (in front, a bit above)
const FRAME_MARGIN := 1.1 # how much room around the model, as a multiple of its size
const REST_ANGLE := -0.5 # radians the model is turned by when not spinning, so it shows a bit of its side
const DISABLED_TINT := Color(0.45, 0.45, 0.45) # how dark a disabled entry's picture shows
const LINE_GAP := 8 # px between the lines under the picture (the Box's separation in the scene)
const FLASH_TIME := 0.5 # seconds a refused cell's border stays red
const LOOK := &"PickerCell" # theme variation: quiet border, white under the mouse
const LOOK_GOOD := &"PickerCellGood" # theme variation: green border (a good entry, or a choice that went through)
const LOOK_BAD := &"PickerCellBad" # theme variation: red border (a refused choice, for a moment)

# Getting References for everyone in the scene
@onready var _picture: SubViewportContainer = %Picture # shows the little world's picture
@onready var _viewport: SubViewport = %Viewport # the cell's own little world
@onready var _turntable: Node3D = %Turntable # turns the model; its origin is the model's centre
@onready var _camera: Camera3D = %Camera # looks at the turntable
@onready var _name_label: Label = %Name # the entry's name under the picture
@onready var _detail_label: Label = %Detail # the optional second line (a price, ...)

# Declaring tracking variables
var item_id: String = "" # the id of the entry this cell shows, like "milk"
var description: String = "" # the entry's longer text, for the picker to show while pointed at ("" = none)
var _live: bool = false # true while pointed at: drawing every frame and turning
var _look: StringName = LOOK # the border it goes back to after a red flash
var _flash: Tween # the red flash going on (null if none)


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	set_process(false)
	focus_mode = Control.FOCUS_NONE # mouse only: no keyboard focus, so arrows, Enter and E do nothing
	theme_type_variation = _look
	mouse_entered.connect(_set_live.bind(true))
	mouse_exited.connect(_set_live.bind(false))


# Called every frame while the cell is pointed at. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	_turntable.rotate_y(SPIN_SPEED * delta)


func setup(entry: PickerEntry) -> void:
	## This function shows an entry in the cell and frames its model (call it once the cell is in the tree)
	# entry: what to show
	show_entry(entry)
	# a Button doesn't grow with its children: the scene's size fits the picture and the name, so only a detail line
	# adds height (measured on that one-line label; the name wraps, and a wrapping label's minimum height is no use)
	if _detail_label.visible:
		custom_minimum_size.y += _detail_label.get_combined_minimum_size().y + LINE_GAP
	var visual: Node3D = entry.make_visual.call() # the cell owns it from here
	_turntable.add_child(visual) # in the tree now, so a PropVisual has swapped in and fitted its model

	# the model's centre onto the turntable's axis, then the camera far enough back to see all of it
	var box: AABB = visual.shown_bounds() if visual is PropVisual else PropVisual.bounds_of(visual)
	visual.position = -box.get_center()
	var radius = maxf(box.size.length() / 2.0, 0.01) * FRAME_MARGIN # metres from the centre to the farthest corner
	var distance = radius / sin(deg_to_rad(_camera.fov) / 2.0) # metres back so that sphere fills the view
	_camera.position = VIEW_DIRECTION.normalized() * distance
	_camera.look_at(Vector3.ZERO)
	_camera.near = maxf(distance - radius * 2.0, 0.01)
	_camera.far = distance + radius * 2.0
	_turntable.rotation.y = REST_ANGLE
	_redraw_once()


func show_entry(entry: PickerEntry) -> void:
	## This function shows an entry's words and state, keeping the model (setup, or an update to the same entry)
	# entry: what to show
	item_id = entry.id
	description = entry.description
	_name_label.text = entry.label
	_detail_label.text = entry.detail
	_detail_label.visible = entry.detail != ""
	disabled = not entry.enabled
	_picture.modulate = DISABLED_TINT if disabled else Color.WHITE
	_set_look(LOOK_GOOD if entry.good else LOOK)


func mark_good() -> void:
	## This function turns the border green for good (the choice went through)
	_set_look(LOOK_GOOD)


func flash_bad() -> void:
	## This function flashes the border red for a moment (the choice was refused), then puts it back
	if _flash != null:
		_flash.kill()
	theme_type_variation = LOOK_BAD
	_flash = create_tween()
	_flash.tween_callback(func() -> void: theme_type_variation = _look).set_delay(FLASH_TIME)


func _set_look(look: StringName) -> void:
	## This function sets the border the cell keeps (a red flash going on ends early)
	# look: LOOK or LOOK_GOOD
	_look = look
	if _flash != null:
		_flash.kill()
		_flash = null
	theme_type_variation = look


func _set_live(live: bool) -> void:
	## This function starts or stops turning and drawing every frame
	# live: true while the cell is pointed at
	# Guard case for no change
	if live == _live:
		return
	_live = live
	set_process(live)
	if live:
		_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	else:
		_redraw_once()


func _redraw_once() -> void:
	## This function draws the picture once more and then keeps it
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
