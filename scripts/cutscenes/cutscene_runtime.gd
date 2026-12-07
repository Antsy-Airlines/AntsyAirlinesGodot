class_name CutsceneRuntime
extends Node3D
## Cutscene runtime: plays the in-game cinematics on this computer only, through the CutsceneDirector under it.
## - Loading intro: a few shots of the crates, the cargo ramp and the plane when the airport loads.
## - Takeoff: a chase camera that follows the real (networked) takeoff clock.
## - Landing / game over: a stand-in plane on a local stage lands on a runway, or crashes in the clouds.
## The server still owns the takeoff, the flight phase, the cargo and every player position: this never moves the
## live plane. While a cinematic plays it locks our own player and hides the gameplay HUDs, then restores them.
## The landing and the crash can be skipped by a crew vote (CinematicSkipVote): they jump to their last frame and
## end the normal way. The intro and the takeoff can't: the intro plays at a different time on each computer, and
## the takeoff camera only follows the real takeoff, which goes on the same either way.
## The lobby adds it under the airport on computers with a screen; it frees itself on a headless one.

# Declaring Default/Const variables
const LANDING_SECONDS := 11.0 # how long the landing cinematic lasts
const CRASH_SECONDS := 10.0 # how long the crash cinematic lasts
const STAGE_MODEL_PATH := "res://assets/plane/antsy-airplane.glb" # stand-in plane for the landing and crash stages
const INTRO_TRIES := 150 # how many times the intro checks for our player and a camera before giving up
const INTRO_RETRY := 0.1 # seconds between two checks
const INTRO_SETTLE := 0.25 # seconds to wait once our player is there, before the intro starts
const MIN_TAKEOFF_SHOT := 0.3 # seconds: shortest takeoff shot, when joining near its end
const CAPTION_WIDTH := 940.0 # pixels: caption box width
const CAPTION_TOP := -112.0 # pixels from the bottom of the screen to the caption's top
const CAPTION_BOTTOM := -53.0 # pixels from the bottom of the screen to the caption's bottom
const CINEMATIC_FOV := 58.0 # degrees: the cinematic camera's field of view
const RAMP_FOCUS := 0.55 # how far up the cargo ramp the intro's ramp shot looks (0 = its foot, 1 = the hold)
const RAMP_SHOT_FROM := Vector3(11.3, 4.3, -13.0) # metres, plane space: the ramp shot's start, from the ramp (behind, right)
const RAMP_SHOT_TO := Vector3(5.8, 2.8, -9.0) # metres, plane space: the ramp shot's end, closer and lower
const SMOKE_STEP := 0.07 # crash progress between two smoke puffs
const SMOKE_END := 0.85 # crash progress after which no more smoke puffs come
const FIRE_AT := 0.83 # crash progress at which the fireball appears

@export var play_loading_intro := true # play the intro when the airport loads
@export var play_takeoff_cinematic := true # follow the takeoff with the chase camera
@export var play_game_over_cinematic := true # play the crash on game over

# Getting References for everyone in the scene
@onready var airport: Node3D = get_parent() # the airport this sits under
@onready var director: CutsceneDirector = $CutsceneDirector # plays shots and motions with the cinematic camera
@onready var takeoff: Takeoff = airport.get_node("Takeoff") # the networked takeoff
@onready var plane: Node3D = airport.get_node("Plane") # the live plane (hidden, never moved, while a stage plays)
@onready var loading_timer: LoadingTimer = airport.get_node_or_null("LoadingTimer") # the loading countdown (waits for the intro), or null

