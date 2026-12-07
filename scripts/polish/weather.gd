extends Node3D
## Storms: some rounds the forecast says storm. The airport is overcast and drizzly while the crew loads, then once
## the plane levels off the storm builds around it: the sky closes into a dark, moving cloud deck, the haze turns
## grey and thick, heavy rain streaks past the windows, and lightning strikes in the distance. Each strike lights
## up the sky and throws a cold flash through the cabin, and its thunder rolls in a moment later (sooner and
## harder the closer it hit, with a jolt of camera shake for the close ones).
##
## The server picks the forecast when the round's airport loads (storm_chance; or set_forecast(), which the
## route uses), and every computer asks it, so the whole crew flies the same weather. How strong the storm is
## comes from how long the plane has been flying, so a late joiner sees the same storm as everyone else.
## The plane's windows get wet too: drops bead and run down the glass on the ground and stream back (and up over
## the windscreen) once the plane is rolling.
##
## Night flights: some rounds fly at night (night_chance). The sun becomes cold moonlight, the sky goes deep
## blue with stars and a moon, floodlights light the loading area, the runway edges light up for the takeoff,
## and the plane shows its navigation lights and strobes (see night_lights.gd). Night and storm can come together.
## The look, rain and sounds are local: skipped on a headless server. Lightning timing is local too.

signal forecast_changed # everyone: the server told us this round's weather

# Declaring Default/Const variables
const SOUNDS := preload("res://scripts/polish/weather_sounds.gd")
const NIGHT_LIGHTS := preload("res://scripts/polish/night_lights.gd")
const SKY_SHADER := preload("res://assets/env/weather_sky.gdshader")
const GLASS_SHADER := preload("res://assets/plane/glass.gdshader")
const AIRPORT_LEVEL := 0.35 # how stormy it is on the ground before takeoff (overcast, drizzle, no lightning)
const LIGHTNING_START := 0.6 # storm level from which lightning strikes
const AISLE_X := -1.32 # plane space: the middle of the cabin
const HULL_HALF := 2.6 # plane space: half the fuselage width
const NOSE_Z := 15.5 # plane space: the tip of the nose
const DAY_FOG := Color(0.72, 0.8, 0.88) # clear haze (what the flight sky uses)
const STORM_FOG := Color(0.27, 0.3, 0.35) # haze inside the storm
const STORM_SUN := Color(0.62, 0.68, 0.78) # what little sun gets through
const NIGHT_FOG := Color(0.03, 0.045, 0.08) # haze at night
const MOONLIGHT := Color(0.6, 0.7, 1.0)
const NIGHT_AMBIENT := Color(0.3, 0.37, 0.55) # moonlit blue, bright enough to see crates and faces by
const FLASH_COLOR := Color(0.82, 0.87, 1.0)
const SOUND_SPEED := 343.0 # metres per second
const THUNDER_SCALE := 0.6 # thunder comes a little sooner than real life, so it still feels tied to the flash

@export var takeoff: Node # .phase_changed, .phase
@export var flight_loop: Node3D # .running, .time_flying
@export var world_env: WorldEnvironment
@export var sun: DirectionalLight3D
@export var plane: Node3D # rain streaks and navigation lights ride with it
@export var runways: Node3D # night: edge lights go along these (they slide away with the airport on takeoff)
@export var ground: Node3D # night: the floodlight poles stand on it (hidden with the airport in flight)
@export_range(0.0, 1.0) var storm_chance: float = 0.25 # chance a round flies into a storm
@export_range(0.0, 1.0) var night_chance: float = 0.3 # chance a round flies at night
@export var storm_delay: float = 8.0 # seconds after levelling off before the storm starts to build
@export var storm_build: float = 25.0 # seconds from drizzle to full storm
@export var lightning_gap: Vector2 = Vector2(3.5, 10.0) # seconds between strikes at full storm (min, max)

## Tests and tools: -1 lets the server roll the forecast, 0 never storms, 1 always storms.
static var forced_storm: int = -1
## Tests and tools: -1 lets the server roll, 0 never night, 1 always night.
static var forced_night: int = -1

