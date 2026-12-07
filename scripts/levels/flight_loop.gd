extends Node3D
## The scenery outside the plane in flight: Kushagra's mountain terrain (from flight.tscn), copied into a few
## islands that come one at a time, alternating left and right of the plane. Haze thickens toward the horizon
## (depth fog), so the next island stays hidden until the one before it has gone by, and the edge of the ocean never shows.
## They slide backwards once and are removed behind the plane, so no new islands keep appearing.
## After a while clouds close in until only white shows outside the windows.
## The plane holds still while flying (so players can walk around inside it); only this scenery moves.
## Place this node where the plane is, facing the way it flies (+z). Every computer slides it by itself.

# Declaring Default/Const variables
const TERRAIN_SCENE := preload("res://assets/terrain/mountain3D.glb") # Kushagra's terrain

@export var island_count: int = 4 # terrain copies, one after another
@export var island_gap: float = 2200.0 # metres between islands along the flight (one island is 580 across at 10x scale)
@export var island_side: float = 700.0 # metres left or right of the plane each island passes
@export var first_island: float = 900.0 # metres ahead of the plane the first island starts
@export var terrain_scale: float = 10.0 # same scale as flight.tscn
@export var drop: float = 80.0 # metres below the plane the water and islands sit (close enough to see from the emergency door)
@export var speed: float = 45.0 # metres per second the scenery slides past (the plane's speed)
@export var haze_begin: float = 700.0 # metres from the plane where the haze starts
@export var haze_end: float = 1600.0 # metres from the plane where only haze shows (hides the next island and the ocean's edge)

# controls for the clouds (PLACEHOLDER: white fog until real clouds are made)
@export var world_env: WorldEnvironment # the sky, fogged over for the clouds
@export var cloud_delay: float = 120.0 # seconds of flying before the clouds close in
@export var cloud_fade_time: float = 20.0 # seconds the clouds take to cover everything
@export var cloud_end: float = 300.0 # metres from the plane where only cloud shows once covered (hides the terrain, the cabin stays clear)
@export var cloud_color: Color = Color(0.92, 0.94, 0.97) # cloud white
@export var quiet_db: float = -30.0 # how much quieter the engines get once the clouds cover everything (barely heard)

# Declaring tracking variables
var running: bool = false # true while the scenery slides
var time_flying: float = 0.0 # seconds since the flight started (the takeoff sets it for late joiners)
var quiet_sounds: Array = [] # sound players that fade with the clouds (the takeoff gives it the engines)
var _loud_db: Array = [] # each quiet sound's volume before the clouds
var _islands: Array[Node3D] = [] # the terrain copies still ahead of or beside the plane
var clear_from: float = -1.0 # time_flying when the clouds started clearing for the landing (-1 = not clearing)
var _env: Environment # our own copy of the sky settings, so the clouds never leak into the next game


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	visible = false
	$Water.position.y = -drop # keep the ocean at the same height as the island bases

	# laying the islands out ahead of the plane, one every island_gap metres, alternating sides
	for i in island_count:
		var island = TERRAIN_SCENE.instantiate()
		island.scale = Vector3.ONE * terrain_scale
		var side = island_side if i % 2 == 0 else -island_side
		island.position = Vector3(side, -drop, first_island + i * island_gap)
		add_child(island)
		_islands.append(island)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	# Guard case for scenery that isn't sliding yet
	if not running:
		return

	# thickening the clouds once we have flown long enough
	time_flying += delta
	if _env != null:
		_env.fog_depth_begin = lerpf(haze_begin, 0.0, cloud_cover())
		_env.fog_depth_end = lerpf(haze_end, cloud_end, cloud_cover())

	# the engines fade as the clouds close in
	for i in quiet_sounds.size():
		quiet_sounds[i].volume_db = _loud_db[i] + quiet_db * cloud_cover()

	for island in _islands.duplicate():
		# sliding back past the plane
		island.position.z -= speed * delta

		# an island lost in the haze behind is removed, not sent back to the front
		if island.position.z < -haze_end:
			_islands.erase(island)
			island.queue_free()


func start(at: Transform3D) -> void:
	## This function shows the scenery under the plane and starts sliding it
	# at: where the plane is, facing the way it flies
	global_transform = at
	visible = true
	running = true

	# the water pattern slides back with the islands (the water shader scrolls in world space)
	var flow = -global_basis.z * speed
	var water = $Water
	water.material_override = water.material_override.duplicate()
	water.material_override.set_shader_parameter("scroll_velocity", Vector2(flow.x, flow.z))

	# remembering how loud the fading sounds are before the clouds
	_loud_db = quiet_sounds.map(func(s): return s.volume_db)

	# Guard case for no sky to put clouds in
	if world_env == null:
		return

	# swapping in our own copy of the sky settings: haze toward the horizon, the clouds still clear
	_env = world_env.environment.duplicate()
	_env.fog_enabled = true
	_env.fog_mode = Environment.FOG_MODE_DEPTH
	_env.fog_density = 1.0 # fully hidden at the end of the haze
	_env.fog_depth_begin = haze_begin
	_env.fog_depth_end = haze_end
	_env.fog_light_color = cloud_color
	_env.fog_sky_affect = 1.0 # the sky turns white too
	world_env.environment = _env


func skip_ahead(seconds: float) -> void:
	## This function jumps the scenery to where it is after flying a while (a late joiner catching up)
	# seconds: how long the flight has been going
	time_flying = seconds
	for island in _islands.duplicate():
		island.position.z -= speed * seconds
		if island.position.z < -haze_end:
			_islands.erase(island)
			island.queue_free()


func cloud_cover() -> float:
	## This function says how much the clouds cover right now (0 = clear, 1 = only clouds outside)
	var cover = clampf((time_flying - cloud_delay) / cloud_fade_time, 0.0, 1.0)
	if clear_from >= 0.0:
		cover *= 1.0 - clampf((time_flying - clear_from) / cloud_fade_time, 0.0, 1.0)
	return cover


func clear_clouds() -> void:
	## This function starts clearing the clouds, so the crew can see the runway on the final approach
	if clear_from < 0.0:
		clear_from = time_flying


func island_spots() -> Array:
	## This function gives where each island is along the flight right now, for tests
	return _islands.map(func(t): return t.position.z)
