extends Node

# Fade to black between scene switches, with clouds drifting down the black screen so it feels like
# flying through them. Autoloaded as SceneTransition. Headless servers switch straight away.
# cover() and reveal() also let a scene hide a big change of view (see FlightTransition at takeoff).
# The clouds sweep in from the edges to fill the screen, drift down it while covered, and part from the middle.
# Real cloud pictures (PNGs with transparent edges) dropped in cloud_folder are used for the clouds, in parallax
# layers; without any, the shader draws its own.

@export_range(0.0, 2.0, 0.05) var fade_seconds := 0.45
@export_range(0.0, 2.0, 0.05) var hold_seconds := 0.4
@export var cloud_textures: Array[Texture2D] = [] # real cloud pictures; empty = every picture in cloud_folder
@export_dir var cloud_folder := "res://assets/transitions/clouds"
@export var cloud_count := 12 # cloud pictures on screen at once
@export var cloud_speed := 0.08 # screens per second the nearest clouds drift down (the far ones are slower)

@onready var fade_rect: ColorRect = $FadeLayer/Blackout
@onready var cloud_layer: Control = $FadeLayer/Clouds

var playing := false
var _fade_amount := 0.0
var _fade: Tween
var _clouds: Array[Dictionary] = [] # one per cloud picture: rect, depth (0 far, 1 near), x and y in screens


func _ready() -> void:
	if cloud_textures.is_empty():
		cloud_textures = _load_cloud_folder()
	_build_clouds()
	UiHider.keep($FadeLayer) # part of the picture: it stays while the UI is hidden (H)
	_set_fade(0.0)
	_show(false)


func _process(delta: float) -> void:
	if not cloud_layer.visible or _clouds.is_empty():
		return
	var screen := cloud_layer.size
	var part := 1.0 - _fade_amount # 0 = covered, 1 = clear
	for cloud in _clouds:
		var depth: float = cloud.depth
		cloud.y = fposmod(cloud.y + delta * cloud_speed * lerpf(0.4, 1.0, depth) + 0.7, 2.4) - 0.7
		var rect: TextureRect = cloud.rect
		# bigger while sweeping in, settling to their size once covered
		var height := screen.y * lerpf(0.3, 0.85, depth) * (1.0 + 0.5 * part)
		var aspect := float(rect.texture.get_width()) / maxf(rect.texture.get_height(), 1.0)
		rect.size = Vector2(height * aspect, height)
		# clouds come in from the edges as the screen covers and part outwards as it clears
		var spot := Vector2(cloud.x, cloud.y)
		var out := (spot - Vector2(0.5, 0.5)).normalized()
		spot += out * part * part * 1.1
		rect.position = spot * screen - rect.size / 2.0
		var shade := lerpf(0.6, 0.95, depth)
		rect.modulate = Color(shade, shade, shade, smoothstep(0.0, 0.6, _fade_amount) * lerpf(0.4, 0.85, depth))


func change_scene(path: String) -> void:
	# A switch asked for during a fade still happens, just without its own fade.
	if DisplayServer.get_name() == "headless" or playing:
		get_tree().change_scene_to_file(path)
		return

	await cover()
	get_tree().change_scene_to_file(path)
	await get_tree().scene_changed
	await reveal()


func cover(seconds := fade_seconds) -> void:
	# Fades to black with clouds and stays there until reveal().
	if playing:
		return
	playing = true
	_show(true)
	await _fade_to(1.0, seconds)


func reveal(hold := hold_seconds, seconds := fade_seconds) -> void:
	# Holds on the clouds for hold seconds, then fades back in (waits for a cover still fading in first).
	if not playing:
		return
	if _fade != null and _fade.is_running():
		await _fade.finished
	if hold > 0.0:
		await get_tree().create_timer(hold).timeout
	await _fade_to(0.0, seconds)
	_show(false)
	playing = false


func _build_clouds() -> void:
	## Lays out the cloud pictures far to near, so near ones draw on top; turns the shader clouds off when there are any
	for child in cloud_layer.get_children():
		child.queue_free()
	_clouds.clear()
	var material := fade_rect.material as ShaderMaterial
	material.set_shader_parameter("show_clouds", cloud_textures.is_empty())
	if cloud_textures.is_empty():
		return

	var random := RandomNumberGenerator.new()
	random.seed = 7 # the same layout every time
	var depths: Array[float] = []
	for i in cloud_count:
		depths.append(random.randf())
	depths.sort()
	for i in cloud_count:
		var rect := TextureRect.new()
		rect.texture = cloud_textures[i % cloud_textures.size()]
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_SCALE
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rect.flip_h = random.randf() < 0.5
		cloud_layer.add_child(rect)
		_clouds.append({ "rect": rect, "depth": depths[i], "x": random.randf_range(0.0, 1.0), "y": random.randf_range(-0.5, 1.5) })


func _load_cloud_folder() -> Array[Texture2D]:
	var textures: Array[Texture2D] = []
	if not DirAccess.dir_exists_absolute(cloud_folder):
		return textures
	for file in ResourceLoader.list_directory(cloud_folder):
		var texture := load(cloud_folder.path_join(file)) as Texture2D
		if texture != null:
			textures.append(texture)
	return textures


func _show(on: bool) -> void:
	fade_rect.visible = on
	cloud_layer.visible = on


func _fade_to(alpha: float, seconds := fade_seconds) -> void:
	if seconds <= 0.0:
		_set_fade(alpha)
		return
	_fade = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT) # eases in and out, no pops
	_fade.tween_method(_set_fade, _fade_amount, alpha, seconds)
	await _fade.finished


func _set_fade(alpha: float) -> void:
	_fade_amount = alpha
	(fade_rect.material as ShaderMaterial).set_shader_parameter("fade", alpha)
