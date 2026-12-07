extends Node
class_name GameLoopManager
## The round from start to finish, and the one place that decides when the flight ends.
## LOADING -> TAKEOFF -> FLYING, then the flight ends one of two ways:
##   landed: the plane has flown flight_seconds, then the crew flies the final approach and lands it (Landing calls
##           finish_flight(true)); with no Landing in the airport it lands by itself. F8 lands it in a debug run.
##   crashed: Integrity hit 0 (Integrity calls finish_flight(false)), or F9 in a debug run
## The moment it ends the server freezes the payout (FlightResults.end_flight), stops new challenges and stops
## Integrity draining. Everyone sees the landing or crash cinematic (LANDING / GAME_OVER), then the results
## screen (RESULTS). Back to Lobby on that screen sends the crew to the waiting room, and this goes back to LOBBY
## until the host starts the next round.

signal phase_changed(phase: int, round_number: int)
signal loading_complete(loaded: int, total: int)

enum Phase { LOBBY, LOADING, TAKEOFF, FLYING, LANDING, GAME_OVER, RESULTS }

# How long the aircraft flies before it lands (the challenge director ramps up over the first 8 minutes).
@export_range(10.0, 900.0, 5.0) var flight_seconds: float = 600.0
# How long the landing / crash cinematic gets before the results show (the cinematics take about 12 s).
@export_range(2.0, 60.0, 0.5) var landing_seconds: float = 13.5
@export_range(2.0, 60.0, 0.5) var game_over_seconds: float = 13.5

var phase: int = Phase.LOBBY
var round_number: int = 0
var all_cargo_loaded: bool = false

var _airport: Node3D
var _takeoff: Node
var _cargo: Node
var _flight_loop: Node3D
var _results: Node
var _landing: Node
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
	HighLevelNetworkHandler.game_ended.connect(_on_game_ended)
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
		_results = _airport.get_node_or_null("FlightResults")
		_landing = _airport.get_node_or_null("Plane/Landing")
		if _takeoff == null or _cargo == null or _flight_loop == null or _results == null:
			push_error("Game loop: airport is missing Takeoff, Cargo, FlightLoop or FlightResults")
			_binding = false
			return

		# Cosmetic guides appear on every playable client, never on the room server.
		if DisplayServer.get_name() != "headless" and _airport.get_node_or_null("LoadingGuides") == null:
			var guide_scene := load("res://scenes/polish/airport_loading_decor.tscn") as PackedScene
			if guide_scene != null:
				var guides := guide_scene.instantiate()
				guides.name = "LoadingGuides"
				_airport.add_child(guides)

		if not _takeoff.is_connected("phase_changed", _on_takeoff_phase_changed):
			_takeoff.connect("phase_changed", _on_takeoff_phase_changed)
		if not _cargo.is_connected("cargo_changed", _on_cargo_changed):
			_cargo.connect("cargo_changed", _on_cargo_changed)
		_on_cargo_changed(int(_cargo.call("_loaded_count")), _cargo.get_node("Crates").get_child_count())
		_binding = false

		if multiplayer.is_server():
			# the route the host picked makes this round's flight harder (and pay more)
			var airline := get_parent().get_node_or_null("Airline")
			if airline != null and phase == Phase.LOBBY:
				airline.call("apply_route", _airport)
			if phase == Phase.LOBBY:
				round_number += 1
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
	if phase == Phase.LANDING or phase == Phase.GAME_OVER or phase == Phase.RESULTS:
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
			# the crew flies the approach and the Landing ends the flight; without one the plane lands by itself
			if is_instance_valid(_landing) and _landing.has_method("begin_approach"):
				_landing.call("begin_approach")
			else:
				finish_flight(true)
	elif phase == Phase.LANDING or phase == Phase.GAME_OVER:
		_end_remaining -= delta
		if _end_remaining <= 0.0:
			_end_remaining = INF
			_show_results()


func finish_flight(success: bool) -> void:
	## This function ends the flight, once: landed (success) or crashed (server only)
	# Integrity calls this with false when it hits 0; the Landing calls it with true at touchdown.
	if not multiplayer.is_server() or phase != Phase.FLYING:
		return
	# freezing the payout now, so nothing during the cinematic changes it, and calming the plane down
	if is_instance_valid(_results):
		_results.call("end_flight", success)
	if is_instance_valid(_airport):
		var director := _airport.get_node_or_null("ChallengeDirector")
		if director != null and director.has_method("stop"):
			director.call("stop")
		var integrity := _airport.get_node_or_null("Integrity")
		if integrity != null and integrity.has_method("hold"):
			integrity.call("hold")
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
		_show_transition("LANDING", "Touching down")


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
		_show_transition("GAME OVER", "The plane went down")


func _crash_cinematic_active() -> bool:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(_airport):
		return false
	var runtime := _airport.get_node_or_null("CutsceneRuntime")
	return runtime != null and runtime.has_method("crash_cinematic_active") and bool(runtime.call("crash_cinematic_active"))


func _show_results() -> void:
	## This function shows the frozen results once the cinematic is over (server only)
	if is_instance_valid(_results):
		_results.call("show_results")
		_enter_results.rpc()
	else:
		# no results to show: straight back to the waiting room
		HighLevelNetworkHandler.end_game()


@rpc("authority", "call_local", "reliable")
func _enter_results() -> void:
	## This function runs on everyone when the results screen comes up
	if phase != Phase.LANDING and phase != Phase.GAME_OVER:
		return
	_set_phase(Phase.RESULTS)
	_hide_transition()


func _on_game_ended() -> void:
	## This function runs on everyone when the crew goes back to the waiting room (the airport goes away)
	_airport = null
	_takeoff = null
	_cargo = null
	_flight_loop = null
	_results = null
	_landing = null
	_binding = false
	_end_remaining = -1.0
	all_cargo_loaded = false
	_unlock_after_transition()
	if _shade_tween != null:
		_shade_tween.kill()
	if _transition_layer != null:
		_transition_layer.visible = false
	_set_phase(Phase.LOBBY)


@rpc("any_peer", "call_remote", "reliable")
func _request_state() -> void:
	if not multiplayer.is_server():
		return
	var state_to_send: int = phase
	var round_to_send: int = round_number
	# the game started but the server hasn't bound the new airport yet: it is about to be the next round
	if state_to_send == Phase.LOBBY and HighLevelNetworkHandler.is_started:
		state_to_send = Phase.LOADING
		round_to_send += 1
	_send_state.rpc_id(multiplayer.get_remote_sender_id(), state_to_send, maxi(round_to_send, 1))


@rpc("authority", "call_remote", "reliable")
func _send_state(server_phase: int, server_round: int) -> void:
	round_number = server_round
	_set_phase(server_phase)
	if server_phase == Phase.LANDING:
		if not _landing_cinematic_active():
			_show_transition("LANDING", "Preparing the next airport")
	elif server_phase == Phase.GAME_OVER:
		if not _crash_cinematic_active():
			_show_transition("GAME OVER", "The plane went down")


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
		Phase.RESULTS: return "RESULTS"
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
