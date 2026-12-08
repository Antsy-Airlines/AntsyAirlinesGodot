class_name CutsceneRuntime
extends Node3D
## Cutscene runtime: plays the in-game cinematics on this computer only, through the CutsceneDirector under it.
## - Loading intro: a few shots of the crates, the cargo ramp and the plane when the airport loads.
## - Takeoff: a chase camera that follows the real (networked) takeoff clock.
## - Death: when our own player dies, a short shot of what killed them, then the Spectator takes over.
## - Landing / game over: a stand-in plane on a local stage lands on a runway, or crashes in the clouds; the crash
##   says why the flight ended (GameLoopManager.end_reason).
## The server still owns the takeoff, the flight phase, the cargo and every player position: this never moves the
## live plane. The director locks our player and hides the HUDs while each cinematic plays (see CutsceneDirector).
## Skipping (Cutscene.Skip): the intro and a death are LOCAL (our own skip key ends them, on this computer only).
## The takeoff, the landing and the crash are CREW_VOTE (CinematicSkipVote): they jump to their last frame and end
## the normal way. A skipped takeoff also skips the takeoff itself (Takeoff.skip_to_flying): the clouds cover the
## view while the camera hands back, and the plane is flying when they part.
## The lobby adds it under the airport on computers with a screen; it frees itself on a headless one.

# Declaring Default/Const variables
const PLANE_SPEED := 1.5 # how much faster the stand-in plane flies the landing and crash than their first tuning (same path and framing, less time)
const LANDING_SECONDS := 11.0 / PLANE_SPEED # seconds the landing cinematic lasts
const CRASH_SECONDS := 10.0 / PLANE_SPEED # seconds the crash cinematic lasts
const FIRE_GROW_SECONDS := 0.4 # seconds the crash fireball takes to burst to full size (eased out, so it pops)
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
const FIRE_AT := 0.83 # crash progress at which the fireball appears (and the plane hits: the explosion sound)
const TOUCHDOWN_AT := 0.69 # landing progress at which the wheels meet the runway
const LANDING_SOUND_SLOT := &"plane_impact" # the landing's sound slot: starts with the landing, trimmed to LANDING_SECONDS (ends as it goes black)
const CRASH_SOUND_SLOT := &"crash_impact" # the crash's sound slot: starts with the crash, trimmed to CRASH_SECONDS (ends as it goes black)
const EXPLOSION_SLOT := &"explosion" # the crash's fireball sound slot
const EXPLOSION_DB := -4.0 # decibels: the explosion sits a little under the crash sound it plays over
const CRASH_TRAVEL := 130.0 # metres the crashing plane travels forward (+Z, its nose) over the cinematic, past its run-in
const CRASH_SINK := 87.0 # metres the crashing plane drops over the cinematic
const CRASH_FIRST_SINK := 0.3 # share of CRASH_SINK that is a steady drop from the first frame (the rest speeds up)
const DEATH_SECONDS := 3.0 # seconds the death shot's camera moves
const DEATH_HOLD := 0.8 # seconds the death shot holds at its end
const DEATH_PROP_FROM := Vector3(0.0, 2.5, 5.0) # metres, plane space: the propeller death shot's start, from where we died (in front, above)
const DEATH_PROP_TO := Vector3(0.0, 5.0, 12.0) # metres, plane space: its end, further out
const DEATH_FALL_SIDE := 12.0 # metres: the fall shot sits this far to the plane's side (never straight under it)
const DEATH_FALL_PULL := 1.6 # how much further from the plane the fall shot ends than it starts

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
var _game_loop: GameLoopManager # the round's game loop (in the lobby scene), or null
var _my_life: Life # our own player's life, watched for our death (null until our player spawns)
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
var _cinematic_sound_started := false # true once the landing / crash sound started (or the clip was already past its end)
var _cinematic_player: AudioStreamPlayer # the UI player the landing / crash sound plays on (null when none)
var _cinematic_slot := LANDING_SOUND_SLOT # the slot _cinematic_player plays (the landing or the crash sound)
var _explosion_player: AudioStreamPlayer # the UI player the crash's explosion plays on (null when none)


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# Guard case for a headless computer (the server, tests): nobody watches
	if DisplayServer.get_name() == "headless":
		queue_free()
		return

	takeoff.phase_changed.connect(_on_takeoff_phase_changed)
	_style_cinematic_caption()

	_game_loop = get_tree().get_first_node_in_group(GameLoopManager.GROUP) as GameLoopManager
	if _game_loop != null:
		_game_loop.phase_changed.connect(_on_game_loop_phase)
		if _game_loop.skip_vote != null:
			_game_loop.skip_vote.skipped.connect(_on_cinematic_skipped)
	_intro_with_timer_waiting.call_deferred()
	_watch_my_life.call_deferred()


