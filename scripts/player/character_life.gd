extends Node
## Makes a player's ant react to the flight: it braces and stumbles in turbulence, gets knocked flat by a hard
## jolt, carries crates and trays in its arms, panics when the plane is falling apart, and plays emotes
## (1 wave, 2 cheer, 3 shrug, 4 point).
## Every computer works out the poses itself from things it already knows (turbulence, integrity, who holds what)
## plus the player's synced emote and knocked_down, and hands them to the BodyLanguage on the skeleton.
## Only the player's own computer decides emotes, jolts and knockdowns (the synchronizer sends the result).
## Standing still and bracing keeps an ant on its feet; walking or running through rough air is what throws it about.

# Declaring Default/Const variables
const EMOTE_ACTIONS := ["emote_wave", "emote_cheer", "emote_shrug", "emote_point"] # in BodyLanguage.Emote order
const EMOTE_TIME := 3.0 # seconds an emote plays
const EMOTE_GRACE := 0.3 # seconds after starting an emote before walking cancels it
const PANIC_FROM := 30.0 # integrity at which ants start to panic
const PANIC_FULL := 10.0 # integrity at which they panic as hard as they can
const DOWN_TIME := 1.8 # seconds a knocked-down player lies on the floor
const TIP_RATE := 7.0 # how fast the body tips over and gets back up (per second)
const DOWN_EYE_DROP := 1.3 # metres the first-person view drops while lying down
const DOWN_ROLL := 0.45 # radians the first-person view rolls while lying down
const SPRINTING := 6.0 # metres per second that counts as running (walking is 5)

@export var knock_chance: float = 0.4 # chance turbulence knocks a walking player down when it hits (running: always; standing still: never)
@export var jolt_gap_min: float = 2.5 # shortest gap (seconds) between jolts while the air is rough
@export var jolt_gap_max: float = 4.5 # longest gap
@export var jolt_push: float = 2.5 # metres per second a jolt shoves a standing player sideways
@export var jolt_knock_chance: float = 0.15 # chance a jolt knocks a running player down

# Getting References for everyone in the scene
@onready var player: CharacterBody3D = get_parent()
@onready var body: BodyLanguage = player.get_node_or_null("CharacterMesh/Armature/Skeleton3D/BodyLanguage")
@onready var _mesh: Node3D = player.get_node("CharacterMesh")
@onready var _pivot: Node3D = player.get_node_or_null("CameraPivot")

# Declaring tracking variables
var tip: float = 0.0 # 0 standing, 1 lying flat (eases toward knocked_down)
var _airport: Node # the airport the player is in (looked up now and then)
var _look_in: float = 0.0 # seconds until we look for the airport again
var _was_rough: bool = false # our computer: the air was rough last frame
var _jolt_in: float = 0.0 # our computer: seconds until the next jolt
var _emote_left: float = 0.0 # our computer: seconds the emote keeps playing
var _down_left: float = 0.0 # our computer: seconds until we get back up
var _pivot_y: float = 0.0 # where the camera pivot sits while standing


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	if _pivot != null:
		_pivot_y = _pivot.position.y


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	_find_airport(delta)
	if player.is_multiplayer_authority() and not HighLevelNetworkHandler.is_server_launch():
		_decide(delta)
	_show(delta)


# ---------------- our own player: emotes, jolts, knockdowns ----------------

func _decide(delta: float) -> void:
	## This function reads the emote keys and takes the turbulence hits, for our own player
	# delta: seconds since the last frame
	# getting back up
	if player.knocked_down:
		_down_left -= delta
		if _down_left <= 0.0:
			player.knocked_down = false

	_decide_emote(delta)

	# turbulence: a hit when it starts, then jolts every few seconds while it lasts
	var rough = is_rough()
	if rough and not _was_rough:
		_jolt_in = randf_range(jolt_gap_min, jolt_gap_max)
		if can_fall() and walking() and (running() or randf() < knock_chance):
			knock_down()
	elif rough:
		_jolt_in -= delta
		if _jolt_in <= 0.0:
			_jolt_in = randf_range(jolt_gap_min, jolt_gap_max)
			jolt()
	_was_rough = rough


func _decide_emote(delta: float) -> void:
	## This function starts an emote on a key press, and ends it when its time is up or we walk off
	# delta: seconds since the last frame
	for i in EMOTE_ACTIONS.size():
		if InputMap.has_action(EMOTE_ACTIONS[i]) and Input.is_action_just_pressed(EMOTE_ACTIONS[i]):
			play_emote(i + 1)

	# Guard case for no emote going
	if player.emote == BodyLanguage.Emote.NONE:
		return
	_emote_left -= delta
	var walked = Vector2(player.velocity.x, player.velocity.z).length() > 0.5 and _emote_left < EMOTE_TIME - EMOTE_GRACE
	if _emote_left <= 0.0 or walked or player.knocked_down or not _free_hands():
		player.emote = BodyLanguage.Emote.NONE


