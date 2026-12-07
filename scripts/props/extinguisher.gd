class_name Extinguisher
extends Interactable
## The fire extinguisher: a red bottle on the floor at the front right of the cabin. Q takes it (hands must be
## empty), and Q at the same spot puts it back. Only one player can hold it; the cabin fire is put out with it.
## The server decides who holds it; every computer shows it on its spot or in that player's hands.

# Declaring Default/Const variables
const REACH := 1.6 # metres a player can reach the extinguisher's spot from
const HAND_OFF := Vector3(0.18, 0.75, 0.4) # where the held bottle's bottom sits from the player's feet (right hand)
const BOTTLE_RADIUS := 0.08
const BOTTLE_HEIGHT := 0.42
const BOTTLE_COLOR := Color(0.85, 0.1, 0.08)
const ITEM := "extinguisher" # what the player holds, for other systems that check held_item

@export var cargo: Node3D # the cargo manager: a player carrying a crate can't take it

# Declaring tracking variables
var holder_id: int = 0 # who holds it (0 = on its spot), on every computer
var _bottle: Node3D # the bottle, placed every frame (top level, so it can follow a player)
var _sign: Label3D # "EXTINGUISHER" over its spot, hidden while someone holds it


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	interact_range = REACH
	use_action = &"pick_up" # Q, like the toolkit
	_bottle = make_bottle()
	_bottle.top_level = true
	add_child(_bottle)

	_sign = Label3D.new()
	_sign.text = "EXTINGUISHER"
	_sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_sign.modulate = BOTTLE_COLOR.lightened(0.35)
	_sign.outline_size = 8
	_sign.font_size = 28
	_sign.pixel_size = 0.004
	_sign.position = Vector3(0, 0.7, 0)
	add_child(_sign)

	# the server lets go of a player who leaves; everyone else asks who holds it
	if multiplayer.is_server():
		HighLevelNetworkHandler.player_left.connect(_on_player_left)
	else:
		_request_state.rpc_id(1)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(_delta: float) -> void:
	var player = _player(holder_id) if holder_id != 0 else null
	_sign.visible = player == null
	if player == null:
		_bottle.global_transform = global_transform
	else:
		_bottle.global_transform = Transform3D(player.global_basis, player.global_transform * HAND_OFF)
		player.set("held_item", ITEM) # a late joiner's players may arrive after the extinguisher


func get_prompt(player: Node3D) -> String:
	## This function says what pressing Q would do here: take the extinguisher or put it back (see Interactable)
	var id = player.name.to_int()
	if holder_id == id:
		return "Press Q to put the extinguisher back"
	# Guard case for someone else holding it, a seated player, or hands full
	if holder_id != 0 or player.get("seat") != null or player.get("held_item"):
		return ""
	if cargo != null and cargo.holds_crate(id):
		return ""
	return "Press Q to take the extinguisher"


func interact(id: int) -> void:
	## This function takes the extinguisher or puts it back (server only; the Interactor checked the prompt)
	_set_holder.rpc(0 if holder_id == id else id)


func holds(id: int) -> bool:
	## This function says if a player holds the extinguisher
	return id != 0 and holder_id == id


func nozzle(id: int) -> Vector3:
	## This function gives where the spray comes out for the player holding it (the bottle's top)
	var player = _player(id)
	if player == null:
		return global_position
	return player.global_transform * (HAND_OFF + Vector3(0, BOTTLE_HEIGHT, 0.05))


@rpc("authority", "call_local", "reliable")
func _set_holder(id: int) -> void:
	## This function runs on everyone when the extinguisher is taken or put back
	# id: who holds it now (0 = back on its spot)
	var old = _player(holder_id) if holder_id != 0 else null
	if old != null:
		old.set("held_item", "")
	holder_id = id


func _on_player_left(id: int) -> void:
	## This function puts the extinguisher back if its holder left (server only)
	if holder_id == id:
		_set_holder.rpc(0)


@rpc("any_peer", "call_remote", "reliable")
func _request_state() -> void:
	## This function runs on the server when a computer loads the airport and asks who holds the extinguisher
	_set_holder.rpc_id(multiplayer.get_remote_sender_id(), holder_id)


static func make_bottle() -> Node3D:
	## This function builds the red bottle with its black nozzle, with its bottom at the origin
	var root = Node3D.new()
	var body = MeshInstance3D.new()
	var tube = CylinderMesh.new()
	tube.top_radius = BOTTLE_RADIUS
	tube.bottom_radius = BOTTLE_RADIUS
	tube.height = BOTTLE_HEIGHT
	body.mesh = tube
	body.position.y = BOTTLE_HEIGHT / 2.0
	var red = StandardMaterial3D.new()
	red.albedo_color = BOTTLE_COLOR
	red.roughness = 0.35
	body.material_override = red
	root.add_child(body)

	var head = MeshInstance3D.new()
	var cap = BoxMesh.new()
	cap.size = Vector3(0.05, 0.06, 0.14)
	head.mesh = cap
	head.position = Vector3(0, BOTTLE_HEIGHT + 0.03, 0.03)
	var black = StandardMaterial3D.new()
	black.albedo_color = Color(0.06, 0.06, 0.07)
	head.material_override = black
	root.add_child(head)
	return root


func _player(id: int) -> Node3D:
	## This function finds a player by peer id (players are named by their id)
	var scene = get_tree().current_scene
	if scene == null:
		return null
	return scene.get_node_or_null(str(id))
