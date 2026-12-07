extends CharacterBody3D

signal seat_changed(seated: bool) # emitted on every computer when this player sits down or gets up

const SPEED = 5.0
const JUMP_VELOCITY = 4.5
const SHOVE_FADE = 6.0 # metres per second each second a turbulence shove dies away
const MIN_STEP_HEIGHT = 0.01 # rises smaller than this are left to move_and_slide
const STEP_PROBE_DISTANCE = 0.05 # how far past a ledge's edge the surface check looks

## Tallest ledge the player walks up (or down) without jumping or falling. Keep floor_snap_length similar.
@export var max_step_height: float = 0.35
@export_range(1.0, 3.0, 0.1) var sprint_multiplier := 1.8 # walk speed scale while Shift is held with free hands

# State variables
@export var on_floor: bool
@export var on_floor_previous: bool
@export var just_landed: bool
@export var velocity_proxy: Vector3 = Vector3.ZERO
@export var head_look: Vector2 = Vector2.ZERO # radians (yaw, pitch) the head turns while seated, set by our camera and synced
var seat: Seat = null # the seat this player sits in (null when standing), set on every computer by the seat
var username: String = "" # name from the title screen, set by the spawner before the player is added
var speed_mul: float = 1.0 # walk speed scale, lowered by the cargo manager while carrying something heavy
var hands_free := true # false while carrying or holding a crate (set by the cargo manager), which blocks sprinting
var held_item: String = "" # "food" or "water" from the galley, "" for empty hands (set on every computer by the food service)
@export var emote: int = 0 # BodyLanguage.Emote playing now (0 = none), set by our own CharacterLife and synced
@export var knocked_down: bool = false # true while turbulence has us flat on the floor, set by our own CharacterLife and synced
var shove: Vector3 = Vector3.ZERO # metres per second a turbulence jolt pushes us, fading out (our own computer)


@onready var char_mesh = $CharacterMesh
@onready var animation_player = $AnimationPlayer
@onready var footstep_sound = $FootstepPlayer3D
@onready var jump_sound = $JumpPlayer3D
@onready var land_sound = $LandPlayer3D
@onready var name_tag: Label3D = $NameTag # floating name above the player

func _enter_tree() -> void:
	set_multiplayer_authority(name.to_int())

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	name_tag.text = username
	name_tag.visible = !is_multiplayer_authority() # hiding our own tag, others still see it

func _update_animation() -> void:
	if seat != null:
		animation_player.speed_scale = 1
		animation_player.play("sit")
	elif knocked_down:
		animation_player.speed_scale = 1
		animation_player.play("fall")
	elif not on_floor:
		animation_player.speed_scale = 1
		# rising off a jump, then falling
		animation_player.play("jump" if velocity_proxy.y > 0.5 else "fall")
	elif velocity_proxy.length() > 0.1:
		# running plays the walk faster, so the feet keep up with the ground
		var stride = clampf(Vector2(velocity_proxy.x, velocity_proxy.z).length() / SPEED, 0.6, 1.8)
		# compare against facing (rig faces local +Z) so it holds after mouse-look turns the body
		if velocity_proxy.dot(transform.basis.z) > 0:
			animation_player.speed_scale = stride
			animation_player.play("Walk")
		else:
			animation_player.speed_scale = -stride
			animation_player.play("Walk")
	else:
		animation_player.play("Idle")

func _on_footstep() -> void:
	if multiplayer.is_server():
		return
	# play footstep sound here
	footstep_sound.play()
	pass

