extends Node3D
## Particle effects on the plane, driven by what the challenges are doing:
## - sparks and smoke at the electrical box while it is broken
## - wind streaks and loose paper blowing through the cabin while the emergency door is burst open
## - vapor trails off the wingtips in rough air
## - smoke (and then fire) from the right engine as Integrity runs low, and a big plume once it crashes
## - a see-through blur disc on each propeller once it spins fast
## Child of the Plane, in plane space. In flight the plane holds still and the scenery moves, so anything
## that should stream behind the plane is pushed backwards (-z) at the flight speed.
## Local visuals only: skipped on a headless server, never touches gameplay or networking.

# Declaring Default/Const variables
const FLIGHT_SPEED := 45.0 # metres per second the scenery slides past (matches the flight loop)
const WINGTIPS := [Vector3(-22.6, -0.95, -3.0), Vector3(19.95, -0.95, -3.0)] # plane space
const RIGHT_ENGINE := Vector3(-10.0, -0.95, 0.2) # plane space, just behind the propeller hub
const PROP_HUBS := [Vector3(7.37, -0.95, 2.25), Vector3(-10.0, -0.95, 2.25)] # plane space, in front of the blades
const PROP_RADIUS := 1.6
const SMOKE_START := 30.0 # integrity below which the engine smokes
const FIRE_START := 12.0 # integrity below which it also burns

@export var electrical_box: Node3D # .broken
@export var emergency_door: Node3D # .active, .doorway
@export var turbulence: Node # .active
@export var integrity: Node # .integrity, .has_crashed
@export var propellers: Node # .speed (revolutions per second), .max_speed

# Declaring tracking variables
var sparks: GPUParticles3D
var box_smoke: GPUParticles3D
var door_wind: GPUParticles3D
var door_paper: GPUParticles3D
var vapor: Array[GPUParticles3D] = []
var engine_smoke: GPUParticles3D
var engine_fire: GPUParticles3D
var prop_discs: Array[MeshInstance3D] = []
var _disc_mat: StandardMaterial3D
var _spark_wait: float = 0.0


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		set_process(false)
		return
	build()


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	# sparks come in short random bursts, smoke keeps going while broken
	var box_broken = electrical_box != null and electrical_box.get("broken") == true
	box_smoke.emitting = box_broken
	_spark_wait -= delta
	if box_broken and _spark_wait <= 0.0:
		_spark_wait = randf_range(0.3, 1.2)
		sparks.restart()
		sparks.emitting = true

	var door_open = emergency_door != null and emergency_door.get("active") == true
	door_wind.emitting = door_open
	door_paper.emitting = door_open

	var rough = turbulence != null and turbulence.get("active") == true
	for v in vapor:
		v.emitting = rough

	var health := 100.0
	var crashed := false
	if integrity != null and integrity.get("integrity") != null:
		health = float(integrity.integrity)
		crashed = integrity.get("has_crashed") == true
	engine_smoke.emitting = health < SMOKE_START or crashed
	engine_fire.emitting = health < FIRE_START or crashed
	# thicker, darker smoke the worse it gets
	var smoke_mat := engine_smoke.process_material as ParticleProcessMaterial
	var worse := clampf((SMOKE_START - health) / SMOKE_START, 0.0, 1.0)
	engine_smoke.amount_ratio = lerpf(0.35, 1.0, worse)
	smoke_mat.color = Color(0.55, 0.55, 0.55).lerp(Color(0.12, 0.11, 0.1), worse)

	# propeller blur: fades in with speed
	var spin := 0.0
	if propellers != null and propellers.get("speed") != null:
		spin = clampf(float(propellers.speed) / maxf(float(propellers.get("max_speed")), 0.01), 0.0, 1.0)
	for disc in prop_discs:
		disc.visible = spin > 0.3
	_disc_mat.albedo_color.a = 0.22 * smoothstep(0.3, 1.0, spin)


