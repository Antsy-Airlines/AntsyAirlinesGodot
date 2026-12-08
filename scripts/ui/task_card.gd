extends PanelContainer
## Task card: one job on a boarding-pass card. On the left, the job's icon inside a ring; on the right, its name
## in the sign font (with the seconds left) and where to go and what to do.
## The ring is the countdown: it empties as time runs out and turns from the card's colour to red in the last
## third, when the card's stripe flashes too. A job with no countdown shows how far the fix has got in green
## instead, and one with neither shows a plain ring.
## Used by the alert list (one card per problem) and the loading tasks.

# Declaring Default/Const variables
const HudStyle := preload("res://scripts/ui/hud_style.gd") # the HUD look
const WIDTH := 350.0 # pixels
const RING_SIZE := 42.0 # pixels
const COMPACT_RING_SIZE := 28.0 # pixels, on a compact card
const RING_WIDTH := 4.0 # pixels
const ICON_SIZE := 21.0 # pixels
const MARGIN := 7.0 # pixels above and below the card's content
const URGENT_FROM := 0.34 # countdown fraction under which the card is urgent
const FLASH_SPEED := 8.0 # radians per second of the urgent flash

enum Ring { COUNTDOWN, PROGRESS, PLAIN }

# Declaring tracking variables
var kind: String = "" # which problem this card is for ("door", "box", ...)
var color: Color = HudStyle.AMBER # the card's colour: red for crash threats, amber for passengers
var ring_mode: int = Ring.PLAIN # what the ring shows
var fraction: float = 1.0 # how full the ring is, 0 to 1
var urgent: bool = false # true in the last third of a countdown
var compact: bool = false: # true hides the detail line and shrinks the ring, when the list is too long for the screen
	set(value):
		compact = value
		detail_label.visible = not value
		_size_ring(COMPACT_RING_SIZE if value else RING_SIZE)
var title_label: Label # the job's name
var time_label: Label # "13s" (empty without a countdown)
var detail_label: Label # where to go and what to do
var _ring: Control # draws the ring
var _icon: TextureRect # the job's icon in the ring
var _style: StyleBoxFlat # the card, so its stripe can change colour
var _time: float = 0.0 # seconds, for the urgent flash


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(WIDTH, 0)
	_style = HudStyle.panel()
	_style.content_margin_left = 14.0
	_style.content_margin_top = MARGIN
	_style.content_margin_bottom = MARGIN
	add_theme_stylebox_override("panel", _style)

	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)

	_ring = Control.new()
	_ring.custom_minimum_size = Vector2(RING_SIZE, RING_SIZE)
	_ring.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ring.draw.connect(_draw_ring)
	row.add_child(_ring)
	_icon = HudStyle.icon_rect("seatbelt", ICON_SIZE)
	_icon.custom_minimum_size = Vector2.ZERO
	_ring.add_child(_icon)
	_size_ring(RING_SIZE)

	var words = VBoxContainer.new()
	words.add_theme_constant_override("separation", 0)
	words.alignment = BoxContainer.ALIGNMENT_CENTER # a compact card's title sits in the middle
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(words)
	var top = HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.add_child(top)
	title_label = HudStyle.label("", 18, color, true)
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title_label)
	time_label = HudStyle.label("", 18, HudStyle.TEXT, true)
	top.add_child(time_label)
	detail_label = HudStyle.label("", 13, HudStyle.MUTED)
	detail_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail_label.custom_minimum_size = Vector2(WIDTH - RING_SIZE - 48.0, 0)
	words.add_child(detail_label)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	_time += delta
	var flash = 0.5 + 0.5 * sin(_time * FLASH_SPEED) if urgent else 0.0
	_style.border_color = color.lerp(Color(1, 1, 1), flash * 0.6)
	_ring.queue_redraw()


func show_problem(problem: Dictionary) -> void:
	## This function shows one problem from the alert list (see the alert HUD's problems())
	# problem: what it is, where, its countdown and fix progress
	kind = problem.kind
	var timed = problem.time_left >= 0.0 and problem.time_limit > 0.0
	var mode = Ring.COUNTDOWN if timed else (Ring.PROGRESS if problem.progress >= 0.0 else Ring.PLAIN)
	var amount = problem.time_left / problem.time_limit if timed else maxf(problem.progress, 0.0)
	show_task(problem.icon, problem.title, problem.detail, problem.color, mode, amount)
	time_label.text = "%ds" % ceili(problem.time_left) if problem.time_left >= 0.0 else ""


func show_task(icon_name: String, title: String, detail: String, tint: Color, mode: int, amount: float) -> void:
	## This function fills the card in
	# icon_name: its icon (see HudStyle.icon())
	# title: the job's name
	# detail: where to go and what to do
	# tint: the card's colour
	# mode: what the ring shows (Ring)
	# amount: how full the ring is, 0 to 1
	var tex = HudStyle.icon(icon_name)
	if _icon.texture != tex:
		_icon.texture = tex
	title_label.text = title
	detail_label.text = detail
	color = tint
	ring_mode = mode
	fraction = clampf(amount, 0.0, 1.0)
	urgent = mode == Ring.COUNTDOWN and fraction < URGENT_FROM
	var now = ring_color()
	title_label.add_theme_color_override("font_color", color)
	time_label.add_theme_color_override("font_color", now if urgent else HudStyle.TEXT)
	_icon.modulate = now


func _size_ring(px: float) -> void:
	## This function sizes the ring and the icon in it
	# px: the ring's width and height
	_ring.custom_minimum_size = Vector2(px, px)
	var icon = px * ICON_SIZE / RING_SIZE
	_icon.position = Vector2(px - icon, px - icon) / 2.0
	_icon.size = Vector2(icon, icon)


func height(with_detail: bool) -> float:
	## This function says how tall the card is, with or without its detail line (to fit the list on screen)
	# with_detail: true for the full card
	var words = title_label.get_minimum_size().y
	if with_detail:
		words += detail_label.get_minimum_size().y
	return maxf(RING_SIZE if with_detail else COMPACT_RING_SIZE, words) + MARGIN * 2.0


func ring_color() -> Color:
	## This function gives the ring's colour: the card's colour, going red through the last third of a countdown
	if ring_mode == Ring.PROGRESS:
		return HudStyle.GOOD if fraction > 0.0 else color
	if ring_mode == Ring.COUNTDOWN and fraction < URGENT_FROM:
		return color.lerp(HudStyle.DANGER, 1.0 - fraction / URGENT_FROM)
	return color


func _draw_ring() -> void:
	## This function draws the ring: a dark disc, a faint full track, and the arc of what is left (or done)
	var px = _ring.custom_minimum_size.x
	var center = Vector2(px, px) / 2.0
	var radius = px / 2.0 - RING_WIDTH / 2.0
	_ring.draw_circle(center, px / 2.0, HudStyle.BOARD, true, -1.0, true)
	_ring.draw_arc(center, radius, 0.0, TAU, 48, Color(ring_color(), 0.22), RING_WIDTH, true)
	var amount = 1.0 if ring_mode == Ring.PLAIN else fraction
	if amount > 0.0:
		# from 12 o'clock, clockwise
		_ring.draw_arc(center, radius, -PI / 2.0, -PI / 2.0 + TAU * amount, maxi(int(48 * amount), 2), ring_color(), RING_WIDTH, true)
