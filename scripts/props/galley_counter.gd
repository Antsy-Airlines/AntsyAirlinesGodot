class_name GalleyCounter
extends Interactable
## One galley counter at the front of the cabin, against the cockpit wall: one for snacks, one for drinks. E with
## empty hands opens the picker (ItemPicker) to choose a variety; E with one of this counter's items puts it back
## (the front door right beside it also uses E: the one the player looks at wins, see Interactor).
## Every variety of its kind on the menu (ServiceMenu) stands on top, so players see what there is.
## The food service (this node's parent) decides who holds what; the counter only shows itself and passes E on.
## The counter's front is at its origin, facing +z; the cabinet goes back from there to the wall.

# Declaring Default/Const variables
const COUNTER_RANGE := 1.6 # metres a player can reach the counter from
const FOOD_SIZE := Vector3(0.26, 0.44, 0.18) # a chip bag standing up: width, height, depth (metres)
const BOTTLE_RADIUS := 0.09 # a drink, as a bottle (metres)
const BOTTLE_HEIGHT := 0.48
const DISPLAY_WIDTH := 0.95 # metres along the worktop the items on top spread over
const DISPLAY_DEPTH := 0.44 # metres from front to back the rows of items spread over (the worktop is 0.6 deep)

@export_enum("food", "water") var item: String = "food" # the kind this counter gives

# Getting References for everyone in the scene
@onready var _service: Node = get_parent() # the food service
@onready var _sign: WorldLabel = $Sign # "SNACKS" or "DRINKS" on the wall above
@onready var _display: Node3D = $Display # where the items on top sit


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	interact_range = COUNTER_RANGE
	_sign.text = (ServiceMenu.main().kind_name(item) + "s").to_upper()

	# every variety on top, in as many rows as it takes to fit the worktop's width (the first row at the front)
	var varieties = ServiceMenu.main().of_kind(item)
	var width = BOTTLE_RADIUS * 2.0 if item == "water" else FOOD_SIZE.x # metres one item takes across
	var per_row = clampi(floori(DISPLAY_WIDTH / width), 1, maxi(varieties.size(), 1)) # items side by side
	var rows = ceili(float(varieties.size()) / per_row) # rows from front to back
	var step_x = DISPLAY_WIDTH / per_row # metres between items in a row
	var step_z = DISPLAY_DEPTH / rows # metres between rows
	for i in varieties.size():
		var row = i / per_row # this item's row (0 = front)
		var in_row = mini(per_row, varieties.size() - row * per_row) # items in this row
		var shown = make_item(varieties[i].id)
		shown.position.x = (i % per_row - (in_row - 1) / 2.0) * step_x
		shown.position.z = ((rows - 1) / 2.0 - row) * step_z
		_display.add_child(shown)


func get_marker_position(_player: Node3D) -> Vector3:
	## This function floats the marker over the counter top, not over its sign high on the wall (see Interactable)
	# _player: the player asking
	return marker_over(self, false)


func get_prompt(player: Node3D) -> String:
	## This function says what pressing E would do here: take the item or put it back (see Interactable)
	# player: the player asking
	return _service.counter_prompt(player, item)


func interact(id: int) -> void:
	## This function opens the picker or puts the item back (server only, see Interactable)
	# id: the player who pressed E
	_service.use_counter(id, item)


static func make_item(id: String) -> PropVisual:
	## This function builds one snack or drink, with its bottom at the origin: its model (assets/props/<id>.glb)
	## fitted to the kind's size, or a placeholder in the variety's colour until the model exists
	# id: the variety, like "milk" (an id not on the menu gets a plain placeholder)
	var variety = ServiceMenu.main().find(id)
	var kind = variety.kind if variety != null else ""
	var shown = MeshInstance3D.new()
	var mat = StandardMaterial3D.new()
	mat.albedo_color = variety.color if variety != null else Color.WHITE

	# drinks: a bottle
	if kind == "water":
		var bottle = CylinderMesh.new()
		bottle.top_radius = BOTTLE_RADIUS
		bottle.bottom_radius = BOTTLE_RADIUS
		bottle.height = BOTTLE_HEIGHT
		shown.mesh = bottle
		shown.position.y = BOTTLE_HEIGHT / 2.0 # meshes are centred, so lifting it onto the origin
	# snacks (and anything unknown): a bag standing up
	else:
		var box = BoxMesh.new()
		box.size = FOOD_SIZE
		shown.mesh = box
		shown.position.y = FOOD_SIZE.y / 2.0

	shown.material_override = mat
	return PropVisual.wrap(id, shown)
