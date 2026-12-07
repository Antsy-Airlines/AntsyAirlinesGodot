extends CanvasLayer
## Spectate HUD: "Spectating <name>" with "Left click: next / Right click: back" under it, at the bottom of the screen while our dead
## player watches the living (Spectator). Hidden while we are alive.
## Sits under our own player and listens to its Spectator; freed on the server and on other players.

# Declaring Default/Const variables
const WATCHING_TEXT := "Spectating %s" # the top line, with the watched player's name
const NOBODY_TEXT := "Nobody left to watch" # the top line when everyone is dead
const NEXT_TEXT := "Left click: next / Right click: back" # the hint line

# Getting References for everyone in the scene
@onready var _panel: PanelContainer = %SpectatePanel # the box, hidden while alive
@onready var _label: Label = %SpectateLabel # who we watch
@onready var _hint: Label = %SpectateHint # how to switch

# Declaring tracking variables
var _spectator: Spectator # our player's spectating camera


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# the server has no screen, and other players' HUDs aren't ours to show
	if HighLevelNetworkHandler.is_server_launch() or not is_multiplayer_authority():
		queue_free()
		return

	_panel.visible = false
	_spectator = get_parent().get_node_or_null("Spectator") as Spectator
	# Guard case for a player without a spectating camera
	if _spectator == null:
		return
	_spectator.target_changed.connect(_on_target_changed)
	Life.of(get_parent()).dead_changed.connect(_on_dead_changed)


func text() -> String:
	## This function gives what the HUD says right now ("" while hidden), for tests
	if not _panel.visible:
		return ""
	if not _hint.visible:
		return _label.text
	return _label.text + "\n" + _hint.text


func _on_target_changed(target_name: String) -> void:
	## This function shows who we watch now
	# target_name: their username ("" for nobody)
	_panel.visible = _spectator.spectating
	_label.text = WATCHING_TEXT % target_name if target_name != "" else NOBODY_TEXT
	_hint.text = NEXT_TEXT
	_hint.visible = target_name != ""


func _on_dead_changed(dead: bool) -> void:
	## This function hides the HUD when our player comes back to life
	# dead: true when we just died
	if not dead:
		_panel.visible = false
