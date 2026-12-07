class_name BodyLanguage
extends SkeletonModifier3D
## Poses an ant's arms, torso and head on top of whatever animation is playing, so characters react to what is
## happening around them: carrying a crate or a tray, flailing for balance in turbulence, panicking when the plane
## is falling apart, and the emotes (wave, cheer, shrug, point).
## Something else decides what the body should be doing (character_life.gd for players, the passenger for NPCs) by
## setting the goal weights below; each weight eases toward its goal here, so poses blend in and out smoothly.
## With every weight at 0 this does nothing, so it costs nothing on a character that is just walking around.
## Runs after the AnimationPlayer has posed the skeleton each frame (see SkeletonModifier3D).

# Declaring Default/Const variables
enum Emote { NONE, WAVE, CHEER, SHRUG, POINT }
const BLEND_RATE := 8.0 # how fast weights ease toward their goals (per second)
const QUIET := 0.001 # weights below this count as off

@export var torso_bone: StringName = &"Bone.001"
@export var head_bone: StringName = &"Bone.002"
@export var upper_arm_l: StringName = &"Bone.004.L"
@export var forearm_l: StringName = &"Bone.005.L"
@export var upper_arm_r: StringName = &"Bone.004.R"
@export var forearm_r: StringName = &"Bone.005.R"

# Goals, set every frame by whoever drives this body (0 = off, 1 = full pose)
var carry_goal: float = 0.0 # arms out in front, holding something
var brace_goal: float = 0.0 # arms out for balance and the body swaying (turbulence)
var panic_goal: float = 0.0 # hands on the head and the head shaking (or arms waving while moving)
var down_goal: float = 0.0 # knocked down: limbs splayed (the driver tips the whole body over)
var emote: int = Emote.NONE # which emote to show while emote_goal is up
var emote_goal: float = 0.0
var moving: bool = false # true while the character walks (panic waves the arms instead of holding the head)

# Weights actually shown (ease toward the goals)
var carry: float = 0.0
var brace: float = 0.0
var panic: float = 0.0
var down: float = 0.0
var emote_weight: float = 0.0
var _shown_emote: int = Emote.NONE # the emote fading out keeps its pose while a new one is asked for
var _t: float = 0.0 # running clock for the wobbles
var _bones: Dictionary = {} # bone name -> index (-1 if the rig doesn't have it)


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	var skeleton = get_skeleton()
	for bone_name in [torso_bone, head_bone, upper_arm_l, forearm_l, upper_arm_r, forearm_r]:
		_bones[bone_name] = skeleton.find_bone(bone_name) if skeleton != null else -1
	_t = randf() * 10.0 # crowds don't wobble in step


func is_posing() -> bool:
	## This function says if any pose is showing at all
	return maxf(maxf(carry, brace), maxf(maxf(panic, down), emote_weight)) > QUIET \
			or maxf(maxf(carry_goal, brace_goal), maxf(maxf(panic_goal, down_goal), emote_goal)) > QUIET


func step(delta: float) -> void:
	## This function eases every weight toward its goal (called by the modification, and by tests)
	# delta: seconds since the last update
	var k = 1.0 - exp(-BLEND_RATE * delta)
	carry = lerpf(carry, carry_goal, k)
	brace = lerpf(brace, brace_goal, k)
	panic = lerpf(panic, panic_goal, k)
	down = lerpf(down, down_goal, k)
	# a new emote takes over once the old one has faded out
	if emote != _shown_emote:
		emote_weight = lerpf(emote_weight, 0.0, k)
		if emote_weight < 0.05:
			_shown_emote = emote
	else:
		emote_weight = lerpf(emote_weight, emote_goal if emote != Emote.NONE else 0.0, k)
	_t += delta


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	# Guard case for a body with nothing to show
	if not is_posing():
		return
	step(delta)
	# the skeleton only re-runs its modifiers when a bone changed, and a still animation (falling, sitting)
	# changes nothing, so it is nudged every frame a pose is showing (the wobbles need it)
	var skeleton = get_skeleton()
	if skeleton != null and skeleton.get_bone_count() > 0:
		skeleton.set_bone_pose_rotation(0, skeleton.get_bone_pose_rotation(0))


func _process_modification_with_delta(_delta: float) -> void:
	## This function poses the bones from the weights (see SkeletonModifier3D)
	# _delta: seconds since the last update
	# Guard case for a body with nothing to show
	if not is_posing():
		return

	_pose_brace()
	_pose_panic()
	_pose_carry()
	_pose_emote()
	_pose_down()


# ---------------- the poses (skeleton space: +Y up, the rig faces +Z, its left arm reaches toward +X) ----------------

func _pose_brace() -> void:
	## Arms thrown out to the sides, flapping for balance, and the body swaying side to side
	if brace <= QUIET:
		return
	var flap = sin(_t * 9.0) * 0.35
	var sway = sin(_t * 3.1) * 0.22 + sin(_t * 7.3) * 0.06
	_turn(torso_bone, Quaternion(Vector3.BACK, sway * brace) * Quaternion(Vector3.RIGHT, 0.12 * brace))
	_aim(upper_arm_l, Vector3(1.0, 0.25 + flap, 0.15), brace)
	_aim(forearm_l, Vector3(1.0, 0.45 + flap, 0.0), brace)
	_aim(upper_arm_r, Vector3(-1.0, 0.25 - flap, 0.15), brace)
	_aim(forearm_r, Vector3(-1.0, 0.45 - flap, 0.0), brace)