# Declaring tracking variables
var _lock := PlayerLock.new() # keeps our player still while a cinematic plays
var _hidden_ui: Dictionary = {} # HUD node -> was it visible before a cinematic hid it
var _paused_ui_inputs: Dictionary = {} # HUD node -> was it taking input before a cinematic paused it
var _landing_active := false # true once the landing cinematic started (the game loop waits for it)
var _crash_active := false # true once the crash cinematic started (the game loop waits for it)
var _stage: Node3D # the local landing or crash stage (null when none)
var _stage_plane: Node3D # the stand-in plane on the stage
var _world: WorldEnvironment # the airport's environment while a stage swapped it
var _old_environment: Environment # the environment to put back after a stage
var _loop: FlightLoop # the flight scenery, hidden and paused while a stage plays
var _loop_was_visible := true # the flight scenery's visibility before the stage
var _loop_was_running := true # was the flight scenery moving before the stage
var _plane_was_visible := true # the live plane's visibility before the stage
var _next_smoke := SMOKE_STEP # crash progress at which the next smoke puff comes
var _fire_spawned := false # true once the crash fireball appeared


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# Guard case for a headless computer (the server, tests): nobody watches
	if DisplayServer.get_name() == "headless":
		queue_free()
		return

	takeoff.phase_changed.connect(_on_takeoff_phase_changed)

	# hiding the gameplay overlays every time the director takes over
	director.cutscene_started.connect(_hide_gameplay_ui)
	director.cutscene_finished.connect(_restore_gameplay_ui)
	_style_cinematic_caption()

	var game_loop := get_tree().get_first_node_in_group(GameLoopManager.GROUP) as GameLoopManager
	if game_loop != null:
		game_loop.phase_changed.connect(_on_game_loop_phase)
		if game_loop.skip_vote != null:
			game_loop.skip_vote.skipped.connect(_on_cinematic_skipped)
	_intro_with_timer_waiting.call_deferred()


# Called when the node leaves the scene tree.
func _exit_tree() -> void:
	# putting everything back when the airport goes away mid-cinematic
	_restore_gameplay_ui()
	_clear_stage()
	_unlock_local_player()


func landing_cinematic_active() -> bool:
	## This function says if the landing cinematic started (the game loop waits for it before the results)
	return _landing_active


func crash_cinematic_active() -> bool:
	## This function says if the crash cinematic started (the game loop waits for it before the results)
	return _crash_active


# ---------------- loading intro ----------------

func _intro_with_timer_waiting() -> void:
	## This function plays the intro while the loading countdown waits, so the countdown starts once the intro is over
	# Guard case for the intro being turned off, or no countdown to hold
	if not play_loading_intro or loading_timer == null:
		_wait_for_player_and_intro()
		return

	loading_timer.set_watching_cutscene(true)
	await _wait_for_player_and_intro()
	if is_inside_tree():
		loading_timer.set_watching_cutscene(false)


func _wait_for_player_and_intro() -> void:
	## This function waits for our player and a camera (the player may spawn a few frames after the airport), then plays the intro
	# Guard case for the intro being turned off
	if not play_loading_intro:
		return

	for attempt in range(INTRO_TRIES):
		# Guard case for the airport going away, or the plane no longer parked
		if not is_inside_tree() or takeoff.phase != Takeoff.Phase.PARKED:
			return
		if _my_player() != null and get_viewport().get_camera_3d() != null:
			await get_tree().create_timer(INTRO_SETTLE).timeout
			if is_inside_tree() and takeoff.phase == Takeoff.Phase.PARKED:
				await _play_intro()
			return
		await get_tree().create_timer(INTRO_RETRY).timeout


func _play_intro() -> void:
	## This function shows the crates, the cargo ramp and the plane, with the steps written under them
	# Guard case for another cinematic already playing
	if director.playing:
		return

	# Guard case for an airport without the markers the shots look at
	var crate := airport.get_node_or_null("Cargo/Crates/Crate1") as Node3D
	var ramp_foot := airport.get_node_or_null("Plane/Doors/CargoDoor/OutsideReach") as Node3D
	var ramp_top := airport.get_node_or_null("Plane/Doors/CargoDoor/InsideReach") as Node3D
	if crate == null or ramp_foot == null or ramp_top == null:
		push_warning("Cutscene intro skipped: missing cargo or door marker")
		return

	# the ramp shot is in the plane's space: from behind and to the side, looking up the lowered ramp into the hold
	var to_plane := plane.global_transform.affine_inverse()
	var ramp_middle := (to_plane * ramp_foot.global_position).lerp(to_plane * ramp_top.global_position, RAMP_FOCUS) # plane space
	var shots: Array[Dictionary] = [
		director.make_shot(crate, Vector3(-5, 3.5, -6), Vector3(3, 3.2, -5), 3.0, "01  |  PICK UP THE CARGO"),
		director.make_local_shot(plane, ramp_middle, RAMP_SHOT_FROM, RAMP_SHOT_TO, 3.0, "02  |  LOAD THE AIRCRAFT"),
		director.make_shot(plane, Vector3(26, 14, -36), Vector3(20, 10, -24), 2.8, "03  |  GET READY FOR DEPARTURE"),
	]
	_lock_local_player()
	director.play_shots(shots)
	await director.cutscene_finished
	_unlock_local_player()


