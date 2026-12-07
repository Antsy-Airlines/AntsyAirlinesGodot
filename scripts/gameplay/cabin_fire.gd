extends Node3D
## Cabin fire: now and then in flight (when the challenge director says) a fire breaks out somewhere in the cabin,
## and it spreads: every few seconds each burning spot may set a spot next to it alight. Every burning spot drains
## Integrity and scares the passengers, and anyone who walks into the flames jumps back out. A player takes the
## extinguisher from the front of the cabin (Q) and holds left click near a burning spot to put it out; once the last
## spot is out the fire is fixed.
## The server spreads the fire and runs the spraying; every computer shows the flames and the spray, and makes its
## own player jump back out of the fire.
## This node sits on the plane with no offset: the spots' positions are the plane's local positions.

signal fixed(ids: Array, seconds: float) # server: these players put the fire out after it burned this long

# Declaring Default/Const variables
const LANES := [-1.95, -0.7] # the spots' x across the cabin (each side of the aisle), in the plane's space
const Z_FROM := -11.0 # the first row of spots along the cabin (plane z)
const Z_STEP := 1.6 # metres between rows of spots
const ROWS := 13 # rows of spots
const FLOOR_Y := -0.594 # the cabin floor, in the plane's local space
const SPRAY_SLACK := 0.75 # extra metres the sprayer can drift before the spray stops
const FLINCH_RANGE := 0.55 # metres from a burning spot that makes a player jump back
const FLINCH_SPEED := 3.0 # m/s a player jumps back out of the flames
const LIGHT_COLOR := Color(1.0, 0.55, 0.2)

@export var integrity: Node # the integrity it drains
@export var rating: Node # the passenger rating: the fire scares the passengers
@export var extinguisher: Node # the extinguisher: only its holder can spray
@export var spread_every: float = 4.0 # seconds between chances to spread
@export var spread_chance: float = 0.4 # chance each burning spot sets a neighbour alight each time
@export var spray_time: float = 1.5 # seconds of spraying to put one spot out
@export var spray_range: float = 2.2 # metres a sprayer can reach a spot from
@export var drain_per_spot: float = 0.3 # integrity lost every second, for every burning spot
@export var scare_every: float = 8.0 # seconds between rating drops while it burns
@export var scare_cost: float = 0.25 # rating lost each time

# Declaring tracking variables
var burning: Array[bool] = [] # which spots burn, on every computer
var heat: Array[float] = [] # how much spraying each spot still needs (seconds), on every computer
var sprayers: Dictionary = {} # peer id -> the spot they spray, on every computer
var spots: Array[Spot] = [] # the spots themselves (each an Interactable for the spray)
var burned_for: float = 0.0 # server: seconds the fire has burned this time
var _fighters: Array = [] # server: players who put out a spot this time
var _spread_in: float = 0.0 # server: seconds until the next chance to spread
var _scare_in: float = 0.0 # server: seconds until the next rating drop
var _spray_fx: Dictionary = {} # this computer: peer id -> the spray particles for them


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	var visuals = not HighLevelNetworkHandler.is_server_launch()
	for row in ROWS:
		for x in LANES:
			var spot = Spot.new()
			spot.name = "Spot%d" % spots.size()
			spot.fire = self
			spot.index = spots.size()
			spot.position = Vector3(x, FLOOR_Y, Z_FROM + row * Z_STEP)
			spot.interact_range = spray_range
			if visuals:
				spot.build_flames(spots.size() % 4 == 0) # a flickering light on every few spots
			add_child(spot)
			spots.append(spot)
			burning.append(false)
			heat.append(0.0)

	# everyone but the server asks what is already burning
	if not multiplayer.is_server():
		_request_state.rpc_id(1)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	# spraying on every computer (the server's count is the one that matters)
	for id in sprayers:
		var i = sprayers[id]
		heat[i] = maxf(heat[i] - delta, 0.0)
	_show_spray()

	# Guard case for clients, or no fire
	if not multiplayer.is_server() or burning_count() == 0:
		return
	_while_burning(delta)


# Called every physics frame.
func _physics_process(_delta: float) -> void:
	_flinch_local_player()


# ---------------- for the director ----------------

func can_start() -> bool:
	## This function says if a fire could break out now (for the director)
	return burning_count() == 0


func start() -> bool:
	## This function sets one random spot alight (server only, for the director)
	# returns: true if it started
	if not can_start():
		return false
	burned_for = 0.0
	_fighters = []
	_spread_in = spread_every
	_scare_in = scare_every
	ignite(randi() % spots.size())
	return true