# Called when the node leaves the scene tree.
func _exit_tree() -> void:
	# putting the live plane and the scenery back when the airport goes away mid-cinematic (the director puts back
	# our player and the HUDs itself)
	_clear_stage()
	_stop_cinematic_sounds(0.0)
	if is_instance_valid(_my_life) and _my_life.dead_changed.is_connected(_on_my_dead_changed):
		_my_life.dead_changed.disconnect(_on_my_dead_changed)
	_my_life = null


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
	await director.play(Cutscene.from_shots(shots, Cutscene.Skip.LOCAL))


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

	# following the real takeoff clock: only the camera moves (the game moves the airport around the plane); how long
	# is only known once the cockpit view has faded out (_time_live_takeoff)
	var cutscene := Cutscene.from_motion(MIN_TAKEOFF_SHOT, _live_takeoff_frame, Cutscene.Skip.CREW_VOTE)
	cutscene.prepare = _time_live_takeoff
	await director.play(cutscene)


func _time_live_takeoff(cutscene: Cutscene) -> bool:
	## This function sets the chase camera to last as long as the takeoff has left, once the screen is black
	# cutscene: the takeoff cutscene
	# returns: false when the takeoff ended during the fade (the cockpit view comes straight back)
	# Guard case for the takeoff being over already
	if not is_instance_valid(takeoff) or takeoff.phase != Takeoff.Phase.TAKEOFF:
		return false
	var total := takeoff.roll_time + takeoff.climb_time # seconds the whole takeoff takes
	cutscene.seconds = maxf(total - takeoff.time_in, MIN_TAKEOFF_SHOT)
	return true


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
	# Guard case for a landing already started, or the airport going away
	if _landing_active or not is_inside_tree():
		return

	# Guard case for nobody to show it to
	if _my_player() == null:
		return

	# set before any wait: the game loop asks right after the phase change whether the cinematic plays here
	_landing_active = true
	await _end_running_cutscene()

	# Guard case for the airport going away meanwhile
	if not is_inside_tree():
		return
	await director.play(_ending_cutscene(LANDING_SECONDS, _landing_frame, _prepare_landing))

	# Guard case for the airport going away during the shot (_exit_tree cleaned up)
	if not is_inside_tree():
		return
	_clear_stage()


func _play_live_crash() -> void:
	## This function sends the stand-in plane down through the clouds in smoke and fire; the game loop then shows the results
	# Guard case for a crash already started, or the airport going away
	if _crash_active or not is_inside_tree():
		return

	# Guard case for nobody to show it to
	if _my_player() == null:
		return

	# set before any wait: the game loop asks right after the phase change whether the cinematic plays here
	_crash_active = true
	await _end_running_cutscene()

	# Guard case for the airport going away meanwhile
	if not is_inside_tree():
		return
	await director.play(_ending_cutscene(CRASH_SECONDS, _crash_frame, _prepare_crash))

	# Guard case for the airport going away during the shot (_exit_tree cleaned up)
	if not is_inside_tree():
		return
	_clear_stage()


func _ending_cutscene(seconds: float, frame_update: Callable, stage_setup: Callable) -> Cutscene:
	## This function describes the landing or the crash: the crew votes to skip it, and our player stays locked
	## behind the results screen after it (the director lets go when the airport goes away). Its stage is built
	## once the flight view has faded out, so the live plane and the scenery keep moving until then
	# seconds: how long it lasts
	# frame_update: places the stand-in plane and the camera for a progress
	# stage_setup: builds the stage behind the black (the cutscene's prepare)
	var cutscene := Cutscene.from_motion(seconds, frame_update, Cutscene.Skip.CREW_VOTE)
	cutscene.keep_locked = true
	cutscene.prepare = stage_setup
	return cutscene


