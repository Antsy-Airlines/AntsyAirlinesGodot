extends Node3D
## Loose luggage: when the plane hits rough air the overhead bins burst open and bags tumble into the aisle. They
## slide up and down it as the plane rolls and lurches (much harder while the turbulence lasts), knock into anyone
## standing in their way, and annoy the passengers until someone stows them again: E at a bag puts it back up.
## The turbulence spills them (see turbulence.gd); the director only counts them, it never spills them itself.
## The server slides the bags and sends where they are a few times a second; every computer shows them smoothly and
## shoves its own player when a fast bag hits them.
## This node sits on the plane with no offset: the bags' positions are the plane's local positions.

# Declaring Default/Const variables
const AISLE_MIN := Vector2(-2.1, -12.0) # the aisle's corner (x across, z along the plane) the bags stay inside
const AISLE_MAX := Vector2(-0.5, 9.0) # the other corner
const FLOOR_Y := -0.594 # the cabin floor, in the plane's local space
const BAG_SIZE := Vector3(0.42, 0.3, 0.2) # a suitcase (width, height, depth)
const BAG_COLORS := [Color(0.25, 0.32, 0.55), Color(0.55, 0.18, 0.16), Color(0.2, 0.42, 0.28), Color(0.62, 0.5, 0.2), Color(0.3, 0.3, 0.32), Color(0.52, 0.3, 0.5)]
const BAG_RADIUS := 0.24 # how close two bags get before they knock apart (metres)
const SYNC_EVERY := 1.0 / 15.0 # seconds between position updates from the server
const SHOVE_SPEED := 1.2 # a bag slower than this (m/s) doesn't shove anyone
const SHOVE_RANGE := 0.5 # metres from a bag a player gets shoved
const SHOVE_SCALE := 1.4 # how hard a shove is, times the bag's speed
const MAX_SPEED := 4.5 # the fastest a bag slides (m/s)
const STOW_RANGE := 1.4 # metres a player can stow a bag from
const FOLLOW := 14.0 # how fast clients catch up with the server's bag positions

@export var turbulence: Node # the turbulence: bags slide much harder while it lasts
@export var rating: Node # the passenger rating: loose bags annoy the passengers
@export var bag_count: int = 6 # bags in the overhead bins
@export var sway_accel: float = 0.5 # m/s² the plane's gentle roll slides loose bags in calm air
@export var kick_speed: float = 2.6 # m/s a lurch in rough air throws a bag at most
@export var kick_every: Vector2 = Vector2(0.25, 0.8) # seconds between lurches in rough air (shortest, longest)
@export var friction: float = 1.6 # how fast a bag stops sliding by itself (per second)
@export var annoy_every: float = 8.0 # seconds between rating drops while bags are loose
@export var annoy_cost: float = 0.08 # rating lost each time, for every loose bag

# Declaring tracking variables
var loose: Array[bool] = [] # which bags are loose in the aisle (false = stowed in the bins), on every computer
var bags: Array[Node3D] = [] # the bags themselves (hidden while stowed)
var _vel: Array[Vector2] = [] # server: each bag's slide (x, z m/s); clients: the server's last word on it
var _target: Array[Vector3] = [] # clients: where the server last said each bag is (x, z, yaw)
var _kick_in: float = 0.0 # server: seconds until the next lurch
var _sync_in: float = 0.0 # server: seconds until the next position update
var _annoy_in: float = 0.0 # server: seconds until the next rating drop
var _sway_time: float = 0.0 # server: drives the plane's gentle roll


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	for i in bag_count:
		var bag = Bag.new()
		bag.name = "Bag%d" % (i + 1)
		bag.luggage = self
		bag.index = i
		bag.interact_range = STOW_RANGE
		bag.add_child(_make_bag_mesh(BAG_COLORS[i % BAG_COLORS.size()]))
		bag.visible = false
		add_child(bag)
		bags.append(bag)
		loose.append(false)
		_vel.append(Vector2.ZERO)
		_target.append(Vector3.ZERO)

	# everyone but the server asks which bags are already loose
	if not multiplayer.is_server():
		_request_state.rpc_id(1)


# Called every physics frame. 'delta' is the elapsed time since the previous frame.
func _physics_process(delta: float) -> void:
	if multiplayer.is_server():
		_slide(delta)
	else:
		_follow(delta)
	_shove_local_player()


# ---------------- for the turbulence and the director ----------------

func spill(count: int) -> int:
	## This function bursts the bins open and drops bags into the aisle (server only)
	# count: how many bags fall out at most
	# returns: how many fell
	var stowed = []
	for i in bags.size():
		if not loose[i]:
			stowed.append(i)
	stowed.shuffle()
	var fell = 0
	for i in stowed.slice(0, count):
		var spot = Vector2(randf_range(AISLE_MIN.x, AISLE_MAX.x), randf_range(AISLE_MIN.y + 1.0, AISLE_MAX.y - 1.0))
		_set_loose.rpc(i, true, Vector3(spot.x, spot.y, randf() * TAU))
		_vel[i] = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) # tumbling out of the bin
		fell += 1
	if fell > 0 and loose_count() == fell:
		_annoy_in = annoy_every
	return fell


