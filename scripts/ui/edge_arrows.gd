extends Control
## Edge arrows: for every problem you can't see right now (behind you, or off to the side), a badge at the edge
## of the screen with its icon in its alert colour, an arrow pointing the way, and how far it is. A problem that is
## on screen needs no arrow (its warning already floats over it in the world).
## Arrows keep clear of the HUD panels (anything in the "hud_panel" group), so they never cover the lobby code,
## the top bar, the plane diagram or the alert list, nor each other. The alert HUD builds this and feeds it its
## problems().

# Declaring Default/Const variables
const HudStyle := preload("res://scripts/ui/hud_style.gd") # the HUD look
const GROUP := "hud_panel" # HUD panels the arrows must not cover
const EDGE := 56.0 # pixels from the screen edge to the middle of a badge
const BADGE_RADIUS := 20.0 # pixels
const ICON_SIZE := 22.0 # pixels
const POINTER := 12.0 # pixels the arrow tip sticks out past the badge
const ON_SCREEN_MARGIN := 40.0 # pixels: a problem this far inside the screen edge counts as seen
const MAX_ARROWS := 5 # the most arrows at once (the most urgent ones)
const PULSE_SPEED := 5.0 # radians per second of the badge's pulse

var hud: Node # the alert HUD: problems()
var arrows: Array = [] # what was drawn last frame: [{"at": Vector2, "dir": Vector2, "problem": Dictionary, "metres": float}] (for tests)
var _time: float = 0.0 # seconds, for the pulse
var _icons: Dictionary = {} # icon name -> texture, loaded once
var _font: Font = HudStyle.DISPLAY_FONT # the distance under each badge


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	_time += delta
	arrows = place_arrows() if is_visible_in_tree() and hud != null else []
	queue_redraw()


func place_arrows() -> Array:
	## This function works out where each off-screen problem's arrow goes
	var camera = get_viewport().get_camera_3d()
	if camera == null:
		return []
	var screen = get_viewport_rect().size
	var center = screen / 2.0
	var area = Rect2(Vector2(EDGE, EDGE), screen - Vector2(EDGE, EDGE) * 2.0)
	var blocks = _blocked()
	var out = []
	for problem in hud.problems():
		if out.size() >= MAX_ARROWS:
			break
		# the nearest spot of this problem (passenger problems can have several)
		var best = null
		for spot in problem.spots:
			if best == null or camera.global_position.distance_to(spot) < camera.global_position.distance_to(best):
				best = spot
		if best == null:
			continue
		var behind = camera.is_position_behind(best)
		var seen = camera.unproject_position(best)
		if not behind and Rect2(Vector2.ZERO, screen).grow(-ON_SCREEN_MARGIN).has_point(seen):
			continue

		# from the middle of the screen towards it (turned around if it is behind us), out to the edge
		var dir = (seen - center) * (-1.0 if behind else 1.0)
		if behind and dir.length() < 1.0:
			dir = Vector2.DOWN # right behind us
		dir = dir.normalized()
		var at = _to_edge(center, dir, area)
		at = _clear_of(at, blocks, area)
		out.append({"at": at, "dir": dir, "problem": problem, "metres": camera.global_position.distance_to(best)})
		# the next badges keep clear of this one (and its distance) too
		blocks.append(Rect2(at - Vector2(BADGE_RADIUS, BADGE_RADIUS), Vector2(BADGE_RADIUS, BADGE_RADIUS) * 2.0).grow_individual(0, 20, 0, 20))
	return out


func _to_edge(center: Vector2, dir: Vector2, area: Rect2) -> Vector2:
	## This function goes from the middle of the screen in a direction until it meets the edge of an area
	# center: the middle of the screen
	# dir: which way (normalised)
	# area: the screen shrunk by EDGE
	var reach = INF
	if dir.x > 0.0001:
		reach = minf(reach, (area.end.x - center.x) / dir.x)
	elif dir.x < -0.0001:
		reach = minf(reach, (area.position.x - center.x) / dir.x)
	if dir.y > 0.0001:
		reach = minf(reach, (area.end.y - center.y) / dir.y)
	elif dir.y < -0.0001:
		reach = minf(reach, (area.position.y - center.y) / dir.y)
	return center + dir * reach


