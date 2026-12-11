extends CanvasLayer
## The controls list in the bottom-right corner: each key and what it does, read from the InputMap so a changed
## binding shows up here. The toggle_controls key (F1) collapses it to its heading and opens it again; the choice
## lasts for the rest of the run. Sits under our own player (other players' copies and the server's free themselves).

# Declaring Default/Const variables
const ACTION := &"toggle_controls" # the input action that collapses and opens the list
const HEADING_TEXT := "Controls  %s" # the heading, %s is the collapse key
const ROWS: Array[Dictionary] = [
	{"actions": [&"move_forward", &"move_left", &"move_back", &"move_right"], "text": "Move"},
	{"actions": [&"jump"], "text": "Jump"},
	{"actions": [&"sprint"], "text": "Sprint"},
	{"actions": [&"interact"], "text": "Interact"},
	{"actions": [&"carry"], "text": "Carry passenger"},
	{"actions": [&"drop"], "text": "Drop"},
	{"actions": [&"switch_camera"], "text": "Camera"},
	{"actions": [&"hide_ui"], "text": "Hide UI"},
	{"actions": [&"toggle_menu"], "text": "Menu"},
	{"actions": [&"toggle_debug"], "text": "Debug panel", "debug": true},
] # one row per control: the actions whose keys it shows (run together), what it does, and "debug" for rows only
# shown while the debug panel is available (DebugPanel.is_enabled)

# Getting References for everyone in the scene
@onready var _heading: Label = %Heading # "Controls  F1"
@onready var _list: GridContainer = %List # key and action, two columns

# Declaring tracking variables
static var _collapsed: bool = false # true while only the heading shows (kept across scenes for the run)


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# the server has no screen, and other players' lists aren't ours to show
	if HighLevelNetworkHandler.is_server_launch() or not is_multiplayer_authority():
		queue_free()
		return

	_heading.text = HEADING_TEXT % KeyNames.of(ACTION, "F1")
	_build_rows()
	_list.visible = not _collapsed


# Called for input nothing else used (a focused text box keeps its keys).
func _unhandled_input(event: InputEvent) -> void:
	# Guard case for other input and key repeat
	if event.is_echo() or not event.is_action_pressed(ACTION):
		return
	set_collapsed(not _collapsed)
	get_viewport().set_input_as_handled()


func set_collapsed(collapsed: bool) -> void:
	## This function collapses the list to its heading, or opens it again
	# collapsed: true to show only the heading
	_collapsed = collapsed
	_list.visible = not collapsed


func is_collapsed() -> bool:
	## This function says if only the heading shows
	return _collapsed


func shown_rows() -> Array[Dictionary]:
	## This function gives the rows this run shows: every row, less the debug ones when there is no debug panel
	var rows: Array[Dictionary] = []
	for row in ROWS:
		if not row.get("debug", false) or DebugPanel.is_enabled():
			rows.append(row)
	return rows


func _build_rows() -> void:
	## This function fills the list with a key label and an action label per row
	for row in shown_rows():
		var actions: Array[StringName] = []
		actions.assign(row.actions)

		var key := Label.new()
		key.theme_type_variation = &"AccentLabel"
		key.text = KeyNames.joined(actions)
		_list.add_child(key)

		var what := Label.new()
		what.text = row.text
		_list.add_child(what)
