class_name Passenger
extends Node3D
## One NPC passenger: walks a fixed route from the plane's door to their seat, sits down, and now and then says
## something in a speech bubble over their head.
## Nothing here goes over the network: the boarding manager tells every computer the same route and the same
## boarding clock, and each computer poses the passenger from that clock itself (see pose_at).
## The body is the player's own character (mesh, skeleton and animations), borrowed from the player scene so
## passengers always look and sit exactly like players do.

enum State { WAITING, WALKING, SITTING_DOWN, SEATED }

# Declaring Default/Const variables
const PLAYER_SCENE := preload("res://scenes/player/player.tscn") # where the body is borrowed from
const WALK_SPEED := 1.6 # metres per second down the aisle (players walk at 5)
const WALK_ANIM_SPEED := 0.6 # walk animation playback scale, so the steps match the slower walk
const TURN_TIME := 0.3 # seconds to turn to face a new direction at a corner of the route
const SIT_TIME := 0.6 # seconds to lower from standing in the row into the seat
const BUBBLE_TIME := 3.5 # seconds a speech bubble stays up
const BUBBLE_FADE := 0.5 # seconds of that the bubble spends fading out
const BUBBLE_HEIGHT := 2.05 # metres above the feet for the bottom of the bubble while standing
const SEATED_BUBBLE_HEIGHT := 1.4 # metres above the seated origin, low enough to stay under the overhead bins

# controls for the food and water thought cloud
const CLOUD_ICONS := {
	"food": preload("res://assets/challenges/food.png"),
	"water": preload("res://assets/challenges/water.png"),
}
const CLOUD_CALM := Color(1, 1, 1) # plenty of time left
const CLOUD_HURRY := Color(1.0, 0.72, 0.3) # orange at half time
const CLOUD_LATE := Color(1.0, 0.35, 0.3) # red when time is almost up

# Getting References for everyone in the scene
@onready var bubble: Label3D = $Bubble # the speech bubble over the head
@onready var request: Node3D = $Request # thought cloud for food or water, with a countdown beside it
@onready var _cloud: Sprite3D = $Request/Cloud # the cloud itself (changes colour as time runs out)
@onready var _icon: Sprite3D = $Request/Icon # food or water picture inside the cloud
@onready var _time_label: Label3D = $Request/Time # seconds left

# Declaring tracking variables
var seat: Seat = null # the seat this passenger walks to
var board_at: float = 0.0 # boarding-clock seconds when this passenger appears at the door
var state: int = State.WAITING # what the passenger is doing at the last update
var _route: PackedVector3Array = [] # corners of the walk, in the parent's space (door first, the spot in the row last)
var _sit: Transform3D # where the seated pose goes, in the parent's space
var _anim: AnimationPlayer # the borrowed animations
var _tint_color: Color = Color.WHITE # colour multiplied over the clothes
var _bubble_tween: Tween # the bubble's fade, if one is playing


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	_borrow_body()
	bubble.visible = false
	request.visible = false
	visible = false


func setup(new_seat: Seat, route: PackedVector3Array, sit: Transform3D, start: float, tint: Color) -> void:
	## This function gives the passenger their seat and the way there (call before adding to the tree)
	# new_seat: the seat they walk to
	# route: corners of the walk in the parent's space, from the door to the standing spot in the row
	# sit: the seated transform in the parent's space
	# start: boarding-clock seconds when they appear at the door
	# tint: colour multiplied over their clothes, so passengers don't all look the same
	seat = new_seat
	_route = route
	_sit = sit
	board_at = start
	_tint_color = tint


func walk_time() -> float:
	## This function gives how long the walk from the door to the row takes, in seconds
	var total = 0.0
	for i in range(1, _route.size()):
		total += _route[i - 1].distance_to(_route[i]) / WALK_SPEED
	return total


func done_at() -> float:
	## This function gives the boarding-clock time when this passenger is fully seated
	return board_at + walk_time() + SIT_TIME


func state_at(time: float) -> int:
	## This function says what the passenger is doing at a moment of the boarding clock
	# time: boarding-clock seconds
	var t = time - board_at
	if t < 0.0:
		return State.WAITING
	if t < walk_time():
		return State.WALKING
	if t < walk_time() + SIT_TIME:
		return State.SITTING_DOWN
	return State.SEATED


func pose_at(time: float) -> Transform3D:
	## This function gives where the passenger is at a moment of the boarding clock, in the parent's space
	# time: boarding-clock seconds
	var t = maxf(time - board_at, 0.0)

	# sitting down: easing from the standing spot in the row into the seat
	var walk = walk_time()
	if t >= walk:
		var standing = Transform3D(Basis(Vector3.UP, _leg_yaw(_route.size() - 2)), _route[_route.size() - 1])
		var amount = clampf((t - walk) / SIT_TIME, 0.0, 1.0)
		return standing.interpolate_with(_sit, smoothstep(0.0, 1.0, amount))

	# walking: finding the leg of the route we are on
	var leg = 0
	var leg_start = 0.0
	while leg < _route.size() - 2:
		var leg_time = _route[leg].distance_to(_route[leg + 1]) / WALK_SPEED
		if t < leg_start + leg_time:
			break
		leg_start += leg_time
		leg += 1

	var leg_t = t - leg_start
	var pos = _route[leg].move_toward(_route[leg + 1], leg_t * WALK_SPEED)

	# turning at the corner: from the last leg's facing to this one's
	var yaw = _leg_yaw(leg)
	if leg > 0:
		yaw = lerp_angle(_leg_yaw(leg - 1), yaw, clampf(leg_t / TURN_TIME, 0.0, 1.0))
	return Transform3D(Basis(Vector3.UP, yaw), pos)


