extends Node3D

# The intro still uses the existing camera pans. The other three keys now animate
# the actual airplane scene in this LOCAL preview. No multiplayer state is changed.

const TAKEOFF_SECONDS := 12.0 / Takeoff.PATH_SPEED # seconds: sped up like the real takeoff
const LANDING_SECONDS := 11.0 / CutsceneRuntime.PLANE_SPEED # seconds: sped up like the live landing
const CRASH_SECONDS := 10.0 / CutsceneRuntime.PLANE_SPEED # seconds: sped up like the live crash
const CRASH_IMPACT := 0.73

@onready var airport: Node3D = $Airport
@onready var director: CutsceneDirector = $CutsceneDirector
@onready var help: Label = $HelpLayer/Help
@onready var game_over: CanvasLayer = $GameOverLayer
@onready var flash: ColorRect = $FlashLayer/Flash
@onready var plane: Node3D = $Airport/Plane
@onready var runway: Marker3D = $Airport/RunwayStart
@onready var takeoff_system: Node = $Airport/Takeoff

var _parked_transform: Transform3D
var _roll_time: float = 14.0
var _climb_time: float = 14.0
var _impact_position: Vector3
var _impact_happened := false
var _last_crash_progress := 0.0
var _smoke_timer := 0.0
var _smoke: Array[Dictionary] = []
var _smoke_mesh: SphereMesh
var _explosion: MeshInstance3D
var _explosion_material: StandardMaterial3D


func _ready() -> void:
	_parked_transform = plane.global_transform
	_roll_time = float(takeoff_system.get("roll_time"))
	_climb_time = float(takeoff_system.get("climb_time"))
	game_over.visible = false
	flash.color.a = 0.0
	_setup_effects()
	director.cutscene_started.connect(func(): help.visible = false)
	director.cutscene_finished.connect(func(): help.visible = true)
	await get_tree().process_frame
	play_intro()


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or director.playing:
		return
	match event.keycode:
		KEY_1: play_intro()
		KEY_2: play_takeoff()
		KEY_3: play_landing()
		KEY_4: play_crash()


func _reset_preview() -> void:
	plane.global_transform = _parked_transform
	plane.visible = true
	game_over.visible = false
	_explosion.visible = false
	flash.color.a = 0.0
	_impact_happened = false
	_last_crash_progress = 0.0
	_smoke_timer = 0.0
	for entry: Dictionary in _smoke:
		var node: MeshInstance3D = entry["node"]
		if is_instance_valid(node):
			node.queue_free()
	_smoke.clear()


func _reset_behind_black(_cutscene: Cutscene) -> bool:
	# The director calls this once the screen is black, so the plane jumps back to its parking spot unseen.
	_reset_preview()
	return true


func _preview(cutscene: Cutscene) -> Cutscene:
	cutscene.prepare = _reset_behind_black
	return cutscene


func play_intro() -> void:
	if director.playing:
		return
	var crate := airport.get_node_or_null("Cargo/Crates/Crate1") as Node3D
	var door := airport.get_node_or_null("Plane/Doors/CargoDoor/OutsideReach") as Node3D
	if crate == null or door == null:
		push_error("Cutscene preview: expected cargo crates or plane cargo door missing")
		return
	var shots: Array[Dictionary] = [
		director.make_shot(crate, Vector3(-6, 3, -7), Vector3(2, 2.8, -5), 3.2, "LOAD THE CARGO"),
		director.make_shot(door, Vector3(13, 6, -11), Vector3(6, 3.5, 4), 3.2, "DELIVER TO THE REAR RAMP")
	]
	director.play(_preview(Cutscene.from_shots(shots, Cutscene.Skip.LOCAL)))


func play_takeoff() -> void:
	if director.playing:
		return
	# This uses the same runway origin and path_at() trajectory as the actual takeoff.
	# We animate the model only because this scene is an offline presentation test.
	await director.play(_preview(Cutscene.from_motion(TAKEOFF_SECONDS, _takeoff_frame, Cutscene.Skip.LOCAL)))


