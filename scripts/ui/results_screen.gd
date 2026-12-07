extends CanvasLayer

const RatingHud := preload("res://scripts/ui/rating_hud.gd")
const TILE_STYLE := preload("res://scenes/ui/hud_panel_style.tres")
const TEXT_COLOR := Color(0.92, 0.94, 0.98)
const AMBER := Color(0.98, 0.66, 0.22)
const STRUCK_COLOR := Color(0.5, 0.53, 0.6)
const DIM_COLOR := Color(0, 0, 0, 0.45)
const CRASH_DIM_COLOR := Color(0.3, 0.02, 0.02, 0.45)
const LINE_GAP := 0.3
const COUNT_TIME := 0.6

@onready var _results: Node = get_parent()
@onready var _dim: ColorRect = %Dim
@onready var _card: PanelContainer = %Card
@onready var _header: Label = %Header
@onready var _crew_count: Label = %CrewCount
@onready var _crew_row: HBoxContainer = %CrewRow
@onready var _lines: Array[Control] = [%CargoLine, %RatingLine, %BonusLine, %DamageLine]
@onready var _cargo_value: RichTextLabel = %CargoValue
@onready var _rating_value: RichTextLabel = %RatingValue
@onready var _bonus_value: RichTextLabel = %BonusValue
@onready var _damage_value: RichTextLabel = %DamageValue
@onready var _payout_value: Label = %PayoutValue
@onready var _ready_button: Button = %ReadyButton
@onready var _countdown: Label = %Countdown
@onready var _back_button: Button = %BackButton

var _tween: Tween


func _ready() -> void:
	if HighLevelNetworkHandler.is_server_launch():
		set_process(false) # _process would still run once before the free, with nothing built
		queue_free()
		return

	visible = false
	_results.results_shown.connect(_show)
	_results.ready_changed.connect(_show_ready)
	_back_button.pressed.connect(_on_back)


func _process(_delta: float) -> void:
	if not visible:
		return
	# keeping the mouse free for Back to Lobby, even if a cinematic finishing late captured it again
	if Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_countdown.text = "%ds" % ceili(_results.time_left)


func _show(results: Dictionary) -> void:
	var landed: bool = results.landed
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	_header.text = "LANDED" if landed else "CRASHED"
	_header.add_theme_color_override("font_color", RatingHud.GOOD_COLOR if landed else RatingHud.BAD_COLOR)
	_crew_count.text = "Crew of %d" % results.crew.size()
	_dim.color = DIM_COLOR if landed else CRASH_DIM_COLOR
	var style: StyleBoxFlat = _card.get_theme_stylebox("panel").duplicate()
	if not landed:
		style.border_color = Color(RatingHud.BAD_COLOR, 0.35)
	_card.add_theme_stylebox_override("panel", style)

	for tile in _crew_row.get_children():
		tile.queue_free()
	for member in results.crew:
		_crew_row.add_child(_make_tile(member))

	_set_value(_cargo_value, "$%d" % results.cargo_value, TEXT_COLOR, landed)
	_set_value(_rating_value, "%.1f / 5" % results.rating, TEXT_COLOR, landed)
	_set_value(_bonus_value, "+$%d" % results.fix_bonus, RatingHud.GOOD_COLOR, landed)
	_set_value(_damage_value, "-$%d" % results.damage_cost, RatingHud.BAD_COLOR, landed)
	_payout_value.add_theme_color_override("font_color", AMBER if landed else RatingHud.BAD_COLOR)

	_back_button.disabled = false
	_show_ready(_results.ready_ids.size())
	_play_in(results.payout)


func _make_tile(member: Dictionary) -> PanelContainer:
	var tile = PanelContainer.new()
	tile.add_theme_stylebox_override("panel", TILE_STYLE)
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var rows = VBoxContainer.new()
	tile.add_child(rows)
	rows.add_child(_make_label(member.name, 18, TEXT_COLOR))
	rows.add_child(_make_label("Crates %d · Served %d · Fixes %d" % [member.cargo, member.served, member.fixes], 14, AMBER))
	return tile


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var label = Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _set_value(label: RichTextLabel, text: String, color: Color, landed: bool) -> void:
	label.add_theme_color_override("default_color", color if landed else STRUCK_COLOR)
	label.text = "[right]%s[/right]" % (text if landed else "[s]%s[/s]" % text)


func _play_in(payout: int) -> void:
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
	_payout_value.text = "$%d" % roundi(value)


func _show_ready(ready_count: int) -> void:
	_ready_button.text = "Ready %d/%d" % [ready_count, _results.results.crew.size()]


func _on_back() -> void:
	_back_button.disabled = true
	_results.ready_up()
