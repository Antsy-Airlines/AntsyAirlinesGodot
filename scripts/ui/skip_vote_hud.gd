class_name SkipVoteHud
extends CanvasLayer
## Skip vote prompt: "Press SPACE to skip  1/3" at the top of the screen while the takeoff, landing or crash
## cinematic plays, then "Voted to skip  1/3" once we voted, counting up as the crew votes. Hidden once the cinematic
## was skipped.
## Reads everything from the CinematicSkipVote that adds it; no networking of its own. Frees itself on a server.

# Declaring Default/Const variables
const PROMPT_TEXT := "Press %s to skip" # before we vote, with the key name
const VOTED_TEXT := "Voted to skip" # after we voted
const COUNT_TEXT := "  %d/%d" # votes of players, added once the server sent a count

@export var skip_vote: CinematicSkipVote # the vote this shows

# Getting References for everyone in the scene
@onready var _panel: Control = %SkipPanel # the whole prompt, hidden unless a skippable cinematic plays
@onready var _label: Label = %SkipLabel # "Press SPACE to skip  1/3"


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# the server has no screen
	if HighLevelNetworkHandler.is_server_launch():
		set_process(false) # _process would still run once before the free
		queue_free()
		return
	_panel.visible = false


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(_delta: float) -> void:
	var shown := skip_vote != null and skip_vote.open and not skip_vote.is_skipped
	_panel.visible = shown
	# Guard case for nothing to show
	if not shown:
		return
	_label.text = prompt_text()


func prompt_text() -> String:
	## This function gives the prompt's line for the vote as it stands
	# Guard case for no vote to show
	if skip_vote == null:
		return ""

	var line := VOTED_TEXT if skip_vote.has_voted else PROMPT_TEXT % CinematicSkipVote.key_name()
	if skip_vote.total > 0:
		line += COUNT_TEXT % [skip_vote.votes, skip_vote.total]
	return line