func active_count() -> int:
	## This function says if anything burns, as a count (for the director)
	return 1 if burning_count() > 0 else 0


func burning_count() -> int:
	## This function counts the burning spots
	return burning.count(true)


func ignite(i: int) -> void:
	## This function sets a spot alight (server only)
	# i: which spot
	if i >= 0 and i < spots.size() and not burning[i]:
		_set_burning.rpc(i, true)


func neighbours(i: int) -> Array:
	## This function lists the spots right next to one (across the aisle, and the rows in front and behind)
	# i: which spot
	var lanes = LANES.size()
	var row = i / lanes
	var lane = i % lanes
	var near = []
	if row > 0:
		near.append(i - lanes)
	if row < ROWS - 1:
		near.append(i + lanes)
	if lane > 0:
		near.append(i - 1)
	if lane < lanes - 1:
		near.append(i + 1)
	return near


func alert() -> Array:
	## This function gives the alert list's line while it burns: [crash threat?, title, detail], or []
	var count = burning_count()
	if count == 0:
		return []
	var what = "1 spot" if count == 1 else "%d spots" % count
	var doing = "spraying..." if not sprayers.is_empty() else "Q for the extinguisher at the front, hold left click to spray"
	return [true, "FIRE", "%s burning: %s" % [what, doing]]


# ---------------- spraying ----------------

func spray(id: int, i: int) -> void:
	## This function starts a player spraying a spot (server only)
	# id: the player
	# i: which spot
	if burning[i] and _holds(id) and not sprayers.has(id):
		_set_spray.rpc(id, i, heat[i])


func stop_spray(id: int) -> void:
	## This function stops a player spraying (server only)
	if sprayers.has(id):
		var i = sprayers[id]
		_set_spray.rpc(id, -1, heat[i])


# ---------------- while it burns (server) ----------------

func _while_burning(delta: float) -> void:
	## This function drains integrity, scares the passengers, spreads the flames, and runs the spraying (server only)
	# delta: seconds since the last frame
	burned_for += delta
	if integrity != null:
		integrity.damage(drain_per_spot * burning_count() * delta)
	_scare_in -= delta
	if _scare_in <= 0.0:
		_scare_in = scare_every
		if rating != null:
			rating.change(-scare_cost)

	_spread_in -= delta
	if _spread_in <= 0.0:
		_spread_in = spread_every
		_spread()

	for id in sprayers.keys():
		var i = sprayers[id]
		var player = _player(id)
		if player == null or not _holds(id) or spots[i].get_distance(player) > spray_range + SPRAY_SLACK:
			_set_spray.rpc(id, -1, heat[i])
		elif heat[i] <= 0.0:
			if not _fighters.has(id):
				_fighters.append(id)
			_set_spray.rpc(id, -1, 0.0)
			_set_burning.rpc(i, false)
			if burning_count() == 0:
				fixed.emit(_fighters.duplicate(), burned_for)


func _spread() -> void:
	## This function lets every burning spot maybe set one of its neighbours alight (server only)
	var lit = []
	for i in spots.size():
		if not burning[i] or randf() >= spread_chance:
			continue
		var cold = neighbours(i).filter(func(n): return not burning[n] and not lit.has(n))
		if not cold.is_empty():
			lit.append(cold.pick_random())
	for i in lit:
		ignite(i)


@rpc("authority", "call_local", "reliable")
func _set_burning(i: int, on: bool) -> void:
	## This function runs on everyone when a spot catches fire or is put out
	# i: which spot
	# on: true when it catches
	burning[i] = on
	heat[i] = spray_time if on else 0.0
	spots[i].set_flames(on)


@rpc("authority", "call_local", "reliable")
func _set_spray(id: int, i: int, left: float) -> void:
	## This function runs on everyone when someone starts or stops spraying
	# id: the player
	# i: the spot they spray (-1 = they stopped)
	# left: how much spraying that spot still needs, so every computer agrees
	if sprayers.has(id):
		heat[sprayers[id]] = left
	if i < 0:
		sprayers.erase(id)
	else:
		sprayers[id] = i
		heat[i] = left


# ---------------- every computer ----------------

func _flinch_local_player() -> void:
	## This function makes our own player jump back out of the flames
	if burning_count() == 0:
		return
	var me = _local_player()
	if me == null or me.get("seat") != null:
		return
	var at = to_local(me.global_position)
	if absf(at.y - FLOOR_Y) > 1.0:
		return
	for i in spots.size():
		if not burning[i]:
			continue
		var gap = Vector3(at.x - spots[i].position.x, 0, at.z - spots[i].position.z)
		if gap.length() > FLINCH_RANGE:
			continue
		var away = gap.normalized() if gap.length() > 0.01 else Vector3(0, 0, 1)
		me.push = global_basis * (away * FLINCH_SPEED)
		return


