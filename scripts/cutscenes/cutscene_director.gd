class_name CutsceneDirector
extends Node3D

signal cutscene_started
signal cutscene_finished

const BAR_SHARE := 0.11 # letterbox bar height, as a share of the screen height
const BAR_MIN := 120.0 # pixels: tall enough that the bottom caption sits inside the bar
const CARD_TITLE_COLOR := Color(1, 0.88, 0.56, 1)

@export_range(0.0, 2.0, 0.05) var fade_seconds := 0.45

@onready var cinematic_camera: Camera3D = $CinematicCamera
@onready var fade_rect: ColorRect = $FadeLayer/Blackout
@onready var caption: Label = $CaptionLayer/Caption

var playing := false
var skipping := false # set by skip(): the shots still running cut short
var letterbox := 0.0: set = set_letterbox # 0 no bars .. 1 full cinema bars
var _previous_camera: Camera3D
var _previous_mouse_mode: Input.MouseMode
var _bars_layer: CanvasLayer
var _top_bar: ColorRect
var _bottom_bar: ColorRect
var _card_layer: CanvasLayer
var _card_box: VBoxContainer
var _card_title: Label
var _card_lines: Label


func _ready() -> void:
	fade_rect.modulate.a = 0.0
	caption.visible = false
	_build_letterbox()
	_build_title_card()


# ---------------- letterbox and title card ----------------

func _build_letterbox() -> void:
	# Below the fade (100) and the caption (101), above every gameplay HUD.
	_bars_layer = CanvasLayer.new()
	_bars_layer.name = "LetterboxLayer"
	_bars_layer.layer = 99
	add_child(_bars_layer)
	_top_bar = _make_bar(Control.PRESET_TOP_WIDE)
	_bottom_bar = _make_bar(Control.PRESET_BOTTOM_WIDE)
	_bars_layer.visible = false


func _make_bar(preset: Control.LayoutPreset) -> ColorRect:
	var bar := ColorRect.new()
	bar.color = Color.BLACK
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bars_layer.add_child(bar)
	bar.set_anchors_and_offsets_preset(preset)
	return bar


func bar_height() -> float:
	## Full letterbox bar height in pixels for the current screen.
	var screen_h := get_viewport().get_visible_rect().size.y
	return maxf(screen_h * BAR_SHARE, BAR_MIN)


func set_letterbox(amount: float) -> void:
	letterbox = clampf(amount, 0.0, 1.0)
	if _top_bar == null:
		return
	var h := bar_height() * letterbox
	_top_bar.offset_top = 0.0
	_top_bar.offset_bottom = h
	_bottom_bar.offset_top = -h
	_bottom_bar.offset_bottom = 0.0
	_bars_layer.visible = letterbox > 0.0


func show_letterbox(on: bool, seconds: float = 0.6) -> void:
	var bars := create_tween()
	bars.set_trans(Tween.TRANS_CUBIC)
	bars.set_ease(Tween.EASE_OUT if on else Tween.EASE_IN)
	bars.tween_property(self, "letterbox", 1.0 if on else 0.0, seconds)


func _build_title_card() -> void:
	_card_layer = CanvasLayer.new()
	_card_layer.name = "TitleCardLayer"
	_card_layer.layer = 102 # over the fade: the card shows on black
	add_child(_card_layer)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_layer.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card_box = VBoxContainer.new()
	_card_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_card_box.add_theme_constant_override("separation", 14)
	center.add_child(_card_box)
	_card_title = _card_label(64, CARD_TITLE_COLOR)
	_card_lines = _card_label(24, Color(0.92, 0.94, 0.98))
	_card_layer.visible = false


func _card_label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color.BLACK)
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	_card_box.add_child(label)
	return label


func _show_card(card: Dictionary) -> void:
	# Title card on black: fades in, holds, fades out. Cut short by skip().
	_card_title.text = str(card.get("title", ""))
	_card_lines.text = str(card.get("lines", ""))
	_card_box.modulate.a = 0.0
	_card_layer.visible = true
	var seconds := maxf(float(card.get("seconds", 2.5)), 0.6)
	var card_tween := create_tween()
	card_tween.tween_property(_card_box, "modulate:a", 1.0, 0.5)
	card_tween.tween_interval(seconds - 1.0)
	card_tween.tween_property(_card_box, "modulate:a", 0.0, 0.5)
	await _run(card_tween)
	_card_layer.visible = false


