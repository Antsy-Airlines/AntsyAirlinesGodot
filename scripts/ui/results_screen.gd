extends CanvasLayer
## Results screen: LANDED or CRASHED with the crew size, a tile for each player with what they did, the breakdown
## (cargo value, passenger rating, fast fix bonus, damage) and the crew payout. The lines fade in one after another,
## then the payout counts up. On a crash the values are struck through and the payout is $0.
## Back to Lobby readies us up; Ready X/N and the countdown next to it show when everyone goes back.
## Sits under the flight results and listens to it. Hidden until the flight ends.

# Declaring Default/Const variables
const RatingHud := preload("res://scripts/ui/rating_hud.gd") # GOOD_COLOR and BAD_COLOR
const TILE_STYLE := preload("res://scenes/ui/hud_panel_style.tres") # the crew tiles, like the HUD panels
const TEXT_COLOR := Color(0.92, 0.94, 0.98) # names and plain values, like the HUD labels
const AMBER := Color(0.98, 0.66, 0.22) # the stats line and the payout, like the title screen button
const STRUCK_COLOR := Color(0.5, 0.53, 0.6) # values after a crash
const DIM_COLOR := Color(0, 0, 0, 0.45) # behind the card
const CRASH_DIM_COLOR := Color(0.3, 0.02, 0.02, 0.45) # behind the card after a crash
const LINE_GAP := 0.3 # seconds between breakdown lines fading in
const COUNT_TIME := 0.6 # seconds the payout counts up

# Getting References for everyone in the scene
@onready var _results: Node = get_parent() # the flight results
@onready var _dim: ColorRect = %Dim # darkens the game behind the card
@onready var _card: PanelContainer = %Card # the whole report
@onready var _header: Label = %Header # LANDED or CRASHED
@onready var _crew_count: Label = %CrewCount # "Crew of 3"
@onready var _crew_row: HBoxContainer = %CrewRow # one tile per player
@onready var _lines: Array[Control] = [%CargoLine, %RatingLine, %BonusLine, %DamageLine] # breakdown, in fade-in order
@onready var _cargo_value: RichTextLabel = %CargoValue # "$800"
@onready var _rating_value: RichTextLabel = %RatingValue # "4.5 / 5"
@onready var _bonus_value: RichTextLabel = %BonusValue # "+$50"
@onready var _damage_value: RichTextLabel = %DamageValue # "-$40"
@onready var _payout_value: Label = %PayoutValue # "$1,000", counts up
@onready var _ready_button: Button = %ReadyButton # "Ready 1/3", shows only
@onready var _countdown: Label = %Countdown # seconds until everyone goes back
@onready var _back_button: Button = %BackButton # readies us up

# Declaring tracking variables
var _tween: Tween # the lines fading in and the payout counting up
var airline_line: RichTextLabel # the route flown, the airline's bank and any route it unlocked
var replay_button: Button # plays the landing again on this computer (only after a landing with a recording)


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# the server has no screen, so it doesn't need the results
	if HighLevelNetworkHandler.is_server_launch():
		set_process(false) # _process would still run once before the free, with nothing built
		queue_free()
		return

	visible = false
	_make_airline_line()
	_make_replay_button()
	_results.results_shown.connect(_show)
	_results.ready_changed.connect(_show_ready)
	_back_button.pressed.connect(_on_back)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(_delta: float) -> void:
	# Guard case for no results yet
	if not visible:
		return
	# keeping the mouse free for Back to Lobby, even if a cinematic finishing late captured it again
	if Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_countdown.text = "%ds" % ceili(_results.time_left)


func _show(results: Dictionary) -> void:
	## This function fills in the report and plays it in
	# results: what the flight results sent (see FlightResults.finish_flight)
	var landed: bool = results.landed
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE # so Back to Lobby can be clicked

	# the header and the card's colours: green and plain for a landing, red for a crash
	_header.text = "LANDED" if landed else "CRASHED"
	_header.add_theme_color_override("font_color", RatingHud.GOOD_COLOR if landed else RatingHud.BAD_COLOR)
	_crew_count.text = "Crew of %d" % results.crew.size()
	_dim.color = DIM_COLOR if landed else CRASH_DIM_COLOR
	var style: StyleBoxFlat = _card.get_theme_stylebox("panel").duplicate()
	if not landed:
		style.border_color = Color(RatingHud.BAD_COLOR, 0.35)
	_card.add_theme_stylebox_override("panel", style)

	# one tile per player (award rules aren't picked yet, so just the stats)
	for tile in _crew_row.get_children():
		tile.queue_free()
	for member in results.crew:
		_crew_row.add_child(_make_tile(member))

	# the breakdown, struck through on a crash
	_set_value(_cargo_value, "$%d" % results.cargo_value, TEXT_COLOR, landed)
	_set_value(_rating_value, "%.1f / 5" % results.rating, TEXT_COLOR, landed)
	_set_value(_bonus_value, "+$%d" % results.fix_bonus, RatingHud.GOOD_COLOR, landed)
	_set_value(_damage_value, "-$%d" % results.damage_cost, RatingHud.BAD_COLOR, landed)
	_payout_value.add_theme_color_override("font_color", AMBER if landed else RatingHud.BAD_COLOR)

	_show_airline(results)
	replay_button.visible = landed and _runtime() != null and bool(_runtime().call("can_replay_landing"))
	replay_button.disabled = false
	_back_button.disabled = false
	_show_ready(_results.ready_ids.size())
	_play_in(results.payout)


