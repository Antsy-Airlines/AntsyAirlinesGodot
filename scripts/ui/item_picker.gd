class_name ItemPicker
extends CanvasLayer
## The item picker: a reusable pop-up grid of choices, each a live 3D view with a name (ItemCell). Whoever opens it
## passes PickerEntry objects (id, name, how to build the model, an optional detail line like a price, enabled or not)
## and listens to `chosen` for the id picked. The picker knows nothing about food, shops or the network.
## Used by the galley (FoodService opens it on our computer when the server says we pressed E at a counter). Another
## feature (a shop) instances scenes/ui/item_picker.tscn in its own level or HUD and does the same.
## Tab (the menu key), the X in the card's top right corner, or a click outside the card closes it without choosing
## anything. Esc is left alone: in a browser it frees the mouse and leaves full screen.
## While open it frees the mouse; our player can still walk (the opener's server re-checks range on every pick), and
## walking more than WALK_AWAY_DISTANCE from where it opened closes it. It is mouse only: hovering a cell turns its border
## white and click chooses it (no keyboard focus; E and the movement keys do nothing while it is open). The grid
## scrolls once there are more rows than fit (MAX_ROWS_SHOWN). Entries with a description show it under the grid
## while the mouse is on their cell.
## Choosing closes it, unless it was opened with keep_open (a shop): then the opener answers with flash() (a green
## border for a choice that went through, a red flash for a refused one) and refresh() (new details, same cells).
## It closes itself when a cutscene starts or our player dies. Freed on dedicated servers (no screen).
## It stays on screen while the UI is hidden (H), like the lobby menu.

signal chosen(item_id: String) # our computer: the player picked the entry with this id
signal closed # our computer: the picker went away (picked or not)

# Declaring Default/Const variables
const CELL_SCENE := preload("res://scenes/ui/item_cell.tscn") # one grid cell
const CLOSE_ACTION := &"toggle_menu" # the input action that closes it (Tab, the same key as the lobby menu)
const DEFAULT_HINT := "Click to take" # the line under the grid unless open() says otherwise (close_hint() is added)
const MAX_COLUMNS := 4 # cells per row at most
const MAX_ROWS_SHOWN := 2 # rows shown before the grid scrolls
const WALK_AWAY_DISTANCE := 3.0 # metres our player may walk from where it opened before it closes itself

# Getting References for everyone in the scene
@onready var _dim: ColorRect = %Dim # darkens the game behind; clicking it closes the picker
@onready var _title: Label = %Title # "Choose a drink"
@onready var _scroll: ScrollContainer = %Scroll # scrolls the grid when it is taller than MAX_ROWS_SHOWN
@onready var _grid: GridContainer = %Grid # the cells
@onready var _description: Label = %Description # the pointed-at entry's description (hidden if no entry has one)
@onready var _hint: Label = %Hint # how to use it
@onready var _close_button: Button = %CloseButton # the X in the card's top right corner

# Declaring tracking variables
var _opened_at: Vector3 = Vector3.ZERO # where our player stood when it opened (metres, world space)
var _previous_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_CAPTURED # mouse mode to give back on close
var _keep_open: bool = false # true: choosing leaves the picker open (the opener answers with flash and refresh)


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# Guard case for a dedicated server: no screen, no picker
	if HighLevelNetworkHandler.is_server_launch():
		queue_free()
		return
	visible = false
	set_process(false)
	set_process_input(false)
	UiHider.keep(self) # a menu players still need: it stays while the UI is hidden (H), cells built later too
	_dim.gui_input.connect(_on_dim_input)
	_close_button.pressed.connect(close)


# Called when the node leaves the scene tree (the level unloads, or the lobby's waiting room is put away).
func _exit_tree() -> void:
	close() # gives the mouse back too


# Called every frame while open. 'delta' is the elapsed time since the previous frame.
func _process(_delta: float) -> void:
	# a cutscene taking the screen, our player dying or leaving, or walking away from the counter closes it
	var me = _my_player()
	if CutsceneDirector.is_playing() or me == null or Life.is_dead(me):
		close()
	elif me.global_position.distance_to(_opened_at) > WALK_AWAY_DISTANCE:
		close()


# Called for every input event while open, before the GUI and the game see it.
func _input(event: InputEvent) -> void:
	# Tab closes without taking anything (and doesn't reach the lobby menu)
	if event.is_action_pressed(CLOSE_ACTION):
		get_viewport().set_input_as_handled()
		close()
		return

	# E does nothing while it is open (it would use the counter behind it again); the mouse chooses
	if event.is_action("interact"):
		get_viewport().set_input_as_handled()


static func close_hint() -> String:
	## This function gives the "Tab to close" part of the line under the grid, with the key read from the InputMap
	return "%s to close" % KeyNames.of(CLOSE_ACTION, "Tab")


static func with_close_hint(hint: String) -> String:
	## This function adds how to close it to a line under the grid, like "Click to take   TAB to close"
	# hint: what to do in the picker
	return "%s   %s" % [hint, close_hint()]