func _show_spray() -> void:
	## This function shows a white jet from every sprayer's extinguisher to the spot they spray
	if HighLevelNetworkHandler.is_server_launch():
		return
	for id in _spray_fx.keys():
		if not sprayers.has(id):
			_spray_fx[id].emitting = false
	for id in sprayers:
		var fx: CPUParticles3D = _spray_fx.get(id)
		if fx == null:
			fx = _make_spray()
			_spray_fx[id] = fx
		var from = extinguisher.nozzle(id) if extinguisher != null else global_position
		var to = spots[sprayers[id]].global_position + Vector3(0, 0.3, 0)
		if from.distance_to(to) > 0.05:
			fx.global_transform = Transform3D(Basis.looking_at(to - from), from)
		fx.emitting = true


func _make_spray() -> CPUParticles3D:
	## This function builds one extinguisher jet (shoots along its -z)
	var fx = CPUParticles3D.new()
	fx.top_level = true
	fx.amount = 60
	fx.lifetime = 0.45
	fx.direction = Vector3(0, 0, -1)
	fx.spread = 9.0
	fx.initial_velocity_min = 4.0
	fx.initial_velocity_max = 5.5
	fx.gravity = Vector3(0, -1.0, 0)
	fx.scale_amount_min = 0.5
	fx.scale_amount_max = 1.4
	var puff = SphereMesh.new()
	puff.radius = 0.06
	puff.height = 0.12
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.97, 1.0, 0.6)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	puff.material = mat
	fx.mesh = puff
	add_child(fx)
	return fx


# ---------------- joining late ----------------

@rpc("any_peer", "call_remote", "reliable")
func _request_state() -> void:
	## This function runs on the server when a computer loads the airport and asks what is burning
	_apply_state.rpc_id(multiplayer.get_remote_sender_id(), burning.duplicate(), heat.duplicate(), sprayers.duplicate())


@rpc("authority", "call_remote", "reliable")
func _apply_state(which: Array, left: Array, spraying: Dictionary) -> void:
	## This function runs on a client with the server's view of the fire
	for i in mini(spots.size(), which.size()):
		_set_burning(i, which[i])
		heat[i] = left[i]
	sprayers = spraying


# ---------------- helpers ----------------

func _holds(id: int) -> bool:
	## This function says if a player holds the extinguisher
	return extinguisher != null and extinguisher.holds(id)


func _local_player() -> Node3D:
	## This function finds the player this computer moves (none on a dedicated server)
	var scene = get_tree().current_scene
	if scene == null or HighLevelNetworkHandler.is_server_launch():
		return null
	var me = scene.get_node_or_null(str(multiplayer.get_unique_id()))
	return me if me is CharacterBody3D else null


func _player(id: int) -> Node3D:
	## This function finds a player by peer id (players are named by their id)
	var scene = get_tree().current_scene
	if scene == null:
		return null
	return scene.get_node_or_null(str(id))


