extends Node3D

# Local in-game cinematics. Takeoff itself remains controlled by the existing networked system.

@export var play_loading_intro := true
@export var play_takeoff_cinematic := true
@export var play_game_over_cinematic := true

@onready var airport: Node3D = get_parent()
@onready var director: CutsceneDirector = $CutsceneDirector
@onready var takeoff: Node = airport.get_node("Takeoff")
@onready var plane: Node3D = airport.get_node("Plane")

var _locked_player: CharacterBody3D
var _player_physics_was_on := true
var _camera_input_was_on := true
var _interaction_process_was_on := true
var _interaction_input_was_on := true


# Scene tests exercise playback logic without a display. Server instances keep the default.
var allow_headless_playback := false


func _ready() -> void:
	if DisplayServer.get_name() == "headless" and not allow_headless_playback:
		queue_free()
		return
	takeoff.phase_changed.connect(_on_takeoff_phase_changed)
	# Hide the gameplay overlays every time the local director takes control.
	director.cutscene_started.connect(_hide_gameplay_ui)
	director.cutscene_finished.connect(_restore_gameplay_ui)
	_style_cinematic_caption()
	set_process(false) # only while the intro can be skipped
	var game_loop := get_parent().get_parent().get_node_or_null("GameLoop") as GameLoopManager
	if game_loop != null:
		game_loop.phase_changed.connect(_on_game_loop_phase)
	_wait_for_player_and_intro.call_deferred()
	_start_landing_recorder()


func _wait_for_player_and_intro() -> void:
	if not play_loading_intro:
		return
	# The networked player may spawn a few frames after the airport does.
	for attempt in range(150):
		if not is_inside_tree() or int(takeoff.get("phase")) != 0:
			return
		if _my_player() != null and get_viewport().get_camera_3d() != null:
			await get_tree().create_timer(0.25).timeout
			if is_inside_tree() and int(takeoff.get("phase")) == 0:
				_play_intro()
			return
		await get_tree().create_timer(0.1).timeout


func _play_intro() -> void:
	if director.playing:
		return
	var crate := airport.get_node_or_null("Cargo/Crates/Crate1") as Node3D
	var cargo_door := airport.get_node_or_null("Plane/Doors/CargoDoor/OutsideReach") as Node3D
	if crate == null or cargo_door == null:
		push_warning("Cutscene intro skipped: missing cargo or door marker")
		return
	var shots := intro_shots(crate, cargo_door)
	_lock_local_player()
	director.show_letterbox(true, 0.01)
	_intro_skip_hint(true)
	director.play_shots(shots)
	await director.cutscene_finished
	_intro_skip_hint(false)
	director.show_letterbox(false, 0.3)
	_unlock_local_player()


func intro_shots(crate: Node3D, cargo_door: Node3D) -> Array[Dictionary]:
	## The opening: a title card on black, a slow sweep around the parked plane, then what to do.
	var first := director.make_orbit(plane, 44.0, 9.0, 205.0, 135.0, 4.2, intro_route_caption())
	first["card"] = {"title": "ANTSY AIRLINES", "lines": intro_card_lines(), "seconds": 2.4}
	var shots: Array[Dictionary] = [first]
	shots.append(director.make_shot(crate, Vector3(-5, 3.5, -6), Vector3(3, 3.2, -5), 2.4, "01  |  PICK UP THE CARGO"))
	shots.append(director.make_shot(cargo_door, Vector3(13, 6, -11), Vector3(7, 4, 3), 2.4, "02  |  LOAD IT BEFORE TAKEOFF"))
	return shots


func _airline() -> Node:
	var scene := get_tree().current_scene
	return scene.get_node_or_null("Airline") if scene != null else null


func intro_route_caption() -> String:
	var airline := _airline()
	if airline == null:
		return "NOW BOARDING"
	var info: Dictionary = airline.call("route_info", int(airline.get("route")))
	return "NOW BOARDING  |  %s" % str(info.get("name", "")).to_upper()


func intro_card_lines() -> String:
	var lines: PackedStringArray = []
	var airline := _airline()
	var flight := 1
	if airline != null:
		flight = int(airline.get("flights")) + 1
	lines.append("FLIGHT AA-%03d" % (100 + flight))
	var crew := intro_crew_names()
	if not crew.is_empty():
		lines.append("CREW  ·  " + " · ".join(crew))
	return "\n".join(lines)