func is_open() -> bool:
	## This function says if the picker is showing
	return visible


func open(title: String, entries: Array[PickerEntry], hint: String = DEFAULT_HINT, keep_open: bool = false) -> void:
	## This function shows the grid with these choices and stops our player until it closes
	# title: the heading, like "Choose a drink"
	# entries: the choices, in order
	# hint: the line under the grid saying how to use it (how to close it is added)
	# keep_open: true to stay open after a choice (a shop answers with flash and refresh)
	# Guard case for nothing to choose from
	if entries.is_empty():
		return

	_clear()
	_keep_open = keep_open
	_title.text = title
	_hint.text = with_close_hint(hint)
	_description.text = ""
	_description.visible = entries.any(func(entry): return entry.description != "")
	var first: ItemCell = null # one of the cells, to measure
	for entry in entries:
		var cell: ItemCell = CELL_SCENE.instantiate()
		_grid.add_child(cell)
		cell.setup(entry)
		cell.pressed.connect(_choose.bind(entry.id))
		cell.mouse_entered.connect(_describe.bind(cell))
		if first == null:
			first = cell
	_size_grid(first, entries.size())

	# Guard case for opening again while open (another counter): only the cells change
	if is_open():
		return

	visible = true
	set_process(true)
	set_process_input(true)
	var me = _my_player()
	_opened_at = me.global_position if me != null else Vector3.ZERO
	_previous_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_scroll.scroll_vertical = 0


func close() -> void:
	## This function hides the picker without taking anything and locks the mouse again
	# Guard case for already closed
	if not is_open():
		return

	visible = false
	set_process(false)
	set_process_input(false)
	_clear() # frees the cells and their little worlds
	if Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = _previous_mouse_mode # something else may have taken the mouse meanwhile
	closed.emit()


func refresh(title: String, entries: Array[PickerEntry], hint: String) -> void:
	## This function updates the words and states of the cells shown, keeping the cells and their models (a shop
	## after a purchase); cells whose id isn't in entries stay as they are
	# title: the new heading
	# entries: the choices, by id
	# hint: the new line under the grid (how to close it is added)
	# Guard case for a closed picker
	if not is_open():
		return
	_title.text = title
	_hint.text = with_close_hint(hint)
	for cell in cells():
		for entry in entries:
			if entry.id == cell.item_id:
				cell.show_entry(entry)


func flash(item_id: String, good: bool) -> void:
	## This function answers a choice on its cell: a green border if it went through, a red flash if it was refused
	# item_id: the entry chosen
	# good: true if it went through
	for cell in cells():
		if cell.item_id != item_id:
			continue
		if good:
			cell.mark_good()
		else:
			cell.flash_bad()


func cells() -> Array[ItemCell]:
	## This function lists the cells shown right now, in order (for tests)
	var found: Array[ItemCell] = []
	for child in _grid.get_children():
		if child is ItemCell and not child.is_queued_for_deletion():
			found.append(child)
	return found


func _choose(item_id: String) -> void:
	## This function says what was picked, and closes the picker unless it stays open for answers
	# item_id: the chosen entry's id
	if not _keep_open:
		close()
	chosen.emit(item_id)


func _describe(cell: ItemCell) -> void:
	## This function shows the description of the cell pointed at
	# cell: the cell the mouse is on
	_description.text = cell.description


func _size_grid(cell: ItemCell, count: int) -> void:
	## This function sets the columns and how tall the scroll area is: up to MAX_ROWS_SHOWN rows, then it scrolls
	# cell: one of the cells (they are all the same size)
	# count: how many cells there are
	_grid.columns = clampi(count, 1, MAX_COLUMNS)
	var rows = ceili(float(count) / _grid.columns) # rows the grid needs
	var shown = mini(rows, MAX_ROWS_SHOWN) # rows that fit without scrolling
	var cell_size: Vector2 = cell.get_combined_minimum_size()
	var gap_x = _grid.get_theme_constant("h_separation") # px between columns
	var gap_y = _grid.get_theme_constant("v_separation") # px between rows
	var bar = _scroll.get_v_scroll_bar().get_combined_minimum_size().x if rows > shown else 0.0 # px for the scroll bar
	_scroll.custom_minimum_size = Vector2(
		_grid.columns * cell_size.x + (_grid.columns - 1) * gap_x + bar,
		shown * cell_size.y + (shown - 1) * gap_y)


func _clear() -> void:
	## This function removes every cell (at the end of the frame: a cell may be in the middle of its own click)
	for child in _grid.get_children():
		child.visible = false # out of the grid's layout right away
		child.queue_free()


func _on_dim_input(event: InputEvent) -> void:
	## This function closes the picker on a click outside the card
	# event: the input on the dimmed background
	if event is InputEventMouseButton and event.pressed:
		close()


func _my_player() -> CharacterBody3D:
	## This function finds our own player (null if there is none on this computer yet)
	var scene = get_tree().current_scene
	if scene == null:
		return null
	return scene.get_node_or_null(str(multiplayer.get_unique_id())) as CharacterBody3D