func skip() -> void:
	## Cuts the shots that are playing short; the director still fades back to the game.
	if playing:
		skipping = true


func _run(tween: Tween) -> void:
	# Like awaiting tween.finished, but returns at once on skip() (a killed tween never emits finished).
	while tween.is_valid() and tween.is_running():
		if skipping:
			tween.kill()
			return
		await get_tree().process_frame


func estimate_seconds(shots: Array[Dictionary]) -> float:
	## Roughly how long play_shots takes, fades included.
	var total := fade_seconds * 2.0 # in from black, out at the end
	for i in range(shots.size()):
		var shot: Dictionary = shots[i]
		if i > 0:
			total += fade_seconds * 2.0
		total += float(shot.get("duration", 2.0)) + float(shot.get("hold", 0.0))
		if shot.has("card"):
			total += float(shot["card"].get("seconds", 2.5))
	return total + fade_seconds # back to the game


func make_orbit(focus: Node3D, radius: float, height: float, from_deg: float, to_deg: float, duration: float, title: String = "", hold: float = 0.0) -> Dictionary:
	# A sweeping camera move around a node: from_deg/to_deg are angles around it (0 = behind, -z).
	var center := focus.global_position
	var shot := {"orbit": true, "center": center, "radius": radius, "height": height,
		"from_deg": from_deg, "to_deg": to_deg, "duration": duration, "hold": hold, "title": title}
	shot["from"] = orbit_transform(shot, 0.0)
	return shot


static func orbit_transform(shot: Dictionary, t: float) -> Transform3D:
	var angle := deg_to_rad(lerpf(float(shot["from_deg"]), float(shot["to_deg"]), t))
	var center: Vector3 = shot["center"]
	var spot := center + Vector3(sin(angle), 0.0, -cos(angle)) * float(shot["radius"]) + Vector3.UP * float(shot["height"])
	return Transform3D(Basis(), spot).looking_at(center + Vector3.UP * 2.0, Vector3.UP)


func _orbit_step(t: float, shot: Dictionary) -> void:
	cinematic_camera.global_transform = orbit_transform(shot, t)


func make_shot(focus: Node3D, from_offset: Vector3, to_offset: Vector3, duration: float, title: String = "", hold: float = 0.3) -> Dictionary:
	# Camera offsets are in world coordinates. The camera looks at the supplied node.
	var point := focus.global_position
	var a := Transform3D(Basis(), point + from_offset).looking_at(point, Vector3.UP)
	var b := Transform3D(Basis(), point + to_offset).looking_at(point, Vector3.UP)
	return {"from": a, "to": b, "duration": duration, "hold": hold, "title": title}


func play_shots(shots: Array[Dictionary], leave_black: bool = false) -> void:
	if playing or shots.is_empty():
		return

	playing = true
	_previous_camera = get_viewport().get_camera_3d()
	_previous_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	cutscene_started.emit()

	skipping = false
	fade_rect.modulate.a = 1.0
	cinematic_camera.global_transform = shots[0]["from"]
	cinematic_camera.make_current()
	if shots[0].has("card"):
		await _show_card(shots[0]["card"])
	await _fade_to(0.0)

	for i in range(shots.size()):
		if skipping:
			break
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
		if shot.get("orbit", false):
			move.tween_method(_orbit_step.bind(shot), 0.0, 1.0, duration)
		else:
			move.tween_property(cinematic_camera, "global_transform", shot["to"], duration)
		await _run(move)

		var hold := maxf(float(shot.get("hold", 0.0)), 0.0)
		if hold > 0.0 and not skipping:
			var wait := create_tween()
			wait.tween_interval(hold)
			await _run(wait)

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
	skipping = false
	cutscene_finished.emit()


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
	while elapsed < duration and is_inside_tree():
		await get_tree().process_frame
		elapsed = minf(float(Time.get_ticks_usec() - started_at) / 1000000.0, duration)
		frame_update.call(elapsed / duration)

	caption.visible = false
	await _fade_to(1.0)
	if not leave_black:
		if is_instance_valid(_previous_camera) and _previous_camera != cinematic_camera:
			_previous_camera.make_current()
		await _fade_to(0.0)

	Input.mouse_mode = _previous_mouse_mode
	playing = false
	cutscene_finished.emit()