# Declaring tracking variables
var storm: bool = false # this round flies into a storm (the same on every computer)
var night: bool = false # this round flies at night (the same on every computer)
var night_lights: Node3D # the lights that only come on at night
var storm_level: float = 0.0 # how stormy it is right now (0 = clear, 1 = full storm)
var flash: float = 0.0 # how bright the lightning is right now (0..1)
var strikes: int = 0 # lightning strikes so far, for tests
var flight_rain: Array[GPUParticles3D] = [] # streaks past the plane in flight
var ground_rain: GPUParticles3D # rain falling around the camera on the ground
var bolt: MeshInstance3D # the last lightning bolt (hidden between strikes)
var rain_sound: AudioStreamPlayer
var thunder_sounds: Array[AudioStreamPlayer] = []
var windows: Array[GeometryInstance3D] = [] # the plane's glass, wet in the rain
var window_flow: float = 0.0 # 0 = drops run down the glass, 1 = the airflow pushes them (eased in on takeoff)
var _visual: bool = false # there is a screen to show it on
var _built: bool = false
var _storm_built: bool = false
var _env: Environment # our own copy of the sky settings, so the storm never leaks into the next round
var _original_env: Environment # what the airport had before the storm
var _base: Dictionary = {} # settings from before the storm, to blend from
var _sky_mat: ShaderMaterial
var _sky: Sky
var _rain_mat: StandardMaterial3D
var _heightfield: GPUParticlesCollisionHeightField3D
var _flash_light: DirectionalLight3D
var _bolt_mat: ShaderMaterial
var _next_strike: float = 2.0
var _since_strike: float = 99.0
var _strike_power: float = 1.0
var _strike_dir: Vector3 = Vector3.FORWARD
var _thunder_queue: Array = [] # [seconds left, power] for thunder still on its way
var _was_flying: bool = false


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	_visual = DisplayServer.get_name() != "headless"
	if multiplayer.is_server():
		storm = _roll(forced_storm, storm_chance)
		night = _roll(forced_night, night_chance)
		if takeoff != null:
			takeoff.phase_changed.connect(_on_phase_changed)
		_apply_forecast()
	else:
		_request_state.rpc_id(1)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	storm_level = level_at_time()
	if not _visual or not _built or not (storm or night):
		return

	var flying = flight_loop != null and flight_loop.get("running") == true
	_update_env()
	if storm:
		_update_windows(delta)
		_update_rain(flying)
		_update_lightning(delta, flying)


static func flash_curve(t: float) -> float:
	## This function gives how bright a lightning flash is t seconds after the strike (a double flicker, then fading)
	if t < 0.0:
		return 0.0
	if t < 0.07:
		return 1.0
	if t < 0.13:
		return 0.2
	if t < 0.2:
		return 0.85
	return 0.85 * exp(-(t - 0.2) * 9.0)


func level_at_time() -> float:
	## This function says how stormy it is right now, from how long the plane has been flying
	if not storm:
		return 0.0
	if flight_loop == null or flight_loop.get("running") != true:
		return AIRPORT_LEVEL
	var into = float(flight_loop.time_flying) - storm_delay
	return lerpf(AIRPORT_LEVEL, 1.0, clampf(into / storm_build, 0.0, 1.0))


func rain_amount() -> float:
	## This function says how hard it is raining right now (0..1), for the windows
	return storm_level


# ---------------- the forecast (the server decides, everyone follows) ----------------

func set_forecast(now_storm: bool, now_night: bool = night) -> void:
	## This function sets this round's weather (server only; the route calls it when the round starts)
	# now_storm: true to fly into a storm
	# now_night: true to fly at night (left out: keeps what was rolled)
	if not multiplayer.is_server():
		return
	storm = now_storm
	night = now_night
	_apply_forecast()


func _roll(forced: int, chance: float) -> bool:
	## This function rolls one part of this round's forecast (server only). Only real games roll; tests stay clear.
	# forced: -1 to roll, 0 for no, 1 for yes
	# chance: how likely a yes is
	if forced >= 0:
		return forced == 1
	var network = get_node_or_null("/root/HighLevelNetworkHandler")
	if network == null or network.get("is_started") != true:
		return false
	return randf() < chance


func _on_phase_changed(phase: int) -> void:
	## This function tells everyone the forecast again as the takeoff starts, in case it changed after they asked
	if phase == 1:
		_sync.rpc(storm, night)


@rpc("any_peer", "call_remote", "reliable")
func _request_state() -> void:
	_sync.rpc_id(multiplayer.get_remote_sender_id(), storm, night)


@rpc("authority", "call_local", "reliable")
func _sync(now_storm: bool, now_night: bool) -> void:
	## This function runs on everyone when the server says what the weather is
	storm = now_storm
	night = now_night
	_apply_forecast()