func _make_airline_line() -> void:
	## This function adds the airline line under the payout
	airline_line = RichTextLabel.new()
	airline_line.name = "AirlineLine"
	airline_line.bbcode_enabled = true
	airline_line.fit_content = true
	airline_line.scroll_active = false
	airline_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	airline_line.add_theme_font_size_override("normal_font_size", 16)
	airline_line.add_theme_font_size_override("bold_font_size", 16)
	airline_line.visible = false
	_card.get_node("Box").add_child(airline_line)


func _show_airline(results: Dictionary) -> void:
	## This function fills in the airline line: route and pay, the bank so far, and any route just unlocked
	# Guard case for results without an airline (tests, tools)
	if str(results.get("route", "")) == "":
		airline_line.visible = false
		return
	airline_line.visible = true
	var text = "[center]%s (pay x%.1f)  ·  Airline bank [b][color=#%s]$%d[/color][/b]" % [results.route, float(results.route_pay), AMBER.to_html(false), int(results.bank)]
	for route_name in results.get("unlocked", []):
		text += "\n[color=#%s][b]New route unlocked: %s![/b][/color]" % [RatingHud.GOOD_COLOR.to_html(false), route_name]
	airline_line.text = text + "[/center]"


func _make_tile(member: Dictionary) -> PanelContainer:
	## This function builds one crew tile: the player's name over what they did
	# member: {name, cargo, served, fixes} for one player
	var tile = PanelContainer.new()
	tile.add_theme_stylebox_override("panel", TILE_STYLE)
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var rows = VBoxContainer.new()
	tile.add_child(rows)
	rows.add_child(_make_label(member.name, 18, TEXT_COLOR))
	rows.add_child(_make_label("Crates %d · Served %d · Fixes %d" % [member.cargo, member.served, member.fixes], 14, AMBER))
	return tile


func _make_label(text: String, font_size: int, color: Color) -> Label:
	## This function builds a label for a crew tile
	# text: what it says
	# font_size: how big
	# color: the text colour
	var label = Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _set_value(label: RichTextLabel, text: String, color: Color, landed: bool) -> void:
	## This function puts one breakdown value in, in its colour, or grey and struck through after a crash
	# label: the value on the right of the line
	# text: the value
	# color: its colour after a landing
	# landed: false for a crash
	label.add_theme_color_override("default_color", color if landed else STRUCK_COLOR)
	label.text = "[right]%s[/right]" % (text if landed else "[s]%s[/s]" % text)


func _play_in(payout: int) -> void:
	## This function fades the breakdown lines in one after another, then counts the payout up
	# payout: the crew payout to count up to
	if _tween != null:
		_tween.kill()
	for line in _lines:
		line.modulate.a = 0.0
	_show_payout(0.0)

	_tween = create_tween()
	for i in _lines.size():
		_tween.parallel().tween_property(_lines[i], "modulate:a", 1.0, LINE_GAP).set_delay(i * LINE_GAP)
	_tween.tween_method(_show_payout, 0.0, float(payout), COUNT_TIME).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)


func _show_payout(value: float) -> void:
	## This function shows the payout while it counts up
	# value: the amount so far
	_payout_value.text = "$%d" % roundi(value)


func _show_ready(ready_count: int) -> void:
	## This function shows how many players pressed Back to Lobby
	# ready_count: players ready now
	_ready_button.text = "Ready %d/%d" % [ready_count, _results.results.crew.size()]


func _on_back() -> void:
	## This function readies us up for the lobby (only once)
	_back_button.disabled = true
	_results.ready_up()


# ---------------- watching the landing again ----------------

func _make_replay_button() -> void:
	## This function adds Watch Replay to the footer, before Back to Lobby
	replay_button = Button.new()
	replay_button.name = "ReplayButton"
	replay_button.text = "Watch Replay"
	replay_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	replay_button.visible = false
	_back_button.add_sibling(replay_button)
	_back_button.get_parent().move_child(replay_button, _back_button.get_index())
	replay_button.pressed.connect(watch_replay)


func _runtime() -> Node:
	## This function finds the cutscene runtime next to the flight results (null in tests and tools without it)
	var airport = _results.get_parent()
	return airport.get_node_or_null("CutsceneRuntime") if airport != null else null


func watch_replay() -> void:
	## This function hides the card, plays the landing again on this computer only, then brings the card back
	var runtime = _runtime()
	# Guard case for no replay to show
	if runtime == null or not bool(runtime.call("can_replay_landing")):
		return
	replay_button.disabled = true
	visible = false
	await runtime.call("play_landing_replay")
	# the crew may have gone back to the lobby while we watched
	if is_inside_tree():
		visible = true
		replay_button.disabled = false