func _prepare_landing(_cutscene: Cutscene) -> bool:
	## This function builds the landing stage and its runway (behind the black)
	# _cutscene: the landing cutscene (unused)
	# returns: false if the stage couldn't be built (the view goes straight back)
	# Guard case for the airport going away, or no stage
	if not is_inside_tree() or not _make_stage("LocalLandingStage"):
		return false
	_build_runway()
	_cinematic_sound_started = false
	return true


func _prepare_crash(_cutscene: Cutscene) -> bool:
	## This function builds the crash stage and its clouds (behind the black)
	# _cutscene: the crash cutscene (unused)
	# returns: false if the stage couldn't be built (the view goes straight back)
	# Guard case for the airport going away, or no stage
	if not is_inside_tree() or not _make_stage("LocalCrashStage"):
		return false
	_build_crash_clouds()
	_next_smoke = 0.0 # the smoke trail is there from the first frame
	_fire_spawned = false
	_cinematic_sound_started = false
	return true


func _end_running_cutscene() -> void:
	## This function cuts short whatever cinematic is playing (our death shot, when the last death crashed the plane)
	## and waits until it is over, so the landing or crash can start
	# Guard case for nothing playing
	if not director.playing:
		return
	director.skip_to_end()
	await director.cutscene_finished


func _on_cinematic_skipped() -> void:
	## This function jumps the takeoff, landing or crash to its last frame when the crew voted to skip it; the director
	## then ends it the normal way, so _play_live_landing / _play_live_crash clean up exactly as after a full run
	# Guard case for no crew-skippable cinematic playing here (a late joiner sees the dark transition instead)
	if director.skip_mode() != Cutscene.Skip.CREW_VOTE:
		return
	director.skip_to_end()
	# the landing / crash sounds fade out with the picture
	_stop_cinematic_sounds(director.fade_seconds)


func end_reason() -> int:
	## This function gives why the flight ended, as the game loop says (a crash with no game loop: integrity)
	return _game_loop.end_reason if is_instance_valid(_game_loop) else GameLoopManager.EndReason.INTEGRITY_FAILED


static func crash_distance(progress: float, enter_speed: float) -> float:
	## This function gives how far along its path (+Z, stage space) the crashing plane is: it comes in at the speed it
	## was flying and slows as it dives, ending CRASH_TRAVEL past the stage's middle like before
	# progress: 0..1 through the crash
	# enter_speed: metres per second the plane flies on the first frame (the flight speed)
	# a run-in behind the middle that shrinks away as (1 - progress)^3, sized so the first frame moves at enter_speed
	var run_in := maxf(enter_speed * CRASH_SECONDS - CRASH_TRAVEL, 0.0) / 3.0 # metres
	return CRASH_TRAVEL * progress - run_in * pow(1.0 - progress, 3.0)


static func crash_height(progress: float) -> float:
	## This function gives how high (stage space) the crashing plane is: dropping from the first frame, faster and faster
	# progress: 0..1 through the crash
	var steady := CRASH_SINK * CRASH_FIRST_SINK # metres dropped at a steady rate
	return 18.0 - steady * progress - (CRASH_SINK - steady) * progress * progress


static func crash_caption(progress: float, reason: int) -> String:
	## This function gives the crash cinematic's caption for a point in it, saying why the plane went down
	# progress: 0..1 through the crash
	# reason: the game loop's EndReason
	var why := GameLoopManager.end_reason_text(reason).to_upper()
	if progress < 0.42:
		return "MAYDAY  |  " + why
	elif progress < 0.8:
		return "LOSING ALTITUDE"
	return "GAME OVER  |  " + why


# ---------------- our own death ----------------

func _watch_my_life() -> void:
	## This function waits for our player (they may spawn a few frames after the airport), then watches their life
	for attempt in range(INTRO_TRIES):
		# Guard case for the airport going away
		if not is_inside_tree():
			return
		var life := Life.of(_my_player())
		if life != null:
			_my_life = life
			life.dead_changed.connect(_on_my_dead_changed)
			return
		await get_tree().create_timer(INTRO_RETRY).timeout