func pull_toward(spot: Vector2, accel: float, delta: float) -> void:
	## This function drags every loose bag toward a point, like a blown-out window sucking the cabin air out (server only)
	# spot: where they are pulled to (x, z in the plane's space)
	# accel: how hard (m/s²)
	# delta: seconds since the last frame
	for i in bags.size():
		if loose[i]:
			var to = spot - Vector2(bags[i].position.x, bags[i].position.z)
			if to.length() > 0.05:
				_vel[i] += to.normalized() * accel * delta


func can_start() -> bool:
	## This function says if the director could start it: never, the turbulence spills the bags (for the director)
	return false


func start() -> bool:
	## This function would start it for the director; the turbulence spills the bags instead
	return false


func active_count() -> int:
	## This function says if bags are loose, as a count (for the director)
	return 1 if loose_count() > 0 else 0


func loose_count() -> int:
	## This function counts the bags loose in the aisle
	return loose.count(true)


func stow(i: int) -> void:
	## This function puts a loose bag back in the bins (server only)
	# i: which bag
	if i >= 0 and i < loose.size() and loose[i]:
		_vel[i] = Vector2.ZERO
		_set_loose.rpc(i, false, Vector3.ZERO)


func alert() -> Array:
	## This function gives the alert list's line while bags are loose: [crash threat?, title, detail], or [] for none
	var count = loose_count()
	if count == 0:
		return []
	var what = "1 bag" if count == 1 else "%d bags" % count
	return [false, "LOOSE LUGGAGE", "%s sliding in the aisle: E to stow" % what]


# ---------------- sliding (server) ----------------

func _slide(delta: float) -> void:
	## This function slides the loose bags as the plane rolls and lurches, knocks them apart and off the walls,
	## annoys the passengers, and sends where the bags are now and then (server only)
	# delta: seconds since the last frame
	if loose_count() == 0:
		return
	var rough = turbulence != null and turbulence.active
	_sway_time += delta

	# a lurch in rough air throws every bag a different way
	_kick_in -= delta
	var kick = rough and _kick_in <= 0.0
	if kick:
		_kick_in = randf_range(kick_every.x, kick_every.y)

	for i in bags.size():
		if not loose[i]:
			continue
		var v = _vel[i]
		# the plane's slow roll, side to side and a little fore and aft (each bag a bit out of step)
		v += Vector2(sin(_sway_time * 0.6 + i), 0.4 * sin(_sway_time * 0.35 + i * 2.0)) * sway_accel * delta
		if kick:
			v += Vector2(randf_range(-0.6, 0.6), randf_range(-1.0, 1.0)).normalized() * randf_range(0.4, 1.0) * kick_speed
		v *= exp(-friction * delta)
		v = v.limit_length(MAX_SPEED)
		var bag = bags[i]
		bag.position.x += v.x * delta
		bag.position.z += v.y * delta
		bag.rotation.y += v.x * delta * 0.8 # spinning a little as it goes

		# bouncing off the seats and the ends of the aisle
		if bag.position.x < AISLE_MIN.x or bag.position.x > AISLE_MAX.x:
			bag.position.x = clampf(bag.position.x, AISLE_MIN.x, AISLE_MAX.x)
			v.x = -v.x * 0.4
		if bag.position.z < AISLE_MIN.y or bag.position.z > AISLE_MAX.y:
			bag.position.z = clampf(bag.position.z, AISLE_MIN.y, AISLE_MAX.y)
			v.y = -v.y * 0.4
		_vel[i] = v
	_knock_apart()

	# the passengers don't like bags flying down the aisle
	_annoy_in -= delta
	if _annoy_in <= 0.0:
		_annoy_in = annoy_every
		if rating != null:
			rating.change(-annoy_cost * loose_count())

	_sync_in -= delta
	if _sync_in <= 0.0:
		_sync_in = SYNC_EVERY
		_sync.rpc(_pack())


func _knock_apart() -> void:
	## This function pushes two loose bags apart when they overlap, swapping some of their slide (server only)
	for a in bags.size():
		for b in range(a + 1, bags.size()):
			if not loose[a] or not loose[b]:
				continue
			var pa = Vector2(bags[a].position.x, bags[a].position.z)
			var pb = Vector2(bags[b].position.x, bags[b].position.z)
			var gap = pb - pa
			var dist = gap.length()
			if dist >= BAG_RADIUS * 2.0 or dist < 0.0001:
				continue
			var n = gap / dist
			var overlap = BAG_RADIUS * 2.0 - dist
			bags[a].position -= Vector3(n.x, 0, n.y) * overlap * 0.5
			bags[b].position += Vector3(n.x, 0, n.y) * overlap * 0.5
			var closing = (_vel[a] - _vel[b]).dot(n)
			if closing > 0.0:
				_vel[a] -= n * closing
				_vel[b] += n * closing