func _pose_panic() -> void:
	## Standing still: hands clamped on the head, which shakes. Moving: both arms waving over the head.
	if panic <= QUIET:
		return
	if moving:
		var wave = sin(_t * 12.0)
		_aim(upper_arm_l, Vector3(0.45, 1.0, 0.2 + 0.4 * wave), panic)
		_aim(forearm_l, Vector3(0.3, 1.0, 0.3 * wave), panic)
		_aim(upper_arm_r, Vector3(-0.45, 1.0, 0.2 - 0.4 * wave), panic)
		_aim(forearm_r, Vector3(-0.3, 1.0, -0.3 * wave), panic)
	else:
		_aim(upper_arm_l, Vector3(0.7, 0.75, 0.35), panic)
		_aim(forearm_l, Vector3(-0.7, 0.55, 0.25), panic)
		_aim(upper_arm_r, Vector3(-0.7, 0.75, 0.35), panic)
		_aim(forearm_r, Vector3(0.7, 0.55, 0.25), panic)
	_turn(head_bone, Quaternion(Vector3.UP, sin(_t * 14.0) * 0.35 * panic))


func _pose_carry() -> void:
	## Both arms reaching forward, forearms turned in, holding something in front of the chest
	if carry <= QUIET:
		return
	_aim(upper_arm_l, Vector3(0.3, -0.3, 1.0), carry)
	_aim(forearm_l, Vector3(-0.35, 0.15, 1.0), carry)
	_aim(upper_arm_r, Vector3(-0.3, -0.3, 1.0), carry)
	_aim(forearm_r, Vector3(0.35, 0.15, 1.0), carry)


func _pose_emote() -> void:
	## The emote being shown
	var w = emote_weight
	if w <= QUIET:
		return
	match _shown_emote:
		Emote.WAVE:
			var wave = sin(_t * 10.0) * 0.55
			_aim(upper_arm_r, Vector3(-0.55, 1.0, 0.25), w)
			_aim(forearm_r, Vector3(-0.2 + wave, 1.0, 0.3), w)
			_turn(head_bone, Quaternion(Vector3.BACK, 0.12 * w))
		Emote.CHEER:
			var bounce = absf(sin(_t * 7.0)) * 0.35
			_aim(upper_arm_l, Vector3(0.45, 1.0, 0.1 + bounce), w)
			_aim(forearm_l, Vector3(0.25, 1.0, bounce), w)
			_aim(upper_arm_r, Vector3(-0.45, 1.0, 0.1 + bounce), w)
			_aim(forearm_r, Vector3(-0.25, 1.0, bounce), w)
			_turn(head_bone, Quaternion(Vector3.LEFT, 0.25 * w))
		Emote.SHRUG:
			var lift = 0.15 + absf(sin(_t * 2.5)) * 0.1
			_aim(upper_arm_l, Vector3(0.7, -0.55 + lift, 0.25), w)
			_aim(forearm_l, Vector3(0.75, 0.35, 0.8), w)
			_aim(upper_arm_r, Vector3(-0.7, -0.55 + lift, 0.25), w)
			_aim(forearm_r, Vector3(-0.75, 0.35, 0.8), w)
			_turn(head_bone, Quaternion(Vector3.BACK, -0.25 * w))
		Emote.POINT:
			_aim(upper_arm_r, Vector3(-0.1, 0.15, 1.0), w)
			_aim(forearm_r, Vector3(-0.05, 0.2, 1.0), w)
			_turn(torso_bone, Quaternion(Vector3.UP, 0.15 * w))


func _pose_down() -> void:
	## Knocked flat: arms and head flopped out (the driver lays the whole body down)
	if down <= QUIET:
		return
	var twitch = sin(_t * 5.0) * 0.08
	_aim(upper_arm_l, Vector3(1.0, 0.6 + twitch, -0.3), down)
	_aim(forearm_l, Vector3(0.6, 1.0, -0.2), down)
	_aim(upper_arm_r, Vector3(-1.0, 0.5 - twitch, -0.35), down)
	_aim(forearm_r, Vector3(-0.8, 0.3, -0.6), down)
	_turn(head_bone, Quaternion(Vector3.UP, 0.5 * down) * Quaternion(Vector3.LEFT, -0.3 * down))


# ---------------- helpers ----------------

func aim_rotation(bone: int, dir: Vector3) -> Basis:
	## This function gives a bone's skeleton-space rotation that points it along dir, built from its rest pose
	## (bones run along their own +Y), so a pose looks the same whatever animation was playing underneath
	# bone: the bone index
	# dir: where the bone should point, in skeleton space
	var rest = get_skeleton().get_bone_global_rest(bone).basis.orthonormalized()
	var turn = Quaternion(rest.y.normalized(), dir.normalized())
	return Basis(turn) * rest


func _aim(bone_name: StringName, dir: Vector3, weight: float) -> void:
	## This function blends a bone from its animated pose toward pointing along dir
	var bone: int = _bones.get(bone_name, -1)
	if bone < 0:
		return
	var skeleton = get_skeleton()
	var pose = skeleton.get_bone_global_pose(bone)
	var from = Quaternion(pose.basis.orthonormalized())
	var to = Quaternion(aim_rotation(bone, dir))
	pose.basis = Basis(from.slerp(to, clampf(weight, 0.0, 1.0))).scaled(pose.basis.get_scale())
	skeleton.set_bone_global_pose(bone, pose)


func _turn(bone_name: StringName, turn: Quaternion) -> void:
	## This function turns a bone on top of its animated pose, in skeleton space
	var bone: int = _bones.get(bone_name, -1)
	if bone < 0:
		return
	var skeleton = get_skeleton()
	var pose = skeleton.get_bone_global_pose(bone)
	pose.basis = Basis(turn) * pose.basis
	skeleton.set_bone_global_pose(bone, pose)