func intro_crew_names() -> PackedStringArray:
	var names: PackedStringArray = []
	var scene := get_tree().current_scene
	if scene == null:
		return names
	for child in scene.get_children():
		if child is CharacterBody3D and str(child.name).is_valid_int():
			var who := str(child.get("username"))
			names.append(who.to_upper() if not who.is_empty() else "ANT %s" % child.name)
	return names


# Hold SPACE to skip the intro (only on this computer: the loading clock is the server's).
const SKIP_HOLD := 0.6
var _skip_layer: CanvasLayer
var _skip_label: Label
var _skip_held := 0.0


func _intro_skip_hint(on: bool) -> void:
	_skip_held = 0.0
	if on and _skip_layer == null:
		_skip_layer = CanvasLayer.new()
		_skip_layer.layer = 101
		add_child(_skip_layer)
		_skip_label = Label.new()
		_skip_label.text = "Hold SPACE to skip"
		_skip_label.add_theme_font_size_override("font_size", 16)
		_skip_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.65))
		_skip_layer.add_child(_skip_label)
		_skip_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		_skip_label.offset_left = -220.0
		_skip_label.offset_top = 22.0
		_skip_label.offset_right = -28.0
		_skip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if _skip_layer != null:
		_skip_layer.visible = on
	set_process(on)


func _process(delta: float) -> void:
	if not director.playing:
		return
	if Input.is_action_pressed("jump"):
		_skip_held += delta
	else:
		_skip_held = 0.0
	_skip_label.text = "Skipping..." if _skip_held > 0.0 else "Hold SPACE to skip"
	if _skip_held >= SKIP_HOLD:
		director.skip()


func _on_takeoff_phase_changed(phase: int) -> void:
	# Takeoff.PARKED = 0; Takeoff.TAKEOFF = 1; Takeoff.FLYING = 2.
	if phase == 1 and play_takeoff_cinematic:
		_play_live_takeoff()


func _play_live_takeoff() -> void:
	if director.playing:
		await director.cutscene_finished
		await get_tree().process_frame # Let the intro restore input before taking control.
	if not is_inside_tree() or int(takeoff.get("phase")) != 1:
		return
	if _my_player() == null or get_viewport().get_camera_3d() == null:
		return

	# Follow the real takeoff clock. Only the local cinematic camera moves;
	# don't move the plane here because the game already moves the airport around it.
	var total: float = float(takeoff.get("roll_time")) + float(takeoff.get("climb_time"))
	var remaining: float = maxf(total - float(takeoff.get("time_in")), 0.3)
	_lock_local_player()
	director.play_motion(remaining, Callable(self, "_live_takeoff_frame"))
	await director.cutscene_finished
	_unlock_local_player()


func _live_takeoff_frame(_progress: float) -> void:
	if not is_instance_valid(plane) or not is_instance_valid(takeoff):
		return
	var roll_time: float = float(takeoff.get("roll_time"))
	var climb_time: float = float(takeoff.get("climb_time"))
	var elapsed: float = float(takeoff.get("time_in"))
	var progress: float = clampf(elapsed / maxf(roll_time + climb_time, 0.1), 0.0, 1.0)

	var side: float = lerpf(30.0, -21.0, smoothstep(0.35, 0.88, progress))
	var height: float = lerpf(12.0, 21.0, progress)
	var behind: float = lerpf(-43.0, -66.0, progress)
	var offset := Vector3(side, height, behind)
	var camera := director.cinematic_camera
	camera.global_position = plane.global_position + plane.global_basis.orthonormalized() * offset
	camera.look_at(plane.global_position + Vector3.UP * 3.5, Vector3.UP)

	if elapsed < roll_time - 0.4:
		_set_caption("TAKEOFF  |  RUNWAY ROLL")
	elif elapsed < roll_time + 2.5:
		_set_caption("LIFTOFF!")
	else:
		_set_caption("CLIMBING INTO THE SKY")


func _set_caption(message: String) -> void:
	director.caption.text = message
	director.caption.visible = true


