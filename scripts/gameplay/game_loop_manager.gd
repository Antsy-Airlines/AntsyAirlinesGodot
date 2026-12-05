extends Node
class_name GameLoopManager

signal phase_changed(phase: int, round_number: int)
signal loading_complete(loaded: int, total: int)

enum Phase { LOBBY, LOADING, TAKEOFF, FLYING, LANDING, GAME_OVER }

# How long the aircraft stays in the flight phase before the next arrival.
@export_range(10.0, 600.0, 5.0) var flight_seconds: float = 150.0
@export_range(2.0, 60.0, 0.5) var landing_seconds: float = 13.5
@export_range(2.0, 60.0, 0.5) var game_over_seconds: float = 13.5

var phase: int = Phase.LOBBY
var round_number: int = 0
var all_cargo_loaded: bool = false

var _airport: Node3D
var _takeoff: Node
var _cargo: Node
var _flight_loop: Node3D
var _binding := false
var _end_remaining := -1.0
var _transition_layer: CanvasLayer
var _shade: ColorRect
var _message: Label
var _shade_tween: Tween
var _locked_player: CharacterBody3D
var _physics_was_on := true
var _camera_input_was_on := true
var _interactor_process_was_on := true
var _interactor_input_was_on := true


func _ready() -> void:
	HighLevelNetworkHandler.game_started.connect(_on_game_started)
	if DisplayServer.get_name() != "headless":
		_make_transition_screen()
	if HighLevelNetworkHandler.is_started:
		_on_game_started()


func _on_game_started() -> void:
	if _binding:
		return
	_binding = true
	_bind_airport.call_deferred()


func _bind_airport() -> void:
	# The lobby creates the airport after its own game_started callback.
	for attempt in range(120):
		await get_tree().process_frame
		if not is_inside_tree():
			return
		var found := get_parent().get_node_or_null("Airport") as Node3D
		if found == null:
			continue
		_airport = found
		_takeoff = _airport.get_node_or_null("Takeoff")
		_cargo = _airport.get_node_or_null("Cargo")
		_flight_loop = _airport.get_node_or_null("FlightLoop") as Node3D
		if _takeoff == null or _cargo == null or _flight_loop == null:
			push_error("Game loop: airport is missing Takeoff, Cargo, or FlightLoop")
			_binding = false
			return

		# Cosmetic guides appear on every playable client, never on the room server.
		if DisplayServer.get_name() != "headless" and _airport.get_node_or_null("LoadingGuides") == null:
			var guide_scene := load("res://scenes/polish/airport_loading_decor.tscn") as PackedScene
			if guide_scene != null:
				var guides := guide_scene.instantiate()
				guides.name = "LoadingGuides"
				_airport.add_child(guides)

		_takeoff.connect("phase_changed", Callable(self, "_on_takeoff_phase_changed"))
		_cargo.connect("cargo_changed", Callable(self, "_on_cargo_changed"))
		_on_cargo_changed(int(_cargo.call("_loaded_count")), _cargo.get_node("Crates").get_child_count())
		_binding = false

		if multiplayer.is_server():
			if phase == Phase.LOBBY:
				round_number = 1
				_set_phase(Phase.LOADING)
		else:
			if phase == Phase.LOBBY:
				_set_phase(Phase.LOADING)
			_request_state.rpc_id(1)

		# Takeoff can already be in progress if this is a late-joining client.
		_on_takeoff_phase_changed(int(_takeoff.get("phase")))
		return

	_binding = false
	push_warning("Game loop: airport did not appear after the game started")


func _on_cargo_changed(loaded: int, total: int) -> void:
	var newly_complete: bool = not all_cargo_loaded and total > 0 and loaded == total
	all_cargo_loaded = total > 0 and loaded == total
	if newly_complete and phase == Phase.LOADING:
		loading_complete.emit(loaded, total)
	# The existing cockpit lever still controls departure. Do not activate it here.


func _on_takeoff_phase_changed(takeoff_phase: int) -> void:
	if phase == Phase.LANDING or phase == Phase.GAME_OVER:
		return
	if takeoff_phase == 1 and phase == Phase.LOADING:
		_set_phase(Phase.TAKEOFF)
	elif takeoff_phase == 2 and (phase == Phase.LOADING or phase == Phase.TAKEOFF):
		_set_phase(Phase.FLYING)


