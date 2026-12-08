extends CanvasLayer
## Autoload (DebugPanel): one developer panel for every debug action, opened with F9 (toggle_debug). Each action is
## a button. Only runs from the Godot editor and Singleplayer admin (HighLevelNetworkHandler.is_admin) get it.
## Exported builds in any other mode and dedicated servers never show it, and add_action does nothing there.
## Systems add their own actions with add_action(source, ...). An action goes away when its source leaves the tree,
## and its button is greyed out while its `available` check says no (e.g. "Land now" outside a flight).

# Declaring Default/Const variables
const ACTION := &"toggle_debug" # the input action (F9) that opens and closes the panel
const LAYER := 250 # canvas layer, over every HUD and the scene transition
const MARGIN := 16 # px: gap between the panel and the screen's top-left corner
const TITLE := "DEBUG  (%s)" # the panel's heading, %s is the toggle key

# Declaring tracking variables
var _actions: Array[Dictionary] = [] # each {source: Node, label: String, run: Callable, available: Callable}
var _sources: Dictionary = {} # Node -> true: nodes with actions, watched for leaving the tree
var _panel: PanelContainer # the panel, built on first open
var _list: VBoxContainer # the action buttons
var _previous_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_VISIBLE # mouse mode to give back on close


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)


# Called every frame while the panel is open.
func _process(_delta: float) -> void:
	_refresh_buttons()


# Called for key presses nothing else used.
func _unhandled_key_input(event: InputEvent) -> void:
	# Guard case for other keys, releases, key repeat, and runs that never get the panel
	if event.is_echo() or not event.is_action_pressed(ACTION) or not is_enabled():
		return
	set_open(not is_open())
	get_viewport().set_input_as_handled()


func is_enabled() -> bool:
	## This function says if this computer gets the panel: a run from the editor, or Singleplayer admin
	## (never a dedicated server). It can change at runtime: choosing Singleplayer admin turns it on
	return not HighLevelNetworkHandler.is_server_launch() 			and (OS.has_feature("editor") or HighLevelNetworkHandler.is_admin)


func is_open() -> bool:
	## This function says if the panel is showing
	return _panel != null and _panel.visible


func set_open(open: bool) -> void:
	## This function shows or hides the panel, freeing the mouse while it shows
	# open: true to show it
	# Guard case for nothing to change, or no panel on this computer
	if open == is_open() or not is_enabled():
		return

	if open:
		_build()
		UiHider.keep(self) # a developer tool, not game UI: it stays while the UI is hidden (H)
		_previous_mouse_mode = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = _previous_mouse_mode # something else may have taken the mouse meanwhile
	_panel.visible = open
	set_process(open)


func add_action(source: Node, label: String, run: Callable, available: Callable = Callable()) -> void:
	## This function adds a button to the panel (nothing happens outside debug runs)
	# source: the node the action belongs to; the button goes away when it leaves the tree
	# label: the button's text, e.g. "Land now"
	# run: called when the button is pressed (on this computer; send an RPC from it for server actions)
	# available: optional, returns false while the action can't be used (its button is greyed out)
	# Guard case for builds and launches that never get the panel
	if not is_enabled():
		return

	_actions.append({source = source, label = label, run = run, available = available})
	if not _sources.has(source):
		_sources[source] = true
		source.tree_exiting.connect(_remove_actions_of.bind(source), CONNECT_ONE_SHOT)
	_rebuild_list()


func action_labels() -> PackedStringArray:
	## This function lists the actions' labels in panel order (for tests)
	var labels := PackedStringArray()
	for action in _actions:
		labels.append(action.label)
	return labels


func run_action(label: String) -> bool:
	## This function runs an action as if its button was pressed, and says if it ran
	# label: the action's label
	for action in _actions:
		if action.label == label and _is_available(action):
			(action.run as Callable).call()
			return true
	return false


func _remove_actions_of(source: Node) -> void:
	## This function drops every action of a node that is leaving the tree
	# source: the node leaving
	_actions.assign(_actions.filter(func(action: Dictionary) -> bool: return action.source != source))
	_sources.erase(source)
	_rebuild_list()


func _is_available(action: Dictionary) -> bool:
	## This function says if an action can be used right now
	# action: one entry of _actions
	var available: Callable = action.available
	return not available.is_valid() or available.call()


func _build() -> void:
	## This function makes the panel the first time it opens: a card with a heading and a column of buttons
	# Guard case for already built
	if _panel != null:
		return

	_panel = PanelContainer.new()
	_panel.theme_type_variation = &"Card"
	_panel.position = Vector2(MARGIN, MARGIN)
	_panel.visible = false
	add_child(_panel)

	var column := VBoxContainer.new()
	_panel.add_child(column)
	var heading := Label.new()
	heading.text = TITLE % KeyNames.of(ACTION, "F9")
	heading.theme_type_variation = &"MutedLabel"
	column.add_child(heading)

	_list = VBoxContainer.new()
	column.add_child(_list)
	_rebuild_list()


func _rebuild_list() -> void:
	## This function remakes the buttons from the actions
	# Guard case for the panel not being built yet (it builds the list when it opens)
	if _list == null:
		return

	for child in _list.get_children():
		child.free()
	for action in _actions:
		var button := Button.new()
		button.text = action.label
		button.focus_mode = Control.FOCUS_NONE # space and enter stay with the game (jump, skip vote)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.pressed.connect(run_action.bind(action.label))
		_list.add_child(button)
	_refresh_buttons()
	_panel.reset_size() # shrinks back when actions go away


func _refresh_buttons() -> void:
	## This function greys out the buttons whose actions can't be used right now
	for i in range(mini(_actions.size(), _list.get_child_count())):
		(_list.get_child(i) as Button).disabled = not _is_available(_actions[i])
