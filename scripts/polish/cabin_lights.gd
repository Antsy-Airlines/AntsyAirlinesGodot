extends Node3D
## Lights inside the plane: warm ceiling lights down the cabin, a cool glow over the cockpit panel, a red EXIT
## sign over the emergency door, and a ReflectionProbe that gives the cabin its own indoor ambient light so it
## stops picking up the bright blue sky. Child of the Plane, so it moves with it.
## The lights flicker while the electrical box is broken and shiver a little in rough air. An amber light strobes
## by the box while it is broken, and when Integrity runs low the cabin lights pulse red.
## Local visuals only: skipped on a headless server, never touches gameplay or networking.

# Declaring Default/Const variables
const CEILING_Y := 2.55 # plane space: just under the cabin ceiling (floor is at -0.59, ceiling at 2.77)
const AISLE_X := -1.32 # plane space: the middle of the aisle
const CABIN_LIGHT_Z := [-10.0, -6.0, -2.0, 2.0, 6.0, 9.5] # plane space: one ceiling light every 4 m
const WARM := Color(1.0, 0.84, 0.64) # warm-white cabin light (about 3200 K)
const COCKPIT_BLUE := Color(0.55, 0.75, 1.0) # instrument panel glow
const EXIT_RED := Color(1.0, 0.12, 0.08)
const ALERT_RED := Color(1.0, 0.18, 0.1) # cabin lights in an emergency
const STROBE_AMBER := Color(1.0, 0.62, 0.12) # the light by a broken electrical box
const ALERT_START := 40.0 # integrity below which the cabin starts pulsing red

@export var electrical_box: Node # flickers the lights while its .broken is true
@export var turbulence: Node # shivers the lights while its .active is true
@export var emergency_door: Node # the EXIT sign goes over its doorway
@export var integrity: Node # the cabin pulses red as its .integrity runs low
@export var cabin_energy: float = 0.75 # brightness of each ceiling light
@export var cabin_range: float = 5.5 # metres each ceiling light reaches

# Declaring tracking variables
var cabin_lights: Array[OmniLight3D] = [] # the ceiling lights, for flicker and tests
var _time: float = 0.0
var _flicker_hold: float = 0.0 # seconds left in the current flicker step
var _flicker_level: float = 1.0 # how bright the flicker step is (0 = out, 1 = full)
var _strobe: OmniLight3D # amber light by the electrical box


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		set_process(false)
		return
	_build()


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	_time += delta
	var level := 1.0

	# a broken electrical box makes the lights stutter: random short steps between dim and full
	if electrical_box != null and electrical_box.get("broken"):
		_flicker_hold -= delta
		if _flicker_hold <= 0.0:
			_flicker_hold = randf_range(0.04, 0.22)
			_flicker_level = 0.05 if randf() < 0.3 else randf_range(0.45, 1.0)
		level = _flicker_level
	# rough air gives the lights a faint shiver
	elif turbulence != null and turbulence.get("active"):
		level = 0.9 + 0.1 * sin(_time * 23.0) * sin(_time * 7.0)

	# low integrity: the white light gives way to a slow red pulse
	var alert := alert_level()
	var pulse := 0.5 + 0.5 * sin(_time * 4.0)
	var color := WARM.lerp(ALERT_RED, alert * (0.55 + 0.45 * pulse))
	level *= 1.0 - 0.35 * alert * (1.0 - pulse)

	# the amber strobe by a broken box: two quick flashes every second
	if _strobe != null:
		var broken = electrical_box != null and electrical_box.get("broken")
		var beat := fmod(_time, 1.0)
		_strobe.visible = broken and (beat < 0.08 or (beat > 0.18 and beat < 0.26))

	for i in cabin_lights.size():
		cabin_lights[i].light_color = color
		# each light slightly out of step, so a flicker ripples down the cabin instead of blinking as one
		var own = level if level >= 0.99 else clampf(level + 0.15 * sin(_time * 31.0 + i * 1.7), 0.0, 1.0)
		cabin_lights[i].light_energy = cabin_energy * own