func _my_player() -> CharacterBody3D:
	var scene := get_tree().current_scene
	if scene == null:
		return null
	return scene.get_node_or_null(str(multiplayer.get_unique_id())) as CharacterBody3D


func _lock_local_player() -> void:
	if is_instance_valid(_locked_player):
		return
	var player := _my_player()
	if player == null:
		return
	_locked_player = player
	_player_physics_was_on = player.is_physics_processing()
	player.set_physics_process(false)

	var camera := player.get_node_or_null("CameraPivot")
	if camera != null:
		_camera_input_was_on = camera.is_processing_unhandled_input()
		camera.set_process_unhandled_input(false)

	var interactor := player.get_node_or_null("Interactor")
	if interactor != null:
		_interaction_process_was_on = interactor.is_processing()
		_interaction_input_was_on = interactor.is_processing_unhandled_input()
		interactor.set_process(false)
		interactor.set_process_unhandled_input(false)


func _unlock_local_player() -> void:
	if not is_instance_valid(_locked_player):
		_locked_player = null
		return
	_locked_player.set_physics_process(_player_physics_was_on)
	var camera := _locked_player.get_node_or_null("CameraPivot")
	if camera != null:
		camera.set_process_unhandled_input(_camera_input_was_on)
	var interactor := _locked_player.get_node_or_null("Interactor")
	if interactor != null:
		interactor.set_process(_interaction_process_was_on)
		interactor.set_process_unhandled_input(_interaction_input_was_on)
	_locked_player = null


# Only the local client hides UI, and original visibility/input state is restored.
var _hidden_ui: Dictionary = {}
var _paused_ui_inputs: Dictionary = {}


func _style_cinematic_caption() -> void:
	var title := director.caption
	title.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	title.offset_left = -470.0
	title.offset_right = 470.0
	title.offset_top = -112.0
	title.offset_bottom = -53.0
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 29)
	# The camera is only a display camera; this does not change the player camera.
	director.cinematic_camera.fov = 58.0


func _hide_gameplay_ui() -> void:
	var scene := get_tree().current_scene
	if scene != null:
		_hide_ui_node(scene.get_node_or_null("LobbyHud"))
	_hide_ui_node(airport.get_node_or_null("TopBar"))
	_hide_ui_node(airport.get_node_or_null("AlertHud"))
	var me := _my_player()
	if me != null:
		_hide_ui_node(me.get_node_or_null("Interactor/InteractionPrompt"))
		_hide_ui_node(me.get_node_or_null("SeatHint"))


func _hide_ui_node(node: Node) -> void:
	if node == null:
		return
	# These HUD nodes are CanvasLayer / Control nodes with 'visible'.
	if not _hidden_ui.has(node):
		_hidden_ui[node] = bool(node.get("visible"))
	node.set("visible", false)
	if node.has_method("set_process_unhandled_input"):
		if not _paused_ui_inputs.has(node):
			_paused_ui_inputs[node] = node.is_processing_unhandled_input()
		node.set_process_unhandled_input(false)


func _restore_gameplay_ui() -> void:
	for node in _hidden_ui.keys():
		if is_instance_valid(node) and node.is_inside_tree():
			node.set("visible", _hidden_ui[node])
	for node in _paused_ui_inputs.keys():
		if is_instance_valid(node) and node.is_inside_tree():
			node.set_process_unhandled_input(_paused_ui_inputs[node])
	_hidden_ui.clear()
	_paused_ui_inputs.clear()


# The landing presentation is local-only. The server still owns the flight phase,
# cargo and player positions; this stage never moves the live airplane.
const LANDING_SECONDS := 11.0
const LANDING_MODEL_PATH := "res://assets/plane/antsy-airplane.glb"

var _landing_active := false
var _landing_stage: Node3D
var _landing_visual: Node3D
var _landing_world: WorldEnvironment
var _landing_old_environment: Environment
var _landing_loop: Node3D
var _landing_loop_was_visible := true
var _landing_loop_was_running := true
var _landing_real_plane_was_visible := true


func _on_game_loop_phase(next_phase: int, _round_number: int) -> void:
	if next_phase == GameLoopManager.Phase.LANDING:
		_play_live_landing()
	elif next_phase == GameLoopManager.Phase.GAME_OVER and play_game_over_cinematic:
		_play_live_crash()


