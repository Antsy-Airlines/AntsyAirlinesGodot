extends Node
## Autoload (Sfx): named sound slots artists fill by dropping a file in. `Sfx.play(&"crate_pickup", pos)` plays
## res://assets/sfx/crate_pickup.ogg (or .wav, .mp3) at a spot in the world; `Sfx.play_ui(&"ui_click")` plays one
## that isn't anywhere in particular; `Sfx.loop(&"cabin_noise", node)` keeps one going on a node until `Sfx.stop`.
## One-shot players are pooled and taken over when every one is busy, so a kept one-shot player is stopped with
## `Sfx.stop_if_playing(player, slot)` or `Sfx.fade_out(player, slot, seconds)`, which leave it alone once it moved on.
## A slot with no file yet stays silent (one verbose print the first time), so code can call slots before the sound
## exists. Lookups are cached. Silent on a dedicated server.
## Sounds are local: callers play them where every computer already shows a result (`_set_*` RPCs with call_local),
## never in server-only code, so everyone hears them. The slot list is in assets/sfx/README.md.
## Every UI button (BaseButton) clicks with `ui_click` when pressed; set the meta `no_click` on one to keep it quiet.

# Declaring Default/Const variables
const BASE_DIR := "res://assets/sfx" # where the slot files live
const EXTENSIONS: Array[String] = ["ogg", "wav", "mp3"] # file types tried for a slot, in this order
const POOL_SIZE := 16 # positional players shared by every one-shot sound
const UI_POOL_SIZE := 4 # non-positional players shared by every one-shot sound
const CLICK_SLOT := &"ui_click" # played by every UI button press
const NO_CLICK_META := &"no_click" # meta on a button that shouldn't click
const FADE_OUT_DB := -60.0 # decibels a fade_out() ends at, quiet enough to stop without a click

# Declaring tracking variables
var base_dir: String = BASE_DIR: set = set_base_dir # where slot files are looked for (tests point it elsewhere)
var _streams: Dictionary = {} # slot -> its AudioStream, or null when it has no file (cache)
var _pool: Array[SoundCuePlayer] = [] # positional players, reused
var _ui_pool: Array[AudioStreamPlayer] = [] # non-positional players, reused
var _next: int = 0 # the positional player to take over when every one is busy
var _next_ui: int = 0 # the non-positional player to take over when every one is busy
var _silent: bool = false # true on a dedicated server: nobody there to hear anything


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	_silent = HighLevelNetworkHandler.is_server_launch()
	# Guard case for a dedicated server: no players needed
	if _silent:
		return

	for i in POOL_SIZE:
		var player = SoundCuePlayer.new()
		player.name = "Sound%d" % i
		_pool.append(player)
		add_child(player)
	for i in UI_POOL_SIZE:
		var player = AudioStreamPlayer.new()
		player.name = "UiSound%d" % i
		_ui_pool.append(player)
		add_child(player)

	# clicking on every button, the ones already there and every one added later
	get_tree().node_added.connect(_on_node_added)
	for button in get_tree().root.find_children("*", "BaseButton", true, false):
		_on_node_added(button)


func set_base_dir(dir: String) -> void:
	## This function changes where slot files are looked for and forgets what was found before
	# dir: a res:// folder
	base_dir = dir
	_streams.clear()


func play(slot: StringName, pos: Vector3, volume_db: float = 0.0) -> AudioStreamPlayer3D:
	## This function plays a slot once at a spot in the world
	# slot: the sound's name (its file name without the extension)
	# pos: where it comes from (global)
	# volume_db: louder or quieter than the file
	# returns: the player it plays on, or null if it stays silent
	var stream = stream_for(slot)
	# Guard case for a server, or a slot with no file yet
	if _silent or stream == null:
		return null

	var player = _free_player()
	player.global_position = pos
	player.volume_db = volume_db
	player.play_cue(stream)
	return player


func play_ui(slot: StringName, volume_db: float = 0.0) -> AudioStreamPlayer:
	## This function plays a slot once, not from anywhere in particular (menus, beeps, cinematics)
	# slot: the sound's name (its file name without the extension)
	# volume_db: louder or quieter than the file
	# returns: the player it plays on, or null if it stays silent
	var stream = stream_for(slot)
	# Guard case for a server, or a slot with no file yet
	if _silent or stream == null:
		return null

	var player = _free_ui_player()
	player.stream = stream
	player.volume_db = volume_db
	player.play()
	return player


func loop(slot: StringName, node: Node3D, volume_db: float = 0.0) -> AudioStreamPlayer3D:
	## This function keeps a slot playing on a node, over and over, until stop() (it goes when the node goes)
	# slot: the sound's name (its file name without the extension)
	# node: what it comes from (and follows)
	# volume_db: louder or quieter than the file
	# returns: the player to pass to stop(), or null if it stays silent
	var stream = stream_for(slot)
	# Guard case for a server, a slot with no file yet, or nothing to play it on
	if _silent or stream == null or not is_instance_valid(node):
		return null

	var player = SoundCuePlayer.new()
	player.name = "Loop_%s" % slot
	player.volume_db = volume_db
	node.add_child(player)
	player.finished.connect(player.play) # starts over even if the file wasn't imported as a loop
	player.play_cue(stream)
	return player