# ---------------- takeoff ----------------

func _on_takeoff_phase_changed(phase: int) -> void:
	## This function starts the chase camera when the takeoff roll begins
	# phase: the takeoff's new Phase
	if phase == Takeoff.Phase.TAKEOFF and play_takeoff_cinematic:
		_play_live_takeoff()


func _play_live_takeoff() -> void:
	## This function follows the real takeoff with the cinematic camera until the plane levels off
	# letting the intro finish and restore input before taking over
	if director.playing:
		await director.cutscene_finished
		await get_tree().process_frame

	# Guard case for the takeoff being over already, or nobody (or no camera) to show it to
	if not is_inside_tree() or takeoff.phase != Takeoff.Phase.TAKEOFF:
		return
	if _my_player() == null or get_viewport().get_camera_3d() == null:
		return

	# following the real takeoff clock: only the camera moves (the game moves the airport around the plane)
	var total := takeoff.roll_time + takeoff.climb_time
	var remaining := maxf(total - takeoff.time_in, MIN_TAKEOFF_SHOT)
	_lock_local_player()
	director.play_motion(remaining, _live_takeoff_frame)
	await director.cutscene_finished
	_unlock_local_player()


func _live_takeoff_frame(_progress: float) -> void:
	## This function places the chase camera for this frame of the takeoff (from the takeoff's own clock)
	# _progress: the director's progress (unused: the takeoff clock is the one that matters)
	# Guard case for the airport going away mid-shot
	if not is_instance_valid(plane) or not is_instance_valid(takeoff):
		return

	var elapsed := takeoff.time_in # seconds since the roll started
	var progress := clampf(elapsed / maxf(takeoff.roll_time + takeoff.climb_time, 0.1), 0.0, 1.0) # 0..1 through the takeoff

	# swinging from the right side to the left, rising and dropping back as the plane climbs
	var side := lerpf(30.0, -21.0, smoothstep(0.35, 0.88, progress)) # metres to the side
	var height := lerpf(12.0, 21.0, progress) # metres up
	var behind := lerpf(-43.0, -66.0, progress) # metres behind
	var camera := director.cinematic_camera
	camera.global_position = plane.global_position + plane.global_basis.orthonormalized() * Vector3(side, height, behind)
	camera.look_at(plane.global_position + Vector3.UP * 3.5, Vector3.UP)

	if elapsed < takeoff.roll_time - 0.4:
		_set_caption("TAKEOFF  |  RUNWAY ROLL")
	elif elapsed < takeoff.roll_time + 2.5:
		_set_caption("LIFTOFF!")
	else:
		_set_caption("CLIMBING INTO THE SKY")


# ---------------- landing and game over ----------------

func _on_game_loop_phase(next_phase: int, _round_number: int) -> void:
	## This function plays the landing or the crash when the round reaches it
	# next_phase: the game loop's new Phase
	# _round_number: which round (unused)
	if next_phase == GameLoopManager.Phase.LANDING:
		_play_live_landing()
	elif next_phase == GameLoopManager.Phase.GAME_OVER and play_game_over_cinematic:
		_play_live_crash()


func _play_live_landing() -> void:
	## This function lands the stand-in plane on a local runway; the game loop then shows the results over it
	# Guard case for a cinematic already playing, or the airport going away
	if _landing_active or director.playing or not is_inside_tree():
		return

	# Guard case for nobody to show it to, or no stage
	if _my_player() == null or not _make_stage("LocalLandingStage"):
		return
	_build_runway()

	_landing_active = true
	_lock_local_player()
	director.play_motion(LANDING_SECONDS, _landing_frame)
	await director.cutscene_finished

	# Guard case for the airport going away during the shot (_exit_tree cleaned up)
	if not is_inside_tree():
		return
	_clear_stage()
	# the player stays locked behind the results screen; _exit_tree lets go when the airport goes away


func _play_live_crash() -> void:
	## This function sends the stand-in plane down through the clouds in smoke and fire; the game loop then shows the results
	# Guard case for a cinematic already playing, or the airport going away
	if _crash_active or director.playing or not is_inside_tree():
		return

	# Guard case for nobody to show it to, or no stage
	if _my_player() == null or not _make_stage("LocalCrashStage"):
		return
	_build_crash_clouds()

	_crash_active = true
	_next_smoke = SMOKE_STEP
	_fire_spawned = false
	_lock_local_player()
	director.play_motion(CRASH_SECONDS, _crash_frame)
	await director.cutscene_finished

	# Guard case for the airport going away during the shot (_exit_tree cleaned up)
	if not is_inside_tree():
		return
	_clear_stage()
	# the player stays locked behind the results screen; _exit_tree lets go when the airport goes away