func update(time: float) -> void:
	## This function poses the passenger and picks the animation for a moment of the boarding clock
	# time: boarding-clock seconds
	state = state_at(time)
	visible = state != State.WAITING

	# Guard case for a passenger who hasn't reached the door yet
	if state == State.WAITING:
		return
	transform = pose_at(time)

	if state == State.WALKING:
		_play("Walk", WALK_ANIM_SPEED)
		bubble.position.y = BUBBLE_HEIGHT
	else:
		_play("sit", 1.0)
		bubble.position.y = SEATED_BUBBLE_HEIGHT


func say(text: String) -> void:
	## This function shows a line in the speech bubble for a few seconds, then fades it out
	# text: what the passenger says
	bubble.text = text
	bubble.visible = true
	bubble.modulate.a = 1.0
	bubble.outline_modulate.a = 1.0

	# starting the fade over, if they were already talking
	if _bubble_tween != null:
		_bubble_tween.kill()
	_bubble_tween = create_tween()
	_bubble_tween.tween_interval(BUBBLE_TIME - BUBBLE_FADE)
	_bubble_tween.tween_property(bubble, "modulate:a", 0.0, BUBBLE_FADE)
	_bubble_tween.parallel().tween_property(bubble, "outline_modulate:a", 0.0, BUBBLE_FADE)
	_bubble_tween.tween_callback(bubble.hide)


func is_talking() -> bool:
	## This function says if the speech bubble is up
	return bubble.visible


func show_request(item: String, time_left: float, time_limit: float) -> void:
	## This function shows the thought cloud with what they want and how long they will still wait
	# item: "food" or "water"
	# time_left: seconds before they give up
	# time_limit: seconds they wait in total
	request.visible = true
	_icon.texture = CLOUD_ICONS.get(item)
	_time_label.text = "%ds" % ceili(time_left)

	# white while there is time, orange at half time, red near the end
	var left = clampf(time_left / maxf(time_limit, 0.01), 0.0, 1.0)
	var color = CLOUD_LATE.lerp(CLOUD_HURRY, left * 2.0)
	if left > 0.5:
		color = CLOUD_HURRY.lerp(CLOUD_CALM, (left - 0.5) * 2.0)
	_cloud.modulate = color
	_time_label.modulate = color


func clear_request() -> void:
	## This function hides the thought cloud (they got what they wanted, or gave up)
	request.visible = false


func has_request() -> bool:
	## This function says if they are waiting for food or water
	return request.visible


func _leg_yaw(leg: int) -> float:
	## This function gives the facing (yaw) along one leg of the route; the rig faces +Z, like the player's
	# leg: 0 for the leg from the door
	var dir = _route[leg + 1] - _route[leg]
	return atan2(dir.x, dir.z)


func _play(anim_name: StringName, speed: float) -> void:
	## This function plays an animation unless it is already playing
	# anim_name: like "Walk" or "sit"
	# speed: playback scale
	_anim.speed_scale = speed
	if _anim.current_animation != anim_name:
		_anim.play(anim_name)


func _borrow_body() -> void:
	## This function takes the character mesh and animations out of a player scene and keeps them for this passenger
	var player = PLAYER_SCENE.instantiate()
	var mesh: Node3D = player.get_node("CharacterMesh")
	_anim = player.get_node("AnimationPlayer")

	# the head turner follows a seated player's camera, which a passenger doesn't have
	mesh.get_node("Armature/Skeleton3D/HeadLook").free()

	# moving them over keeps the animation's root path (../CharacterMesh) working
	for part in [mesh, _anim]:
		player.remove_child(part)
		add_child(part)
		_own(part)
	player.free()

	_tint(mesh.get_node("Armature/Skeleton3D/character"), _tint_color)


func _own(node: Node) -> void:
	## This function makes this passenger the owner of a borrowed part and everything under it
	# node: the part
	node.owner = self
	for child in node.get_children():
		_own(child)


func _tint(mesh: MeshInstance3D, tint: Color) -> void:
	## This function colours this passenger's copy of the character material (other characters keep theirs)
	# mesh: the character mesh
	# tint: colour multiplied over the texture
	for i in mesh.get_surface_override_material_count():
		var mat = mesh.get_active_material(i)
		if mat is BaseMaterial3D:
			mat = mat.duplicate()
			mat.albedo_color = mat.albedo_color * tint
			mesh.set_surface_override_material(i, mat)


func _on_footstep() -> void:
	## This function is called by the walk animation on each step (players play a sound; passengers stay quiet)
	pass