func _apply_forecast() -> void:
	## This function shows (or clears) the storm and the night the forecast says
	storm_level = level_at_time()
	forecast_changed.emit()
	if not _visual:
		return
	var active := storm or night
	if active and not _built:
		_build()
	if not _built:
		return
	if storm and not _storm_built:
		_make_storm()

	if night and night_lights == null:
		night_lights = NIGHT_LIGHTS.new()
		night_lights.name = "NightLights"
		night_lights.setup(plane, runways, ground, takeoff)
		add_child(night_lights)
	if night_lights != null:
		night_lights.set_on(night)

	# swapping in our own copy of the airport's sky settings, so the weather never leaks into the next round
	if active and _env == null and world_env != null:
		_original_env = world_env.environment
		_env = _original_env.duplicate()
		world_env.environment = _env
	elif not active and _env != null and world_env != null:
		if world_env.environment == _env:
			world_env.environment = _original_env
		_env = null
		if sun != null:
			sun.light_energy = _base.sun_energy
			sun.light_color = _base.sun_color

	if not _storm_built:
		return
	for rain in flight_rain:
		rain.emitting = false
	ground_rain.emitting = storm
	_was_flying = false
	if storm:
		rain_sound.play()
	else:
		rain_sound.stop()
	_flash_light.visible = false
	bolt.visible = false


# ---------------- the look ----------------

func _update_env() -> void:
	## This function darkens the sky, haze and sun as the storm grows (or for the night), and lights them up in a flash
	if world_env == null:
		return
	# the flight loop swaps in its own copy when the plane levels off: from then on that is the one we darken
	var env := world_env.environment
	if env == null:
		return
	_env = env
	var s := storm_level
	var gloom := minf(s * 1.8, 1.0) # even the drizzle on the ground is properly overcast
	var dark := 1.0 if night else 0.0

	env.sky = _sky
	_sky_mat.set_shader_parameter("storm", gloom)
	_sky_mat.set_shader_parameter("night", dark)
	_sky_mat.set_shader_parameter("flash", flash)
	_sky_mat.set_shader_parameter("flash_dir", _strike_dir)

	# the cloud puffs outside turn storm grey (or night dark), and light up with the flash
	var clouds = flight_loop.get_node_or_null("CloudField") if flight_loop != null else null
	if clouds != null and clouds.has_method("set_weather_tint"):
		var lit := Color(1.0, 0.98, 0.95).lerp(Color(0.5, 0.53, 0.58), gloom)
		var shade := Color(0.66, 0.7, 0.78).lerp(Color(0.2, 0.22, 0.26), gloom)
		if night:
			lit = Color(0.1, 0.12, 0.17).lerp(lit * 0.25, gloom) # moonlit tops
			shade = Color(0.03, 0.04, 0.07).lerp(shade * 0.2, gloom)
		clouds.set_weather_tint(lit.lerp(FLASH_COLOR * 1.4, flash), shade.lerp(FLASH_COLOR, flash * 0.7), lerpf(1.0, 1.15, s))

	env.fog_enabled = true
	var haze := DAY_FOG.lerp(STORM_FOG, gloom).lerp(NIGHT_FOG * lerpf(1.0, 0.7, gloom), dark)
	env.fog_light_color = haze.lerp(FLASH_COLOR, flash * 0.5)
	env.fog_sky_affect = 0.25 * s
	var thick := lerpf(4000.0, 650.0, s) # metres where only haze shows at this storm level
	if flight_loop != null and flight_loop.get("running") == true:
		env.fog_depth_end = minf(env.fog_depth_end, thick)
		env.fog_depth_begin = minf(env.fog_depth_begin, env.fog_depth_end * 0.25)
	else:
		env.fog_depth_end = minf(_base.fog_end, thick)
		env.fog_depth_begin = minf(_base.fog_begin, thick * 0.25)
	if night:
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = NIGHT_AMBIENT
		env.ambient_light_energy = 0.55 * lerpf(1.0, 0.7, s) + flash * 0.9
	else:
		env.ambient_light_energy = _base.ambient * lerpf(1.0, 0.6, s) + flash * 0.9

	if sun != null:
		var energy: float = _base.sun_energy * (0.3 if night else 1.0)
		var color: Color = MOONLIGHT if night else _base.sun_color
		sun.light_energy = energy * lerpf(1.0, 0.18, gloom)
		sun.light_color = color.lerp(STORM_SUN * (0.6 if night else 1.0), gloom)