func _process(delta: float) -> void:
	if not multiplayer.is_server():
		return

	if phase == Phase.FLYING and is_instance_valid(_flight_loop):
		# Use the team's flight clock, including its late-join synchronization.
		if float(_flight_loop.get("time_flying")) >= flight_seconds:
			finish_flight(true)
	elif phase == Phase.LANDING or phase == Phase.GAME_OVER:
		_end_remaining -= delta
		if _end_remaining <= 0.0:
			_end_remaining = INF
			_start_next_round.rpc()


func finish_flight(success: bool) -> void:
	# A future server-side landing/crash system can call this directly.
	if not multiplayer.is_server() or phase != Phase.FLYING:
		return
	if success:
		_begin_landing.rpc()
	else:
		_begin_game_over.rpc()


@rpc("authority", "call_local", "reliable")
func _begin_landing() -> void:
	if phase == Phase.LANDING or phase == Phase.GAME_OVER:
		return
	_set_phase(Phase.LANDING)
	if multiplayer.is_server():
		_end_remaining = landing_seconds
	if not _landing_cinematic_active():
		_show_transition("LANDING", "Preparing the next airport")


func _landing_cinematic_active() -> bool:
	# Called after phase_changed, so the local cutscene has a chance to start.
	# If a client cannot show it, retain the existing dark transition fallback.
	if DisplayServer.get_name() == "headless" or not is_instance_valid(_airport):
		return false
	var runtime := _airport.get_node_or_null("CutsceneRuntime")
	return runtime != null and runtime.has_method("landing_cinematic_active") and bool(runtime.call("landing_cinematic_active"))


@rpc("authority", "call_local", "reliable")
func _begin_game_over() -> void:
	if phase == Phase.GAME_OVER or phase == Phase.LANDING:
		return
	_set_phase(Phase.GAME_OVER)
	if multiplayer.is_server():
		_end_remaining = game_over_seconds
	if not _crash_cinematic_active():
		_show_transition("GAME OVER", "The next round will begin shortly")


func _crash_cinematic_active() -> bool:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(_airport):
		return false
	var runtime := _airport.get_node_or_null("CutsceneRuntime")
	return runtime != null and runtime.has_method("crash_cinematic_active") and bool(runtime.call("crash_cinematic_active"))


@rpc("authority", "call_local", "reliable")
func _start_next_round() -> void:
	if phase != Phase.LANDING and phase != Phase.GAME_OVER:
		return
	# The lobby preserves network player nodes and replaces only the airport.
	if not get_parent().has_method("restart_airport_round"):
		push_error("Game loop: lobby is missing restart_airport_round()")
		return
	if _shade != null:
		_shade.color.a = 1.0
		_message.text = "NEXT ROUND"
		_transition_layer.visible = true

	_airport = null
	_takeoff = null
	_cargo = null
	_flight_loop = null
	_binding = false
	_end_remaining = -1.0
	all_cargo_loaded = false
	get_parent().call("restart_airport_round")
	_unlock_after_transition()
	round_number += 1
	_set_phase(Phase.LOADING)
	_on_game_started()
	_hide_transition()


@rpc("any_peer", "call_remote", "reliable")
func _request_state() -> void:
	if not multiplayer.is_server():
		return
	var state_to_send: int = phase
	if state_to_send == Phase.LOBBY and HighLevelNetworkHandler.is_started:
		state_to_send = Phase.LOADING
	_send_state.rpc_id(multiplayer.get_remote_sender_id(), state_to_send, maxi(round_number, 1))


@rpc("authority", "call_remote", "reliable")
func _send_state(server_phase: int, server_round: int) -> void:
	round_number = server_round
	_set_phase(server_phase)
	if server_phase == Phase.LANDING:
		if not _landing_cinematic_active():
			_show_transition("LANDING", "Preparing the next airport")
	elif server_phase == Phase.GAME_OVER:
		if not _crash_cinematic_active():
			_show_transition("GAME OVER", "The next round will begin shortly")


