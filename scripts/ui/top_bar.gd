extends CanvasLayer
## Top bar: one compact departure-board strip at the top middle of the screen with everything the crew keeps an
## eye on. While parked: the countdown to departure, the cargo loaded and what it is worth. From the takeoff on: the
## flight clock (time until the final approach, then the approach's own countdown), the plane's health, the
## passenger rating and the payout the flight would earn if it landed now.
## Health and rating flash red when they drop. Every number here is already on every computer, so each player
## builds the bar on their own. (This replaces the old cargo, rating and integrity panels.)

# Declaring Default/Const variables
const HudStyle := preload("res://scripts/ui/hud_style.gd") # the HUD look
const LoadingTimer := preload("res://scripts/gameplay/loading_timer.gd") # the clock text
const FlightResults := preload("res://scripts/gameplay/flight_results.gd") # the payout sum
const GOOD_COLOR := Color(0.35, 0.85, 0.4) # full health or rating
const OK_COLOR := Color(0.98, 0.8, 0.25) # half
const BAD_COLOR := Color(0.95, 0.3, 0.25) # near 0
const FLASH_COLOR := Color(1.0, 0.4, 0.35) # a segment's tint right after a drop
const FLASH_TIME := 0.8 # seconds for the flash to fade
const HURRY_TIME := 30.0 # seconds left when a countdown turns red
const CLOCK_COLOR := Color(0.96, 0.95, 0.9) # a countdown normally
const HURRY_COLOR := Color(1.0, 0.35, 0.3) # a countdown near the end
const FLIGHT_SECONDS := 600.0 # flight length when there is no game loop to ask (tests, tools)
const TOP := 10.0 # pixels from the top of the screen

@export var takeoff: Node # which phase the plane is in
@export var cargo: Node3D # the cargo manager: crates loaded and what they are worth
@export var loading_timer: Node # the countdown to departure
@export var integrity: Node # the plane's health
@export var rating: Node # the passenger rating
@export var flight_loop: Node3D # how long the plane has been flying
@export var landing: Node # the final approach (optional)
@export var results: Node # the flight results: what the payout would be

# Declaring tracking variables
var bar: PanelContainer # the whole strip
var clock_caption: Label # "DEPARTS IN", "LANDS IN" or "FINAL APPROACH"
var clock_label: Label # "3:42"
var cargo_segment: Control # crates loaded (only while parked)
var cargo_label: Label # "2/8"
var health_segment: Control # the plane's health (from the takeoff on)
var health_label: Label # "89%" or "CRASHED"
var health_bar: ProgressBar # fills up to the health
var rating_segment: Control # the passenger rating (from the takeoff on)
var rating_label: Label # "4.5"
var payout_caption: Label # "CARGO VALUE" while parked, "PAYOUT" from the takeoff on
var payout_label: Label # "$350"
var _health_fill: StyleBoxFlat # the health bar's fill, recoloured with the health
var _separators: Array[Control] = [] # the rules between segments, hidden with the segment after them
var _flashes: Dictionary = {} # segment -> the flash tween playing on it


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# the server has no screen
	if HighLevelNetworkHandler.is_server_launch():
		set_process(false) # _process would still run once before the free, with nothing built
		queue_free()
		return
	layer = 5
	_build()

	if integrity != null:
		integrity.integrity_changed.connect(_show_health)
		integrity.crashed.connect(_on_crashed)
		_show_health(integrity.integrity, 0.0)
	if rating != null:
		rating.rating_changed.connect(_show_rating)
		_show_rating(rating.rating, 0.0)
	_update()


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(_delta: float) -> void:
	_update()


static func bar_color(amount: float) -> Color:
	## This function gives the colour for a health or rating: green when full, yellow at half, red near 0
	# amount: how full, 0 to 1
	amount = clampf(amount, 0.0, 1.0)
	if amount > 0.5:
		return OK_COLOR.lerp(GOOD_COLOR, (amount - 0.5) * 2.0)
	return BAD_COLOR.lerp(OK_COLOR, amount * 2.0)