func landing_cinematic_active() -> bool:
	return _landing_active


func _play_live_landing() -> void:
	if _landing_active or director.playing or not is_inside_tree():
		return
	if _my_player() == null or not _make_landing_stage():
		return

	_landing_active = true
	_lock_local_player()
	# Fades back to the game at the end; the game loop then shows the results screen over it.
	_replay_badge(_has_replay())
	director.play_motion(LANDING_SECONDS, Callable(self, "_landing_frame"))
	await director.cutscene_finished
	_replay_badge(false)
	if not is_inside_tree():
		return
	_clear_landing_stage()
	_landing_active = false
	# The player stays locked behind the results screen; _exit_tree releases them when the airport goes away.


# ---------------- the landing replay ----------------
# The recorder follows the real approach on this computer; the landing cinematic flies the display plane along
# the same line (offset from the centreline, gear, how it ended), and the results screen can play it again.
const LandingRecorderScript := preload("res://scripts/cinematics/landing_recorder.gd")
const REPLAY_FROM := 0.55 # the replay shows the approach from here (share of it flown) to touchdown
const TOUCHDOWN_AT := 0.69 # share of the cinematic where the wheels meet the runway

var landing_recorder: Node
var _replay_layer: CanvasLayer


func _start_landing_recorder() -> void:
	var landing := airport.get_node_or_null("Plane/Landing")
	if landing == null or not landing.has_signal("approach_started"):
		return
	landing_recorder = LandingRecorderScript.new()
	landing_recorder.name = "LandingRecorder"
	add_child(landing_recorder)
	landing_recorder.attach(landing)


func _has_replay() -> bool:
	return landing_recorder != null and bool(landing_recorder.call("has_replay"))


func can_replay_landing() -> bool:
	## This function says if the results screen may offer the landing replay
	return _has_replay() and str(landing_recorder.get("result")) != "go_around"


func play_landing_replay() -> void:
	## This function plays the landing again (the results screen's Watch Replay button); returns when it is over
	if _landing_active or director.playing or not is_inside_tree() or not _make_landing_stage():
		return
	_landing_active = true
	_replay_badge(true)
	director.play_motion(LANDING_SECONDS, Callable(self, "_landing_frame"))
	await director.cutscene_finished
	_replay_badge(false)
	if is_inside_tree():
		_clear_landing_stage()
	_landing_active = false


func _replay_badge(on: bool) -> void:
	if on and _replay_layer == null:
		_replay_layer = CanvasLayer.new()
		_replay_layer.layer = 101
		add_child(_replay_layer)
		var badge := Label.new()
		badge.text = "\u25CF REPLAY"
		badge.add_theme_font_size_override("font_size", 26)
		badge.add_theme_color_override("font_color", Color(1.0, 0.3, 0.27))
		badge.add_theme_color_override("font_shadow_color", Color.BLACK)
		badge.add_theme_constant_override("shadow_offset_x", 2)
		badge.add_theme_constant_override("shadow_offset_y", 2)
		badge.position = Vector2(36, 26)
		_replay_layer.add_child(badge)
		var blink := badge.create_tween().set_loops()
		blink.tween_property(badge, "modulate:a", 0.25, 0.55)
		blink.tween_property(badge, "modulate:a", 1.0, 0.55)
	if _replay_layer != null:
		_replay_layer.visible = on


func replay_offset(progress: float) -> float:
	## Metres off the centreline in the cinematic at progress (0..1), from the recording (0 without one)
	if not _has_replay():
		return 0.0
	if progress >= TOUCHDOWN_AT:
		return float(landing_recorder.call("touchdown_offset"))
	var flown := lerpf(REPLAY_FROM, 1.0, progress / TOUCHDOWN_AT)
	return float(landing_recorder.call("offset_at", flown))


func _replay_gear_down(progress: float) -> bool:
	if not _has_replay():
		return true
	return bool(landing_recorder.call("gear_at", lerpf(REPLAY_FROM, 1.0, minf(progress / TOUCHDOWN_AT, 1.0))))