func _on_my_dead_changed(dead: bool) -> void:
	## This function plays the death shot when our player dies (deferred: the Spectator takes the view first, so the
	## director hands the view back to it after the shot)
	# dead: true when we just died
	if dead:
		_play_death.call_deferred()


func _play_death() -> void:
	## This function shows what killed our player, then hands the view to the Spectator
	# letting a cinematic still playing (the end of the takeoff) finish first
	if director.playing:
		await director.cutscene_finished

	# Guard case for the airport going away, or being alive again, or the flight already over (its ending plays)
	if not is_inside_tree() or not is_instance_valid(_my_life) or not _my_life.dead:
		return
	if _landing_active or _crash_active:
		return

	var me := _my_player()
	# Guard case for our player gone
	if me == null:
		return
	await director.play(death_cutscene(_my_life.cause, me.global_position))


func death_cutscene(cause: int, spot: Vector3) -> Cutscene:
	## This function describes the death shot for a cause: the propeller from in front, or the plane from below as
	## we fall away from it; the caption says what happened
	# cause: the Life.Cause
	# spot: where our player died (world space)
	var shot: Dictionary # the one shot
	if cause == Life.Cause.PROPELLER:
		var at := plane.global_transform.affine_inverse() * spot # plane space
		shot = director.make_local_shot(plane, at, DEATH_PROP_FROM, DEATH_PROP_TO, DEATH_SECONDS, death_caption(cause), DEATH_HOLD)
	else:
		# looking back up at the plane from where we fell, then further away; off to its side so the camera is
		# never straight under what it looks at
		var below := spot - plane.global_position # metres, world space
		below += plane.global_basis.orthonormalized().x * DEATH_FALL_SIDE
		shot = director.make_point_shot(plane.global_position, below, below * DEATH_FALL_PULL, DEATH_SECONDS, death_caption(cause), DEATH_HOLD)
	var shots: Array[Dictionary] = [shot]
	return Cutscene.from_shots(shots, Cutscene.Skip.LOCAL)


