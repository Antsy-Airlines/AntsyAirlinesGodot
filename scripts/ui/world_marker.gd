class_name WorldMarker
extends WorldLabel
## A marker floating in the world over something: a "v" pointing down at it, with optional lines above it (a name,
## a distance). It always faces the camera and stays the same size near or far; the arrow's tip sits on the spot
## it is given. Set `kind` for its colour (WorldLabel) and `see_through` to show it through walls.
## The loading task marker (ObjectiveHud, amber, seen through walls) and the marker over what E would use
## (Interactor, plain) are both one of these. Every marker joins GROUP, so one can step aside when another already
## points at the same spot (another_near).

# Declaring Default/Const variables
const GROUP := &"world_marker" # every marker, so markers can find each other
const ARROW := "v" # the pointer under the text
const SIZE := 48 # px: the font size (a multiple of 8 for the pixel font)
const SCREEN_PIXEL := 0.0011 # world size of one font pixel at fixed size, so the marker reads the same everywhere
const BOB_HEIGHT := 12.0 # font px: how far the marker bobs up from its spot (never below it)
const BOB_RATE := 1.2 # bobs per second

@export var see_through: bool = false: set = set_see_through # true: drawn over walls and everything else
@export var bob: bool = true # true: the marker bobs up and down over its spot


# Called when the marker is made, before the scene's values are applied.
func _init() -> void:
	billboard = BaseMaterial3D.BILLBOARD_ENABLED
	fixed_size = true # the same size near or far
	pixel_size = SCREEN_PIXEL
	font_size = SIZE
	vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM # the arrow's tip is the node's position
	visible = false
	sharp = true # read at a glance: drawn crisp over the pixelated view


# Called when the node enters the scene tree.
func _enter_tree() -> void:
	add_to_group(GROUP)


# Called every frame: bobs the text on screen. The node itself stays on its spot, so another_near still compares spots.
func _process(_delta: float) -> void:
	# Guard case for a hidden or still marker
	if not visible or not bob:
		return
	offset.y = bob_offset(Time.get_ticks_msec() / 1000.0)


static func bob_offset(time: float) -> float:
	## This function gives how far up the marker is at a moment, in font pixels: a sine between 0 and BOB_HEIGHT
	# time: seconds
	return BOB_HEIGHT * 0.5 * (1.0 + sin(time * TAU * BOB_RATE))


func set_see_through(on: bool) -> void:
	## This function shows the marker through walls, or not
	# on: true to draw it over everything
	see_through = on
	no_depth_test = on


func point_at(spot: Vector3, lines: String = "") -> void:
	## This function shows the marker with its arrow on a spot, with optional text above the arrow
	# spot: where the arrow points (global)
	# lines: text over the arrow, one or more lines ("" for the arrow alone)
	global_position = spot
	text = ARROW if lines == "" else "%s\n%s" % [lines, ARROW]
	visible = true


func hide_marker() -> void:
	## This function hides the marker until it points at something again
	visible = false


static func another_near(me: WorldMarker, spot: Vector3, radius: float) -> bool:
	## This function says if another shown marker already points near a spot (seen from above), so this one can step aside
	# me: the marker asking (left out)
	# spot: where it would point (global)
	# radius: metres, across the ground, that count as the same spot
	for node in me.get_tree().get_nodes_in_group(GROUP):
		var other := node as WorldMarker
		# Guard case for ourselves, and markers not shown
		if other == me or not other.is_visible_in_tree():
			continue
		var gap := other.global_position - spot
		if Vector2(gap.x, gap.z).length() <= radius:
			return true
	return false
