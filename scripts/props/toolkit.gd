class_name Toolkit
extends Interactable
## The toolkit: a red case on the floor at the front of the cabin. Q takes it (hands must be empty, no crate,
## no food or water), and Q at the same spot puts it back. Only one player can hold it; the electrical box
## needs it to be repaired.
## The server decides who holds it; every computer shows it on its spot or in that player's hands.

# Declaring Default/Const variables
const KIT_RANGE := 1.6 # metres a player can reach the toolkit's spot from
const HAND_OFF := Vector3(0, 1.0, 0.45) # where the held case's bottom sits from the player's feet (up, in front)
const CASE_SIZE := Vector3(0.42, 0.16, 0.26) # case width, height, depth (metres)
const CASE_COLOR := Color(0.8, 0.15, 0.12) # red case
const ITEM := "toolkit" # what the player holds, for other systems that check held_item

@export var cargo: CargoManager # the cargo manager: a player carrying a crate can't take it

# Declaring tracking variables
var holder_id: int = 0 # who holds it (0 = on its spot), on every computer
var _case: Node3D # the case mesh, placed every frame (top level, so it can follow a player)
var _sign: Label3D # "TOOLKIT" over its spot, hidden while someone holds it


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	interact_range = KIT_RANGE
	use_action = &"pick_up" # Q, like the galley
	_case = make_case()
	_case.top_level = true
	add_child(_case)

	# a sign over its spot, so players can find it when the electrical box fails
	_sign = Label3D.new()
	_sign.text = "TOOLKIT"
	_sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_sign.modulate = CASE_COLOR.lightened(0.3)
	_sign.outline_size = 8
	_sign.font_size = 28
	_sign.pixel_size = 0.004
	_sign.position = Vector3(0, 0.55, 0)
	add_child(_sign)

	# the server lets go of a player who leaves; everyone else asks who holds it
	if multiplayer.is_server():
		HighLevelNetworkHandler.player_left.connect(_on_player_left)
	else:
		_request_state.rpc_id(1)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(_delta: float) -> void:
	# on its spot, or in front of whoever holds it
	var player = _player(holder_id) if holder_id != 0 else null
	_sign.visible = player == null
	if player == null:
		_case.global_transform = global_transform
	else:
		_case.global_transform = Transform3D(player.global_basis, player.global_transform * HAND_OFF)
		player.set("held_item", ITEM) # a late joiner's players may arrive after the toolkit


func get_prompt(player: Node3D) -> String:
	## This function says what pressing Q would do here: take the toolkit or put it back (see Interactable)
	# player: the player asking
	var id = player.name.to_int()

	# holding it: putting it back
	if holder_id == id:
		return "Press Q to put the toolkit back"

	# Guard case for someone else holding it, a seated player, or hands full
	if holder_id != 0 or player.get("seat") != null or player.get("held_item"):
		return ""
	if cargo != null and cargo.holds_crate(id):
		return ""
	return "Press Q to take the toolkit"


func interact(id: int) -> void:
	## This function takes the toolkit or puts it back (server only; the Interactor checked the prompt)
	# id: the player who pressed Q
	_set_holder.rpc(0 if holder_id == id else id)


func holds(id: int) -> bool:
	## This function says if a player holds the toolkit
	# id: the player
	return id != 0 and holder_id == id


@rpc("authority", "call_local", "reliable")
func _set_holder(id: int) -> void:
	## This function runs on everyone when the toolkit is taken or put back
	# id: who holds it now (0 = back on its spot)
	# emptying the old holder's hands
	var old = _player(holder_id) if holder_id != 0 else null
	if old != null:
		old.set("held_item", "")
	holder_id = id


func _on_player_left(id: int) -> void:
	## This function puts the toolkit back if its holder left (server only)
	# id: the player who left
	if holder_id == id:
		_set_holder.rpc(0)


@rpc("any_peer", "call_remote", "reliable")
func _request_state() -> void:
	## This function runs on the server when a computer loads the airport and asks who holds the toolkit
	_set_holder.rpc_id(multiplayer.get_remote_sender_id(), holder_id)


static func make_case() -> Node3D:
	## This function builds the red tool case, with its bottom at the origin
	var root = Node3D.new()
	var shown = MeshInstance3D.new()
	var box = BoxMesh.new()
	box.size = CASE_SIZE
	shown.mesh = box
	shown.position.y = CASE_SIZE.y / 2.0 # meshes are centred, so lifting it onto the origin
	var mat = StandardMaterial3D.new()
	mat.albedo_color = CASE_COLOR
	shown.material_override = mat
	root.add_child(shown)
	return root


func _player(id: int) -> Node3D:
	## This function finds a player by peer id (players are named by their id)
	# id: the peer
	# Guard case for no current scene (the map loaded by a tool or test, not by the game)
	var scene = get_tree().current_scene
	if scene == null:
		return null
	return scene.get_node_or_null(str(id))
