extends Node
## Slow motion on a near crash: when the plane nearly goes down, the whole room drops to slow motion for a moment,
## the picture drains of colour and the sound slows with it, then everything speeds back up.
## What counts as a near crash (server only, while the game loop is FLYING, at most once per cooldown):
##   Integrity falls to near_crash_at or below without hitting 0 (it only ever goes down, so once per flight), and
##   the landing misses the runway and goes around.
## Multiplayer: the server decides and tells everyone at once, and every computer, the room server included, slows
## Engine.time_scale the same way. So the whole room shares one clock: the server's challenge timers, the flight
## clock and the landing approach slow exactly as much as what each player sees, and nothing has to catch up.
## Each computer times the effect in real seconds, so a slowed frame can't make the effect itself last longer.
## Sits under Integrity (it adds this node itself), so the path is the same on every computer.

signal slow_motion_started(reason: String) # everyone
signal slow_motion_ended # everyone

# Declaring Default/Const variables
const RAMP_IN := 0.18 # real seconds from full speed to slow
const HOLD := 1.5 # real seconds at the slowest
const RAMP_OUT := 0.7 # real seconds back to full speed
const VIGNETTE_SHADER := """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float amount = 0.0;
void fragment() {
	vec3 c = texture(screen_tex, SCREEN_UV).rgb;
	float grey = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(c, vec3(grey) * vec3(1.02, 0.98, 0.94), amount * 0.75);
	float edge = smoothstep(0.35, 0.95, length(SCREEN_UV - vec2(0.5)) * 1.4);
	c *= 1.0 - edge * amount * 0.6;
	COLOR = vec4(c, 1.0);
}
"""

@export var slowest: float = 0.3 # Engine.time_scale at the slowest
@export var near_crash_at: float = 20.0 # integrity at or below this (above 0) is a near crash
@export var cooldown: float = 20.0 # real seconds before another near crash can slow things again

# Declaring tracking variables
var active: bool = false # everyone: the effect is playing
var reason: String = "" # everyone: what set it off
var _started_us: int = 0 # everyone: Time.get_ticks_usec() when it began
var _last_trigger_us: int = -1 # server: when it last went off
var _integrity: Node # the parent
var _layer: CanvasLayer # the colour drain and caption (null on servers)
var _shade: ColorRect
var _caption: Label


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_integrity = get_parent()
	if multiplayer.is_server():
		_integrity.integrity_changed.connect(_on_integrity_changed)
		var landing = _integrity.get_parent().get_node_or_null("Plane/Landing") if _integrity.get_parent() != null else null
		if landing != null and landing.has_signal("touched_down"):
			landing.touched_down.connect(_on_touched_down)
	_integrity.crashed.connect(stop)
	if DisplayServer.get_name() != "headless":
		_build_overlay()
	set_process(false)


func _exit_tree() -> void:
	# never leave the next scene in slow motion
	if active:
		_apply(1.0)


# ---------------- deciding (server) ----------------

func _on_integrity_changed(value: float, dif: float) -> void:
	if dif < 0.0 and value > 0.0 and value <= near_crash_at and value - dif > near_crash_at:
		trigger("CLOSE CALL!")


func _on_touched_down(result: String) -> void:
	if result == "go_around":
		trigger("GO AROUND!")


func can_trigger() -> bool:
	## This function says if a near crash may slow the room down now (server)
	if active or bool(_integrity.get("has_crashed")) or bool(_integrity.get("held")):
		return false
	if _last_trigger_us >= 0 and float(Time.get_ticks_usec() - _last_trigger_us) / 1000000.0 < cooldown:
		return false
	return _flying()


func _flying() -> bool:
	## Only mid-flight: never during the landing or crash cinematics, the results or a tool/test without a game loop
	var scene := get_tree().current_scene
	var loop = scene.get_node_or_null("GameLoop") if scene != null else null
	return loop != null and int(loop.get("phase")) == GameLoopManager.Phase.FLYING


func trigger(why: String) -> void:
	## This function slows the whole room down for a moment (server only)
	if not multiplayer.is_server() or not can_trigger():
		return
	_last_trigger_us = Time.get_ticks_usec()
	_begin.rpc(why)


# ---------------- playing it (everyone) ----------------

@rpc("authority", "call_local", "reliable")
func _begin(why: String) -> void:
	reason = why
	active = true
	_started_us = Time.get_ticks_usec()
	if _caption != null:
		_caption.text = why
	set_process(true)
	slow_motion_started.emit(why)


func stop() -> void:
	## This function ends the effect at once on this computer (a crash, or the scene closing)
	if not active:
		return
	active = false
	set_process(false)
	_apply(1.0)
	slow_motion_ended.emit()


static func scale_at(t: float, low: float) -> float:
	## The time scale t real seconds into the effect: ease down, hold, ease back up
	if t < 0.0:
		return 1.0
	if t < RAMP_IN:
		return lerpf(1.0, low, smoothstep(0.0, 1.0, t / RAMP_IN))
	if t < RAMP_IN + HOLD:
		return low
	if t < RAMP_IN + HOLD + RAMP_OUT:
		return lerpf(low, 1.0, smoothstep(0.0, 1.0, (t - RAMP_IN - HOLD) / RAMP_OUT))
	return 1.0


static func total_seconds() -> float:
	return RAMP_IN + HOLD + RAMP_OUT


func _process(_delta: float) -> void:
	var t := float(Time.get_ticks_usec() - _started_us) / 1000000.0
	if t >= total_seconds():
		stop()
		return
	_apply(scale_at(t, slowest))


func _apply(time_scale: float) -> void:
	Engine.time_scale = time_scale
	AudioServer.playback_speed_scale = time_scale # the sound slows and deepens with the picture
	if _layer == null:
		return
	var amount := clampf((1.0 - time_scale) / maxf(1.0 - slowest, 0.01), 0.0, 1.0)
	(_shade.material as ShaderMaterial).set_shader_parameter("amount", amount)
	_layer.visible = amount > 0.001
	_caption.modulate.a = amount


func _build_overlay() -> void:
	_layer = CanvasLayer.new()
	_layer.name = "SlowMotionLayer"
	_layer.layer = 90 # over the HUD, under the cinematics
	add_child(_layer)
	_shade = ColorRect.new()
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = VIGNETTE_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = shader
	_shade.material = mat
	_layer.add_child(_shade)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_caption = Label.new()
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.add_theme_font_size_override("font_size", 44)
	_caption.add_theme_color_override("font_color", Color(1.0, 0.42, 0.36))
	_caption.add_theme_color_override("font_shadow_color", Color.BLACK)
	_caption.add_theme_constant_override("shadow_offset_x", 3)
	_caption.add_theme_constant_override("shadow_offset_y", 3)
	_layer.add_child(_caption)
	_caption.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_caption.offset_left = -400.0
	_caption.offset_right = 400.0
	_caption.offset_top = 150.0
	_caption.offset_bottom = 210.0
	_layer.visible = false