static func death_caption(cause: int) -> String:
	## This function gives the death shot's caption for a cause
	# cause: the Life.Cause
	match cause:
		Life.Cause.PROPELLER: return "CAUGHT IN A PROPELLER"
		Life.Cause.FALL: return "YOU FELL OUT OF THE PLANE"
	return "YOU DIED"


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
		var along := 180.0 - float(i) * 21.0 # metres along the flight path (the plane flies towards +Z)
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
	var descent := clampf(progress / TOUCHDOWN_AT, 0.0, 1.0) # 0..1 through the descent (touchdown at 69 %)
	var altitude := 72.0 * pow(1.0 - smoothstep(0.0, 1.0, descent), 1.2) # metres above the runway
	var flare := -deg_to_rad(4.5) * sin(PI * clampf((progress - 0.49) / 0.26, 0.0, 1.0)) # radians nose-up
	_stage_plane.transform = Transform3D(Basis(Vector3.RIGHT, flare), Vector3(0, altitude, travel))

	# a side camera that drops lower and closer as the plane comes in
	var camera_height := lerpf(18.0, 9.0, smoothstep(0.3, 0.8, progress)) # metres up
	var camera_back := lerpf(-90.0, -55.0, progress) # metres behind
	var cam := director.cinematic_camera
	cam.global_position = _stage_plane.global_position + _stage.global_basis * Vector3(41.0, camera_height, camera_back)
	cam.look_at(_stage_plane.global_position + Vector3.UP * 2.0, Vector3.UP)

	if not _cinematic_sound_started:
		_cinematic_sound_started = true
		_play_cinematic_sound(progress, LANDING_SOUND_SLOT, LANDING_SECONDS)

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

	if not _cinematic_sound_started:
		_cinematic_sound_started = true
		_play_cinematic_sound(progress, CRASH_SOUND_SLOT, CRASH_SECONDS)

	# coming in at flight speed and diving faster and faster, nose (+Z) first, nose down and rolling
	var sink := crash_height(progress) # metres up (going down)
	var drift := -18.0 * progress # metres to the side
	var distance := crash_distance(progress, takeoff.flight_speed if is_instance_valid(takeoff) else 0.0) # metres along the path
	var pitch := deg_to_rad(11.0 + 70.0 * progress * progress) # radians nose-down
	var roll := deg_to_rad(34.0 * sin(PI * progress)) # radians of roll
	_stage_plane.transform = Transform3D(Basis(Vector3.RIGHT, pitch) * Basis(Vector3.FORWARD, roll), Vector3(drift, sink, distance))

	# tracking the descent first, then holding the shot so the plane falls out of frame
	var cam := director.cinematic_camera
	var static_spot := _stage.to_global(Vector3(33.0, 28.0, 56.0)) # ahead of the plane, to its side
	var tracking_spot := _stage_plane.global_position + _stage.global_basis * Vector3(35.0, 19.0, 62.0)
	var release := smoothstep(0.43, 0.80, progress) # 0 = tracking, 1 = holding
	cam.global_position = tracking_spot.lerp(static_spot, release)
	var target := _stage_plane.global_position.lerp(_stage.to_global(Vector3(0.0, 0.0, 88.0)), release)
	cam.look_at(target + Vector3.UP * 2.0, Vector3.UP)

	# a smoke puff behind the plane every SMOKE_STEP, then one fireball near the end
	if progress >= _next_smoke and progress < SMOKE_END:
		var puff := _stage_sphere(Color(0.15, 0.17, 0.20, 0.56), 3.5)
		puff.position = _stage_plane.transform * Vector3(0.0, 1.5, -5.5) # behind the tail
		create_tween().tween_property(puff, "scale", Vector3.ONE * 2.8, 2.6)
		_next_smoke += SMOKE_STEP
	if progress > FIRE_AT and not _fire_spawned:
		_fire_spawned = true
		var fire := _stage_sphere(Color(1.0, 0.43, 0.11, 0.9), 5.5)
		fire.position = _stage_plane.position + Vector3(0.0, -4.0, 0.0)
		create_tween().tween_property(fire, "scale", Vector3.ONE * 7.0, FIRE_GROW_SECONDS).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		_play_explosion(progress)

	_set_caption(crash_caption(progress, end_reason()))


# ---------------- sound ----------------

func _play_cinematic_sound(progress: float, slot: StringName, seconds: float) -> void:
	## This function starts the landing or crash sound on the clip's first frame (like the takeoff roar), so it ends
	## as the clip fades to black; not positional, since the camera is far away. A clip already in progress (a long
	## first frame) starts the sound that far in, and one already at its end (a skip) stays quiet
	# progress: 0..1 through the landing or crash when the sound starts
	# slot: the sound to play (trimmed to the clip's length)
	# seconds: how long the clip lasts
	# Guard case for a skip landing on the last frame
	if progress >= 1.0:
		return

	_cinematic_slot = slot
	_cinematic_player = Sfx.play_ui(slot)
	if _cinematic_player != null and progress > 0.0:
		_cinematic_player.seek(progress * seconds)


func _play_explosion(progress: float) -> void:
	## This function plays the crash's explosion as the fireball appears; a skip that jumps past the moment stays
	## quiet instead of firing it over the results
	# progress: 0..1 through the crash
	# Guard case for a skip landing on the last frame
	if progress >= 1.0:
		return
	_explosion_player = Sfx.play_ui(EXPLOSION_SLOT, EXPLOSION_DB)


func _stop_cinematic_sounds(seconds: float) -> void:
	## This function fades out the long landing / crash sound and the explosion (a crew skip, or the airport going
	## back to the waiting room), unless their shared UI players already moved on to other sounds
	# seconds: how long the fade takes (0 stops them right away)
	Sfx.fade_out(_cinematic_player, _cinematic_slot, seconds)
	Sfx.fade_out(_explosion_player, EXPLOSION_SLOT, seconds)
	_cinematic_player = null
	_explosion_player = null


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


# ---------------- our player ----------------

func _my_player() -> CharacterBody3D:
	## This function finds our own player (or null before it spawns)
	# Guard case for no current scene
	var scene := get_tree().current_scene
	if scene == null:
		return null
	return scene.get_node_or_null(str(multiplayer.get_unique_id())) as CharacterBody3D