func _physics_process(delta: float) -> void:
	# test playing animation
	_update_animation()

	if !is_multiplayer_authority():
		return

	# Guard case for sitting: the seat holds us, and Jump only gets us up
	if seat != null:
		_stay_seated()
		return

	# Add the gravity.
	if not is_on_floor():
		velocity += get_gravity() * delta

	# Handle jump (on_floor also covers rolling down a step edge). Nobody jumps while knocked flat.
	if Input.is_action_just_pressed("jump") and on_floor and not knocked_down:
		velocity.y = JUMP_VELOCITY
		jump_sound.play()

	# Get the input direction and handle the movement/deceleration.
	# As good practice, you should replace UI actions with custom gameplay actions.
	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if knocked_down:
		input_dir = Vector2.ZERO # lying on the floor until we get back up
	var direction := (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	direction = -1 * direction # multiply by negative 1 because rig is flipped backwards
	# Shift runs, but only with free hands
	var sprint := sprint_multiplier if hands_free and Input.is_action_pressed("sprint") else 1.0
	if direction:
		velocity.x = direction.x * SPEED * speed_mul * sprint
		velocity.z = direction.z * SPEED * speed_mul * sprint
	else:
		velocity.x = move_toward(velocity.x, 0, SPEED)
		velocity.z = move_toward(velocity.z, 0, SPEED)

	# a turbulence jolt pushes us on top of walking, and fades out
	if not shove.is_zero_approx():
		velocity.x += shove.x
		velocity.z += shove.z
		shove = shove.move_toward(Vector3.ZERO, SHOVE_FADE * delta)

	_try_step_up(delta)
	move_and_slide()
	on_floor = _is_grounded()
	just_landed = on_floor and not on_floor_previous
	if just_landed:
		land_sound.play()
	on_floor_previous = on_floor
	velocity_proxy = velocity


func take_seat(new_seat: Seat) -> void:
	## This function sits the player down (runs on every computer; our own computer moves us onto the seat)
	# new_seat: the seat we sit in
	seat = new_seat
	velocity = Vector3.ZERO
	velocity_proxy = Vector3.ZERO
	if is_multiplayer_authority():
		head_look = Vector2.ZERO
		global_transform = new_seat.sit_transform()
	seat_changed.emit(true)


func leave_seat(old_seat: Seat) -> void:
	## This function gets the player up (runs on every computer; our own computer moves us to the seat's exit point)
	# old_seat: the seat we are getting up from
	# Guard case for a seat we aren't in
	if seat != old_seat:
		return
	seat = null
	if is_multiplayer_authority():
		global_transform = old_seat.exit_transform()
		on_floor_previous = true # standing up isn't a landing
	seat_changed.emit(false)
	head_look = Vector2.ZERO


func _stay_seated() -> void:
	## This function keeps our seated player on the seat, and turns a Jump press into getting up (the press is used up)
	if Input.is_action_just_pressed("jump"):
		seat.request_stand()
		# Guard case for having got up already (offline, the server answers at once)
		if seat == null:
			return

	# following the seat, so we stay put when the plane moves
	global_transform = seat.sit_transform()
	velocity = Vector3.ZERO
	velocity_proxy = Vector3.ZERO
	on_floor = true
	on_floor_previous = true
	just_landed = false


func _is_grounded() -> bool:
	## On the floor, or still walking down off a step: the rounded capsule rolls over ledge edges
	## for a few frames, which shouldn't count as falling (no fall animation or land sound on stairs).
	if is_on_floor():
		return true
	return on_floor_previous and velocity.dot(up_direction) <= 0.0 \
			and test_move(global_transform, -up_direction * max_step_height)


func _try_step_up(delta: float) -> void:
	## Lifts the player onto a low ledge that blocks this frame's horizontal move.
	## Sweeps the real collision shape (up, forward, down) so off-centre hits and ceilings are respected.
	if not is_on_floor():
		return
	var motion := Vector3(velocity.x, 0.0, velocity.z) * delta
	if motion.is_zero_approx():
		return

	# only step when a wall-like surface blocks the move (slopes are left to move_and_slide)
	var hit := KinematicCollision3D.new()
	if not test_move(global_transform, motion, hit) or _is_walkable(hit.get_normal()):
		return

	# rise as far as the ceiling allows
	var rise := up_direction * max_step_height
	if test_move(global_transform, rise, hit):
		rise = hit.get_travel()
	if rise.dot(up_direction) < MIN_STEP_HEIGHT:
		return

	# the raised shape must be able to make the move
	var raised := global_transform.translated(rise)
	if test_move(raised, motion):
		return

	# and land on walkable ground no higher than we rose
	if not test_move(raised.translated(motion), -rise, hit):
		return
	var height := _ledge_height(hit, motion.normalized())
	if height < MIN_STEP_HEIGHT or height > rise.dot(up_direction):
		return

	# the rise sweep already proved this height is clear above us
	global_position += up_direction * height


func _ledge_height(hit: KinematicCollision3D, forward: Vector3) -> float:
	## Height of the walkable surface the step sweep landed on, above our feet (-1 if not walkable).
	## The rounded capsule usually lands on the ledge's corner, whose normal is slanted and whose
	## contact sits below the top, so a short ray just past the contact point reads the real surface.
	if _is_walkable(hit.get_normal()):
		return (hit.get_position() - global_position).dot(up_direction)
	var probe := hit.get_position() + forward * STEP_PROBE_DISTANCE
	var query := PhysicsRayQueryParameters3D.create(
			probe + up_direction * STEP_PROBE_DISTANCE, probe - up_direction * STEP_PROBE_DISTANCE,
			collision_mask, [get_rid()])
	var ray := get_world_3d().direct_space_state.intersect_ray(query)
	if ray.is_empty() or not _is_walkable(ray.normal):
		return -1.0
	return (ray.position - global_position).dot(up_direction)


func _is_walkable(normal: Vector3) -> bool:
	return normal.angle_to(up_direction) <= floor_max_angle