func _update_rain(flying: bool) -> void:
	## This function rains harder as the storm grows: around the camera on the ground, streaking past in flight
	if flying != _was_flying:
		_was_flying = flying
		ground_rain.emitting = not flying
		for rain in flight_rain:
			rain.emitting = flying

	var s := storm_level
	for rain in flight_rain:
		rain.amount_ratio = clampf(s, 0.05, 1.0)
	ground_rain.amount_ratio = clampf(s * 1.4, 0.05, 1.0)
	# at night the streaks only catch a little light, until lightning shows every drop
	var shade := lerpf(0.45 if night else 1.0, 1.0, flash)
	_rain_mat.albedo_color = Color(0.78 * shade, 0.83 * shade, 0.92 * shade, (0.14 if night else 0.22) + 0.25 * flash)

	# the ground rain falls around whoever is looking, and the roofs above (the plane's too) keep it off them
	var cam := get_viewport().get_camera_3d()
	if cam != null and not flying:
		ground_rain.global_position = cam.global_position + Vector3(0, 9, 0)

	rain_sound.volume_db = linear_to_db(clampf(s, 0.001, 1.0) * (1.0 if flying else 0.6)) - 4.0


func _update_lightning(delta: float, flying: bool) -> void:
	## This function strikes lightning now and then once the storm is strong enough, and rolls in its thunder
	_since_strike += delta
	flash = flash_curve(_since_strike) * _strike_power
	_flash_light.visible = flash > 0.01
	_flash_light.light_energy = 3.0 * flash
	bolt.visible = _since_strike < 0.28 and flash > 0.05
	_bolt_mat.set_shader_parameter("glow", flash)

	for item in _thunder_queue.duplicate():
		item[0] -= delta
		if item[0] <= 0.0:
			_thunder_queue.erase(item)
			_play_thunder(item[1])

	if not flying or storm_level < LIGHTNING_START:
		return
	_next_strike -= delta
	if _next_strike <= 0.0:
		strike()


func strike(distance: float = -1.0) -> void:
	## This function strikes lightning somewhere around the plane (local only)
	# distance: metres from the plane (-1 picks one at random)
	if distance < 0.0:
		distance = randf_range(220.0, 1300.0)
	var calm := inverse_lerp(1.0, LIGHTNING_START, storm_level) # 0 at full storm
	_next_strike = randf_range(lightning_gap.x, lightning_gap.y) * lerpf(1.0, 1.8, clampf(calm, 0.0, 1.0))
	_since_strike = 0.0
	_strike_power = clampf(1.35 - distance / 1100.0, 0.35, 1.0)
	flash = _strike_power
	strikes += 1

	# somewhere around the plane, more often ahead and to the sides where the windows look
	var angle := randf_range(-2.4, 2.4)
	var center := plane.global_transform if plane != null else global_transform
	var ground := center * Vector3(sin(angle) * distance, -80.0, cos(angle) * distance)
	_strike_dir = (ground + Vector3(0, 260, 0) - center.origin).normalized()
	_make_bolt(ground, center.origin)
	bolt.visible = true
	_flash_light.visible = true

	# the flash comes from the strike, so shadows in the cabin fall away from it
	_flash_light.global_transform = Transform3D(Basis.looking_at(-_strike_dir.lerp(Vector3.UP, 0.3)), Vector3.ZERO)

	# thunder takes the time sound needs to get here (squeezed a little)
	_thunder_queue.append([distance / SOUND_SPEED * THUNDER_SCALE, _strike_power])

	# a close one jolts the camera
	if distance < 450.0:
		var feel = get_node_or_null("../CameraFeel")
		if feel != null and feel.has_method("add_trauma"):
			feel.add_trauma(0.3)


func _play_thunder(power: float) -> void:
	## This function plays a thunder clap, louder for a closer strike
	for player in thunder_sounds:
		if not player.playing:
			var claps := SOUNDS.thunder()
			player.stream = claps[randi() % claps.size()]
			player.pitch_scale = randf_range(0.8, 1.1)
			player.volume_db = linear_to_db(clampf(power, 0.05, 1.0)) - 1.0
			player.play()
			return


func _update_windows(delta: float) -> void:
	## This function wets the plane's windows as hard as it rains; once the plane rolls, the airflow takes the drops
	var moving = takeoff != null and int(takeoff.get("phase")) > 0
	window_flow = move_toward(window_flow, 1.0 if moving else 0.0, delta / 6.0)
	var back := -plane.global_basis.z if plane != null else Vector3.BACK
	for glass in windows:
		glass.set_instance_shader_parameter("rain", storm_level)
		glass.set_instance_shader_parameter("flow", window_flow)
		glass.set_instance_shader_parameter("back_dir", back)