func _takeoff_frame(progress: float) -> void:
	var flight_seconds: float = (_roll_time + _climb_time) * progress
	var path: Transform3D = takeoff_system.call("path_at", flight_seconds)
	plane.global_transform = runway.global_transform * path

	# Follow from the side and rear so the runway rolls underneath and then drops away.
	var side: float = lerpf(43.0, -28.0, smoothstep(0.42, 0.65, progress))
	var height: float = lerpf(12.0, 21.0, progress)
	var back: float = lerpf(-75.0, -105.0, progress)
	# Start beside the runway with a fixed camera: the plane visibly rolls past.
	# Blend smoothly into a following shot before liftoff.
	var opening: Vector3 = runway.global_position + runway.global_basis * Vector3(48.0, 12.0, -30.0)
	var following: Vector3 = plane.global_position + runway.global_basis * Vector3(side, height, back)
	var blend: float = smoothstep(0.07, 0.29, progress)
	var cam: Camera3D = director.cinematic_camera
	cam.global_position = opening.lerp(following, blend)
	cam.look_at(plane.global_position + Vector3.UP * 3.0, Vector3.UP)

	var liftoff: float = _roll_time / (_roll_time + _climb_time)
	if progress < liftoff - 0.03:
		_set_caption("TAKEOFF  |  RUNWAY ROLL")
	elif progress < liftoff + 0.13:
		_set_caption("LIFTOFF!")
	else:
		_set_caption("CLIMBING INTO THE SKY")


func play_landing() -> void:
	if director.playing:
		return
	await director.play(_preview(Cutscene.from_motion(LANDING_SECONDS, _landing_frame, Cutscene.Skip.LOCAL)))


func _landing_frame(progress: float) -> void:
	# Descend onto the real runway and then roll forward, all in the offline preview.
	var travel: float = lerpf(-250.0, 230.0, progress)
	var descent: float = clampf(progress / 0.69, 0.0, 1.0)
	var height: float = 72.0 * pow(1.0 - smoothstep(0.0, 1.0, descent), 1.2)
	var flare: float = -deg_to_rad(4.5) * sin(PI * clampf((progress - 0.49) / 0.26, 0.0, 1.0))
	var bank: Basis = Basis(Vector3.RIGHT, flare)
	plane.global_transform = runway.global_transform * Transform3D(bank, Vector3(0, height, travel))

	var camera_height: float = lerpf(18.0, 9.0, smoothstep(0.3, 0.8, progress))
	var camera_back: float = lerpf(-90.0, -55.0, progress)
	_point_camera_at(plane.global_position, Vector3(41.0, camera_height, camera_back), Vector3.UP * 2.0)

	if progress < 0.61:
		_set_caption("FINAL APPROACH  |  DESCENDING")
	elif progress < 0.75:
		_set_caption("TOUCHDOWN!")
	else:
		_set_caption("LANDING COMPLETE  |  ROLLING OUT")


func play_crash() -> void:
	if director.playing:
		return
	var crash := _preview(Cutscene.from_motion(CRASH_SECONDS, _crash_frame, Cutscene.Skip.LOCAL))
	crash.leave_black = true
	await director.play(crash)
	game_over.visible = true


