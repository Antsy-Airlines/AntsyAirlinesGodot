class_name GalleyCounter
extends Interactable
## One galley counter at the front of the cabin, against the cockpit wall: E takes food or water from it, or puts it
## back (the front door right beside it also uses E: the one the player looks at wins, see Interactor).
## The food service (this node's parent) decides who holds what; the counter only shows itself and passes E on.
## The counter's front is at its origin, facing +z; the cabinet goes back from there to the wall.

# Declaring Default/Const variables
const COUNTER_RANGE := 1.6 # metres a player can reach the counter from
const FOOD_COLOR := Color(0.86, 0.55, 0.24) # meal box
const WATER_COLOR := Color(0.35, 0.65, 1.0, 0.75) # see-through bottle
const FOOD_SIZE := Vector3(0.3, 0.1, 0.22) # meal box width, height, depth (metres)
const BOTTLE_RADIUS := 0.045 # water bottle
const BOTTLE_HEIGHT := 0.24
const SHOWN_COUNT := 3 # items lined up on top, so you can tell the two counters apart
const SHOWN_GAP := 0.34 # metres between the items on top

@export var item: String = "food" # what this counter gives: "food" or "water"

# Getting References for everyone in the scene
@onready var _service: Node = get_parent() # the food service
@onready var _sign: WorldLabel = $Sign # "FOOD" or "WATER" on the wall above
@onready var _display: Node3D = $Display # where the items on top sit


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	interact_range = COUNTER_RANGE
	_sign.text = item.to_upper()

	# lining up a few items on top
	for i in SHOWN_COUNT:
		var shown = make_item(item)
		shown.position.x = (i - (SHOWN_COUNT - 1) / 2.0) * SHOWN_GAP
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
	## This function takes the item or puts it back (server only, see Interactable)
	# id: the player who pressed E
	_service.use_counter(id, item)


static func make_item(kind: String) -> PropVisual:
	## This function builds a meal box or a water bottle, with its bottom at the origin
	## (assets/props/food.glb or water.glb once they exist, the primitive placeholder until then)
	# kind: "food" or "water"
	var shown = MeshInstance3D.new()
	var mat = StandardMaterial3D.new()

	# water: a see-through blue bottle
	if kind == "water":
		var bottle = CylinderMesh.new()
		bottle.top_radius = BOTTLE_RADIUS
		bottle.bottom_radius = BOTTLE_RADIUS
		bottle.height = BOTTLE_HEIGHT
		shown.mesh = bottle
		shown.position.y = BOTTLE_HEIGHT / 2.0 # meshes are centred, so lifting it onto the origin
		mat.albedo_color = WATER_COLOR
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# food: an orange meal box
	else:
		var box = BoxMesh.new()
		box.size = FOOD_SIZE
		shown.mesh = box
		shown.position.y = FOOD_SIZE.y / 2.0
		mat.albedo_color = FOOD_COLOR

	shown.material_override = mat
	return PropVisual.wrap(kind, shown)
