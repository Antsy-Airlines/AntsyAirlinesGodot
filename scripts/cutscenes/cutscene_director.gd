class_name CutsceneDirector
extends Node3D
## Cutscene director: plays a Cutscene (camera shots or a motion) with its own cinematic camera, fading in and out
## through black (the clip's clock already runs under each fade, so no frame is ever held still), and is the one place that handles what every cutscene needs on this computer:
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
	UiHider.keep($FadeLayer) # part of the picture: it stays while the UI is hidden (H)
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
	## This function plays a cutscene to its end (or its skip); await it to know when the gameplay camera is back.
	## Nothing pops: the gameplay view fades to black while the world keeps moving, the cutscene's prepare runs behind
	## the black, and the cutscene's clock already runs while it fades in (and still runs while it fades out)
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
	set_process(true)
	cutscene_started.emit()

	# covering the gameplay view first: it keeps moving under the fade, and the HUDs go with it
	await _fade_to(1.0)
	# Guard case for the director going away during the cover (_exit_tree put everything back)
	if not is_inside_tree():
		playing = false
		return
	_hide_ui()

	# setting the cutscene's stage behind the black; one that can't be set just hands the view back
	var ready_to_play := true # false when the cutscene's prepare called it off
	if cutscene.prepare.is_valid():
		ready_to_play = bool(cutscene.prepare.call(cutscene))
	if ready_to_play:
		cinematic_camera.make_current()
		if cutscene.is_motion():
			await _run_motion(cutscene.seconds, cutscene.frame_update)
		else:
			await _run_shots(cutscene.shots)

	# Guard case for the director going away mid-cutscene (_exit_tree put everything back)
	if not is_inside_tree():
		playing = false
		return

	# the last clip already faded to black while still moving, so the camera change isn't seen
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
	## This function moves the camera through each shot; each one fades in already moving and fades out over its end
	# shots: the shots, in order
	for shot in shots:
		# Guard case for a skip, or the director going away
		if _skip_requested or not is_inside_tree():
			return

		caption.text = str(shot.get("title", ""))
		caption.visible = not caption.text.is_empty()
		var duration := maxf(float(shot.get("duration", 2.0)), 0.01) # seconds for the move
		var hold := maxf(float(shot.get("hold", 0.0)), 0.0) # seconds resting at the end
		var from: Transform3D = shot["from"] # where the camera starts
		var to: Transform3D = shot["to"] # where the camera ends
		var total := duration + hold # seconds the shot lasts
		# easing out: the camera is already moving when the shot fades in, and settles into the hold
		var place := func(progress: float) -> void:
			var move := clampf(progress * total / duration, 0.0, 1.0) # 0..1 through the move
			cinematic_camera.global_transform = from.interpolate_with(to, sin(move * PI * 0.5))
		await _run_clip(total, place)


func _run_motion(seconds: float, frame_update: Callable) -> void:
	## This function calls the motion's update every frame with the progress, until it ends or is skipped
	# seconds: how long it lasts
	# frame_update: places the camera for a progress (0..1)
	caption.visible = true
	await _run_clip(seconds, frame_update)


func _run_clip(seconds: float, frame_update: Callable) -> void:
	## This function runs one clip (a motion, or one shot) from a black screen: its clock starts on the first frame,
	## the fade in overlaps its start and the fade out its end, so no frame on screen is ever held still. A skip fades
	## out from wherever it is (still moving), then lands on the last frame behind the black
	# seconds: how long the clip lasts
	# frame_update: places the camera (and any props) for a progress (0..1)
	var duration: float = maxf(seconds, 0.01) # seconds
	var edge: float = minf(fade_seconds, duration * 0.5) # seconds each fade takes inside the clip
	var started_at: int = Time.get_ticks_usec() # when the clip started (µs)
	var elapsed: float = 0.0 # seconds into the clip
	var skipped_at: float = -1.0 # seconds into the clip when a skip started its fade out (-1: no skip)
	var skipped_alpha: float = 0.0 # how black the screen was when the skip came
	fade_rect.modulate.a = 1.0
	frame_update.call(0.0)
	while is_inside_tree():
		await get_tree().process_frame
		# Guard case for the director going away during the frame
		if not is_inside_tree():
			return
		elapsed = float(Time.get_ticks_usec() - started_at) / 1000000.0
		if _skip_requested and skipped_at < 0.0:
			skipped_at = elapsed
			skipped_alpha = fade_rect.modulate.a
		frame_update.call(minf(elapsed / duration, 1.0))

		var fade_in: float = 1.0 - _fade_part(elapsed, edge) # black still left from the fade in
		var fade_out: float = _fade_part(elapsed - (duration - edge), edge) # black from the fade out at the end
		var alpha: float = maxf(fade_in, fade_out) # how black the screen is now
		if skipped_at >= 0.0:
			alpha = maxf(alpha, skipped_alpha + _fade_part(elapsed - skipped_at, fade_seconds))
		fade_rect.modulate.a = minf(alpha, 1.0)

		if skipped_at >= 0.0 and fade_rect.modulate.a >= 1.0:
			break
		if skipped_at < 0.0 and elapsed >= duration:
			break
	# a skip lands on the last frame, the same one a full run ends on
	if skipped_at >= 0.0 and elapsed < duration and is_inside_tree():
		frame_update.call(1.0)


static func _fade_part(seconds_in: float, seconds: float) -> float:
	## This function says how far through a fade a moment is (0 before it starts, 1 once it's done)
	# seconds_in: seconds since the fade started (negative before it)
	# seconds: how long the fade takes (0 or less: instant)
	# Guard case for an instant fade
	if seconds <= 0.0:
		return 1.0 if seconds_in >= 0.0 else 0.0
	return clampf(seconds_in / seconds, 0.0, 1.0)


func _fade_to(alpha: float) -> void:
	## This function fades the black overlay to an alpha (at once when it is already there)
	# alpha: 1 for black, 0 for clear
	# Guard case for no fade needed, or no time to fade
	if is_equal_approx(fade_rect.modulate.a, alpha) or fade_seconds <= 0.0 or not is_inside_tree():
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