func stop(player: Node) -> void:
	## This function stops a sound from loop() and throws its player away
	# player: what loop() returned (null is fine)
	# Guard case for a loop that never started, or is already gone
	if not is_instance_valid(player):
		return
	player.queue_free()


func is_playing(player: Node, slot: StringName) -> bool:
	## This function says if a kept one-shot player still plays a slot (a busy pool hands its players to new sounds)
	# player: what play() or play_ui() returned (null is fine)
	# slot: the sound it was started with
	var stream = stream_for(slot) # the slot's sound (null when it has no file)
	return stream != null and is_instance_valid(player) and player.playing and player.stream == stream


func stop_if_playing(player: Node, slot: StringName) -> void:
	## This function stops a kept one-shot player, unless it already moved on to another sound
	# player: what play() or play_ui() returned (null is fine)
	# slot: the sound it was started with
	# Guard case for a sound that is over, or a player reused for something else
	if not is_playing(player, slot):
		return
	player.stop()


func fade_out(player: Node, slot: StringName, seconds: float) -> void:
	## This function fades a kept one-shot player down to FADE_OUT_DB and stops it, then puts its volume back for the
	## next sound; it leaves the player alone if it moves on to another sound meanwhile
	# player: what play() or play_ui() returned (null is fine)
	# slot: the sound it was started with
	# seconds: how long the fade takes (0 stops it right away)
	# Guard case for a sound that is over, or a player reused for something else
	if not is_playing(player, slot):
		return
	# Guard case for no time to fade
	if seconds <= 0.0:
		player.stop()
		return

	var stream: AudioStream = player.stream # what it plays now (a different stream means it moved on)
	var start_db: float = player.volume_db # decibels before the fade, put back afterwards
	var fade = create_tween() # runs on this autoload, so it outlives whoever asked for it
	fade.tween_method(_fade_step.bind(player, stream), start_db, FADE_OUT_DB, seconds)
	fade.tween_callback(_end_fade.bind(player, stream, start_db))


func has_slot(slot: StringName) -> bool:
	## This function says if a slot has a file
	# slot: the sound's name
	return stream_for(slot) != null


func stream_for(slot: StringName) -> AudioStream:
	## This function finds a slot's sound, once; later calls use the cached answer
	# slot: the sound's name (its file name without the extension)
	# returns: the sound, or null if no file is there yet
	if _streams.has(slot):
		return _streams[slot]

	var found: AudioStream = null
	for ext in EXTENSIONS:
		var path = "%s/%s.%s" % [base_dir, slot, ext]
		if ResourceLoader.exists(path):
			found = load(path) as AudioStream
			break
	if found == null:
		print_verbose("Sfx: slot '%s' has no file yet (%s/%s.ogg, .wav or .mp3)" % [slot, base_dir, slot])
	_streams[slot] = found
	return found


func _on_node_added(node: Node) -> void:
	## This function makes a new UI button click when pressed
	# node: any node that just joined the tree
	# Guard case for anything that isn't a button
	if not node is BaseButton:
		return

	var click = _on_button_pressed.bind(node) # the button's click (bound to it)
	# Guard case for a button that is already hooked up (it was moved, so it joined the tree again)
	if node.pressed.is_connected(click):
		return
	node.pressed.connect(click)


func _on_button_pressed(button: BaseButton) -> void:
	## This function plays the click for a pressed button
	# button: the button that was pressed
	# Guard case for a button that opts out
	if button.has_meta(NO_CLICK_META):
		return
	play_ui(CLICK_SLOT)


func _fade_step(volume_db: float, player, stream: AudioStream) -> void:
	## This function sets one step of a fade_out() on its player, while the player still plays the faded sound
	# volume_db: decibels for this step
	# player: the faded player (untyped: it may have been freed)
	# stream: the sound being faded
	# Guard case for a player that went away or moved on to another sound
	if not is_instance_valid(player) or player.stream != stream:
		return
	player.volume_db = volume_db


func _end_fade(player, stream: AudioStream, volume_db: float) -> void:
	## This function stops a faded player and puts its volume back, while it still plays the faded sound
	# player: the faded player (untyped: it may have been freed)
	# stream: the sound that was faded
	# volume_db: decibels to put back for the player's next sound
	# Guard case for a player that went away or moved on to another sound
	if not is_instance_valid(player) or player.stream != stream:
		return
	player.stop()
	player.volume_db = volume_db


func _free_player() -> SoundCuePlayer:
	## This function gives a positional player that isn't busy, or takes over the oldest one
	for player in _pool:
		if not player.playing:
			return player
	_next = (_next + 1) % _pool.size()
	return _pool[_next]


func _free_ui_player() -> AudioStreamPlayer:
	## This function gives a non-positional player that isn't busy, or takes over the oldest one
	for player in _ui_pool:
		if not player.playing:
			return player
	_next_ui = (_next_ui + 1) % _ui_pool.size()
	return _ui_pool[_next_ui]