func _find_windows() -> void:
	## This function finds every pane of glass on the plane (meshes using the glass shader)
	if plane == null:
		return
	for mesh in plane.find_children("*", "MeshInstance3D", true, false):
		for i in mesh.mesh.get_surface_count():
			var mat = mesh.get_active_material(i)
			if mat is ShaderMaterial and mat.shader == GLASS_SHADER:
				windows.append(mesh)
				break


# ---------------- building it (once, when the forecast first says storm or night) ----------------

func _build() -> void:
	## This function makes the sky (the storm parts come later, only if a storm is forecast)
	_built = true

	# remembering how things looked before the storm, to blend from
	var env := world_env.environment if world_env != null else Environment.new()
	_base = {
		"ambient": env.ambient_light_energy,
		"fog_begin": env.fog_depth_begin if env.fog_enabled else 4000.0,
		"fog_end": env.fog_depth_end if env.fog_enabled else 4000.0,
		"sun_energy": sun.light_energy if sun != null else 1.0,
		"sun_color": sun.light_color if sun != null else Color.WHITE,
	}

	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = SKY_SHADER
	_sky = Sky.new()
	_sky.sky_material = _sky_mat


func _make_storm() -> void:
	## This function makes the rain, lightning and storm sounds (once, when a storm is forecast)
	_storm_built = true
	_flash_light = DirectionalLight3D.new()
	_flash_light.name = "LightningFlash"
	_flash_light.light_color = FLASH_COLOR
	_flash_light.shadow_enabled = true
	_flash_light.visible = false
	add_child(_flash_light)

	_bolt_mat = ShaderMaterial.new()
	_bolt_mat.shader = _bolt_shader()
	bolt = MeshInstance3D.new()
	bolt.name = "Bolt"
	bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bolt.material_override = _bolt_mat
	bolt.visible = false
	bolt.top_level = true
	add_child(bolt)

	_rain_mat = StandardMaterial3D.new()
	_rain_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_rain_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_rain_mat.albedo_color = Color(0.78, 0.83, 0.92, 0.22)
	_rain_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_make_ground_rain()
	_make_flight_rain()
	_find_windows()

	rain_sound = AudioStreamPlayer.new()
	rain_sound.name = "RainSound"
	rain_sound.stream = SOUNDS.rain()
	add_child(rain_sound)
	for i in 2:
		var player := AudioStreamPlayer.new()
		player.name = "Thunder%d" % i
		add_child(player)
		thunder_sounds.append(player)


func _make_ground_rain() -> void:
	## This function makes the rain on the ground: falls around the camera and stops on anything overhead
	_heightfield = GPUParticlesCollisionHeightField3D.new()
	_heightfield.name = "RainRoofs"
	_heightfield.size = Vector3(50, 40, 50)
	_heightfield.resolution = GPUParticlesCollisionHeightField3D.RESOLUTION_256
	_heightfield.update_mode = GPUParticlesCollisionHeightField3D.UPDATE_MODE_WHEN_MOVED
	_heightfield.follow_camera_enabled = true
	add_child(_heightfield)

	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(22, 0.5, 22)
	process.direction = Vector3(0.08, -1, 0.04)
	process.spread = 2.0
	process.initial_velocity_min = 13.0
	process.initial_velocity_max = 16.0
	process.gravity = Vector3.ZERO
	process.collision_mode = ParticleProcessMaterial.COLLISION_HIDE_ON_CONTACT

	ground_rain = GPUParticles3D.new()
	ground_rain.name = "GroundRain"
	ground_rain.amount = 5000
	ground_rain.lifetime = 1.4
	ground_rain.process_material = process
	ground_rain.draw_pass_1 = _streak(0.35)
	ground_rain.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	ground_rain.collision_base_size = 0.02
	ground_rain.visibility_aabb = AABB(Vector3(-25, -30, -25), Vector3(50, 34, 50))
	ground_rain.top_level = true
	ground_rain.emitting = false
	add_child(ground_rain)