func build() -> void:
	## This function makes every effect (stopped); _process turns them on and off
	var box_spot := Vector3(0.6, 0.3, -11.6)
	if electrical_box != null and electrical_box.is_inside_tree():
		box_spot = to_local(electrical_box.to_global(Vector3(0, 0, 0.15)))
	sparks = _sparks(box_spot)
	box_smoke = _smoke(box_spot + Vector3(0, 0.3, 0), Color(0.35, 0.35, 0.37, 0.5), 24, 2.5, Vector3(0, 0.5, 0), 0.4)

	var door := Vector3(0.9, 0.0, -1.88)
	if emergency_door != null and emergency_door.get("doorway") != null:
		door = emergency_door.doorway
	door_wind = _wind(door + Vector3(-0.2, 0.9, 0))
	door_paper = _paper(door + Vector3(-0.2, 0.7, 0))

	for tip in WINGTIPS:
		vapor.append(_vapor(tip))

	engine_smoke = _smoke(RIGHT_ENGINE, Color(0.5, 0.5, 0.5, 0.7), 220, 1.6, Vector3(0, 1.5, -FLIGHT_SPEED * 0.6), 2.4)
	engine_smoke.name = "EngineSmoke"
	engine_fire = _fire(RIGHT_ENGINE)

	_disc_mat = StandardMaterial3D.new()
	_disc_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_disc_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_disc_mat.albedo_color = Color(0.18, 0.18, 0.2, 0.0)
	_disc_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	for hub in PROP_HUBS:
		var disc := MeshInstance3D.new()
		disc.name = "PropBlur"
		var mesh := CylinderMesh.new()
		mesh.top_radius = PROP_RADIUS
		mesh.bottom_radius = PROP_RADIUS
		mesh.height = 0.01
		mesh.radial_segments = 32
		mesh.rings = 1
		disc.mesh = mesh
		disc.material_override = _disc_mat
		disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		disc.position = hub
		disc.rotation_degrees = Vector3(90, 0, 0) # cylinder axis (y) along the flight (z)
		disc.visible = false
		add_child(disc)
		prop_discs.append(disc)


# ---------------- effect builders ----------------

func _particles(effect_name: String, spot: Vector3, amount: int, lifetime: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = effect_name
	p.position = spot
	p.amount = amount
	p.lifetime = lifetime
	p.emitting = false
	p.local_coords = true # the plane holds still in flight; effects ride with it
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-6, -6, -60), Vector3(12, 12, 70))
	add_child(p)
	return p


func _quad(size: float, mat: Material) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.material = mat
	return q


func _soft_material(color: Color, glow: float = 0.0) -> StandardMaterial3D:
	## a round, soft-edged billboard sprite tinted by the particle color
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if glow > 0.0 else BaseMaterial3D.SHADING_MODE_PER_PIXEL
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_color = color
	m.albedo_texture = _puff_texture()
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = Color(color.r, color.g, color.b)
		m.emission_energy_multiplier = glow
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	return m


static var _puff: Texture2D
static func _puff_texture() -> Texture2D:
	## a white radial falloff, shared by every sprite
	if _puff == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 64
		t.height = 64
		_puff = t
	return _puff


func _fade_curve(peak: float = 1.0) -> CurveTexture:
	var c := Curve.new()
	c.add_point(Vector2(0.0, 0.2 * peak))
	c.add_point(Vector2(0.15, peak))
	c.add_point(Vector2(1.0, 0.0))
	var t := CurveTexture.new()
	t.curve = c
	return t


func _grow_curve(from: float, to: float) -> CurveTexture:
	var c := Curve.new()
	c.add_point(Vector2(0.0, from))
	c.add_point(Vector2(1.0, to))
	var t := CurveTexture.new()
	t.curve = c
	return t


func _alpha_ramp(color: Color) -> GradientTexture1D:
	var g := Gradient.new()
	g.set_color(0, Color(color.r, color.g, color.b, 0.0))
	g.add_point(0.12, color)
	g.set_color(g.get_point_count() - 1, Color(color.r, color.g, color.b, 0.0))
	var t := GradientTexture1D.new()
	t.gradient = g
	return t


func _sparks(spot: Vector3) -> GPUParticles3D:
	var p := _particles("Sparks", spot, 40, 0.6)
	p.one_shot = true
	p.explosiveness = 0.9
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 0.4, 1) # out of the box's front
	pm.spread = 55.0
	pm.initial_velocity_min = 1.5
	pm.initial_velocity_max = 4.0
	pm.gravity = Vector3(0, -9.8, 0)
	pm.damping_min = 0.5
	pm.damping_max = 1.5
	pm.scale_min = 0.25
	pm.scale_max = 0.6
	pm.scale_curve = _grow_curve(1.0, 0.0)
	pm.color = Color(1.0, 0.75, 0.3)
	pm.collision_mode = ParticleProcessMaterial.COLLISION_DISABLED
	p.process_material = pm
	var m := _soft_material(Color(1.0, 0.8, 0.4), 6.0)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED # the particle itself turns to face along its flight
	p.draw_pass_1 = _quad(0.05, m)
	p.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	return p