func _on_cinematic_skipped() -> void:
	## This function jumps the landing or crash to its last frame when the crew voted to skip it; the director then
	## ends it the normal way, so _play_live_landing / _play_live_crash clean up exactly as after a full run
	# Guard case for no landing or crash stage playing here (a late joiner sees the dark transition instead)
	if _stage == null or not director.playing:
		return
	director.skip_to_end()


func _make_stage(stage_name: String) -> bool:
	## This function builds a local stage where the live plane is, with a stand-in plane, and hides the live plane,
	## the flight scenery and the fog until _clear_stage
	# stage_name: the stage node's name
	# returns: false if the stand-in plane couldn't load
	# Guard case for the stand-in model missing
	var model_scene := load(STAGE_MODEL_PATH) as PackedScene
	if model_scene == null:
		push_warning("%s: airplane display model could not load" % stage_name)
		return false

	_stage = Node3D.new()
	_stage.name = stage_name
	airport.add_child(_stage)
	_stage.global_transform = plane.global_transform

	# Guard case for a model that isn't a 3D scene
	_stage_plane = model_scene.instantiate() as Node3D
	if _stage_plane == null:
		_stage.queue_free()
		_stage = null
		return false

	# the stand-in is only for show: no scripts, no collisions
	_stage.add_child(_stage_plane)
	_stage_plane.process_mode = Node.PROCESS_MODE_DISABLED
	for obj in _stage_plane.find_children("*", "CollisionObject3D", true, false):
		var collider := obj as CollisionObject3D
		collider.collision_layer = 0
		collider.collision_mask = 0

	# hiding the live plane and pausing the flight scenery
	_plane_was_visible = plane.visible
	plane.visible = false
	_loop = airport.get_node_or_null("FlightLoop") as FlightLoop
	if _loop != null:
		_loop_was_visible = _loop.visible
		_loop_was_running = _loop.running
		_loop.visible = false
		_loop.running = false

	# a copy of the environment without fog, so the stage reads clearly
	_world = airport.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if _world != null and _world.environment != null:
		_old_environment = _world.environment
		var clear_env := _old_environment.duplicate() as Environment
		clear_env.fog_enabled = false
		_world.environment = clear_env
	return true


func _clear_stage() -> void:
	## This function removes the stage and puts back the live plane, the flight scenery and the environment
	if is_instance_valid(plane):
		plane.visible = _plane_was_visible
	if is_instance_valid(_loop):
		_loop.visible = _loop_was_visible
		_loop.running = _loop_was_running
	if is_instance_valid(_world) and is_instance_valid(_old_environment):
		_world.environment = _old_environment
	if is_instance_valid(_stage):
		_stage.queue_free()
	_stage = null
	_stage_plane = null
	_loop = null
	_world = null
	_old_environment = null


func _build_runway() -> void:
	## This function lays a local runway (grass, tarmac, centre and edge lines) on the stage for the landing
	# the tarmac's top is where the stand-in plane's wheels touch down
	var tarmac := -Airplane.WHEEL_DROP # metres, stage space: the tarmac's top
	_stage_box(Vector3(1600, 0.1, 1600), Vector3(0, tarmac - 0.22, 0), Color(0.30, 0.45, 0.29))
	_stage_box(Vector3(38, 0.16, 1000), Vector3(0, tarmac - 0.08, 0), Color(0.16, 0.18, 0.21))
	for index in range(-11, 12):
		_stage_box(Vector3(0.8, 0.04, 16), Vector3(0, tarmac + 0.03, float(index) * 40.0), Color(0.95, 0.95, 0.89))
	for side in [-17.5, 17.5]:
		_stage_box(Vector3(0.42, 0.04, 970), Vector3(side, tarmac + 0.03, 0), Color(0.96, 0.96, 0.92))

	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-48, 30, 0)
	light.light_energy = 1.0
	_stage.add_child(light)


func _build_crash_clouds() -> void:
	## This function scatters see-through clouds under the stage for the plane to fall through
	for i in range(16):
		var along := float(i) * 21.0 - 180.0 # metres along the flight path
		var left := sin(float(i) * 2.1) * 30.0 # metres to the side
		var cloud := _stage_sphere(Color(0.66, 0.71, 0.79, 0.40), 21.0)
		cloud.position = Vector3(left, -8.0 - float(i % 4) * 4.0, along)


