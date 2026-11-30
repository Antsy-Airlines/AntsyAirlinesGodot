extends Node3D
## The scenery outside the plane in flight: Kushagra's mountain terrain (from flight.tscn), copied into rows
## of tiles under and beside the plane that slide backwards once and are removed behind it, so no new islands keep appearing.
## After a while clouds close in over the terrain; the sky above stays visible.
## The plane holds still while flying (so players can walk around inside it); only this scenery moves.
## Place this node where the plane is, facing the way it flies (+z). Every computer slides it by itself.

# Declaring Default/Const variables
const TERRAIN_SCENE := preload("res://assets/terrain/mountain3D.glb") # Kushagra's terrain

@export var tile_count: int = 5 # terrain copies in each row
@export var row_count: int = 3 # rows side by side: left of the plane, under it and right of it
@export var tile_length: float = 580.0 # metres one tile covers along the flight and across (the terrain at 10x scale)
@export var terrain_scale: float = 10.0 # same scale as flight.tscn
@export var drop: float = 400.0 # metres below the plane the terrain sits (same as flight.tscn)
@export var speed: float = 45.0 # metres per second the scenery slides past (the plane's speed)

# controls for the clouds (PLACEHOLDER: white fog until real clouds are made)
@export var world_env: WorldEnvironment # the sky, fogged over for the clouds
@export var flight_sky: Sky # the sky in flight (same as flight.tscn), its ground matching the cloud color
@export var cloud_delay: float = 120.0 # seconds of flying before the clouds close in
@export var cloud_fade_time: float = 20.0 # seconds the clouds take to cover everything
@export var cloud_density: float = 0.012 # fog thickness once covered (hides the terrain, the cabin stays clear)
@export var cloud_color: Color = Color(0.66, 0.7, 0.76) # cloud color, same as flight.tscn's fog and sky ground
@export var quiet_db: float = -30.0 # how much quieter the engines get once the clouds cover everything (barely heard)

# Declaring tracking variables
var running: bool = false # true while the scenery slides
var time_flying: float = 0.0 # seconds since the flight started (the takeoff sets it for late joiners)
var quiet_sounds: Array = [] # sound players that fade with the clouds (the takeoff gives it the engines)
var _loud_db: Array = [] # each quiet sound's volume before the clouds
var _tiles: Array[Node3D] = [] # the terrain copies still ahead of or beside the plane
var _env: Environment # our own copy of the sky settings, so the clouds never leak into the next game


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	visible = false

	# laying the rows side by side, each starting one tile behind the plane
	for row in row_count:
		var side = (row - (row_count - 1) / 2.0) * tile_length # metres left (-) or right (+) of the plane
		for i in tile_count:
			var tile = TERRAIN_SCENE.instantiate()
			tile.scale = Vector3.ONE * terrain_scale
			tile.position = Vector3(side, -drop, (i - 1) * tile_length)
			add_child(tile)
			_tiles.append(tile)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	# Guard case for scenery that isn't sliding yet
	if not running:
		return

	# thickening the clouds once we have flown long enough
	time_flying += delta
	if _env != null:
		_env.fog_density = cloud_density * cloud_cover()

	# the engines fade as the clouds close in
	for i in quiet_sounds.size():
		quiet_sounds[i].volume_db = _loud_db[i] + quiet_db * cloud_cover()

	for tile in _tiles.duplicate():
		# sliding back past the plane
		tile.position.z -= speed * delta

		# a tile that went too far behind is removed, not sent back to the front
		if tile.position.z < -tile_length * 1.5:
			_tiles.erase(tile)
			tile.queue_free()


func start(at: Transform3D) -> void:
	## This function shows the scenery under the plane and starts sliding it
	# at: where the plane is, facing the way it flies
	global_transform = at
	visible = true
	running = true

	# remembering how loud the fading sounds are before the clouds
	_loud_db = quiet_sounds.map(func(s): return s.volume_db)

	# Guard case for no sky to put clouds in
	if world_env == null:
		return

	# swapping in our own copy of the sky settings, with the clouds (fog) still clear
	_env = world_env.environment.duplicate()
	_env.fog_enabled = true
	_env.fog_density = 0.0
	_env.fog_light_color = cloud_color
	_env.fog_sky_affect = 0.0 # the sky stays visible above the clouds
	if flight_sky != null:
		_env.sky = flight_sky
	world_env.environment = _env


func cloud_cover() -> float:
	## This function says how much the clouds cover right now (0 = clear, 1 = only clouds outside)
	return clampf((time_flying - cloud_delay) / cloud_fade_time, 0.0, 1.0)


func tile_spots() -> Array:
	## This function gives where each tile is along the flight right now, for tests
	return _tiles.map(func(t): return t.position.z)