func _make_flight_rain() -> void:
	## This function makes the rain in flight: slabs on each side of the plane and ahead of the nose, streaking
	## back past it. They never cross the fuselage, so no rain falls inside the cabin.
	if plane == null:
		return
	var side_x := HULL_HALF + 12.5
	_flight_rain_slab("RainLeft", Vector3(AISLE_X + side_x, 0, 0), Vector3(11.5, 9, 28), 0.45)
	_flight_rain_slab("RainRight", Vector3(AISLE_X - side_x, 0, 0), Vector3(11.5, 9, 28), 0.45)
	# ahead of the nose the drops only live long enough to get close, never into the cockpit
	_flight_rain_slab("RainAhead", Vector3(AISLE_X, 0.5, NOSE_Z + 33.0), Vector3(14, 8, 26), 0.12)


func _flight_rain_slab(slab_name: String, center: Vector3, extents: Vector3, lifetime: float) -> void:
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = extents
	process.direction = Vector3(0, -0.22, -1).normalized() # streaming back past the plane, falling a little
	process.spread = 1.5
	process.initial_velocity_min = 46.0
	process.initial_velocity_max = 52.0
	process.gravity = Vector3.ZERO

	var rain := GPUParticles3D.new()
	rain.name = slab_name
	rain.amount = 2200
	rain.lifetime = lifetime
	rain.local_coords = true # the plane holds still in flight; the rain streams past it
	rain.position = center
	rain.process_material = process
	rain.draw_pass_1 = _streak(1.1)
	rain.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	rain.visibility_aabb = AABB(-extents - Vector3(0, 6, 30), extents * 2.0 + Vector3(0, 6, 30))
	rain.emitting = false
	plane.add_child(rain)
	flight_rain.append(rain)


func _streak(length: float) -> ArrayMesh:
	## This function gives one rain streak: two thin crossed strips along y, which the particles line up with
	## where the drop is going. Crossed strips (not a camera-facing card) so a drop coming straight at the
	## camera shrinks to a dot instead of showing as a long line.
	var w := 0.008
	var h := length * 0.5
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [Vector3(w, 0, 0), Vector3(0, 0, w)]:
		var a: Vector3 = -side + Vector3(0, -h, 0)
		var b: Vector3 = side + Vector3(0, -h, 0)
		var c: Vector3 = side + Vector3(0, h, 0)
		var d: Vector3 = -side + Vector3(0, h, 0)
		for v in [a, b, c, a, c, d]:
			tool.add_vertex(v)
	var mesh := tool.commit()
	mesh.surface_set_material(0, _rain_mat)
	return mesh


func _make_bolt(ground: Vector3, viewer: Vector3) -> void:
	## This function draws a jagged bolt from the cloud deck down to the sea, with a fork or two, facing the plane
	var top := ground + Vector3(randf_range(-60, 60), 340.0, randf_range(-60, 60))
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trunk := _jagged(top, ground, 16, 28.0)
	_ribbon(tool, trunk, 4.0, viewer)
	for i in randi_range(1, 2):
		var from: Vector3 = trunk[randi_range(3, 9)]
		var to := from + Vector3(randf_range(-120, 120), -randf_range(90, 180), randf_range(-120, 120))
		_ribbon(tool, _jagged(from, to, 7, 18.0), 2.2, viewer)
	bolt.mesh = tool.commit()


func _jagged(from: Vector3, to: Vector3, steps: int, wiggle: float) -> PackedVector3Array:
	var points := PackedVector3Array()
	for i in steps + 1:
		var p := from.lerp(to, float(i) / steps)
		if i > 0 and i < steps:
			p += Vector3(randf_range(-wiggle, wiggle), randf_range(-wiggle, wiggle) * 0.3, randf_range(-wiggle, wiggle))
		points.append(p)
	return points


func _ribbon(tool: SurfaceTool, points: PackedVector3Array, width: float, viewer: Vector3) -> void:
	## This function adds a flat strip along points, turned to face the viewer
	for i in points.size() - 1:
		var a := points[i]
		var b := points[i + 1]
		var side := (b - a).cross(viewer - a).normalized() * width * 0.5
		tool.add_vertex(a - side)
		tool.add_vertex(a + side)
		tool.add_vertex(b + side)
		tool.add_vertex(a - side)
		tool.add_vertex(b + side)
		tool.add_vertex(b - side)


static func _bolt_shader() -> Shader:
	## This function gives the bolt's look: bright, glowing, seen through the haze
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, fog_disabled, shadows_disabled;
uniform float glow = 1.0;
void fragment() {
	ALBEDO = vec3(0.85, 0.9, 1.0) * 6.0 * glow;
}
"""
	return shader
