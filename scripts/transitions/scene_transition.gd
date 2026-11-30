extends Node

# Fade to black between scene switches, with clouds drifting down the black screen so it feels like
# flying through them. Autoloaded as SceneTransition. Headless servers switch straight away.

@export_range(0.0, 2.0, 0.05) var fade_seconds := 0.45
@export_range(0.0, 2.0, 0.05) var hold_seconds := 0.4

@onready var fade_rect: ColorRect = $FadeLayer/Blackout

var playing := false
var _fade_amount := 0.0


func _ready() -> void:
	_set_fade(0.0)
	fade_rect.visible = false


func change_scene(path: String) -> void:
	# A switch asked for during a fade still happens, just without its own fade.
	if DisplayServer.get_name() == "headless" or playing:
		get_tree().change_scene_to_file(path)
		return

	playing = true
	fade_rect.visible = true
	await _fade_to(1.0)
	get_tree().change_scene_to_file(path)
	await get_tree().scene_changed
	if hold_seconds > 0.0:
		await get_tree().create_timer(hold_seconds).timeout
	await _fade_to(0.0)
	fade_rect.visible = false
	playing = false


func _fade_to(alpha: float) -> void:
	if fade_seconds <= 0.0:
		_set_fade(alpha)
		return
	var fade := create_tween()
	fade.tween_method(_set_fade, _fade_amount, alpha, fade_seconds)
	await fade.finished


func _set_fade(alpha: float) -> void:
	_fade_amount = alpha
	(fade_rect.material as ShaderMaterial).set_shader_parameter("fade", alpha)
