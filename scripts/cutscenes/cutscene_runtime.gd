extends Node3D

# Local in-game cinematics. Takeoff itself remains controlled by the existing networked system.

@export var play_loading_intro := true
@export var play_takeoff_cinematic := true

@onready var airport: Node3D = get_parent()
@onready var director: CutsceneDirector = $CutsceneDirector
@onready var takeoff: Node = airport.get_node("Takeoff")
@onready var plane: Node3D = airport.get_node("Plane")

var _locked_player: CharacterBody3D
var _player_physics_was_on := true
var _camera_input_was_on := true
var _interaction_process_was_on := true
var _interaction_input_was_on := true


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		queue_free()
		return
	takeoff.phase_changed.connect(_on_takeoff_phase_changed)
	_wait_for_player_and_intro.call_deferred()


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
	var shots: Array[Dictionary] = [
		director.make_shot(crate, Vector3(-6, 3, -7), Vector3(2, 2.8, -5), 3.2, "LOAD THE CARGO"),
		director.make_shot(cargo_door, Vector3(13, 6, -11), Vector3(6, 3.5, 4), 3.2, "DELIVER TO THE REAR RAMP")
	]
	_lock_local_player()
	director.play_shots(shots)
	await director.cutscene_finished
	_unlock_local_player()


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

	var side: float = lerpf(43.0, -26.0, smoothstep(0.37, 0.88, progress))
	var height: float = lerpf(12.0, 25.0, progress)
	var behind: float = lerpf(-67.0, -95.0, progress)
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


func _exit_tree() -> void:
	_unlock_local_player()