func _replay_result() -> String:
	return str(landing_recorder.get("result")) if _has_replay() else "landed"


func _make_landing_stage() -> bool:
	var model_scene := load(LANDING_MODEL_PATH) as PackedScene
	if model_scene == null:
		push_warning("Landing cinematic: airplane display model could not load")
		return false

	_landing_stage = Node3D.new()
	_landing_stage.name = "LocalLandingStage"
	airport.add_child(_landing_stage)
	_landing_stage.global_transform = plane.global_transform

	_landing_visual = model_scene.instantiate() as Node3D
	if _landing_visual == null:
		_landing_stage.queue_free()
		_landing_stage = null
		return false
	_landing_stage.add_child(_landing_visual)
	_landing_visual.process_mode = Node.PROCESS_MODE_DISABLED
	for obj in _landing_visual.find_children("*", "CollisionObject3D", true, false):
		var collider := obj as CollisionObject3D
		collider.collision_layer = 0
		collider.collision_mask = 0

	# A temporary local runway replaces the empty clouds during this shot.
	_landing_box(Vector3(1600, 0.1, 1600), Vector3(0, -3.62, 0), Color(0.30, 0.45, 0.29))
	_landing_box(Vector3(38, 0.16, 1000), Vector3(0, -3.48, 0), Color(0.16, 0.18, 0.21))
	for index in range(-11, 12):
		_landing_box(Vector3(0.8, 0.04, 16), Vector3(0, -3.37, float(index) * 40.0), Color(0.95, 0.95, 0.89))
	for side in [-17.5, 17.5]:
		_landing_box(Vector3(0.42, 0.04, 970), Vector3(side, -3.37, 0), Color(0.96, 0.96, 0.92))

	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-48, 30, 0)
	light.light_energy = 1.0
	_landing_stage.add_child(light)

	_landing_real_plane_was_visible = plane.visible
	plane.visible = false
	_landing_loop = airport.get_node_or_null("FlightLoop") as Node3D
	if _landing_loop != null:
		_landing_loop_was_visible = _landing_loop.visible
		_landing_loop_was_running = bool(_landing_loop.get("running"))
		_landing_loop.visible = false
		_landing_loop.set("running", false)

	_landing_world = airport.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if _landing_world != null and _landing_world.environment != null:
		_landing_old_environment = _landing_world.environment
		var clear_env := _landing_old_environment.duplicate() as Environment
		clear_env.fog_enabled = false
		_landing_world.environment = clear_env
	return true


func _landing_box(size: Vector3, local_position: Vector3, color: Color) -> void:
	var box := BoxMesh.new()
	box.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.95
	box.material = material
	var piece := MeshInstance3D.new()
	piece.mesh = box
	_landing_stage.add_child(piece)
	piece.position = local_position


func _landing_frame(progress: float) -> void:
	if not is_instance_valid(_landing_visual) or not is_instance_valid(_landing_stage):
		return
	var travel := lerpf(-250.0, 235.0, progress)
	var descent := clampf(progress / TOUCHDOWN_AT, 0.0, 1.0)
	var altitude := 72.0 * pow(1.0 - smoothstep(0.0, 1.0, descent), 1.2)
	var belly := _replay_result() == "belly"
	if belly and progress >= TOUCHDOWN_AT:
		altitude -= 1.1 # no wheels: the fuselage scrapes the runway
	var flare := -deg_to_rad(4.5) * sin(PI * clampf((progress - 0.49) / 0.26, 0.0, 1.0))
	# the recorded line: right of the centreline is +x on the stage; bank into the drift
	var side := replay_offset(progress)
	var drift := replay_offset(minf(progress + 0.02, 1.0)) - side
	var bank := clampf(-drift * 0.18, -0.35, 0.35) * (1.0 - smoothstep(0.6, TOUCHDOWN_AT, progress))
	var tilt := Basis(Vector3.FORWARD, bank) * Basis(Vector3.RIGHT, flare)
	_landing_visual.transform = Transform3D(tilt, Vector3(-side, altitude, travel)) # the plane faces +z, so its right is -x

	var cam := director.cinematic_camera
	var target := _landing_visual.global_position + Vector3.UP * 2.0
	if progress >= 0.5 and progress < 0.8:
		# a low camera beside the touchdown zone watches the wheels meet the runway
		cam.global_position = _landing_stage.to_global(Vector3(-30.0, 2.6, 110.0))
	else:
		var camera_height := lerpf(18.0, 9.0, smoothstep(0.3, 0.8, progress))
		var camera_back := lerpf(-90.0, -55.0, progress)
		cam.global_position = _landing_visual.global_position + _landing_stage.global_basis * Vector3(41.0, camera_height, camera_back)
	cam.look_at(target, Vector3.UP)

	_set_caption(landing_caption(progress, side, _replay_gear_down(progress), _replay_result(), _has_replay()))


