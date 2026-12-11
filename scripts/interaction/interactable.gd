class_name Interactable
extends Node3D
## Something a player can use with E (a door, the cargo). Each player's Interactor picks the one in reach they
## look at (closest to where they aim, then nearest), shows its prompt and a marker over it, and asks the server to run interact() on it.
## Extend this and override get_prompt() and interact(); override get_distance() if "where it is" isn't this node,
## and get_marker_position() if the marker over it (InteractMarker) would float in the wrong spot.
## Almost everything uses E. A few things use the left mouse button instead (use_action = CLICK, like carrying a
## passenger), so they never fight with E over the same spot. Things you hold the button on (hold_to_use) run
## interact() on the press and release() when it is let go.

# Declaring Default/Const variables
const GROUP := &"interactable" # every Interactable joins this group so Interactors can find it
const NO_MARKER := Vector3.INF # get_marker_position(): show no marker (e.g. for what is already in our hands)
const MARKER_GAP := 0.3 # metres between the top of a thing and the marker over it
const PRESS := &"interact" # use_action: E
const CLICK := &"carry" # use_action: the left mouse button

@export var interact_range: float = 2.5 # metres a player can use it from
@export var hold_to_use: bool = false # true: the button is held while using it (interact() on press, release() on let go)
@export var use_action: StringName = PRESS # the input action that uses it: PRESS (E) or CLICK (left mouse button)


# Called when the node enters the scene tree.
func _enter_tree() -> void:
	add_to_group(GROUP)


func get_prompt(_player: Node3D) -> String:
	## This function says what pressing its button would do for a player right now ("" if they can't use it)
	# _player: the player asking
	return ""


func get_distance(player: Node3D) -> float:
	## This function says how far a player is from it, to pick the nearest one and check the range
	# player: the player asking
	return global_position.distance_to(player.global_position)


func get_marker_position(_player: Node3D) -> Vector3:
	## This function says where the marker over it floats when it is what E would use (NO_MARKER for none);
	## by default just above everything it shows (marker_over)
	# _player: the player it would be used by
	return marker_over(self)


static func marker_over(node: Node3D, with_labels: bool = true) -> Vector3:
	## This function gives the spot just above the top of what a node shows (its meshes, and its text unless told
	## not to), or a metre over it if it shows nothing; for get_marker_position()
	# node: the thing to float over
	# with_labels: false to leave out its text (a sign high on the wall over a counter)
	var box := AABB()
	var found := false
	for part in node.find_children("*", "GeometryInstance3D", true, false):
		var shown := part as GeometryInstance3D
		# Guard case for kinds left out: only meshes and (optionally) text, hidden ones, ones that live elsewhere
		# (top level, like a held item), and screen-sized text (markers) that has no real size in the world
		var label := shown as Label3D
		if not (shown is MeshInstance3D or (label != null and with_labels)):
			continue
		if not shown.is_visible_in_tree() or shown.top_level or (label != null and label.fixed_size):
			continue
		var bounds: AABB = shown.global_transform * shown.get_aabb()
		box = bounds if not found else box.merge(bounds)
		found = true
	if not found:
		return node.global_position + Vector3.UP
	return Vector3(box.get_center().x, box.end.y + MARKER_GAP, box.get_center().z)


func pick_bonus() -> float:
	## This function says how many metres closer than it really is it counts when picking what E uses
	## (0 normally; an urgent control can win over something ordinary right next to it, like a seat)
	return 0.0


func can_interact(player: Node3D) -> bool:
	## This function says if a player is in range and has something to do here
	# player: the player asking
	return get_distance(player) <= interact_range and get_prompt(player) != ""


func interact(_id: int) -> void:
	## This function does what pressing its button means (runs on the server only)
	# _id: the player who pressed it
	pass


func release(_id: int) -> void:
	## This function does what letting go of the button means, for things you hold it on (runs on the server only)
	# _id: the player who let go
	pass