func parked() -> bool:
	## This function says if the plane is still at the gate
	return takeoff == null or takeoff.phase == takeoff.Phase.PARKED


func payout() -> int:
	## This function works out what the flight would pay if it landed right now (fast-fix bonuses are left out,
	## since only the server counts them; the results screen has the real number)
	if results == null or cargo == null:
		return cargo.loaded_value() if cargo != null else 0
	var damage = integrity.MAX_INTEGRITY - integrity.integrity if integrity != null else 0.0
	var stars = rating.rating if rating != null else 5.0
	var airline = results._airline()
	var route_pay = airline.pay_multiplier() if airline != null else 1.0
	return roundi(FlightResults.payout_for(results.cargo_value(), stars, 0, damage, true) * route_pay)


func flight_time_left() -> float:
	## This function says how long until the final approach (or, during it, until touchdown); -1 while taking off
	if landing != null and landing.is_flying_approach():
		return landing.time_left
	if takeoff == null or takeoff.phase != takeoff.Phase.FLYING or flight_loop == null:
		return -1.0
	var loop = get_tree().current_scene.get_node_or_null("GameLoop") if get_tree().current_scene != null else null
	var length = loop.flight_seconds if loop != null else FLIGHT_SECONDS
	return maxf(length - flight_loop.time_flying, 0.0)


func _update() -> void:
	## This function updates what changes every frame: which segments show, the clock and the payout
	bar.visible = not _cutscene_playing()
	var at_gate = parked()
	cargo_segment.visible = at_gate
	health_segment.visible = not at_gate
	rating_segment.visible = not at_gate
	_separators[0].visible = cargo_segment.visible
	_separators[1].visible = health_segment.visible
	_separators[2].visible = rating_segment.visible

	# the clock: departure while parked, then the flight, then the approach
	var left = -1.0
	if at_gate:
		clock_caption.text = "DEPARTS IN"
		left = loading_timer.time_left if loading_timer != null and loading_timer.running() else -1.0
	elif landing != null and landing.is_flying_approach():
		clock_caption.text = "FINAL APPROACH"
		left = flight_time_left()
	else:
		clock_caption.text = "LANDS IN" if takeoff.phase == takeoff.Phase.FLYING else "TAKING OFF"
		left = flight_time_left()
	clock_label.text = LoadingTimer.clock(left) if left >= 0.0 else "--:--"
	clock_label.add_theme_color_override("font_color", HURRY_COLOR if left >= 0.0 and left <= HURRY_TIME else CLOCK_COLOR)

	# cargo and what the flight is worth
	if cargo != null:
		var crates = cargo.get_node("Crates").get_children()
		cargo_label.text = "%d/%d" % [crates.filter(func(c): return c.loaded).size(), crates.size()]
	payout_caption.text = "CARGO VALUE" if at_gate else "PAYOUT"
	payout_label.text = "$%d" % (cargo.loaded_value() if at_gate and cargo != null else payout())


func _show_health(value: float, dif: float) -> void:
	## This function updates the health number, bar and colour, and flashes on damage
	# value: the integrity, 0 to 100
	# dif: how much it just moved
	if integrity != null and integrity.has_crashed:
		return
	health_label.text = "%d%%" % int(value)
	health_bar.value = value
	_health_fill.bg_color = bar_color(value / 100.0)
	if dif < 0.0:
		_flash(health_segment)


func _on_crashed() -> void:
	## This function says the plane is down
	health_label.text = "CRASHED"
	health_bar.value = 0.0
	_health_fill.bg_color = BAD_COLOR


func _show_rating(value: float, dif: float) -> void:
	## This function updates the rating, coloured by how good it is, and flashes on a drop
	# value: the rating, 0 to 5
	# dif: how much it just moved
	rating_label.text = "%.1f" % value
	rating_label.add_theme_color_override("font_color", bar_color(value / 5.0))
	if dif < 0.0:
		_flash(rating_segment)


