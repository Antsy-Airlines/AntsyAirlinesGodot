extends CanvasLayer
## Results screen: LANDED or CRASHED with the crew size, a tile for each player with what they did, how long they
## survived and what they earned (the crew payout, or pity money after a crash), the breakdown
## (cargo value, passenger rating, fast fix bonus, damage) and the crew payout. The lines fade in one after another,
## then the payout counts up. On a crash the values are struck through and the payout is $0.
## Back to Lobby readies us up; Ready X/N and the countdown next to it show when everyone goes back.
## Sits under the flight results and listens to it. Hidden until the flight ends.

# Declaring Default/Const variables
const STRUCK_COLOR := UiPalette.STRUCK # values after a crash
const DIM_COLOR := Color(UiPalette.INK, 0.45) # behind the card
const CRASH_DIM_COLOR := Color(UiPalette.BAD * 0.3, 0.45) # behind the card after a crash: a dark red
const LINE_GAP := 0.3 # seconds between breakdown lines fading in
const COUNT_TIME := 0.6 # seconds for the payout to count up

# Getting References for everyone in the scene
@onready var _results: Node = get_parent() # the flight results
@onready var _dim: ColorRect = %Dim # darkens the game behind the card
@onready var _card: PanelContainer = %Card # the whole report
@onready var _header: Label = %Header # LANDED or CRASHED
@onready var _crew_count: Label = %CrewCount # "Crew of 3"
@onready var _crew_row: HBoxContainer = %CrewRow # one tile per player
@onready var _lines: Array[Control] = [%CargoLine, %RatingLine, %BonusLine, %DamageLine] # the breakdown, in order
@onready var _cargo_value: RichTextLabel = %CargoValue # "$450"
@onready var _rating_value: RichTextLabel = %RatingValue # "4.5 / 5"
@onready var _bonus_value: RichTextLabel = %BonusValue # "+$50"
@onready var _damage_value: RichTextLabel = %DamageValue # "-$30"
@onready var _payout_value: Label = %PayoutValue # counts up to the payout
@onready var _ready_button: Button = %ReadyButton # "Ready 1/3" (just shows the count)
@onready var _countdown: Label = %Countdown # seconds until everyone goes back anyway
@onready var _back_button: Button = %BackButton # readies us up

# Declaring tracking variables
var _tween: Tween # the lines fading in and the payout counting up


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# Guard case for the server: it has no screen
	if HighLevelNetworkHandler.is_server_launch():
		set_process(false) # _process would still run once before the free, with nothing built
		queue_free()
		return

	visible = false
	UiStyles.fade(_dim)
	UiHider.keep(self) # the flight's stats stay readable while the UI is hidden (H)
	_results.results_shown.connect(_show)
	_results.ready_changed.connect(_show_ready)
	_back_button.pressed.connect(_on_back)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(_delta: float) -> void:
	# Guard case for the screen being hidden
	if not visible:
		return
	# keeping the mouse free for Back to Lobby, even if a cinematic finishing late captured it again
	if Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_countdown.text = "%ds" % ceili(_results.time_left)


func _show(results: Dictionary) -> void:
	## This function fills in and shows the report
	# results: {landed, cargo_value, rating, fix_bonus, damage_cost, payout, crew}
	var landed: bool = results.landed
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	# the header and the card's look: green and plain for a landing, red for a crash
	_header.text = "LANDED" if landed else "CRASHED"
	_header.theme_type_variation = &"GoodTitleLabel" if landed else &"DangerTitleLabel"
	_crew_count.text = "Crew of %d" % results.crew.size()
	_dim.color = DIM_COLOR if landed else CRASH_DIM_COLOR
	_card.theme_type_variation = &"Card" if landed else &"DangerCard"

	# one tile per player (award rules aren't picked yet, so just the stats)
	for tile in _crew_row.get_children():
		tile.queue_free()
	for member in results.crew:
		_crew_row.add_child(_make_tile(member))

	# the breakdown, struck through on a crash
	_set_value(_cargo_value, "$%d" % results.cargo_value, UiPalette.TEXT, landed)
	_set_value(_rating_value, "%.1f / 5" % results.rating, UiPalette.TEXT, landed)
	_set_value(_bonus_value, "+$%d" % results.fix_bonus, UiPalette.GOOD, landed)
	_set_value(_damage_value, "-$%d" % results.damage_cost, UiPalette.BAD, landed)
	_payout_value.theme_type_variation = &"HeadingAccentLabel" if landed else &"HeadingDangerLabel"

	_back_button.disabled = false
	_show_ready(_results.ready_ids.size())
	_play_in(results.payout)


func _make_tile(member: Dictionary) -> PanelContainer:
	## This function builds one crew tile: the player's name over what they did
	# member: {id, name, cargo, served, fixes, survived, earned} for one player
	var tile = PanelContainer.new()
	tile.theme_type_variation = &"Tile"
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var rows = VBoxContainer.new()
	tile.add_child(rows)
	rows.add_child(_make_label(member.name, &"LargeLabel"))
	rows.add_child(_make_label("Crates %d · Served %d · Fixes %d" % [member.cargo, member.served, member.fixes], &"AccentLabel"))
	rows.add_child(_make_label("Survived %s · Earned $%d" % [time_text(member.get("survived", 0)), member.get("earned", 0)], &"MutedLabel"))
	return tile


static func time_text(seconds: int) -> String:
	## This function writes a duration as minutes and seconds, like "4:05"
	# seconds: whole seconds
	return "%d:%02d" % [seconds / 60, seconds % 60]


func _make_label(text: String, look: StringName) -> Label:
	## This function builds a label for a crew tile
	# text: what it says
	# look: the theme's label variation (its size and colour)
	var label = Label.new()
	label.text = text
	label.theme_type_variation = look
	return label


func _set_value(label: RichTextLabel, text: String, color: Color, landed: bool) -> void:
	## This function writes one breakdown value on the right, in its colour, or grey and struck through on a crash
	# label: the value's label
	# text: the value
	# color: its colour after a landing (plain text needs no colour tag)
	# landed: false strikes it through
	var shown: String = text if landed else "[s]%s[/s]" % text
	var colour: Color = color if landed else STRUCK_COLOR
	if colour != UiPalette.TEXT:
		shown = "[color=#%s]%s[/color]" % [colour.to_html(false), shown]
	label.text = "[right]%s[/right]" % shown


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
	_tween.tween_callback(Sfx.play_ui.bind(&"results_cash")) # ka-ching once the payout is counted up


func _show_payout(value: float) -> void:
	## This function shows the payout while it counts up
	# value: the amount so far
	_payout_value.text = "$%d" % roundi(value)


func _show_ready(ready_count: int) -> void:
	## This function shows how many players are ready to go back
	# ready_count: players who pressed Back to Lobby
	_ready_button.text = "Ready %d/%d" % [ready_count, _results.results.crew.size()]


func _on_back() -> void:
	## This function readies us up for the lobby (once)
	_back_button.disabled = true
	_results.ready_up()
