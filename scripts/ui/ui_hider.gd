class_name UiHider
extends CanvasLayer
## Autoload (HideUi): the hide_ui key (H) hides every HUD so players can take clean screenshots; pressing it again
## brings them back. While hidden, a line in the middle of the screen says how to unhide, then fades away.
## It works through the root window's canvas cull mask rather than each HUD's own visibility: HUDs draw on canvas
## visibility layer 1 (Godot's default), so switching that layer off hides them all while cutscenes and HUD scripts
## keep showing and hiding them as usual. Full-screen layers that belong to the picture rather than the UI (the
## pixelated 3D view, fades, scene transitions, the debug panel) and menus players still need (the Tab menu, the
## results screen) call UiHider.keep(node) to move onto KEEP_LAYER, which stays on. In-world text (Label3D) is 3D,
## so it is never hidden. Screens with no HUD to hide (the title screen) join BLOCK_GROUP, and H does nothing there.

signal ui_hidden_changed(ui_hidden: bool) # the UI was just hidden or shown again (the menu's note follows it)

# Declaring Default/Const variables
const ACTION := &"hide_ui" # the input action that toggles the UI
const HUD_LAYER := 1 # canvas visibility layer every HUD draws on (Godot's default)
const KEEP_LAYER := 2 # canvas visibility layer for layers that stay while the UI is hidden
const BLOCK_GROUP := &"blocks_hide_ui" # while a node in this group is in the tree, H does nothing (the title screen)
const LAYER := 240 # canvas layer of the hint, over every HUD, under the debug panel
const HINT_TEXT := "Press %s to unhide UI" # the hint, %s is the key
const HINT_HOLD := 2.0 # seconds the hint stays fully visible
const HINT_FADE := 1.0 # seconds the hint takes to fade away

# Declaring tracking variables
var ui_hidden: bool = false # true while the HUDs are hidden
var _hint: PanelContainer = null # the "press H to unhide" box (null on a dedicated server)
var _tween: Tween = null # the hint's fade, if one is playing
static var _kept: Array[Node] = [] # roots passed to keep(): what gets added under them later is kept too


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Guard case for a dedicated server: no screen, nothing to hide
	if HighLevelNetworkHandler.is_server_launch():
		set_process_unhandled_input(false)
		return
	_build_hint()
	keep(self)
	get_tree().node_added.connect(_on_node_added)


# Called for input nothing else used (a focused text box keeps its letters).
func _unhandled_input(event: InputEvent) -> void:
	# Guard case for other input and key repeat
	if event.is_echo() or not event.is_action_pressed(ACTION):
		return
	# Guard case for a screen with nothing to hide (the title screen)
	if is_blocked():
		return
	set_ui_hidden(not ui_hidden)
	get_viewport().set_input_as_handled()


func is_blocked() -> bool:
	## This function says if H does nothing right now, because a screen in BLOCK_GROUP is showing
	return get_tree().get_first_node_in_group(BLOCK_GROUP) != null


func set_ui_hidden(hide_ui: bool) -> void:
	## This function hides or shows every HUD, showing the unhide hint for a moment when hiding
	# hide_ui: true to hide them
	ui_hidden = hide_ui
	get_tree().root.set_canvas_cull_mask_bit(HUD_LAYER - 1, not hide_ui)
	_show_hint(hide_ui)
	ui_hidden_changed.emit(hide_ui)


static func keep(node: Node) -> void:
	## This function keeps a node and everything under it on screen while the UI is hidden, by moving them to
	## KEEP_LAYER. Children added under it later are moved too
	# node: a CanvasLayer or Control that is part of the picture (a fade, the 3D view) or a menu players still need
	if not node in _kept:
		_kept.append(node)
	_move_to_keep(node)
	for item in node.find_children("*", "CanvasItem", true, false):
		_move_to_keep(item)


static func _move_to_keep(node: Node) -> void:
	## This function puts one canvas item on KEEP_LAYER (other nodes are skipped)
	# node: a node under a kept root
	var item := node as CanvasItem
	# Guard case for nodes that draw nothing (a CanvasLayer, a SubViewport)
	if item == null:
		return
	item.visibility_layer = 1 << (KEEP_LAYER - 1)


func _on_node_added(node: Node) -> void:
	## This function keeps a new node on screen when it was added under a kept root (rows built at runtime)
	# node: the node that just entered the tree
	# Guard case for nodes that draw nothing
	if not node is CanvasItem:
		return
	for i in range(_kept.size() - 1, -1, -1):
		var root: Node = _kept[i]
		# freed roots (a HUD that left with its scene) are forgotten
		if not is_instance_valid(root):
			_kept.remove_at(i)
		elif root.is_ancestor_of(node):
			_move_to_keep(node)
			return


func _build_hint() -> void:
	## This function builds the hint box in the middle of the screen, hidden until the UI is hidden
	var center := CenterContainer.new()
	center.name = "Center"
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	_hint = PanelContainer.new()
	_hint.name = "Hint"
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.visible = false
	center.add_child(_hint)

	var label := Label.new()
	label.name = "Text"
	label.text = HINT_TEXT % KeyNames.of(ACTION, "H")
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_child(label)


func _show_hint(show_it: bool) -> void:
	## This function shows the hint and fades it out after a moment, or takes it away at once
	# show_it: true when the UI was just hidden
	# Guard case for no screen
	if _hint == null:
		return
	if _tween != null:
		_tween.kill()
	_hint.visible = show_it
	# Guard case for unhiding: nothing to fade
	if not show_it:
		return
	_hint.modulate.a = 1.0
	_tween = create_tween()
	_tween.tween_interval(HINT_HOLD)
	_tween.tween_property(_hint, "modulate:a", 0.0, HINT_FADE)
	_tween.tween_callback(_hint.hide)