func _flash(segment: Control) -> void:
	## This function tints a segment red, then fades it back
	# segment: the part of the bar that dropped
	if _flashes.has(segment) and _flashes[segment] != null:
		_flashes[segment].kill()
	segment.modulate = FLASH_COLOR
	var tween = create_tween()
	tween.tween_property(segment, "modulate", Color(1, 1, 1), FLASH_TIME)
	_flashes[segment] = tween


func _cutscene_playing() -> bool:
	## This function says if a cinematic has the screen right now
	var director = get_parent().get_node_or_null("CutsceneRuntime/CutsceneDirector") if get_parent() != null else null
	return director != null and director.playing


func _build() -> void:
	## This function builds the strip: clock | cargo | health | rating | payout, each an icon over a caption + value
	bar = PanelContainer.new()
	bar.add_theme_stylebox_override("panel", HudStyle.board_panel())
	bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bar.offset_top = TOP
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_to_group("hud_panel") # edge arrows keep clear of it
	add_child(bar)

	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(row)

	var clock = _segment(row, "clock", "DEPARTS IN", HudStyle.AMBER)
	clock_caption = clock[1]
	clock_label = clock[2]
	clock_label.custom_minimum_size = Vector2(64, 0)

	var crates = _segment(row, "crate", "CARGO", HudStyle.AMBER)
	cargo_segment = crates[0]
	cargo_label = crates[2]

	var health = _segment(row, "health", "PLANE", HudStyle.AMBER)
	health_segment = health[0]
	health_label = health[2]
	health_label.custom_minimum_size = Vector2(58, 0)
	health_bar = ProgressBar.new()
	health_bar.show_percentage = false
	health_bar.custom_minimum_size = Vector2(64, 8)
	health_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	health_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	health_bar.value = 100.0
	var back = StyleBoxFlat.new()
	back.bg_color = Color(1, 1, 1, 0.12)
	back.set_corner_radius_all(4)
	health_bar.add_theme_stylebox_override("background", back)
	_health_fill = StyleBoxFlat.new()
	_health_fill.set_corner_radius_all(4)
	health_bar.add_theme_stylebox_override("fill", _health_fill)
	health_segment.add_child(health_bar)

	var stars = _segment(row, "star", "RATING", HudStyle.AMBER)
	rating_segment = stars[0]
	rating_label = stars[2]

	var pay = _segment(row, "payout", "CARGO VALUE", HudStyle.GOOD)
	payout_caption = pay[1]
	payout_label = pay[2]
	payout_label.add_theme_color_override("font_color", HudStyle.GOOD)


func _segment(row: HBoxContainer, icon_name: String, caption: String, tint: Color) -> Array:
	## This function adds one segment to the strip (with a thin rule before it, if it isn't the first)
	# row: the strip's row
	# icon_name: its icon
	# caption: the small amber word over the value
	# tint: the icon colour
	# returns [segment, caption label, value label]
	if row.get_child_count() > 0:
		var rule = ColorRect.new()
		rule.color = Color(HudStyle.AMBER, 0.25)
		rule.custom_minimum_size = Vector2(1, 30)
		rule.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(rule)
		_separators.append(rule)

	var segment = HBoxContainer.new()
	segment.add_theme_constant_override("separation", 8)
	segment.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(segment)
	var icon = HudStyle.icon_rect(icon_name, 22.0, tint)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	segment.add_child(icon)

	var words = VBoxContainer.new()
	words.add_theme_constant_override("separation", -4)
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	segment.add_child(words)
	var small = HudStyle.label(caption, 10, HudStyle.AMBER)
	small.add_theme_font_override("font", HudStyle.BOLD_FONT)
	words.add_child(small)
	var value = HudStyle.label("", 24, HudStyle.TEXT, true)
	words.add_child(value)
	return [segment, small, value]
