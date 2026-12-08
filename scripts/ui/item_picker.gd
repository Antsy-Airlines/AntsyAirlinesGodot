class_name ItemPicker
extends CanvasLayer
## The item picker: a reusable pop-up grid of choices, each a live 3D view with a name (ItemCell). Whoever opens it
## passes PickerEntry objects (id, name, how to build the model, an optional detail line like a price, enabled or not)
## and listens to `chosen` for the id picked. The picker knows nothing about food, shops or the network.
## Used by the galley (FoodService opens it on our computer when the server says we pressed E at a counter). Another
## feature (a shop) instances scenes/ui/item_picker.tscn in its own level or HUD and does the same.
## Esc closes it without choosing anything.
## While open it stops our player (PlayerLock) and frees the mouse. Pick with the mouse, or move the focus with the
## arrow keys or WASD and take with E or Enter. The grid scrolls once there are more rows than fit (MAX_ROWS_SHOWN),
## following the focus.
## It closes itself when a cutscene starts or our player dies. Freed on dedicated servers (no screen).

signal chosen(item_id: String) # our computer: the player picked the entry with this id
signal closed # our computer: the picker went away (picked or not)

# Declaring Default/Const variables
const CELL_SCENE := preload("res://scenes/ui/item_cell.tscn") # one grid cell
const DEFAULT_HINT := "E or click to take   Esc to close" # the line under the grid unless open() says otherwise
const MAX_COLUMNS := 4 # cells per row at most
const MAX_ROWS_SHOWN := 2 # rows shown before the grid scrolls
const MOVES := { # our movement keys -> which way they move the focus in the grid
	"move_forward": SIDE_TOP,
	"move_back": SIDE_BOTTOM,
	"move_left": SIDE_LEFT,
	"move_right": SIDE_RIGHT,
}

# Getting References for everyone in the scene
@onready var _dim: ColorRect = %Dim # darkens the game behind; clicking it closes the picker
@onready var _title: Label = %Title # "Choose a drink"
@onready var _scroll: ScrollContainer = %Scroll # scrolls the grid when it is taller than MAX_ROWS_SHOWN
@onready var _grid: GridContainer = %Grid # the cells
@onready var _hint: Label = %Hint # how to use it

# Declaring tracking variables
var _lock := PlayerLock.new() # keeps our player still while the picker is open
var _previous_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_CAPTURED # mouse mode to give back on close


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# Guard case for a dedicated server: no screen, no picker
	if HighLevelNetworkHandler.is_server_launch():
		queue_free()
		return
	visible = false
	set_process(false)
	set_process_input(false)
	_dim.gui_input.connect(_on_dim_input)


# Called when the node leaves the scene tree (the level unloads).
func _exit_tree() -> void:
	_lock.unlock()


# Called every frame while open. 'delta' is the elapsed time since the previous frame.
func _process(_delta: float) -> void:
	# a cutscene taking the screen, or our player dying or leaving, closes it
	var me = _my_player()
	if CutsceneDirector.is_playing() or me == null or Life.is_dead(me):
		close()


# Called for every input event while open, before the GUI and the game see it.
func _input(event: InputEvent) -> void:
	# Esc closes without taking anything
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()
		return

	# Guard case for key repeats (holding a key moves or takes once)
	if event.is_echo():
		return

	# E chooses the cell with the focus (Enter does too: the focused button handles ui_accept itself)
	if event.is_action_pressed("interact"):
		get_viewport().set_input_as_handled()
		var cell = get_viewport().gui_get_focus_owner() as ItemCell
		if cell != null and not cell.disabled:
			_choose(cell.item_id)
		return

	# WASD moves the focus like the arrow keys do
	for action in MOVES:
		if event.is_action_pressed(action):
			get_viewport().set_input_as_handled()
			_move_focus(MOVES[action])
			return


func is_open() -> bool:
	## This function says if the picker is showing
	return visible


func open(title: String, entries: Array[PickerEntry], hint: String = DEFAULT_HINT) -> void:
	## This function shows the grid with these choices and stops our player until it closes
	# title: the heading, like "Choose a drink"
	# entries: the choices, in order
	# hint: the line under the grid saying how to use it
	# Guard case for nothing to choose from
	if entries.is_empty():
		return

	_clear()
	_title.text = title
	_hint.text = hint
	var first: ItemCell = null # the cell that gets the focus
	for entry in entries:
		var cell: ItemCell = CELL_SCENE.instantiate()
		_grid.add_child(cell)
		cell.setup(entry)
		cell.pressed.connect(_choose.bind(entry.id))
		if first == null:
			first = cell
	_size_grid(first, entries.size())

	# Guard case for opening again while open (another counter): only the cells change
	if is_open():
		first.grab_focus.call_deferred()
		return

	visible = true
	set_process(true)
	set_process_input(true)
	_lock.lock(_my_player())
	_previous_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_scroll.scroll_vertical = 0
	first.grab_focus.call_deferred() # after layout, so the scroll follows it


func close() -> void:
	## This function hides the picker without taking anything and gives our player back
	# Guard case for already closed
	if not is_open():
		return

	visible = false
	set_process(false)
	set_process_input(false)
	_clear() # frees the cells and their little worlds
	_lock.unlock()
	if Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = _previous_mouse_mode # something else may have taken the mouse meanwhile
	closed.emit()


func cells() -> Array[ItemCell]:
	## This function lists the cells shown right now, in order (for tests)
	var found: Array[ItemCell] = []
	for child in _grid.get_children():
		if child is ItemCell and not child.is_queued_for_deletion():
			found.append(child)
	return found


func _choose(item_id: String) -> void:
	## This function closes the picker and says what was picked
	# item_id: the chosen entry's id
	close()
	chosen.emit(item_id)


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


func _move_focus(side: Side) -> void:
	## This function moves the keyboard focus to the next cell on one side, if there is one
	# side: which way
	var focus = get_viewport().gui_get_focus_owner()
	# Guard case for no focus in the grid: starting at the first cell
	if focus == null or not _grid.is_ancestor_of(focus):
		var shown = cells()
		if not shown.is_empty():
			shown[0].grab_focus()
		return
	var next = focus.find_valid_focus_neighbor(side)
	if next != null and _grid.is_ancestor_of(next):
		next.grab_focus()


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