func _smoke(spot: Vector3, color: Color, amount: int, lifetime: float, drift: Vector3, size: float) -> GPUParticles3D:
	var p := _particles("Smoke", spot, amount, lifetime)
	var pm := ParticleProcessMaterial.new()
	pm.direction = drift.normalized() if drift != Vector3.ZERO else Vector3.UP
	pm.spread = 18.0
	pm.initial_velocity_min = drift.length() * 0.7
	pm.initial_velocity_max = drift.length()
	pm.gravity = Vector3(0, 0.3, 0)
	pm.damping_min = 0.2
	pm.damping_max = 0.6
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.scale_min = 0.8
	pm.scale_max = 1.3
	pm.scale_curve = _grow_curve(0.4, 2.2)
	pm.color = Color(color.r, color.g, color.b)
	pm.color_ramp = _alpha_ramp(Color(1, 1, 1, color.a))
	p.process_material = pm
	p.draw_pass_1 = _quad(size, _soft_material(Color.WHITE))
	return p


func _fire(spot: Vector3) -> GPUParticles3D:
	var p := _particles("EngineFire", spot, 60, 0.5)
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 0.3, -1)
	pm.spread = 15.0
	pm.initial_velocity_min = 6.0
	pm.initial_velocity_max = 12.0
	pm.gravity = Vector3.ZERO
	pm.scale_min = 0.6
	pm.scale_max = 1.1
	pm.scale_curve = _grow_curve(1.0, 0.2)
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.95, 0.6, 1.0))
	g.add_point(0.4, Color(1.0, 0.45, 0.08, 0.9))
	g.set_color(g.get_point_count() - 1, Color(0.4, 0.05, 0.0, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	p.process_material = pm
	p.draw_pass_1 = _quad(0.9, _soft_material(Color.WHITE, 3.0))
	return p


func _wind(spot: Vector3) -> GPUParticles3D:
	## thin streaks whipping back through the cabin from the open door
	var p := _particles("DoorWind", spot, 70, 0.7)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.1, 0.8, 0.5)
	pm.direction = Vector3(-0.5, 0, -1)
	pm.spread = 20.0
	pm.initial_velocity_min = 7.0
	pm.initial_velocity_max = 12.0
	pm.gravity = Vector3.ZERO
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 2.0
	pm.turbulence_influence_min = 0.05
	pm.turbulence_influence_max = 0.15
	pm.color_ramp = _alpha_ramp(Color(1, 1, 1, 0.35))
	p.process_material = pm
	var m := _soft_material(Color.WHITE)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED # the particle itself turns to face along its flight
	var q := QuadMesh.new()
	q.size = Vector2(0.03, 0.6)
	q.material = m
	p.draw_pass_1 = q
	p.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	return p


func _paper(spot: Vector3) -> GPUParticles3D:
	## napkins and paper scraps tumbling in the gale
	var p := _particles("DoorPaper", spot, 10, 1.6)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.2, 0.6, 1.5)
	pm.direction = Vector3(-0.3, 0.2, -1)
	pm.spread = 35.0
	pm.initial_velocity_min = 3.0
	pm.initial_velocity_max = 6.0
	pm.gravity = Vector3(0, -2.0, 0)
	pm.angular_velocity_min = -540.0
	pm.angular_velocity_max = 540.0
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 3.0
	pm.color = Color(0.95, 0.94, 0.9)
	p.process_material = pm
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	var q := QuadMesh.new()
	q.size = Vector2(0.14, 0.1)
	q.material = m
	p.draw_pass_1 = q
	return p


func _vapor(tip: Vector3) -> GPUParticles3D:
	## a wispy white trail streaming off a wingtip
	var p := _particles("WingVapor", tip, 80, 0.8)
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 0, -1)
	pm.spread = 2.0
	pm.initial_velocity_min = FLIGHT_SPEED * 0.9
	pm.initial_velocity_max = FLIGHT_SPEED
	pm.gravity = Vector3.ZERO
	pm.scale_min = 0.6
	pm.scale_max = 1.0
	pm.scale_curve = _grow_curve(0.3, 1.6)
	pm.color_ramp = _alpha_ramp(Color(1, 1, 1, 0.5))
	p.process_material = pm
	p.draw_pass_1 = _quad(0.8, _soft_material(Color.WHITE))
	return p
