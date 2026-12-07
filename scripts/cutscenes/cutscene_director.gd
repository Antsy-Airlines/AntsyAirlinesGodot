class_name CutsceneDirector
extends Node3D

signal cutscene_started
signal cutscene_finished

@export_range(0.0, 2.0, 0.05) var fade_seconds := 0.45

@onready var cinematic_camera: Camera3D = $CinematicCamera
@onready var fade_rect: ColorRect = $FadeLayer/Blackout
@onready var caption: Label = $CaptionLayer/Caption

var playing := false
var _previous_camera: Camera3D
var _previous_mouse_mode: Input.MouseMode
var _skip_requested := false # true once skip_to_end() asked the running play_motion to jump to its last frame


func _ready() -> void:
	UiStyles.fade(fade_rect) # dithered steps in the pixel look
	fade_rect.modulate.a = 0.0
	caption.visible = false


func make_shot(focus: Node3D, from_offset: Vector3, to_offset: Vector3, duration: float, title: String = "", hold: float = 0.3) -> Dictionary:
	# Camera offsets are in world coordinates. The camera looks at the supplied node.
	var point := focus.global_position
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


func play_shots(shots: Array[Dictionary], leave_black: bool = false) -> void:
	if playing or shots.is_empty():
		return

	playing = true
	_previous_camera = get_viewport().get_camera_3d()
	_previous_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	cutscene_started.emit()

	fade_rect.modulate.a = 1.0
	cinematic_camera.global_transform = shots[0]["from"]
	cinematic_camera.make_current()
	await _fade_to(0.0)

	for i in range(shots.size()):
		var shot: Dictionary = shots[i]
		if i > 0:
			await _fade_to(1.0)
			cinematic_camera.global_transform = shot["from"]
			await _fade_to(0.0)

		caption.text = str(shot.get("title", ""))
		caption.visible = not caption.text.is_empty()

		var duration := maxf(float(shot.get("duration", 2.0)), 0.01)
		var move := create_tween()
		move.set_trans(Tween.TRANS_SINE)
		move.set_ease(Tween.EASE_IN_OUT)
		move.tween_property(cinematic_camera, "global_transform", shot["to"], duration)
		await move.finished

		var hold := maxf(float(shot.get("hold", 0.0)), 0.0)
		if hold > 0.0:
			await get_tree().create_timer(hold).timeout

	caption.visible = false
	if leave_black:
		await _fade_to(1.0)
	else:
		# Fade to black before returning to gameplay, so camera changes aren't seen.
		await _fade_to(1.0)
		if is_instance_valid(_previous_camera) and _previous_camera != cinematic_camera:
			_previous_camera.make_current()
		await _fade_to(0.0)

	Input.mouse_mode = _previous_mouse_mode
	playing = false
	cutscene_finished.emit()


func skip_to_end() -> void:
	## This function jumps the running play_motion to its last frame; it then ends the normal way (fade out,
	## camera back, cutscene_finished), so whoever waits for it cleans up exactly as after a full run
	# Guard case for nothing playing
	if not playing:
		return
	_skip_requested = true


func reveal_after_transition() -> void:
	# Call after the game loop has switched scenes while the screen was black.
	await _fade_to(0.0)


func _fade_to(alpha: float) -> void:
	if fade_seconds <= 0.0:
		fade_rect.modulate.a = alpha
		return
	var fade := create_tween()
	fade.tween_property(fade_rect, "modulate:a", alpha, fade_seconds)
	await fade.finished


func play_motion(seconds: float, frame_update: Callable, leave_black: bool = false) -> void:
	# A camera/prop animation evaluated every frame. Gameplay systems never have to use this.
	# In a real match, only animate the local camera and let the server own the plane.
	if playing or not frame_update.is_valid():
		return

	playing = true
	_skip_requested = false
	_previous_camera = get_viewport().get_camera_3d()
	_previous_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	cutscene_started.emit()

	fade_rect.modulate.a = 1.0
	cinematic_camera.make_current()
	caption.visible = true
	frame_update.call(0.0)
	await _fade_to(0.0)

	var duration: float = maxf(seconds, 0.01)
	var started_at: int = Time.get_ticks_usec()
	var elapsed: float = 0.0
	while elapsed < duration and is_inside_tree() and not _skip_requested:
		await get_tree().process_frame
		elapsed = minf(float(Time.get_ticks_usec() - started_at) / 1000000.0, duration)
		frame_update.call(elapsed / duration)
	# a skip lands on the last frame, the same one a full run ends on
	if _skip_requested and elapsed < duration:
		frame_update.call(1.0)
	_skip_requested = false

	caption.visible = false
	await _fade_to(1.0)
	if not leave_black:
		if is_instance_valid(_previous_camera) and _previous_camera != cinematic_camera:
			_previous_camera.make_current()
		await _fade_to(0.0)

	Input.mouse_mode = _previous_mouse_mode
	playing = false
	cutscene_finished.emit()
