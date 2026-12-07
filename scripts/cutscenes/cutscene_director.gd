class_name CutsceneDirector
extends Node3D
## Cutscene director: plays a Cutscene (camera shots or a motion) with its own cinematic camera, fading in and out
## through black, and is the one place that handles what every cutscene needs on this computer:
## - locks our player (PlayerLock) while it plays, and lets go after (unless the cutscene keeps them locked),
## - hides every HUD in the HIDE_GROUP group and pauses its input, then puts them back as they were,
## - shows "Press SPACE to skip" for a LOCAL-skippable cutscene and skips it on that key (a CREW_VOTE one is skipped
##   by the crew's CinematicSkipVote, which calls skip_to_end(); a NONE one can't be skipped).
## HUDs that manage their own visibility ask CutsceneDirector.is_playing() instead of looking the director up.
## Purely local: nothing here is networked.

signal cutscene_started # a cutscene took the screen
signal cutscene_finished # the cutscene is over and the gameplay camera is back (or the screen stays black)

# Declaring Default/Const variables
const HIDE_GROUP := &"cutscene_hidden" # HUDs in this group are hidden while a cutscene plays
const SKIP_DELAY := 0.5 # seconds after a cutscene starts before the skip key counts (a key held from gameplay isn't a skip)
const SKIP_TEXT := "Press %s to skip" # the LOCAL skip prompt, with the key name

@export_range(0.0, 2.0, 0.05) var fade_seconds := 0.45 # seconds for each fade to or from black

# Getting References for everyone in the scene
@onready var cinematic_camera: Camera3D = $CinematicCamera # the camera every cutscene looks through
@onready var fade_rect: ColorRect = $FadeLayer/Blackout # the black fade
@onready var caption: Label = $CaptionLayer/Caption # the line under the shot
@onready var skip_panel: Control = %SkipPanel # the LOCAL skip prompt
@onready var skip_label: Label = %SkipLabel # its text

# Declaring tracking variables
static var _current: CutsceneDirector # the director playing right now (null or freed when none)
var playing := false # true while a cutscene plays
var _cutscene: Cutscene # the cutscene playing now (null when none)
var _previous_camera: Camera3D # the camera to give the view back to
var _previous_mouse_mode: Input.MouseMode # the mouse mode to put back
var _skip_requested := false # true once skip_to_end() asked the running cutscene to jump to its end
var _played_for := 0.0 # seconds since the cutscene started
var _lock := PlayerLock.new() # keeps our player still while a cutscene plays
var _hidden_ui: Dictionary = {} # HUD node -> was it visible before the cutscene hid it
var _paused_ui_inputs: Dictionary = {} # HUD node -> was it taking input before the cutscene paused it


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	UiStyles.fade(fade_rect) # dithered steps in the pixel look
	fade_rect.modulate.a = 0.0
	caption.visible = false
	skip_panel.visible = false
	set_process(false)


# Called when the node leaves the scene tree.
func _exit_tree() -> void:
	# putting everything back when the director goes away mid-cutscene (or after one that kept the player locked)
	_restore_hidden_ui()
	_lock.unlock()
	if _current == self:
		_current = null


# Called every frame while a cutscene plays. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	_played_for += delta
	skip_panel.visible = can_skip_locally()


# Called for input nothing else used.
func _unhandled_input(event: InputEvent) -> void:
	# Guard case for anything but a fresh press of the skip key
	if not event.is_action_pressed(Cutscene.SKIP_ACTION):
		return

	# Guard case for a cutscene we can't skip on our own (or one that only just started)
	if not can_skip_locally():
		return

	skip_to_end()
	get_viewport().set_input_as_handled()


static func is_playing() -> bool:
	## This function says if any cutscene has the screen on this computer right now (for HUDs that hide themselves)
	return is_instance_valid(_current) and _current.playing


func skip_mode() -> int:
	## This function gives how the cutscene playing now can be skipped (Cutscene.Skip.NONE when none plays)
	return _cutscene.skip if playing and _cutscene != null else Cutscene.Skip.NONE


func can_skip_locally() -> bool:
	## This function says if our skip key would skip the cutscene playing now
	return skip_mode() == Cutscene.Skip.LOCAL and not _skip_requested and _played_for >= SKIP_DELAY


# ---------------- making shots ----------------

