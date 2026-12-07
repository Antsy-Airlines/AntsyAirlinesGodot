class_name CinematicSkipVote
extends Node
## Cinematic skip vote: while the takeoff, landing or crash cinematic plays (the game loop's TAKEOFF / LANDING /
## GAME_OVER), a player can press skip_cutscene to vote to skip it. The server counts one vote per player per
## cinematic, and only when every connected player has voted does it tell everyone to skip: each screen jumps its
## cinematic to the last frame and lets it end the normal way. After the landing or crash the server's game loop shows the results right after;
## after the takeoff the server's game loop skips the takeoff itself, so the round goes straight to FLYING.
## Players leaving mid-vote lower the total (the rest may then all have voted). Votes reset with every cinematic
## (every game loop phase change closes the vote, and a skippable phase opens a fresh one).
## The game loop adds this as its child "SkipVote" on every computer (the RPCs need the same path everywhere).

signal votes_changed(count: int, total: int) # everyone: the server counted a vote, or the crew changed
signal skipped # everyone: the whole crew voted, so the cinematic jumps to its end

# Declaring Default/Const variables
const ACTION := Cutscene.SKIP_ACTION # the input action that votes (Space)
const VOTE_DELAY := 0.5 # seconds after a cinematic starts before our key counts (a jump pressed as the flight ends isn't a vote)
const HUD_SCENE := "res://scenes/ui/skip_vote_hud.tscn" # the "Press SPACE to skip  n/N" prompt

# Getting References for everyone in the scene
var game_loop: GameLoopManager # the game loop whose cinematics this skips (set before it is added)

# Declaring tracking variables
var open := false # every computer: a skippable cinematic is playing, so votes count
var votes := 0 # every computer: votes the server counted for this cinematic
var total := 0 # every computer: players who must vote (everyone connected)
var has_voted := false # our computer: true once we voted for this cinematic
var is_skipped := false # every computer: true once the whole crew voted and this cinematic was skipped
var open_for := 0.0 # our computer: seconds since this cinematic started
var _voters: Array[int] = [] # server: who voted for this cinematic
var _gone: Array[int] = [] # server: players who left during this cinematic (their node can stay a moment)
var _skip_sent := false # server: true once the skip went out for this cinematic
var _scene: Node # server: the scene the players live in, watched for players coming and going during a vote


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	if game_loop != null:
		game_loop.phase_changed.connect(_on_game_loop_phase)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)

	var hud := (load(HUD_SCENE) as PackedScene).instantiate() as SkipVoteHud
	hud.skip_vote = self
	add_child(hud)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	if open:
		open_for += delta


# Called for input nothing else used.
func _unhandled_input(event: InputEvent) -> void:
	# Guard case for anything but a fresh press of the skip key
	if not event.is_action_pressed(ACTION):
		return

	# Guard case for no vote to give right now (or the cinematic only just started)
	if not can_vote() or open_for < VOTE_DELAY:
		return

	request_skip()
	get_viewport().set_input_as_handled()


func can_vote() -> bool:
	## This function says if our computer can vote now: a skippable cinematic plays, not skipped yet, and we haven't voted
	return open and not is_skipped and not has_voted and not HighLevelNetworkHandler.is_server_launch()


func request_skip() -> void:
	## This function votes to skip the cinematic playing now (our computer), and asks the server to count it
	# Guard case for no vote to give
	if not can_vote():
		return

	has_voted = true
	Sfx.play_ui(&"skip_vote")
	_request_skip.rpc_id(1)


func request_state() -> void:
	## This function asks the server for the votes so far (a late joiner arriving during a cinematic)
	# Guard case for the server, which has them already
	if multiplayer.is_server():
		return
	_request_state.rpc_id(1)


static func key_name() -> String:
	## This function gives the name of the skip key, like "SPACE", for the prompt
	return Cutscene.skip_key_name()


func register_vote(id: int) -> void:
	## This function counts one player's vote, then skips if everyone has voted (server only)
	# id: the player who voted
	# Guard case for clients, or no cinematic to skip
	if not multiplayer.is_server() or not open or _skip_sent:
		return

	# Guard case for someone who isn't a connected player, or voted already
	if not crew_ids().has(id) or _voters.has(id):
		return

	_voters.append(id)
	_recount()


func crew_ids() -> Array[int]:
	## This function gives the players who must vote: every player in the scene who hasn't left (server)
	var ids: Array[int] = []
	var scene := get_tree().current_scene
	# Guard case for no scene
	if scene == null:
		return ids

	for node in scene.get_children():
		if node is CharacterBody3D and not node.is_queued_for_deletion():
			var id := str(node.name).to_int()
			if id > 0 and not _gone.has(id):
				ids.append(id)
	return ids


# ---------------- opening and closing the vote ----------------

static func is_skippable_phase(game_phase: int) -> bool:
	## This function says if the game loop phase plays a cinematic the crew can vote to skip
	# game_phase: the game loop's Phase
	return game_phase in [GameLoopManager.Phase.TAKEOFF, GameLoopManager.Phase.LANDING, GameLoopManager.Phase.GAME_OVER]