@rpc("any_peer", "call_remote", "reliable")
func _request_debug_finish(success: bool) -> void:
	if not multiplayer.is_server():
		return
	if multiplayer.get_remote_sender_id() != HighLevelNetworkHandler.host_id:
		return
	finish_flight(success)


func _unhandled_input(event: InputEvent) -> void:
	# F8 / F9 only work for the host in Godot's debug run, after takeoff ends.
	if not OS.is_debug_build() or phase != Phase.FLYING:
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if not HighLevelNetworkHandler.is_host():
		return
	if event.keycode == KEY_F8:
		_request_debug_finish.rpc_id(1, true)
	elif event.keycode == KEY_F9:
		_request_debug_finish.rpc_id(1, false)


func _set_phase(next_phase: int) -> void:
	if phase == next_phase:
		return
	phase = next_phase
	print("[game loop] round %d: %s" % [round_number, phase_name(phase)])
	phase_changed.emit(phase, round_number)


static func phase_name(which: int) -> String:
	match which:
		Phase.LOBBY: return "LOBBY"
		Phase.LOADING: return "LOADING"
		Phase.TAKEOFF: return "TAKEOFF"
		Phase.FLYING: return "FLYING"
		Phase.LANDING: return "LANDING"
		Phase.GAME_OVER: return "GAME_OVER"
	return "UNKNOWN"


func _make_transition_screen() -> void:
	_transition_layer = CanvasLayer.new()
	_transition_layer.layer = 200
	_transition_layer.visible = false
	add_child(_transition_layer)

	_shade = ColorRect.new()
	_transition_layer.add_child(_shade)
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shade.color = Color(0.02, 0.03, 0.06, 0.0)

	_message = Label.new()
	_transition_layer.add_child(_message)
	_message.set_anchors_preset(Control.PRESET_FULL_RECT)
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_message.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_message.add_theme_font_size_override("font_size", 40)
	_message.add_theme_color_override("font_color", Color(1.0, 0.91, 0.73))
	_message.text = ""


func _show_transition(title: String, detail: String) -> void:
	if _transition_layer == null:
		return
	_lock_for_transition()
	if _shade_tween != null:
		_shade_tween.kill()
	_transition_layer.visible = true
	_message.text = title + "\n" + detail
	_shade.color.a = 0.0
	_shade_tween = create_tween()
	_shade_tween.tween_property(_shade, "color:a", 0.93, 0.7)


func _hide_transition() -> void:
	if _transition_layer == null:
		return
	if _shade_tween != null:
		_shade_tween.kill()
	_message.text = ""
	_shade_tween = create_tween()
	_shade_tween.tween_property(_shade, "color:a", 0.0, 0.65)
	await _shade_tween.finished
	if is_instance_valid(_transition_layer):
		_transition_layer.visible = false


func _lock_for_transition() -> void:
	if is_instance_valid(_locked_player):
		return
	var player := get_parent().get_node_or_null(str(multiplayer.get_unique_id())) as CharacterBody3D
	if player == null:
		return
	_locked_player = player
	_physics_was_on = player.is_physics_processing()
	player.set_physics_process(false)
	var pivot := player.get_node_or_null("CameraPivot")
	if pivot != null:
		_camera_input_was_on = pivot.is_processing_unhandled_input()
		pivot.set_process_unhandled_input(false)
	var interactor := player.get_node_or_null("Interactor")
	if interactor != null:
		_interactor_process_was_on = interactor.is_processing()
		_interactor_input_was_on = interactor.is_processing_unhandled_input()
		interactor.set_process(false)
		interactor.set_process_unhandled_input(false)


func _unlock_after_transition() -> void:
	if not is_instance_valid(_locked_player):
		_locked_player = null
		return
	_locked_player.set_physics_process(_physics_was_on)
	var pivot := _locked_player.get_node_or_null("CameraPivot")
	if pivot != null:
		pivot.set_process_unhandled_input(_camera_input_was_on)
	var interactor := _locked_player.get_node_or_null("Interactor")
	if interactor != null:
		interactor.set_process(_interactor_process_was_on)
		interactor.set_process_unhandled_input(_interactor_input_was_on)
	_locked_player = null


func _exit_tree() -> void:
	_unlock_after_transition()