func _stage_box(size: Vector3, local_position: Vector3, color: Color) -> void:
	## This function adds a flat-coloured box to the stage
	# size: metres
	# local_position: its centre, in stage space
	# color: its colour
	var box := BoxMesh.new()
	box.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.95
	box.material = material
	var piece := MeshInstance3D.new()
	piece.mesh = box
	_stage.add_child(piece)
	piece.position = local_position


func _stage_sphere(color: Color, radius: float) -> MeshInstance3D:
	## This function adds an unshaded, see-through sphere to the stage (clouds, smoke, fire)
	# color: its colour (alpha is the see-through amount)
	# radius: metres
	# returns: the sphere, to place and animate
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = 12
	sphere.rings = 6
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	sphere.material = mat
	var mesh := MeshInstance3D.new()
	mesh.mesh = sphere
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_stage.add_child(mesh)
	return mesh


func _landing_frame(progress: float) -> void:
	## This function moves the stand-in plane and the camera for this frame of the landing
	# progress: 0..1 through the landing
	# Guard case for the stage going away mid-shot
	if not is_instance_valid(_stage_plane) or not is_instance_valid(_stage):
		return

	# gliding in, flaring just before touchdown
	var travel := lerpf(-250.0, 235.0, progress) # metres along the runway
	var descent := clampf(progress / 0.69, 0.0, 1.0) # 0..1 through the descent (touchdown at 69 %)
	var altitude := 72.0 * pow(1.0 - smoothstep(0.0, 1.0, descent), 1.2) # metres above the runway
	var flare := -deg_to_rad(4.5) * sin(PI * clampf((progress - 0.49) / 0.26, 0.0, 1.0)) # radians nose-up
	_stage_plane.transform = Transform3D(Basis(Vector3.RIGHT, flare), Vector3(0, altitude, travel))

	# a side camera that drops lower and closer as the plane comes in
	var camera_height := lerpf(18.0, 9.0, smoothstep(0.3, 0.8, progress)) # metres up
	var camera_back := lerpf(-90.0, -55.0, progress) # metres behind
	var cam := director.cinematic_camera
	cam.global_position = _stage_plane.global_position + _stage.global_basis * Vector3(41.0, camera_height, camera_back)
	cam.look_at(_stage_plane.global_position + Vector3.UP * 2.0, Vector3.UP)

	if progress < 0.61:
		_set_caption("FINAL APPROACH  |  DESCENDING")
	elif progress < 0.75:
		_set_caption("TOUCHDOWN!")
	else:
		_set_caption("LANDING COMPLETE  |  ROLLING OUT")


func _crash_frame(progress: float) -> void:
	## This function moves the stand-in plane and the camera for this frame of the crash, with smoke and a fireball
	# progress: 0..1 through the crash
	# Guard case for the stage going away mid-shot
	if not is_instance_valid(_stage_plane) or not is_instance_valid(_stage):
		return

	# diving faster and faster, nose down and rolling
	var sink := 18.0 - 87.0 * progress * progress # metres up (going down)
	var drift := -18.0 * progress # metres to the side
	var distance := -130.0 * progress # metres along the path
	var pitch := deg_to_rad(11.0 + 70.0 * progress * progress) # radians nose-down
	var roll := deg_to_rad(34.0 * sin(PI * progress)) # radians of roll
	_stage_plane.transform = Transform3D(Basis(Vector3.RIGHT, pitch) * Basis(Vector3.FORWARD, roll), Vector3(drift, sink, distance))

	# tracking the descent first, then holding the shot so the plane falls out of frame
	var cam := director.cinematic_camera
	var static_spot := _stage.to_global(Vector3(33.0, 28.0, -56.0))
	var tracking_spot := _stage_plane.global_position + _stage.global_basis * Vector3(35.0, 19.0, -62.0)
	var release := smoothstep(0.43, 0.80, progress) # 0 = tracking, 1 = holding
	cam.global_position = tracking_spot.lerp(static_spot, release)
	var target := _stage_plane.global_position.lerp(_stage.to_global(Vector3(0.0, 0.0, -88.0)), release)
	cam.look_at(target + Vector3.UP * 2.0, Vector3.UP)

	# a smoke puff behind the plane every SMOKE_STEP, then one fireball near the end
	if progress >= _next_smoke and progress < SMOKE_END:
		var puff := _stage_sphere(Color(0.15, 0.17, 0.20, 0.56), 3.5)
		puff.position = _stage_plane.position + Vector3(0.0, 1.5, 5.5)
		create_tween().tween_property(puff, "scale", Vector3.ONE * 2.8, 2.6)
		_next_smoke += SMOKE_STEP
	if progress > FIRE_AT and not _fire_spawned:
		_fire_spawned = true
		var fire := _stage_sphere(Color(1.0, 0.43, 0.11, 0.9), 5.5)
		fire.position = _stage_plane.position + Vector3(0.0, -4.0, 0.0)
		create_tween().tween_property(fire, "scale", Vector3.ONE * 7.0, 1.5)
		Sfx.play_ui(&"explosion") # not positional: the camera is far from the fireball

	if progress < 0.42:
		_set_caption("MAYDAY  |  EMERGENCY DESCENT")
	elif progress < 0.8:
		_set_caption("LOSING ALTITUDE")
	else:
		_set_caption("GAME OVER")


