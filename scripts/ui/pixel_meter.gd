@tool
class_name PixelMeter
extends Control
## A blocky bar made of separate segments (the HUD's rating and integrity bars). It lights a segment for each
## share of max_value (rounding up, so anything above 0 shows at least one), and colours them with
## UiPalette.meter_color: green, then yellow, then red as it empties. Set fill_color to fix one colour instead.

# Declaring Default/Const variables
const GAP := 2 # px between segments
const EMPTY := Color(UiPalette.TEXT, 0.08) # unlit segments: a faint light over the dark back

@export var max_value: float = 100.0: # the value of a full bar
	set(new_max):
		max_value = maxf(new_max, 0.001)
		queue_redraw()
@export var value: float = 100.0: # how full it is now
	set(new_value):
		value = clampf(new_value, 0.0, max_value)
		queue_redraw()
@export_range(1, 40) var segments: int = 10: # how many blocks make a full bar
	set(new_segments):
		segments = maxi(new_segments, 1)
		queue_redraw()
@export var auto_color: bool = true: # true: green/yellow/red by how full; false: always fill_color
	set(new_auto):
		auto_color = new_auto
		queue_redraw()
@export var fill_color: Color = UiPalette.ACCENT: # the lit segments when auto_color is off
	set(new_color):
		fill_color = new_color
		queue_redraw()


# Called when the control needs drawing.
func _draw() -> void:
	# a dark back with a hard border, then the segments inside it
	var inner = Rect2(Vector2.ZERO, size).grow(-UiPalette.BORDER)
	draw_rect(Rect2(Vector2.ZERO, size), UiPalette.INK)

	var lit = lit_segments()
	var colour = current_color()
	var width = (inner.size.x - GAP * (segments - 1)) / segments
	for i in segments:
		# whole pixels, so every block has hard edges
		var left = floorf(inner.position.x + i * (width + GAP))
		var right = floorf(inner.position.x + i * (width + GAP) + width)
		var block = Rect2(left, inner.position.y, right - left, inner.size.y)
		draw_rect(block, colour if i < lit else EMPTY)


# Called by containers to ask for the smallest size.
func _get_minimum_size() -> Vector2:
	return Vector2(segments * (GAP + 2), 16)


func lit_segments() -> int:
	## This function gives how many segments are lit for the current value
	return ceili(value / max_value * segments - 0.0001)


func current_color() -> Color:
	## This function gives the colour of the lit segments right now
	if auto_color:
		return UiPalette.meter_color(value / max_value)
	return fill_color
