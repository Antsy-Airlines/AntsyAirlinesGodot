extends Node3D
## Cumulus clouds drifting past the plane in flight, made of soft camera-facing puffs (cloud_puff.gdshader).
## Child of the FlightLoop, in its space (the plane at the origin, flying toward +z). While the flight loop runs,
## every cloud slides back at the flight speed and a cloud that has gone by is moved far ahead again, so the sky
## never empties. As the flight loop's clouds close in (its cloud_cover), new clouds come in closer to the
## plane, so the whiteout looks like flying into a cloud bank instead of a fog switch.
## Clouds never come close enough to cut through the cabin. Local visuals only: nothing is built on a headless
## server.

# Declaring Default/Const variables
const PUFF_SHADER := preload("res://assets/terrain/cloud_puff.gdshader")

@export var cloud_count: int = 28 # clouds in the field at once
@export var puffs_per_cloud: Vector2i = Vector2i(5, 9)
@export var field_ahead: float = 1800.0 # metres ahead of the plane clouds appear
@export var field_behind: float = 300.0 # metres behind the plane a cloud is recycled
@export var field_width: float = 900.0 # metres either side of the plane
@export var height_range: Vector2 = Vector2(-60.0, 160.0) # metres below/above the plane
@export var clearance: float = 70.0 # metres a cloud's middle keeps from the plane (shrinks as clouds close in)
@export var min_clearance: float = 30.0 # the closest clouds pass once the clouds have closed in

# Declaring tracking variables
var clouds: Array[Node3D] = []
var _loop: Node # the flight loop (running, speed, cloud_cover())
var _material: ShaderMaterial
var _rng := RandomNumberGenerator.new()


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	_loop = get_parent()
	if DisplayServer.get_name() == "headless":
		set_process(false)
		return
	_rng.seed = 179 # the same sky for everyone
	_material = ShaderMaterial.new()
	_material.shader = PUFF_SHADER
	var noise := NoiseTexture2D.new()
	noise.seamless = true
	noise.width = 256
	noise.height = 256
	var fast := FastNoiseLite.new()
	fast.frequency = 0.012
	fast.fractal_octaves = 4
	noise.noise = fast
	_material.set_shader_parameter("noise_tex", noise)
	for i in cloud_count:
		var cloud := _make_cloud()
		cloud.position = _spot(_rng.randf_range(-field_behind, field_ahead), 0.0)
		clouds.append(cloud)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	if _loop == null or not _loop.get("running"):
		return
	var speed: float = _loop.speed
	var cover: float = _loop.cloud_cover() if _loop.has_method("cloud_cover") else 0.0
	for cloud in clouds:
		cloud.position.z -= speed * delta
		if cloud.position.z < -field_behind:
			cloud.position = _spot(field_ahead + _rng.randf_range(0.0, 300.0), cover)


func _spot(z: float, cover: float) -> Vector3:
	## This function picks a place for a cloud at distance z ahead, keeping it clear of the plane
	var keep := lerpf(clearance, min_clearance, cover)
	var spot := Vector3.ZERO
	for attempt in 8:
		spot = Vector3(_rng.randf_range(-field_width, field_width), _rng.randf_range(height_range.x, height_range.y), z)
		# Guard case for a spot near the plane's path: try again further out
		if Vector2(spot.x, spot.y).length() >= keep:
			break
		spot.x = signf(spot.x if spot.x != 0.0 else 1.0) * (keep + absf(spot.x))
	return spot


func _make_cloud() -> Node3D:
	## This function builds one cloud: a flat-bottomed heap of puffs, bigger in the middle
	var cloud := Node3D.new()
	cloud.name = "Cloud"
	add_child(cloud)
	var size := _rng.randf_range(35.0, 90.0)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	for p in _rng.randi_range(puffs_per_cloud.x, puffs_per_cloud.y):
		var puff := MeshInstance3D.new()
		puff.mesh = quad
		puff.material_override = _material
		puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var spread := Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(0.0, 0.6), _rng.randf_range(-0.6, 0.6))
		puff.position = spread * size
		var s := size * _rng.randf_range(0.7, 1.3) * (1.0 - absf(spread.x) * 0.35)
		puff.scale = Vector3(s * 1.3, s, 1.0)
		cloud.add_child(puff)
	return cloud


func set_weather_tint(lit: Color, shade: Color, opacity_scale: float = 1.0) -> void:
	## This function recolours every cloud at once (for weather: grey storm clouds, dark night clouds)
	# lit: colour of the sunlit tops; shade: colour of the undersides; opacity_scale: 1 = normal thickness
	if _material == null:
		return
	_material.set_shader_parameter("lit_color", lit)
	_material.set_shader_parameter("shade_color", shade)
	_material.set_shader_parameter("opacity", clampf(0.9 * opacity_scale, 0.0, 1.0))