func play_emote(which: int) -> bool:
	## This function starts an emote on our own player (not while knocked down or with full hands)
	# which: a BodyLanguage.Emote
	if player.knocked_down or not _free_hands():
		return false
	player.emote = which
	_emote_left = EMOTE_TIME
	return true


func knock_down() -> void:
	## This function throws our own player to the floor for a moment
	player.knocked_down = true
	player.emote = BodyLanguage.Emote.NONE
	_down_left = DOWN_TIME
	player.shove = -player.global_basis.z * jolt_push # thrown backwards


func jolt() -> void:
	## This function shoves our own player sideways in a bump of turbulence (running players may go down).
	## Standing still and holding on is safe: only a player on the move gets thrown about.
	if not can_fall() or not walking():
		return
	var side = player.global_basis.x * (1.0 if randf() < 0.5 else -1.0)
	player.shove = side * jolt_push
	if running() and randf() < jolt_knock_chance:
		knock_down()


func can_fall() -> bool:
	## This function says if our player is standing where turbulence can throw them about
	return player.seat == null and player.on_floor and not player.knocked_down and not _is_pilot()


func walking() -> bool:
	## This function says if our player is on the move (standing still, they brace and keep their feet)
	return Vector2(player.velocity.x, player.velocity.z).length() > 0.5


func running() -> bool:
	## This function says if our player is running flat out
	return Vector2(player.velocity.x, player.velocity.z).length() > SPRINTING


# ---------------- every computer: what the body shows ----------------

func _show(delta: float) -> void:
	## This function hands the poses to the body, and tips the body over while knocked down
	# delta: seconds since the last frame
	var down = player.knocked_down
	tip = move_toward(tip, 1.0 if down else 0.0, TIP_RATE * delta * (1.0 if down else 0.5))
	var eased = ease(tip, -2.0)
	# lying on the back: the rig faces +Z, so turning about -X lays the head toward -Z
	_mesh.rotation.x = -eased * PI * 0.48
	_mesh.position.y = 0.18 * eased

	# our own first-person view drops to the floor with us
	if _pivot != null and is_instance_valid(_pivot) and player.seat == null:
		_pivot.position.y = _pivot_y - DOWN_EYE_DROP * eased
		var cam = _pivot.get_node_or_null("FirstPersonCamera")
		if cam != null:
			cam.rotation.z = DOWN_ROLL * eased

	# Guard case for a body without the pose layer
	if body == null:
		return
	var carrying = not _free_hands()
	var rough = is_rough() and not _is_pilot()
	body.moving = player.velocity_proxy.length() > 0.5
	body.down_goal = 1.0 if down else 0.0
	body.carry_goal = 1.0 if carrying and not down else 0.0
	body.brace_goal = 0.0 if down else (1.0 if rough and player.seat == null else (0.5 if rough else 0.0))
	body.panic_goal = 0.0 if down or carrying else panic_amount()
	body.emote = player.emote
	body.emote_goal = 1.0 if player.emote != BodyLanguage.Emote.NONE and not down else 0.0


func panic_amount() -> float:
	## This function says how hard this ant panics: 0 while the plane is fine, up to 1 as integrity runs out
	var integrity = _part("Integrity")
	var takeoff = _part("Takeoff")
	# Guard case for no plane, or a plane still on the ground
	if integrity == null or takeoff == null or int(takeoff.get("phase")) != 2:
		return 0.0
	var left = float(integrity.get("integrity"))
	if left >= PANIC_FROM:
		return 0.0
	return clampf(remap(left, PANIC_FROM, PANIC_FULL, 0.4, 1.0), 0.4, 1.0)


func is_rough() -> bool:
	## This function says if the plane is in turbulence right now
	var turbulence = _part("Plane/Turbulence")
	return turbulence != null and bool(turbulence.get("active"))


func _is_pilot() -> bool:
	## This function says if this player holds the turbulence control (they hang on and stay up)
	var turbulence = _part("Plane/Turbulence")
	return turbulence != null and int(turbulence.get("pilot_id")) == player.name.to_int()


func _free_hands() -> bool:
	## This function says if this player's hands are empty (no crate, no food or water)
	if player.held_item != "":
		return false
	var cargo = _part("Cargo")
	return cargo == null or not cargo.has_method("holds_crate") or not cargo.holds_crate(player.name.to_int())


func _part(path: String) -> Node:
	## This function finds a part of the airport (null if there is no airport)
	if _airport == null or not is_instance_valid(_airport):
		return null
	return _airport.get_node_or_null(path)


func _find_airport(delta: float) -> void:
	## This function looks for the airport now and then (it comes and goes between rounds)
	# delta: seconds since the last frame
	if _airport != null and is_instance_valid(_airport) and _airport.is_inside_tree():
		return
	_look_in -= delta
	if _look_in > 0.0:
		return
	_look_in = 0.5
	var scene = get_tree().current_scene
	_airport = scene.get_node_or_null("Airport") if scene != null else null
