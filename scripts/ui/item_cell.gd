class_name ItemCell
extends Button
## One cell of the item picker (ItemPicker): a small live view of a PickerEntry's 3D model over its name and an
## optional detail line (a price, ...), like a Roblox ViewportFrame. A disabled entry shows greyed out.
## The model stands on a turntable in the cell's own little world (a SubViewport with own_world_3d), and the camera
## frames it from its size, so any model fits.
## To stay cheap the cell draws its picture once and then keeps it; only the cell under the mouse or keyboard focus
## draws every frame, while its model turns.

# Declaring Default/Const variables
const SPIN_SPEED := 1.2 # radians per second the model turns while the cell is pointed at
const VIEW_DIRECTION := Vector3(0.0, 0.35, 1.0) # where the camera looks from, seen from the model (in front, a bit above)
const FRAME_MARGIN := 1.1 # how much room around the model, as a multiple of its size
const REST_ANGLE := -0.5 # radians the model is turned by when not spinning, so it shows a bit of its side
const DISABLED_TINT := Color(0.45, 0.45, 0.45) # how dark a disabled entry's picture shows
const LINE_GAP := 8 # px between the lines under the picture (the Box's separation in the scene)

# Getting References for everyone in the scene
@onready var _picture: SubViewportContainer = %Picture # shows the little world's picture
@onready var _viewport: SubViewport = %Viewport # the cell's own little world
@onready var _turntable: Node3D = %Turntable # turns the model; its origin is the model's centre
@onready var _camera: Camera3D = %Camera # looks at the turntable
@onready var _name_label: Label = %Name # the entry's name under the picture
@onready var _detail_label: Label = %Detail # the optional second line (a price, ...)

# Declaring tracking variables
var item_id: String = "" # the id of the entry this cell shows, like "milk"
var _live: bool = false # true while pointed at: drawing every frame and turning


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	set_process(false)
	focus_entered.connect(_set_live.bind(true))
	focus_exited.connect(_refresh_live)
	mouse_entered.connect(_set_live.bind(true))
	mouse_exited.connect(_refresh_live)


# Called every frame while the cell is pointed at. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	_turntable.rotate_y(SPIN_SPEED * delta)


func setup(entry: PickerEntry) -> void:
	## This function shows an entry in the cell and frames its model (call it once the cell is in the tree)
	# entry: what to show
	item_id = entry.id
	_name_label.text = entry.label
	_detail_label.text = entry.detail
	_detail_label.visible = entry.detail != ""
	disabled = not entry.enabled
	if disabled:
		_picture.modulate = DISABLED_TINT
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


func _refresh_live() -> void:
	## This function stays live while either the mouse or the keyboard focus is still on the cell
	_set_live(has_focus() or is_hovered())


func _redraw_once() -> void:
	## This function draws the picture once more and then keeps it
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