func make_shot(focus: Node3D, from_offset: Vector3, to_offset: Vector3, duration: float, title: String = "", hold: float = 0.3) -> Dictionary:
	## This function makes a shot looking at a node, with the camera's offsets in world space
	# focus: what the camera looks at
	# from_offset: where the camera starts, from the focus (world space)
	# to_offset: where the camera ends, from the focus (world space)
	# duration: seconds for the move
	# title: caption under the shot
	# hold: seconds to stay at the end
	return make_point_shot(focus.global_position, from_offset, to_offset, duration, title, hold)


func make_point_shot(point: Vector3, from_offset: Vector3, to_offset: Vector3, duration: float, title: String = "", hold: float = 0.3) -> Dictionary:
	## This function makes a shot looking at a point in the world, with the camera's offsets in world space
	# point: what the camera looks at (world space)
	# from_offset: where the camera starts, from the point (world space; not straight above or below it)
	# to_offset: where the camera ends, from the point (world space; not straight above or below it)
	# duration: seconds for the move
	# title: caption under the shot
	# hold: seconds to stay at the end
	var a := Transform3D(Basis(), point + from_offset).looking_at(point, Vector3.UP)
	var b := Transform3D(Basis(), point + to_offset).looking_at(point, Vector3.UP)
	return {"from": a, "to": b, "duration": duration, "hold": hold, "title": title}


func make_local_shot(frame: Node3D, focus: Vector3, from_offset: Vector3, to_offset: Vector3, duration: float, title: String = "", hold: float = 0.3) -> Dictionary:
	## This function makes a shot measured in a node's own space (e.g. the plane's), so it stays framed however
	## that node is placed or turned
	# frame: the node whose space the points are in
	# focus: what the camera looks at (frame space)
	# from_offset: where the camera starts, from the focus (frame space)
	# to_offset: where the camera ends, from the focus (frame space)
	# duration: seconds for the move
	# title: caption under the shot
	# hold: seconds to stay at the end
	var space := frame.global_transform.orthonormalized()
	var point := space * focus
	var a := Transform3D(Basis(), space * (focus + from_offset)).looking_at(point, Vector3.UP)
	var b := Transform3D(Basis(), space * (focus + to_offset)).looking_at(point, Vector3.UP)
	return {"from": a, "to": b, "duration": duration, "hold": hold, "title": title}


# ---------------- playing ----------------

func play(cutscene: Cutscene) -> void:
	## This function plays a cutscene to its end (or its skip); await it to know when the gameplay camera is back
	# cutscene: what to play, and its rules
	# Guard case for another cutscene playing, or nothing to play
	if playing or cutscene == null or cutscene.is_empty():
		return

	playing = true
	_current = self
	_cutscene = cutscene
	_skip_requested = false
	_played_for = 0.0
	_previous_camera = get_viewport().get_camera_3d()
	_previous_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if cutscene.lock_player:
		_lock.lock(_my_player())
	_hide_ui()
	set_process(true)
	cutscene_started.emit()

	if cutscene.is_motion():
		await _run_motion(cutscene.seconds, cutscene.frame_update)
	else:
		await _run_shots(cutscene.shots)

	# Guard case for the director going away mid-cutscene (_exit_tree put everything back)
	if not is_inside_tree():
		playing = false
		return

	# fading to black before giving the view back, so the camera change isn't seen
	caption.visible = false
	skip_panel.visible = false
	set_process(false)
	await _fade_to(1.0)
	if not cutscene.leave_black:
		if is_instance_valid(_previous_camera) and _previous_camera != cinematic_camera:
			_previous_camera.make_current()
		await _fade_to(0.0)

	Input.mouse_mode = _previous_mouse_mode
	if not cutscene.keep_locked:
		_lock.unlock()
	_restore_hidden_ui()
	_skip_requested = false
	_cutscene = null
	playing = false
	cutscene_finished.emit()


func skip_to_end() -> void:
	## This function jumps the running cutscene to its end: a motion to its last frame, shots past the last one; it
	## then ends the normal way (fade out, camera back, cutscene_finished), so whoever waits for it cleans up exactly
	## as after a full run
	# Guard case for nothing playing
	if not playing:
		return
	_skip_requested = true


func reveal_after_transition() -> void:
	## This function fades in from black (after the game loop switched scenes while the screen was black)
	await _fade_to(0.0)