func alert_level() -> float:
	## This function says how strongly the cabin shows the emergency (0 = normal, 1 = about to crash)
	if integrity == null or integrity.get("integrity") == null:
		return 0.0
	return clampf((ALERT_START - float(integrity.integrity)) / ALERT_START, 0.0, 1.0)


func _build() -> void:
	## This function makes all the lights (called once, when shown on screen)
	for z in CABIN_LIGHT_Z:
		var light := OmniLight3D.new()
		light.name = "CeilingLight"
		light.position = Vector3(AISLE_X, CEILING_Y, z)
		light.light_color = WARM
		light.light_energy = cabin_energy
		light.omni_range = cabin_range
		light.omni_attenuation = 1.4
		light.light_specular = 0.3
		# only every other light casts shadows: enough for seat shadows, cheaper on laptops
		light.shadow_enabled = cabin_lights.size() % 2 == 0
		add_child(light)
		cabin_lights.append(light)

	var panel := OmniLight3D.new()
	panel.name = "CockpitPanelGlow"
	panel.position = Vector3(AISLE_X, 1.0, 12.6)
	panel.light_color = COCKPIT_BLUE
	panel.light_energy = 0.6
	panel.omni_range = 2.2
	add_child(panel)

	_make_exit_sign()

	if electrical_box is Node3D:
		_strobe = OmniLight3D.new()
		_strobe.name = "BoxStrobe"
		_strobe.position = to_local(electrical_box.to_global(Vector3(0, 0.45, 0.25)))
		_strobe.light_color = STROBE_AMBER
		_strobe.light_energy = 2.5
		_strobe.omni_range = 3.5
		_strobe.visible = false
		add_child(_strobe)

	# indoor ambient: the probe box covers the cabin and cockpit, and inside it the ambient light comes from
	# here instead of the sky
	var probe := ReflectionProbe.new()
	probe.name = "CabinProbe"
	probe.position = Vector3(AISLE_X, 1.09, 0.5)
	probe.size = Vector3(4.9, 3.5, 25.5)
	probe.interior = true
	probe.box_projection = true
	probe.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	probe.ambient_color = Color(0.62, 0.58, 0.52)
	probe.ambient_color_energy = 0.55
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.blend_distance = 0.4
	add_child(probe)


func _make_exit_sign() -> void:
	## This function puts a glowing red EXIT sign (and its light) over the emergency door
	var spot := Vector3(0.9, 0.0, -1.88)
	if emergency_door != null and emergency_door.get("doorway") != null:
		spot = emergency_door.doorway
	var sign_pos := Vector3(spot.x - 0.62, 1.85, spot.z) # the wall curves in up here

	var mat := StandardMaterial3D.new()
	mat.albedo_color = EXIT_RED
	mat.emission_enabled = true
	mat.emission = EXIT_RED
	mat.emission_energy_multiplier = 1.4
	var box := MeshInstance3D.new()
	box.name = "ExitSign"
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.06, 0.2, 0.5)
	box.mesh = mesh
	box.material_override = mat
	box.position = sign_pos
	box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(box)

	var label := Label3D.new()
	label.text = "EXIT"
	label.font_size = 40
	label.pixel_size = 0.003
	label.modulate = Color(1, 0.95, 0.9)
	label.position = sign_pos + Vector3(-0.035, 0, 0)
	label.rotation_degrees = Vector3(0, -90, 0) # faces into the cabin (-x)
	add_child(label)

	var glow := OmniLight3D.new()
	glow.name = "ExitGlow"
	glow.position = sign_pos + Vector3(-0.3, -0.1, 0)
	glow.light_color = EXIT_RED
	glow.light_energy = 0.5
	glow.omni_range = 1.6
	add_child(glow)