class Spot extends Interactable:
	## One patch of cabin floor that can burn: hold left click near it with the extinguisher to put it out

	var fire: Node # the cabin fire it belongs to
	var index: int = 0 # which spot it is
	var _flames: GPUParticles3D # the fire (null on the server)
	var _smoke: GPUParticles3D # the smoke rising off it (null on the server)
	var _light: OmniLight3D # a flickering glow (only on some spots)
	var _flicker: float = 0.0 # drives the glow's flicker

	func _ready() -> void:
		use_action = &"drag"

	func _process(delta: float) -> void:
		if _light != null and _light.visible:
			_flicker += delta * 13.0
			_light.light_energy = 1.6 + sin(_flicker) * 0.35 + sin(_flicker * 2.7) * 0.25

	func get_prompt(player: Node3D) -> String:
		## This function says what holding left click would do here (see Interactable)
		if not fire.burning[index] or player.get("seat") != null:
			return ""
		var id = player.name.to_int()
		if not fire._holds(id):
			return ""
		if fire.sprayers.get(id, -1) == index:
			return "Spraying %d%% (keep holding)" % int((1.0 - fire.heat[index] / fire.spray_time) * 100.0)
		if fire.sprayers.has(id):
			return ""
		return "Hold left click to spray the fire"

	func get_distance(player: Node3D) -> float:
		## This function says how far a player is from the spot across the floor
		var gap = player.global_position - global_position
		return Vector2(gap.x, gap.z).length() if is_inside_tree() else INF

	func interact(id: int) -> void:
		## This function starts spraying this spot (server only)
		fire.spray(id, index)

	func release(id: int) -> void:
		## This function stops spraying (server only)
		fire.stop_spray(id)

	func set_flames(on: bool) -> void:
		## This function lights or puts out the flames on this computer
		if _flames != null:
			_flames.emitting = on
			_smoke.emitting = on
		if _light != null:
			_light.visible = on

	func build_flames(with_light: bool) -> void:
		## This function builds the flames and smoke (and maybe a glow), soft billboards like the engine fire
		_flames = _particles(40, 0.7)
		var pm = ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		pm.emission_box_extents = Vector3(0.35, 0.02, 0.5)
		pm.direction = Vector3.UP
		pm.spread = 12.0
		pm.initial_velocity_min = 0.6
		pm.initial_velocity_max = 1.4
		pm.gravity = Vector3(0, 0.8, 0)
		pm.scale_min = 0.7
		pm.scale_max = 1.2
		pm.scale_curve = _curve(1.0, 0.15)
		var g = Gradient.new()
		g.set_color(0, Color(1.0, 0.95, 0.6, 1.0))
		g.add_point(0.4, Color(1.0, 0.45, 0.08, 0.9))
		g.set_color(g.get_point_count() - 1, Color(0.4, 0.05, 0.0, 0.0))
		var gt = GradientTexture1D.new()
		gt.gradient = g
		pm.color_ramp = gt
		_flames.process_material = pm
		_flames.draw_pass_1 = _quad(0.45, _soft(3.0))

		_smoke = _particles(18, 2.2)
		_smoke.position.y = 0.6
		var sm = ParticleProcessMaterial.new()
		sm.direction = Vector3.UP
		sm.spread = 20.0
		sm.initial_velocity_min = 0.4
		sm.initial_velocity_max = 0.8
		sm.gravity = Vector3(0, 0.2, 0)
		sm.scale_curve = _curve(0.5, 2.0)
		var sg = Gradient.new()
		sg.set_color(0, Color(0.12, 0.12, 0.12, 0.0))
		sg.add_point(0.15, Color(0.12, 0.12, 0.12, 0.55))
		sg.set_color(sg.get_point_count() - 1, Color(0.2, 0.2, 0.2, 0.0))
		var sgt = GradientTexture1D.new()
		sgt.gradient = sg
		sm.color_ramp = sgt
		_smoke.process_material = sm
		_smoke.draw_pass_1 = _quad(0.7, _soft(0.0))

		if with_light:
			_light = OmniLight3D.new()
			_light.light_color = LIGHT_COLOR
			_light.omni_range = 3.5
			_light.position.y = 0.5
			_light.shadow_enabled = false
			_light.visible = false
			add_child(_light)

	func _particles(amount: int, lifetime: float) -> GPUParticles3D:
		var p = GPUParticles3D.new()
		p.amount = amount
		p.lifetime = lifetime
		p.emitting = false
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.visibility_aabb = AABB(Vector3(-1, -0.5, -1), Vector3(2, 3, 2))
		add_child(p)
		return p

	func _quad(size: float, mat: Material) -> QuadMesh:
		var q = QuadMesh.new()
		q.size = Vector2(size, size)
		q.material = mat
		return q

	func _soft(glow: float) -> StandardMaterial3D:
		## a round, soft-edged billboard sprite tinted by the particle colour (glowing and additive for flames)
		var m = StandardMaterial3D.new()
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.vertex_color_use_as_albedo = true
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.albedo_texture = _puff()
		if glow > 0.0:
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.emission_enabled = true
			m.emission = Color(1.0, 0.6, 0.2)
			m.emission_energy_multiplier = glow
			m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		return m

	func _curve(from: float, to: float) -> CurveTexture:
		var c = Curve.new()
		c.add_point(Vector2(0.0, from))
		c.add_point(Vector2(1.0, to))
		var t = CurveTexture.new()
		t.curve = c
		return t

	static var _puff_tex: Texture2D
	static func _puff() -> Texture2D:
		## a white radial falloff, shared by every sprite
		if _puff_tex == null:
			var g = Gradient.new()
			g.set_color(0, Color(1, 1, 1, 1))
			g.set_color(1, Color(1, 1, 1, 0))
			var t = GradientTexture2D.new()
			t.gradient = g
			t.fill = GradientTexture2D.FILL_RADIAL
			t.fill_from = Vector2(0.5, 0.5)
			t.fill_to = Vector2(1.0, 0.5)
			t.width = 64
			t.height = 64
			_puff_tex = t
		return _puff_tex
