extends CanvasLayer
## When Integrity runs low, a red vignette with a heartbeat pulse closes in from the screen edges, and close to a
## crash the colors drain out of the world. Local visuals only: skipped on a headless server.
## Only edits the environment once it is a per-flight copy (the flight loop duplicates it at takeoff), so the
## shared preset in assets/env is never changed.

# Declaring Default/Const variables
const VIGNETTE_SHADER := preload("res://assets/shaders/danger_vignette.gdshader")
const START := 40.0 # integrity below which the vignette shows
const DRAIN_START := 0.6 # how far into the danger the colors start draining (0..1)

@export var integrity: Node # reads its .integrity (0..100)
@export var world_env: WorldEnvironment # the world whose colors drain near a crash

# Declaring tracking variables
var danger: float = 0.0 # 0 = fine, 1 = about to crash; eased toward the target so jumps don't pop
var _rect: ColorRect
var _mat: ShaderMaterial
var _time: float = 0.0
var _base_saturation: float = -1.0 # the environment's saturation before we touched it


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	layer = -1 # over the 3D view, under every HUD
	if DisplayServer.get_name() == "headless":
		set_process(false)
		return
	_rect = ColorRect.new()
	_rect.name = "Vignette"
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = VIGNETTE_SHADER
	_rect.material = _mat
	_rect.visible = false
	add_child(_rect)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	_time += delta
	danger = move_toward(danger, target_danger(), delta * 0.8)
	_rect.visible = danger > 0.001
	if _rect.visible:
		# heartbeat: faster as it gets worse
		var rate := lerpf(1.0, 2.2, danger)
		var beat := pow(maxf(sin(_time * TAU * rate), 0.0), 6.0)
		_mat.set_shader_parameter("strength", danger)
		_mat.set_shader_parameter("pulse", beat)
	_drain_colors()


func target_danger() -> float:
	## This function says how close the plane is to crashing (0 = fine, 1 = integrity at 0)
	if integrity == null or integrity.get("integrity") == null:
		return 0.0
	return clampf((START - float(integrity.integrity)) / START, 0.0, 1.0)


func _drain_colors() -> void:
	## This function pulls the saturation down near a crash, on the per-flight copy of the environment only
	if world_env == null or world_env.environment == null:
		return
	var env := world_env.environment
	# Guard case for the shared preset (a saved resource): never edit it
	if env.resource_path != "":
		return
	if _base_saturation < 0.0:
		_base_saturation = env.adjustment_saturation if env.adjustment_enabled else 1.0
	var drain := clampf((danger - DRAIN_START) / (1.0 - DRAIN_START), 0.0, 1.0)
	env.adjustment_enabled = true
	env.adjustment_saturation = lerpf(_base_saturation, 0.35, drain)