func _on_game_loop_phase(next_phase: int, _round_number: int) -> void:
	## This function closes the vote when the game loop moves on, and opens a fresh one when the takeoff, landing or
	## crash cinematic starts (so takeoff votes never carry over to the landing or crash)
	# next_phase: the game loop's new Phase
	# _round_number: which round (unused)
	if open:
		_close_vote()
	if is_skippable_phase(next_phase):
		_open_vote()


func _open_vote() -> void:
	## This function starts a fresh vote for the cinematic that just started
	open = true
	has_voted = false
	is_skipped = false
	open_for = 0.0

	# Guard case for clients: the server counts, and sends the first count
	if not multiplayer.is_server():
		return

	_voters.clear()
	_gone.clear()
	_skip_sent = false
	_watch_scene(get_tree().current_scene)
	_recount()


func _close_vote() -> void:
	## This function ends the vote once the cinematic is over (the results are up, or the round ended)
	open = false
	has_voted = false
	votes = 0
	total = 0
	_voters.clear()
	_gone.clear()
	_watch_scene(null)
	votes_changed.emit(votes, total)


func _watch_scene(scene: Node) -> void:
	## This function follows players joining and leaving the scene during a vote (server), or stops following
	# scene: the scene to watch (null stops)
	if is_instance_valid(_scene):
		if _scene.child_entered_tree.is_connected(_on_scene_child_entered):
			_scene.child_entered_tree.disconnect(_on_scene_child_entered)
		if _scene.child_exiting_tree.is_connected(_on_scene_child_exiting):
			_scene.child_exiting_tree.disconnect(_on_scene_child_exiting)
	_scene = scene
	if scene != null:
		scene.child_entered_tree.connect(_on_scene_child_entered)
		scene.child_exiting_tree.connect(_on_scene_child_exiting)


func _on_scene_child_entered(node: Node) -> void:
	## This function counts a player who joined during the vote (server): they must vote too
	# node: what was added to the scene
	if node is CharacterBody3D:
		_recount.call_deferred()


func _on_scene_child_exiting(node: Node) -> void:
	## This function drops a player who left during the vote (server): the rest may all have voted now
	# node: what is leaving the scene
	if node is CharacterBody3D:
		_drop_player(str(node.name).to_int())


func _on_peer_disconnected(id: int) -> void:
	## This function drops a player whose connection closed during the vote (server; their node may go a moment later)
	# id: the peer who left
	if multiplayer.is_server():
		_drop_player(id)


func _drop_player(id: int) -> void:
	## This function takes a player out of the vote and recounts (server)
	# id: the player who left
	# Guard case for no vote going on
	if not open or _skip_sent:
		return
	if not _gone.has(id):
		_gone.append(id)
	_recount()


func _recount() -> void:
	## This function tells everyone the count, and skips once every remaining player has voted (server)
	# Guard case for no vote going on (a deferred recount after the vote closed), skipped already, or leaving the tree
	if not open or _skip_sent or not is_inside_tree():
		return

	var crew := crew_ids()
	_voters.assign(_voters.filter(func(id: int) -> bool: return crew.has(id)))
	_set_skip_votes.rpc(_voters.size(), crew.size())

	# Guard case for someone still to vote (or nobody left to)
	if crew.is_empty() or _voters.size() < crew.size():
		return
	_skip_sent = true
	_set_skip.rpc()


# ---------------- network ----------------

@rpc("any_peer", "call_local", "reliable")
func _request_skip() -> void:
	## This function runs on the server when a player votes to skip
	# Guard case for not being the server
	if not multiplayer.is_server():
		return
	register_vote(_sender_id())


@rpc("authority", "call_local", "reliable")
func _set_skip_votes(count: int, crew_size: int) -> void:
	## This function runs on everyone when the server counted the votes
	# count: votes so far
	# crew_size: players who must vote
	votes = count
	total = crew_size
	votes_changed.emit(votes, total)


@rpc("authority", "call_local", "reliable")
func _set_skip() -> void:
	## This function runs on everyone when the whole crew voted: the cinematic jumps to its end
	# Guard case for no cinematic playing here, or skipped already
	if not open or is_skipped:
		return
	is_skipped = true
	skipped.emit()


@rpc("any_peer", "call_remote", "reliable")
func _request_state() -> void:
	## This function runs on the server when a late joiner arrives during a cinematic and asks for the votes
	# Guard case for not being the server
	if not multiplayer.is_server():
		return
	_apply_state.rpc_id(multiplayer.get_remote_sender_id(), _voters.size(), crew_ids().size(), _skip_sent)


@rpc("authority", "call_remote", "reliable")
func _apply_state(count: int, crew_size: int, was_skipped: bool) -> void:
	## This function runs on a late joiner with the votes so far (nothing jumps: a late joiner sees the dark transition
	## instead of the landing or crash, and the rest of the takeoff camera)
	# count: votes so far
	# crew_size: players who must vote
	# was_skipped: true if the crew already skipped this cinematic
	votes = count
	total = crew_size
	is_skipped = was_skipped
	votes_changed.emit(votes, total)


func _sender_id() -> int:
	## This function gives who sent the RPC running now (us, when we are the server and called it ourselves)
	var id := multiplayer.get_remote_sender_id()
	return id if id != 0 else multiplayer.get_unique_id()