func _pack() -> PackedFloat32Array:
	## This function packs every bag's x, z, yaw and slide for one position update
	var data = PackedFloat32Array()
	for i in bags.size():
		var bag = bags[i]
		data.append_array([bag.position.x, bag.position.z, bag.rotation.y, _vel[i].x, _vel[i].y])
	return data


# ---------------- showing it (every computer) ----------------

func _follow(delta: float) -> void:
	## This function glides a client's bags toward where the server last said they are
	# delta: seconds since the last frame
	var t = 1.0 - exp(-FOLLOW * delta)
	for i in bags.size():
		if not loose[i]:
			continue
		var bag = bags[i]
		var goal = _target[i]
		bag.position.x = lerpf(bag.position.x, goal.x, t)
		bag.position.z = lerpf(bag.position.z, goal.y, t)
		bag.rotation.y = lerp_angle(bag.rotation.y, goal.z, t)


func _shove_local_player() -> void:
	## This function shoves our own player when a fast bag slides into them
	var me = _local_player()
	if me == null or me.get("seat") != null:
		return
	var at = to_local(me.global_position)
	if absf(at.y - FLOOR_Y) > 1.0:
		return
	for i in bags.size():
		if not loose[i] or _vel[i].length() < SHOVE_SPEED:
			continue
		var gap = Vector2(at.x - bags[i].position.x, at.z - bags[i].position.z)
		if gap.length() > SHOVE_RANGE:
			continue
		var dir = global_basis * Vector3(_vel[i].x, 0, _vel[i].y) * SHOVE_SCALE
		if dir.length() > me.push.length():
			me.push = dir


@rpc("authority", "call_local", "reliable")
func _set_loose(i: int, on: bool, at: Vector3) -> void:
	## This function runs on everyone when a bag falls into the aisle or is stowed
	# i: which bag
	# on: true when it fell out
	# at: where it landed (x, z, yaw)
	loose[i] = on
	var bag = bags[i]
	bag.visible = on
	if on:
		bag.position = Vector3(at.x, FLOOR_Y + BAG_SIZE.y / 2.0, at.y)
		bag.rotation.y = at.z
		_target[i] = at
	else:
		_vel[i] = Vector2.ZERO


@rpc("authority", "call_remote", "unreliable_ordered")
func _sync(data: PackedFloat32Array) -> void:
	## This function runs on clients with where the server's bags are now
	# data: x, z, yaw and slide (x, z) for every bag
	for i in mini(bags.size(), data.size() / 5):
		var k = i * 5
		_target[i] = Vector3(data[k], data[k + 1], data[k + 2])
		_vel[i] = Vector2(data[k + 3], data[k + 4])


# ---------------- joining late ----------------

@rpc("any_peer", "call_remote", "reliable")
func _request_state() -> void:
	## This function runs on the server when a computer loads the airport and asks which bags are loose
	_apply_state.rpc_id(multiplayer.get_remote_sender_id(), loose.duplicate(), _pack())


@rpc("authority", "call_remote", "reliable")
func _apply_state(which: Array, data: PackedFloat32Array) -> void:
	## This function runs on a client with the server's view of the bags
	# which: which bags are loose
	# data: where they are (see _pack)
	for i in mini(bags.size(), which.size()):
		var k = i * 5
		_set_loose(i, which[i], Vector3(data[k], data[k + 1], data[k + 2]))
	_sync(data)


# ---------------- helpers ----------------

func _local_player() -> Node3D:
	## This function finds the player this computer moves (none on a dedicated server)
	var scene = get_tree().current_scene
	if scene == null or HighLevelNetworkHandler.is_server_launch():
		return null
	var me = scene.get_node_or_null(str(multiplayer.get_unique_id()))
	return me if me is CharacterBody3D else null


func _make_bag_mesh(color: Color) -> Node3D:
	## This function builds one suitcase with its handle, centred on its middle
	var root = Node3D.new()
	var body = MeshInstance3D.new()
	var box = BoxMesh.new()
	box.size = BAG_SIZE
	body.mesh = box
	var mat = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.7
	body.material_override = mat
	root.add_child(body)

	var handle = MeshInstance3D.new()
	var bar = BoxMesh.new()
	bar.size = Vector3(0.14, 0.04, 0.04)
	handle.mesh = bar
	handle.position.y = BAG_SIZE.y / 2.0 + 0.02
	var dark = StandardMaterial3D.new()
	dark.albedo_color = Color(0.08, 0.08, 0.09)
	handle.material_override = dark
	root.add_child(handle)
	return root


class Bag extends Interactable:
	## One suitcase: E at it while it's loose puts it back in the bins

	var luggage: Node # the loose luggage it belongs to
	var index: int = 0 # which bag it is

	func get_prompt(player: Node3D) -> String:
		## This function says what pressing E would do at this bag (see Interactable)
		if not luggage.loose[index] or player.get("seat") != null:
			return ""
		return "Press E to stow the bag"

	func interact(_id: int) -> void:
		## This function stows the bag (server only)
		luggage.stow(index)