static func landing_caption(progress: float, side: float, gear: bool, how: String, replay: bool) -> String:
	if progress < 0.61:
		if not replay:
			return "FINAL APPROACH  |  DESCENDING"
		var where := "ON THE CENTRELINE" if absf(side) < 0.5 else "%.0f m %s" % [absf(side), "RIGHT" if side > 0.0 else "LEFT"]
		return "FINAL APPROACH  |  %s  |  GEAR %s" % [where, "DOWN" if gear else "UP"]
	elif progress < 0.75:
		if how == "belly":
			return "BELLY LANDING!"
		if replay:
			return "TOUCHDOWN!  |  %.1f m OFF CENTRE" % absf(side)
		return "TOUCHDOWN!"
	return "LANDING COMPLETE  |  ROLLING OUT"


func _clear_landing_stage() -> void:
	if is_instance_valid(plane):
		plane.visible = _landing_real_plane_was_visible
	if is_instance_valid(_landing_loop):
		_landing_loop.visible = _landing_loop_was_visible
		_landing_loop.set("running", _landing_loop_was_running)
	if is_instance_valid(_landing_world) and is_instance_valid(_landing_old_environment):
		_landing_world.environment = _landing_old_environment
	if is_instance_valid(_landing_stage):
		_landing_stage.queue_free()
	_landing_stage = null
	_landing_visual = null
	_landing_loop = null
	_landing_world = null
	_landing_old_environment = null


# A separate local visual crash sequence for Game Over.
# It never changes the server-owned plane, loaded crates, or player positions.
const CRASH_SECONDS := 10.0

var _crash_active := false
var _crash_stage: Node3D
var _crash_visual: Node3D
var _crash_world: WorldEnvironment
var _crash_old_environment: Environment
var _crash_loop: Node3D
var _crash_loop_was_visible := true
var _crash_loop_was_running := true
var _crash_real_plane_was_visible := true
var _crash_next_smoke := 0.07
var _crash_fire_spawned := false


func crash_cinematic_active() -> bool:
	return _crash_active


func _play_live_crash() -> void:
	if _crash_active or director.playing or not is_inside_tree():
		return
	if _my_player() == null or not _make_crash_stage():
		return
	_crash_active = true
	_crash_next_smoke = 0.07
	_crash_fire_spawned = false
	_lock_local_player()
	director.play_motion(CRASH_SECONDS, Callable(self, "_crash_frame"))
	await director.cutscene_finished
	if not is_inside_tree():
		return
	_clear_crash_stage()
	# The player stays locked behind the results screen; _exit_tree releases them when the airport goes away.


func _make_crash_stage() -> bool:
	var model_scene := load(LANDING_MODEL_PATH) as PackedScene
	if model_scene == null:
		push_warning("Crash cinematic: aircraft model is missing")
		return false

	_crash_stage = Node3D.new()
	_crash_stage.name = "LocalCrashStage"
	airport.add_child(_crash_stage)
	_crash_stage.global_transform = plane.global_transform
	_crash_visual = model_scene.instantiate() as Node3D
	if _crash_visual == null:
		_crash_stage.queue_free()
		_crash_stage = null
		return false
	_crash_stage.add_child(_crash_visual)
	_crash_visual.process_mode = Node.PROCESS_MODE_DISABLED
	for obj in _crash_visual.find_children("*", "CollisionObject3D", true, false):
		var collider := obj as CollisionObject3D
		collider.collision_layer = 0
		collider.collision_mask = 0

	_crash_real_plane_was_visible = plane.visible
	plane.visible = false
	_crash_loop = airport.get_node_or_null("FlightLoop") as Node3D
	if _crash_loop != null:
		_crash_loop_was_visible = _crash_loop.visible
		_crash_loop_was_running = bool(_crash_loop.get("running"))
		_crash_loop.visible = false
		_crash_loop.set("running", false)

	_crash_world = airport.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if _crash_world != null and _crash_world.environment != null:
		_crash_old_environment = _crash_world.environment
		var scene_env := _crash_old_environment.duplicate() as Environment
		scene_env.fog_enabled = false
		_crash_world.environment = scene_env

	for i in range(16):
		var along := float(i) * 21.0 - 180.0
		var left := sin(float(i) * 2.1) * 30.0
		var cloud := _crash_cloud(Color(0.66, 0.71, 0.79, 0.40), 21.0)
		cloud.position = Vector3(left, -8.0 - float(i % 4) * 4.0, along)
	return true