func _clear_of(at: Vector2, blocks: Array, area: Rect2) -> Vector2:
	## This function moves a badge off any HUD panel it would cover: to just below, above, left or right of that
	## panel (or of the next one it lands on), whichever spot nearest to where it wanted to be is clear and on screen
	# at: where the badge would go
	# blocks: the HUD panels' screen rects
	# area: where badges may go
	var pad = BADGE_RADIUS + POINTER + 4.0
	var grown = blocks.map(func(r): return r.grow(pad))
	var tries = [at]
	var best = null
	for depth in 4: # a move can land on another panel, so a few steps
		var next = []
		for spot in tries:
			var hit = null
			for rect in grown:
				if rect.has_point(spot):
					hit = rect
					break
			if hit == null:
				if best == null or spot.distance_to(at) < best.distance_to(at):
					best = spot
				continue
			for option in [Vector2(spot.x, hit.end.y + 1.0), Vector2(spot.x, hit.position.y - 1.0),
					Vector2(hit.position.x - 1.0, spot.y), Vector2(hit.end.x + 1.0, spot.y)]:
				if area.grow(1.0).has_point(option):
					next.append(option)
		tries = next
	return best if best != null else at


func _blocked() -> Array:
	## This function lists the screen rects of the HUD panels showing right now
	var rects = []
	for node in get_tree().get_nodes_in_group(GROUP):
		if node is Control and node.is_visible_in_tree():
			rects.append(node.get_global_rect())
	return rects


func _draw() -> void:
	for arrow in arrows:
		_draw_arrow(arrow.at, arrow.dir, arrow.problem, arrow.metres)


func _draw_arrow(at: Vector2, dir: Vector2, problem: Dictionary, metres: float) -> void:
	## This function draws one badge: a pointer the way to go, the icon in the alert colour, and the distance
	# at: the badge's middle
	# dir: which way the problem is
	# problem: see the alert HUD's problems()
	# metres: how far it is
	var color: Color = problem.color
	var pulse = 0.5 + 0.5 * sin(_time * PULSE_SPEED)
	var side = Vector2(-dir.y, dir.x)
	var tip = at + dir * (BADGE_RADIUS + POINTER)
	var pointer = PackedVector2Array([tip, at + dir * (BADGE_RADIUS - 4.0) + side * 11.0, at + dir * (BADGE_RADIUS - 4.0) - side * 11.0])
	draw_colored_polygon(pointer, color)
	draw_circle(at, BADGE_RADIUS + 3.0 + pulse * 4.0, Color(color, 0.25 * (1.0 - pulse)), true, -1.0, true)
	draw_circle(at, BADGE_RADIUS, HudStyle.BOARD, true, -1.0, true)
	draw_circle(at, BADGE_RADIUS, color, false, 3.0, true)
	var tex = _icon(problem.icon)
	if tex != null:
		draw_texture_rect(tex, Rect2(at - Vector2(ICON_SIZE, ICON_SIZE) / 2.0, Vector2(ICON_SIZE, ICON_SIZE)), false, color)

	# the distance, under the badge (or over it at the bottom of the screen)
	var text = "%d m" % roundi(metres)
	var size = _font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, 15)
	var below = at.y < get_viewport_rect().size.y - 70.0
	var y = at.y + BADGE_RADIUS + 16.0 if below else at.y - BADGE_RADIUS - 6.0
	var pos = Vector2(at.x - size.x / 2.0, y)
	draw_string_outline(_font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 5, Color(0, 0, 0, 0.75))
	draw_string(_font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, HudStyle.TEXT)


func _icon(icon_name: String) -> Texture2D:
	## This function loads an icon once and keeps it
	# icon_name: see HudStyle.icon()
	if not _icons.has(icon_name):
		_icons[icon_name] = HudStyle.icon(icon_name)
	return _icons[icon_name]
