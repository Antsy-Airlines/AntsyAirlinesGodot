class_name Toolkit
extends Interactable
## The toolkit: a red case on the floor at the front of the cabin. E takes it (hands must be empty, no crate,
## no food or water), and E at the same spot puts it back. Only one player can hold it; the electrical box
## needs it to be repaired.
## The server decides who holds it; every computer shows it on its spot or in that player's hands.
## Holding it fills the player's Carry, so nothing else can be picked up meanwhile.

# Declaring Default/Const variables
const KIT_RANGE := 1.6 # metres a player can reach the toolkit's spot from
const HAND_OFF := Vector3(0, 0.75, 0.55) # where the held case's bottom sits from the player's feet (up, in front)
const CASE_SIZE := Vector3(1.26, 0.48, 0.78) # case width, height, depth (metres)
const CASE_COLOR := Color(0.8, 0.15, 0.12) # red case
const ITEM := "toolkit" # what the holder's hands hold (see Carry)

# Declaring tracking variables
var holder_id: int = 0 # who holds it (0 = on its spot), on every computer
var _case: Node3D # the case mesh, placed every frame (top level, so it can follow a player)
var _sign: WorldLabel # "TOOLKIT" over its spot, hidden while someone holds it


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	interact_range = KIT_RANGE
	_case = make_case()
	_case.top_level = true
	add_child(_case)

	# a sign over its spot, so players can find it when the electrical box fails
	_sign = WorldLabel.new()
	_sign.kind = WorldLabel.Kind.SIGN # amber, like the other signs
	_sign.text = "TOOLKIT"
	_sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_sign.sharp = true # drawn crisp over the pixelated view
	_sign.font_size = 32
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


func get_prompt(player: Node3D) -> String:
	## This function says what pressing E would do here: take the toolkit or put it back (see Interactable)
	# player: the player asking
	var id = player.name.to_int()

	# holding it: putting it back
	if holder_id == id:
		return "Press E to put the toolkit back"

	# Guard case for someone else holding it, a seated player, or hands full
	var hands = Carry.of(player)
	if holder_id != 0 or hands == null or not hands.can_pick_up():
		return ""
	return "Press E to take the toolkit"


func interact(id: int) -> void:
	## This function takes the toolkit or puts it back (server only; the Interactor checked the prompt)
	# id: the player who pressed E
	if holder_id == id:
		_give_to(0)
		return

	# Guard case for someone else holding it, or hands that can't take it (the prompt may be a frame old)
	var hands = Carry.of(_player(id))
	if holder_id != 0 or hands == null or not hands.can_pick_up():
		return
	_give_to(id)


func drop_held(id: int) -> void:
	## This function puts the toolkit back on its spot if this player holds it (server only, for Carry.drop)
	# id: the player
	if holder_id == id:
		_give_to(0)


func _give_to(id: int) -> void:
	## This function hands the toolkit to a player or puts it back, for everyone, and fills or empties hands (server only)
	# id: who holds it now (0 = back on its spot)
	var old = Carry.of(_player(holder_id)) if holder_id != 0 else null
	_set_holder.rpc(id)
	if old != null:
		old.release(self)
	var hands = Carry.of(_player(id)) if id != 0 else null
	if hands != null:
		hands.pick_up(ITEM, self)


func holds(id: int) -> bool:
	## This function says if a player holds the toolkit
	# id: the player
	return id != 0 and holder_id == id


@rpc("authority", "call_local", "reliable")
func _set_holder(id: int) -> void:
	## This function runs on everyone when the toolkit is taken or put back, with a rustle where it happens
	# id: who holds it now (0 = back on its spot)
	# Guard case for no change (nothing was taken or put back)
	if id == holder_id:
		return
	Sfx.play(&"toolkit_pickup" if id != 0 else &"toolkit_dropoff", _case.global_position)
	holder_id = id


func _on_player_left(id: int) -> void:
	## This function puts the toolkit back if its holder left (server only)
	# id: the player who left
	if holder_id == id:
		_give_to(0)


@rpc("any_peer", "call_remote", "reliable")
func _request_state() -> void:
	## This function runs on the server when a computer loads the airport and asks who holds the toolkit
	_set_holder.rpc_id(multiplayer.get_remote_sender_id(), holder_id)


static func make_case() -> PropVisual:
	## This function builds the red tool case, with its bottom at the origin
	## (assets/props/toolkit.glb once it exists, the red box placeholder until then)
	var shown = MeshInstance3D.new()
	var box = BoxMesh.new()
	box.size = CASE_SIZE
	shown.mesh = box
	shown.position.y = CASE_SIZE.y / 2.0 # meshes are centred, so lifting it onto the origin
	var mat = StandardMaterial3D.new()
	mat.albedo_color = CASE_COLOR
	shown.material_override = mat
	return PropVisual.wrap(ITEM, shown)


func _player(id: int) -> Node3D:
	## This function finds a player by peer id (players are named by their id)
	# id: the peer
	# Guard case for no current scene (the map loaded by a tool or test, not by the game)
	var scene = get_tree().current_scene
	if scene == null:
		return null
	return scene.get_node_or_null(str(id))