func _crash_cloud(color: Color, radius: float) -> MeshInstance3D:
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
	_crash_stage.add_child(mesh)
	return mesh


func _crash_frame(progress: float) -> void:
	if not is_instance_valid(_crash_visual) or not is_instance_valid(_crash_stage):
		return
	var sink := 18.0 - 87.0 * progress * progress
	var drift := -18.0 * progress
	var distance := -130.0 * progress
	var pitch := deg_to_rad(11.0 + 70.0 * progress * progress)
	var roll := deg_to_rad(34.0 * sin(PI * progress))
	_crash_visual.transform = Transform3D(Basis(Vector3.RIGHT, pitch) * Basis(Vector3.FORWARD, roll), Vector3(drift, sink, distance))

	var cam := director.cinematic_camera
	# Track the descent first, then hold the shot so the plane falls below frame.
	var static_spot := _crash_stage.to_global(Vector3(33.0, 28.0, -56.0))
	var tracking_spot := _crash_visual.global_position + _crash_stage.global_basis * Vector3(35.0, 19.0, -62.0)
	var release := smoothstep(0.43, 0.80, progress)
	cam.global_position = tracking_spot.lerp(static_spot, release)
	var target := _crash_visual.global_position.lerp(_crash_stage.to_global(Vector3(0.0, 0.0, -88.0)), release)
	cam.look_at(target + Vector3.UP * 2.0, Vector3.UP)

	if progress >= _crash_next_smoke and progress < 0.85:
		var puff := _crash_cloud(Color(0.15, 0.17, 0.20, 0.56), 3.5)
		puff.position = _crash_visual.position + Vector3(0.0, 1.5, 5.5)
		var smoke_tween := create_tween()
		smoke_tween.tween_property(puff, "scale", Vector3.ONE * 2.8, 2.6)
		_crash_next_smoke += 0.07
	if progress > 0.83 and not _crash_fire_spawned:
		_crash_fire_spawned = true
		var fire := _crash_cloud(Color(1.0, 0.43, 0.11, 0.9), 5.5)
		fire.position = _crash_visual.position + Vector3(0.0, -4.0, 0.0)
		var blast := create_tween()
		blast.tween_property(fire, "scale", Vector3.ONE * 7.0, 1.5)

	if progress < 0.42:
		_set_caption("MAYDAY  |  EMERGENCY DESCENT")
	elif progress < 0.8:
		_set_caption("LOSING ALTITUDE")
	else:
		_set_caption("GAME OVER")


func _clear_crash_stage() -> void:
	if is_instance_valid(plane):
		plane.visible = _crash_real_plane_was_visible
	if is_instance_valid(_crash_loop):
		_crash_loop.visible = _crash_loop_was_visible
		_crash_loop.set("running", _crash_loop_was_running)
	if is_instance_valid(_crash_world) and is_instance_valid(_crash_old_environment):
		_crash_world.environment = _crash_old_environment
	if is_instance_valid(_crash_stage):
		_crash_stage.queue_free()
	_crash_stage = null
	_crash_visual = null
	_crash_loop = null
	_crash_world = null
	_crash_old_environment = null


func _exit_tree() -> void:
	_restore_gameplay_ui()
	_clear_landing_stage()
	_clear_crash_stage()
	_unlock_local_player()