func _crash_frame(progress: float) -> void:
	var delta: float = maxf(0.0, progress - _last_crash_progress) * CRASH_SECONDS
	_last_crash_progress = progress
	_update_smoke(delta)

	if progress < CRASH_IMPACT:
		var fall: float = clampf(progress / CRASH_IMPACT, 0.0, 1.0)
		var height: float = 125.0 * (1.0 - pow(fall, 2.4))
		var travel: float = lerpf(-110.0, 95.0, fall)
		var lateral: float = 14.0 * sin(fall * 4.5) * fall
		var pitch: float = deg_to_rad(79.0) * fall * fall
		var roll: float = deg_to_rad(105.0) * fall
		var spin: float = deg_to_rad(18.0) * sin(fall * 5.0)
		var turn: Basis = Basis(Vector3.UP, spin) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3(0, 0, 1), roll)
		plane.global_transform = runway.global_transform * Transform3D(turn, Vector3(lateral, height, travel))
		_impact_position = runway.global_transform * Vector3(lateral, 0.9, travel)

		var camera_side: float = lerpf(-55.0, 27.0, fall)
		var camera_up: float = lerpf(23.0, 28.0, fall)
		_point_camera_at(plane.global_position, Vector3(camera_side, camera_up, -78.0), Vector3.UP * 1.0)

		_smoke_timer += delta
		if progress > 0.12 and _smoke_timer >= 0.12:
			_smoke_timer = 0.0
			_add_smoke(plane.global_position + plane.global_basis * Vector3(0, 0, -9))

		_set_caption("MAYDAY!  |  AIRCRAFT OUT OF CONTROL" if progress > 0.35 else "WARNING  |  ENGINE FAILURE")
	else:
		if not _impact_happened:
			_start_impact()
		var after: float = clampf((progress - CRASH_IMPACT) / (1.0 - CRASH_IMPACT), 0.0, 1.0)
		_explosion.scale = Vector3.ONE * lerpf(3.0, 26.0, smoothstep(0.0, 0.72, after))
		var color: Color = _explosion_material.albedo_color
		color.a = 1.0 - smoothstep(0.42, 1.0, after)
		_explosion_material.albedo_color = color
		_set_caption("IMPACT!")
		_point_camera_at(_impact_position, Vector3(42, 24, -69), Vector3.UP * 3.0)


func _point_camera_at(target: Vector3, offset: Vector3, lift: Vector3) -> void:
	# Keep cameras upright even when the plane rolls or points vertically down.
	var basis: Basis = runway.global_transform.basis
	var cam: Camera3D = director.cinematic_camera
	cam.global_position = target + basis * offset
	cam.look_at(target + lift, Vector3.UP)


func _set_caption(title: String) -> void:
	director.caption.text = title
	director.caption.visible = true


func _setup_effects() -> void:
	_smoke_mesh = SphereMesh.new()
	_smoke_mesh.radius = 1.0
	_smoke_mesh.height = 2.0

	_explosion_material = StandardMaterial3D.new()
	_explosion_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_explosion_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_explosion_material.albedo_color = Color(1.0, 0.42, 0.06, 1.0)
	_explosion_material.emission_enabled = true
	_explosion_material.emission = Color(1.0, 0.31, 0.015)
	_explosion_material.emission_energy_multiplier = 2.0

	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	_explosion = MeshInstance3D.new()
	_explosion.name = "ImpactFireball"
	_explosion.mesh = sphere
	_explosion.material_override = _explosion_material
	_explosion.visible = false
	add_child(_explosion)


func _add_smoke(at: Vector3) -> void:
	var puff := MeshInstance3D.new()
	puff.mesh = _smoke_mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.3, 0.32, 0.36, 0.7)
	puff.material_override = mat
	puff.global_position = at
	puff.scale = Vector3.ONE * 0.8
	add_child(puff)
	_smoke.append({"node": puff, "age": 0.0, "material": mat})


func _update_smoke(delta: float) -> void:
	for index in range(_smoke.size() - 1, -1, -1):
		var entry: Dictionary = _smoke[index]
		var node: MeshInstance3D = entry["node"]
		var age: float = float(entry["age"]) + delta
		if age >= 2.2:
			node.queue_free()
			_smoke.remove_at(index)
			continue
		entry["age"] = age
		_smoke[index] = entry
		node.scale = Vector3.ONE * lerpf(0.8, 5.4, age / 2.2)
		node.global_position += Vector3.UP * delta * 1.8
		var mat: StandardMaterial3D = entry["material"]
		var col: Color = mat.albedo_color
		col.a = 0.7 * (1.0 - age / 2.2)
		mat.albedo_color = col


func _start_impact() -> void:
	_impact_happened = true
	plane.visible = false
	_explosion.visible = true
	_explosion.global_position = _impact_position
	_explosion.scale = Vector3.ONE * 3.0
	_explosion_material.albedo_color = Color(1.0, 0.42, 0.06, 1.0)
	flash.color = Color(1.0, 0.88, 0.58, 0.96)
	create_tween().tween_property(flash, "color:a", 0.0, 0.65)
