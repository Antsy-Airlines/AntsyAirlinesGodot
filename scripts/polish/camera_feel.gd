extends Node
## Makes the plane feel physical through the local camera:
## - trauma-based shake: hits add "trauma" (0..1) that decays; the shake is trauma squared, so small bumps stay
##   subtle and big hits really jolt. It turns the camera (pitch, yaw, roll) with smooth noise, on top of the
##   small sideways jolt the Turbulence challenge already gives.
## - a small FOV kick as the plane rolls down the runway and lifts off, easing back once flying.
## Sources: rough air (steady rumble), integrity hits (a jolt sized to the damage), the takeoff roll, the crash.
## Only turns the local player's current camera (never a cutscene camera): its own local rotation and fov (the mouse look turns its parent), and puts them
## back when it lets go. Local visuals only: does nothing on a headless server.
## CameraFeel.strength scales everything (0 = off), for a motion-sensitivity setting.

# Declaring Default/Const variables
const MAX_ANGLE := Vector3(2.2, 1.6, 3.0) # degrees of pitch, yaw, roll at full trauma
const NOISE_SPEED := 22.0 # how fast the shake wanders
const DECAY := 0.9 # trauma lost per second
const FOV_KICK := 7.0 # extra degrees of field of view at the peak of the takeoff

static var strength: float = 1.0 # 0 = no shake or FOV kick (motion-sensitive players), 1 = full

@export var takeoff: Node # phase_changed(phase): 0 parked, 1 taking off, 2 flying
@export var integrity: Node # integrity_changed(value, dif), crashed
@export var turbulence: Node # .active

# Declaring tracking variables
var trauma: float = 0.0 # 0..1
var fov_kick: float = 0.0 # degrees added to the camera's fov right now
var _fov_goal: float = 0.0
var _phase: int = 0
var _time: float = 0.0
var _noise := FastNoiseLite.new()
var _cam: Camera3D # the camera we are moving
var _cam_rotation: Vector3 # its rotation before we touched it
var _cam_fov: float # its fov before we touched it


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		set_process(false)
		return
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 1.0
	if takeoff != null and takeoff.has_signal("phase_changed"):
		takeoff.phase_changed.connect(_on_phase_changed)
	if integrity != null:
		if integrity.has_signal("integrity_changed"):
			integrity.integrity_changed.connect(_on_integrity_changed)
		if integrity.has_signal("crashed"):
			integrity.crashed.connect(func(): add_trauma(1.0))


func add_trauma(amount: float) -> void:
	## This function shakes the camera harder (amount 0..1 is added, capped at 1)
	trauma = clampf(trauma + amount, 0.0, 1.0)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	_time += delta

	# steady sources keep a floor under the trauma while they last
	var floor_level := 0.0
	if turbulence != null and turbulence.get("active") == true:
		floor_level = 0.42
	elif _phase == 1:
		floor_level = 0.22 # rumbling down the runway
	trauma = maxf(trauma - DECAY * delta, floor_level)

	# the FOV eases toward its goal: up while taking off, back to normal once flying
	fov_kick = lerpf(fov_kick, _fov_goal, 1.0 - exp(-delta * (1.2 if _fov_goal > fov_kick else 0.5)))

	_apply()


func shake_angles() -> Vector3:
	## This function gives the camera turn (degrees of pitch, yaw, roll) for the trauma right now
	var amount := trauma * trauma * strength
	if amount <= 0.0:
		return Vector3.ZERO
	var t := _time * NOISE_SPEED
	return Vector3(
		MAX_ANGLE.x * _noise.get_noise_2d(t, 0.0),
		MAX_ANGLE.y * _noise.get_noise_2d(t, 100.0),
		MAX_ANGLE.z * _noise.get_noise_2d(t, 200.0)) * amount


func _apply() -> void:
	## This function moves the current camera, letting go of one we moved before if the view switched
	var cam := get_viewport().get_camera_3d()
	# Guard case for cutscene and debug cameras: only a player's own view is shaken
	if cam != null and not _is_player_camera(cam):
		cam = null
	if cam != _cam:
		_release()
		if cam != null:
			_cam = cam
			_cam_rotation = cam.rotation
			_cam_fov = cam.fov
	if _cam == null:
		return
	var turn := shake_angles()
	_cam.rotation = _cam_rotation + Vector3(deg_to_rad(turn.x), deg_to_rad(turn.y), deg_to_rad(turn.z))
	_cam.fov = _cam_fov + fov_kick * strength


func _is_player_camera(cam: Camera3D) -> bool:
	## This function says if a camera belongs to a player (it hangs somewhere under the player's body)
	var node := cam.get_parent()
	while node != null:
		if node is CharacterBody3D:
			return true
		node = node.get_parent()
	return false


func _release() -> void:
	## This function puts a camera we moved back the way it was
	if _cam != null and is_instance_valid(_cam):
		_cam.rotation = _cam_rotation
		_cam.fov = _cam_fov
	_cam = null


func _exit_tree() -> void:
	_release()


func _on_phase_changed(phase: int) -> void:
	_phase = phase
	if phase == 1:
		_fov_goal = FOV_KICK
		add_trauma(0.35) # brakes off
	else:
		_fov_goal = 0.0
		if phase == 2:
			add_trauma(0.3) # wheels leave the ground


func _on_integrity_changed(_value: float, dif: float) -> void:
	# only real hits jolt (a slow drain moves one point at a time)
	if dif <= -3.0:
		add_trauma(clampf(-dif / 30.0, 0.15, 0.8))
