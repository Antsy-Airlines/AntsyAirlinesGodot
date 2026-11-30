extends Node3D
## Drifts the mountain island with the water and sends it back upstream after a random gap, so it loops like the water.
## Now and then also spawns a smaller copy of the mountain, which is removed once it passes.

# Declaring Default/Const variables
const MOUNTAIN_SCENE := preload("res://assets/terrain/mountain3D.glb") # the island model (same as the Terrain node)
const MODEL_TOP := 31.4 # height of the model's peak above its origin at scale 1 (measured), used to sink it before rising
const MODEL_RADIUS := 29.0 # half the model's width at scale 1 (measured)
@export var water: MeshInstance3D # the water plane; this node sets its shader's scroll_velocity
@export var terrain: Node3D # the mountain island already in the scene
@export var clouds: MeshInstance3D # the cloud plane; this node sets its shader's scroll_velocity too
@export var flow: Vector2 = Vector2(0.0, -150.0) # water, cloud, and island speed in world units per second on x and z
@export var first_spawn_delay: float = 2.0 # seconds before the first copy, so one shows up soon after the scene starts
@export var min_interval: float = 30.0 # shortest gap before a copy spawns or the mountain comes back, in seconds
@export var max_interval: float = 75.0 # longest gap, in seconds
@export var spawn_distance: float = 8000.0 # how far upstream of this node islands appear
@export var rise_time: float = 3.0 # seconds an island takes to rise out of the water, so it does not pop in
@export var despawn_distance: float = 10500.0 # how far downstream of this node islands are removed (past the solid fog, so they never vanish in view)
@export var spawn_half_width: float = 600.0 # islands appear up to this far to either side
@export var min_size: float = 80.0 # smallest copy radius
@export var max_size: float = 200.0 # largest copy radius
@export var min_gap: float = 400.0 # smallest open water between a new island and any other island

# Declaring tracking variables
var _islands: Array[Node3D] = [] # islands on the water right now, the mountain included
var _time_left: float # seconds until the next copy
var _terrain_wait: float # seconds until the mountain comes back, while it is hidden


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	_islands.append(terrain) # it starts where it was placed in the scene
	_time_left = first_spawn_delay
	water.mesh.material.set_shader_parameter("scroll_velocity", flow) # islands, water, and clouds move together
	if clouds:
		clouds.mesh.material.set_shader_parameter("scroll_velocity", flow)


# Called every frame
func _process(delta: float) -> void:
	var velocity := Vector3(flow.x, 0.0, flow.y)
	if velocity.is_zero_approx():
		return
	var dir := velocity.normalized()

	# moving islands with the water, rising until at the surface, and removing the ones that have passed
	for island in _islands.duplicate():
		island.global_position += velocity * delta
		island.global_position.y = minf(island.global_position.y + island.scale.y * MODEL_TOP / rise_time * delta, global_position.y)
		if (island.global_position - global_position).dot(dir) > despawn_distance:
			_islands.erase(island)
			if island == terrain:
				terrain.visible = false
				_terrain_wait = randf_range(min_interval, max_interval)
			else:
				island.queue_free()

	# bringing the mountain back upstream after its gap
	if not terrain.visible:
		_terrain_wait -= delta
		if _terrain_wait <= 0.0:
			_place(terrain, dir)
			terrain.visible = true

	_time_left -= delta
	if _time_left <= 0.0:
		_time_left = randf_range(min_interval, max_interval)
		var copy: Node3D = MOUNTAIN_SCENE.instantiate()
		copy.scale = Vector3.ONE * randf_range(min_size, max_size) / MODEL_RADIUS
		add_child(copy)
		_place(copy, dir)


func _place(island: Node3D, dir: Vector3) -> void:
	## This function puts an island upstream at a random sideways spot and turn, under the water so it rises
	# island: the mountain or a copy
	# dir: the direction the water flows
	var side := dir.cross(Vector3.UP)
	var radius := island.scale.x * MODEL_RADIUS
	var spot := Vector3.ZERO
	for attempt in 10: # trying a few sideways spots until one is clear of the other islands
		spot = global_position - dir * spawn_distance + side * randf_range(-spawn_half_width, spawn_half_width)
		if _is_clear(spot, radius):
			break
		spot -= dir * min_gap # still blocked, so it goes farther upstream, behind the fog
	island.global_position = spot
	island.global_position.y = global_position.y - island.scale.y * MODEL_TOP
	island.rotation.y = randf() * TAU
	_islands.append(island)


func _is_clear(spot: Vector3, radius: float) -> bool:
	## This function checks that a spot has at least min_gap of open water to every island already on the water
	# spot: where the new island would go
	# radius: the new island's radius
	for other in _islands:
		var flat := Vector2(spot.x - other.global_position.x, spot.z - other.global_position.z)
		if flat.length() < radius + other.scale.x * MODEL_RADIUS + min_gap:
			return false
	return true