func _run_shots(shots: Array[Dictionary]) -> void:
	## This function moves the camera through each shot, fading through black between them
	# shots: the shots, in order
	fade_rect.modulate.a = 1.0
	cinematic_camera.global_transform = shots[0]["from"]
	cinematic_camera.make_current()
	await _fade_to(0.0)

	for i in range(shots.size()):
		# Guard case for a skip, or the director going away
		if _skip_requested or not is_inside_tree():
			return

		var shot: Dictionary = shots[i]
		if i > 0:
			await _fade_to(1.0)
			cinematic_camera.global_transform = shot["from"]
			await _fade_to(0.0)

		caption.text = str(shot.get("title", ""))
		caption.visible = not caption.text.is_empty()

		var duration := maxf(float(shot.get("duration", 2.0)), 0.01) # seconds for the move
		var move := create_tween()
		move.set_trans(Tween.TRANS_SINE)
		move.set_ease(Tween.EASE_IN_OUT)
		move.tween_property(cinematic_camera, "global_transform", shot["to"], duration)
		await _wait_or_skip(duration)
		move.kill()
		await _wait_or_skip(maxf(float(shot.get("hold", 0.0)), 0.0))


func _run_motion(seconds: float, frame_update: Callable) -> void:
	## This function calls the motion's update every frame with the progress, until it ends or is skipped
	# seconds: how long it lasts
	# frame_update: places the camera for a progress (0..1)
	fade_rect.modulate.a = 1.0
	cinematic_camera.make_current()
	caption.visible = true
	frame_update.call(0.0)
	await _fade_to(0.0)

	var duration: float = maxf(seconds, 0.01) # seconds
	var started_at: int = Time.get_ticks_usec() # when the motion started (µs)
	var elapsed: float = 0.0 # seconds into the motion
	while elapsed < duration and is_inside_tree() and not _skip_requested:
		await get_tree().process_frame
		elapsed = minf(float(Time.get_ticks_usec() - started_at) / 1000000.0, duration)
		frame_update.call(elapsed / duration)
	# a skip lands on the last frame, the same one a full run ends on
	if _skip_requested and elapsed < duration and is_inside_tree():
		frame_update.call(1.0)


func _wait_or_skip(seconds: float) -> void:
	## This function waits a while, cut short by a skip (or the director leaving the tree)
	# seconds: how long to wait
	var started_at: int = Time.get_ticks_usec() # when the wait started (µs)
	while is_inside_tree() and not _skip_requested and float(Time.get_ticks_usec() - started_at) / 1000000.0 < seconds:
		await get_tree().process_frame


func _fade_to(alpha: float) -> void:
	## This function fades the black overlay to an alpha
	# alpha: 1 for black, 0 for clear
	if fade_seconds <= 0.0 or not is_inside_tree():
		fade_rect.modulate.a = alpha
		return
	var fade := create_tween()
	fade.tween_property(fade_rect, "modulate:a", alpha, fade_seconds)
	await fade.finished


# ---------------- our player and the HUD ----------------

func _my_player() -> CharacterBody3D:
	## This function finds our own player (null before it spawns, or in a scene without players)
	var scene := get_tree().current_scene
	# Guard case for no current scene
	if scene == null:
		return null
	return scene.get_node_or_null(str(multiplayer.get_unique_id())) as CharacterBody3D


func _lock_player() -> void:
	## This function stops our player moving, looking around and interacting (what play() does for a cutscene)
	_lock.lock(_my_player())


func _unlock_player() -> void:
	## This function gives our player back what they had before the lock
	_lock.unlock()


func _hide_ui() -> void:
	## This function hides every HUD in HIDE_GROUP and pauses its input, remembering both
	for node in get_tree().get_nodes_in_group(HIDE_GROUP):
		if not _hidden_ui.has(node):
			_hidden_ui[node] = bool(node.get("visible"))
		node.set("visible", false)
		if not _paused_ui_inputs.has(node):
			_paused_ui_inputs[node] = node.is_processing_unhandled_input()
		node.set_process_unhandled_input(false)
	skip_label.text = SKIP_TEXT % Cutscene.skip_key_name()


func _restore_hidden_ui() -> void:
	## This function shows the HUDs again the way they were before the cutscene
	for node in _hidden_ui.keys():
		if is_instance_valid(node) and node.is_inside_tree():
			node.set("visible", _hidden_ui[node])
	for node in _paused_ui_inputs.keys():
		if is_instance_valid(node) and node.is_inside_tree():
			node.set_process_unhandled_input(_paused_ui_inputs[node])
	_hidden_ui.clear()
	_paused_ui_inputs.clear()