# ---------------- caption ----------------

func _style_cinematic_caption() -> void:
	## This function places the director's caption at the bottom centre and sets the cinematic camera's lens
	var title := director.caption
	title.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	title.offset_left = -CAPTION_WIDTH / 2.0
	title.offset_right = CAPTION_WIDTH / 2.0
	title.offset_top = CAPTION_TOP
	title.offset_bottom = CAPTION_BOTTOM
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.theme_type_variation = &"HeadingAccentLabel"
	# only the display camera: the player's own camera keeps its lens
	director.cinematic_camera.fov = CINEMATIC_FOV


func _set_caption(message: String) -> void:
	## This function shows a line in the caption
	# message: what it says
	director.caption.text = message
	director.caption.visible = true


# ---------------- locking our player ----------------

func _my_player() -> CharacterBody3D:
	## This function finds our own player (or null before it spawns)
	# Guard case for no current scene
	var scene := get_tree().current_scene
	if scene == null:
		return null
	return scene.get_node_or_null(str(multiplayer.get_unique_id())) as CharacterBody3D


func _lock_local_player() -> void:
	## This function stops our player moving, looking around and interacting while a cinematic plays
	_lock.lock(_my_player())


func _unlock_local_player() -> void:
	## This function gives our player back the movement, camera and interaction they had before the lock
	_lock.unlock()


# ---------------- hiding the HUD ----------------

func _hide_gameplay_ui() -> void:
	## This function hides the gameplay HUDs on this computer while a cinematic plays
	var scene := get_tree().current_scene
	if scene != null:
		_hide_ui_node(scene.get_node_or_null("LobbyHud"))
	_hide_ui_node(airport.get_node_or_null("Cargo/CargoHud"))
	_hide_ui_node(airport.get_node_or_null("PassengerRating/RatingHud"))
	_hide_ui_node(airport.get_node_or_null("Integrity/IntegrityHud"))
	_hide_ui_node(airport.get_node_or_null("AlertHud"))
	var me := _my_player()
	if me != null:
		_hide_ui_node(me.get_node_or_null("Interactor/InteractionPrompt"))
		_hide_ui_node(me.get_node_or_null("SeatHint"))


func _hide_ui_node(node: Node) -> void:
	## This function hides one HUD node (a CanvasLayer or Control) and pauses its input, remembering both
	# node: the HUD node (null is skipped)
	# Guard case for a HUD that isn't there
	if node == null:
		return

	if not _hidden_ui.has(node):
		_hidden_ui[node] = bool(node.get("visible"))
	node.set("visible", false)
	if node.has_method("set_process_unhandled_input"):
		if not _paused_ui_inputs.has(node):
			_paused_ui_inputs[node] = node.is_processing_unhandled_input()
		node.set_process_unhandled_input(false)


func _restore_gameplay_ui() -> void:
	## This function shows the HUDs again the way they were before the cinematic
	for node in _hidden_ui.keys():
		if is_instance_valid(node) and node.is_inside_tree():
			node.set("visible", _hidden_ui[node])
	for node in _paused_ui_inputs.keys():
		if is_instance_valid(node) and node.is_inside_tree():
			node.set_process_unhandled_input(_paused_ui_inputs[node])
	_hidden_ui.clear()
	_paused_ui_inputs.clear()
