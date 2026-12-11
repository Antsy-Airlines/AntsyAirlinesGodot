class_name GameLoopManager
extends Node
## Game loop: the round from start to finish, and the one place that decides when the flight ends.
## LOADING -> TAKEOFF -> FLYING, then the flight ends for one of these reasons (EndReason):
##   LANDED: the plane has flown flight_seconds (or the host pressed Land now on the debug panel)
##   INTEGRITY_FAILED: Integrity hit 0 (this listens for its `crashed` signal), or Crash now on the debug panel
##   CREW_DEAD: the last living player died (Life), or left and didn't rejoin within crew_grace_seconds
## Every computer gets the reason (end_reason), so the crash cinematic and the dark transition say why.
## The moment it ends the server freezes the payout (FlightResults.end_flight), stops new challenges and stops
## Integrity draining. Everyone sees the landing or crash cinematic (LANDING / GAME_OVER), then the results
## screen (RESULTS). Back to Lobby on that screen sends the crew to the waiting room, and this goes back to LOBBY
## until the host starts the next round.
## The crew can vote to skip the takeoff, landing or crash cinematic (CinematicSkipVote, the child "SkipVote"): once
## everyone voted on the landing or crash, the results come up skip_results_seconds later, through the same countdown
## as when it plays out; once everyone voted on the takeoff, the takeoff skips itself to FLYING (Takeoff.skip_to_flying).
## Sits in the lobby scene, next to the airport it binds to each round. The server decides the phase; late joiners
## ask for it with _request_state.

signal phase_changed(phase: int, round_number: int) # everyone: the round moved to a new Phase
signal loading_complete(loaded: int, total: int) # everyone: every crate got loaded during LOADING

enum Phase { LOBBY, LOADING, TAKEOFF, FLYING, LANDING, GAME_OVER, RESULTS }
enum EndReason { LANDED, INTEGRITY_FAILED, CREW_DEAD }

# Declaring Default/Const variables
const GROUP := &"game_loop" # the game loop joins this group so the airport's HUDs can find it (it lives in another scene)
const BIND_FRAMES := 120 # frames to wait for the lobby to add the airport after the game starts
const GUIDES_SCENE := "res://scenes/polish/airport_loading_decor.tscn" # loading guides added to the airport on screens
const TRANSITION_LAYER := 200 # canvas layer of the full-screen transition (over every HUD)
const SHADE_COLOR := Color(UiPalette.INK, 0.0) # transition shade colour (alpha is animated)
const SHADE_ALPHA := 0.93 # how dark the shade gets
const SHADE_IN := 0.7 # seconds to fade the shade in
const SHADE_OUT := 0.65 # seconds to fade it out
const MESSAGE_LOOK := &"HeadingLabel" # the transition text's theme look (size and colour)

@export_range(10.0, 900.0, 5.0) var flight_seconds: float = 600.0 # seconds the plane flies before it lands (the director ramps up over the first 8 minutes)
@export_range(2.0, 60.0, 0.5) var landing_seconds: float = 10.0 # seconds the landing cinematic gets before the results show (it takes about 8 s)
@export_range(2.0, 60.0, 0.5) var game_over_seconds: float = 10.0 # seconds the crash cinematic gets before the results show (it takes about 7.5 s)
@export_range(0.0, 5.0, 0.1) var skip_results_seconds: float = 1.0 # seconds from a skip to the results (the cinematic's fade out)
@export_range(0.0, 60.0, 1.0) var crew_grace_seconds: float = 20.0 # seconds the plane keeps flying with nobody alive aboard after a living player left, so they can rejoin (a hidden browser tab)

# Declaring tracking variables
var phase: int = Phase.LOBBY # where the round is, on every computer
var skip_vote: CinematicSkipVote # the crew's vote to skip the takeoff, landing or crash cinematic (on every computer)
var round_number: int = 0 # how many rounds the server started
var end_reason: int = EndReason.LANDED # every computer: why the last flight ended (meaningful from LANDING / GAME_OVER on)
var all_cargo_loaded: bool = false # true while every crate sits in the plane
var _airport: Node3D # this round's airport (null in the lobby)
var _takeoff: Takeoff # the airport's takeoff: its phase drives TAKEOFF and FLYING
var _cargo: CargoManager # the airport's cargo: tells when everything is loaded
var _flight_loop: FlightLoop # the airport's flight clock: the flight lands once it reaches flight_seconds
var _results: FlightResults # the airport's results: frozen when the flight ends, then shown
var _integrity: Integrity # the airport's integrity: its crash ends the flight
var _director: ChallengeDirector # the airport's challenge director: stopped when the flight ends
var _binding := false # true while waiting for the airport to appear
var _end_remaining := -1.0 # server: seconds left of the landing or crash cinematic before the results
var _crew_check_in := INF # server: seconds until we check if anyone is alive aboard, after a living player left
var _transition_layer: CanvasLayer # full-screen transition (screens only), shown when no cinematic plays
var _shade: ColorRect # the transition's dark shade
var _message: Label # the transition's title and detail
var _shade_tween: Tween # the shade's fade
var _lock := PlayerLock.new() # keeps our player still behind the transition


# Called when the node enters the scene tree.
func _enter_tree() -> void:
	add_to_group(GROUP)


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# the skip vote gets the same path on every computer, for its RPCs
	skip_vote = CinematicSkipVote.new()
	skip_vote.name = "SkipVote"
	skip_vote.game_loop = self
	add_child(skip_vote)
	skip_vote.skipped.connect(_on_cinematic_skipped)

	HighLevelNetworkHandler.game_started.connect(_on_game_started)
	HighLevelNetworkHandler.game_ended.connect(_on_game_ended)
	DebugPanel.add_action(self, "Land now", func() -> void: _request_debug_finish.rpc_id(1, EndReason.LANDED), _can_debug_finish)
	DebugPanel.add_action(self, "Crash now", func() -> void: _request_debug_finish.rpc_id(1, EndReason.INTEGRITY_FAILED), _can_debug_finish)
	if DisplayServer.get_name() != "headless":
		_make_transition_screen()

	# joining a game that already started
	if HighLevelNetworkHandler.is_started:
		_on_game_started()


# Called when the node leaves the scene tree.
func _exit_tree() -> void:
	_lock.unlock()


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	# Guard case for clients: the server decides when the flight and the cinematic end
	if not multiplayer.is_server():
		return

	# landing once the flight clock (synced for late joiners too) is up, and crashing once a player who left
	# didn't come back to a crew with nobody else alive
	if phase == Phase.FLYING:
		if is_instance_valid(_flight_loop) and _flight_loop.time_flying >= flight_seconds:
			finish_flight(EndReason.LANDED)
		_count_crew_grace(delta)

	# showing the results once the cinematic had its time
	elif phase == Phase.LANDING or phase == Phase.GAME_OVER:
		_end_remaining -= delta
		if _end_remaining <= 0.0:
			_end_remaining = INF
			_show_results()


func check_crew_soon() -> void:
	## This function asks for a check, crew_grace_seconds from now, that someone aboard is still alive (server only;
	## Life calls it when a living player leaves). The wait lets a player who left to resync rejoin the flight.
	# Guard case for clients, a plane that isn't flying, or a check already on its way
	if not multiplayer.is_server() or phase != Phase.FLYING or _crew_check_in != INF:
		return
	_crew_check_in = crew_grace_seconds


func _count_crew_grace(delta: float) -> void:
	## This function counts down to the crew check, then crashes the plane if nobody aboard is alive (server only)
	# delta: seconds since the last frame
	# Guard case for no check waiting
	if _crew_check_in == INF:
		return
	_crew_check_in -= delta
	if _crew_check_in > 0.0:
		return
	_crew_check_in = INF
	if not Life.anyone_alive(get_tree().current_scene):
		print("[game loop] nobody alive came back aboard: the plane goes down")
		finish_flight(EndReason.CREW_DEAD)


func _can_debug_finish() -> bool:
	## This function says if the debug panel's Land now / Crash now can be used: only the host, while flying
	return phase == Phase.FLYING and HighLevelNetworkHandler.is_host()


# ---------------- binding to the airport ----------------

func _on_game_started() -> void:
	## This function starts looking for the new airport once the game starts
	# Guard case for already looking
	if _binding:
		return
	_binding = true
	_bind_airport.call_deferred()


func _bind_airport() -> void:
	## This function waits for the lobby to add the airport (it does so after its own game_started), then connects to it
	for attempt in range(BIND_FRAMES):
		await get_tree().process_frame

		# Guard case for this node going away while waiting
		if not is_inside_tree():
			return

		# Guard case for the airport not being there yet
		var found := get_parent().get_node_or_null("Airport") as Node3D
		if found == null:
			continue

		_airport = found
		_takeoff = _airport.get_node_or_null("Takeoff") as Takeoff
		_cargo = _airport.get_node_or_null("Cargo") as CargoManager
		_flight_loop = _airport.get_node_or_null("FlightLoop") as FlightLoop
		_results = _airport.get_node_or_null("FlightResults") as FlightResults
		_integrity = _airport.get_node_or_null("Integrity") as Integrity
		_director = _airport.get_node_or_null("ChallengeDirector") as ChallengeDirector

		# Guard case for an airport missing what the round needs
		if _takeoff == null or _cargo == null or _flight_loop == null or _results == null:
			push_error("Game loop: airport is missing Takeoff, Cargo, FlightLoop or FlightResults")
			_binding = false
			return

		_add_loading_guides()

		if not _takeoff.phase_changed.is_connected(_on_takeoff_phase_changed):
			_takeoff.phase_changed.connect(_on_takeoff_phase_changed)
		if not _cargo.cargo_changed.is_connected(_on_cargo_changed):
			_cargo.cargo_changed.connect(_on_cargo_changed)
		if _integrity != null and not _integrity.crashed.is_connected(_on_integrity_crashed):
			_integrity.crashed.connect(_on_integrity_crashed)
		_on_cargo_changed(_cargo.loaded_count(), _cargo.crate_count())
		_binding = false

		# the server starts the round; a client shows LOADING and asks the server where the round really is
		if multiplayer.is_server():
			if phase == Phase.LOBBY:
				round_number += 1
				_set_phase(Phase.LOADING)
		else:
			if phase == Phase.LOBBY:
				_set_phase(Phase.LOADING)
			_request_state.rpc_id(1)

		# a late joiner may arrive with the takeoff already going
		_on_takeoff_phase_changed(_takeoff.phase)
		return

	_binding = false
	push_warning("Game loop: airport did not appear after the game started")


func _add_loading_guides() -> void:
	## This function adds the cosmetic loading guides to the airport, on computers with a screen (never the room server)
	# Guard case for a headless computer, or guides already there
	if DisplayServer.get_name() == "headless" or _airport.get_node_or_null("LoadingGuides") != null:
		return

	var guide_scene := load(GUIDES_SCENE) as PackedScene
	if guide_scene != null:
		var guides := guide_scene.instantiate()
		guides.name = "LoadingGuides"
		_airport.add_child(guides)


func _on_cargo_changed(loaded: int, total: int) -> void:
	## This function tracks whether every crate is loaded, and says so once during LOADING
	## (the cockpit lever still starts the takeoff: this never does)
	# loaded: crates in the plane
	# total: every crate
	var newly_complete := not all_cargo_loaded and total > 0 and loaded == total
	all_cargo_loaded = total > 0 and loaded == total
	if newly_complete and phase == Phase.LOADING:
		loading_complete.emit(loaded, total)


func _on_takeoff_phase_changed(takeoff_phase: int) -> void:
	## This function follows the takeoff: rolling moves the round to TAKEOFF, levelling off to FLYING
	# takeoff_phase: the takeoff's new Phase
	# Guard case for a flight that already ended
	if phase == Phase.LANDING or phase == Phase.GAME_OVER or phase == Phase.RESULTS:
		return

	if takeoff_phase == Takeoff.Phase.TAKEOFF and phase == Phase.LOADING:
		_set_phase(Phase.TAKEOFF)
	elif takeoff_phase == Takeoff.Phase.FLYING and (phase == Phase.LOADING or phase == Phase.TAKEOFF):
		_set_phase(Phase.FLYING)


# ---------------- ending the flight ----------------

func _on_integrity_crashed() -> void:
	## This function ends the flight as a crash when Integrity hits 0 (it fires on every computer; only the server acts)
	finish_flight(EndReason.INTEGRITY_FAILED)


func is_flying() -> bool:
	## This function says if the plane is flying right now (the only phase where players can die)
	return phase == Phase.FLYING


func finish_flight(reason: int) -> void:
	## This function ends the flight, once: landed or crashed (server only)
	# reason: why it ends (EndReason): LANDED lands, anything else crashes
	# Guard case for clients, or a flight that isn't going
	if not multiplayer.is_server() or phase != Phase.FLYING:
		return

	# freezing the payout now, so nothing during the cinematic changes it, and calming the plane down
	var landed := reason == EndReason.LANDED # true for a landing
	if is_instance_valid(_results):
		_results.end_flight(landed)
	if is_instance_valid(_director):
		_director.stop()
	if is_instance_valid(_integrity):
		_integrity.hold()

	if landed:
		_set_landing.rpc()
	else:
		_set_game_over.rpc(reason)


static func end_reason_text(reason: int) -> String:
	## This function says in a few words why the flight ended (the crash caption and the dark transition)
	# reason: the EndReason
	match reason:
		EndReason.LANDED: return "Touching down"
		EndReason.INTEGRITY_FAILED: return "The plane fell apart"
		EndReason.CREW_DEAD: return "Nobody was left to fly it"
	return "The plane went down"


@rpc("authority", "call_local", "reliable")
func _set_landing() -> void:
	## This function runs on everyone when the plane lands: the landing cinematic plays (or the dark transition)
	# Guard case for a flight that already ended
	if phase == Phase.LANDING or phase == Phase.GAME_OVER:
		return

	end_reason = EndReason.LANDED
	_set_phase(Phase.LANDING)
	if multiplayer.is_server():
		_end_remaining = landing_seconds
	if not _landing_cinematic_active():
		_show_transition("LANDING", "Touching down")


@rpc("authority", "call_local", "reliable")
func _set_game_over(reason: int) -> void:
	## This function runs on everyone when the plane crashes: the crash cinematic plays (or the dark transition)
	# reason: why it crashed (EndReason); set before the phase changes, so the cinematic can say it
	# Guard case for a flight that already ended
	if phase == Phase.GAME_OVER or phase == Phase.LANDING:
		return

	end_reason = reason
	_set_phase(Phase.GAME_OVER)
	if multiplayer.is_server():
		_end_remaining = game_over_seconds
	if not _crash_cinematic_active():
		_show_transition("GAME OVER", end_reason_text(reason))


func _landing_cinematic_active() -> bool:
	## This function says if this computer is playing the landing cinematic (checked right after phase_changed,
	## so the cutscene runtime had its chance to start it); if not, the dark transition shows instead
	var runtime := _cutscene_runtime()
	return runtime != null and runtime.landing_cinematic_active()


func _crash_cinematic_active() -> bool:
	## This function says if this computer is playing the crash cinematic (see _landing_cinematic_active)
	var runtime := _cutscene_runtime()
	return runtime != null and runtime.crash_cinematic_active()


func _on_cinematic_skipped() -> void:
	## This function acts on the crew's vote to skip the cinematic (server; every screen jumps its cinematic to the end
	## meanwhile): a skipped takeoff jumps the plane to FLYING; a skipped landing or crash brings the results forward
	## (_process still shows them, once)
	# Guard case for clients
	if not multiplayer.is_server():
		return

	# the takeoff skips itself on every computer; its FLYING then moves the round on as usual
	if phase == Phase.TAKEOFF:
		if is_instance_valid(_takeoff):
			_takeoff.skip_to_flying()
		return

	# Guard case for no landing or crash playing, or the results already on their way
	if phase != Phase.LANDING and phase != Phase.GAME_OVER:
		return
	_end_remaining = minf(_end_remaining, skip_results_seconds)


func _cutscene_runtime() -> CutsceneRuntime:
	## This function finds the airport's cutscene runtime (null on a headless computer, or with no airport)
	# Guard case for a headless computer or no airport: no cinematics here
	if DisplayServer.get_name() == "headless" or not is_instance_valid(_airport):
		return null
	return _airport.get_node_or_null("CutsceneRuntime") as CutsceneRuntime


func _show_results() -> void:
	## This function shows the frozen results once the cinematic is over (server only)
	# Guard case for no results to show: straight back to the waiting room
	if not is_instance_valid(_results):
		HighLevelNetworkHandler.end_game()
		return

	_results.show_results()
	_set_results.rpc()


@rpc("authority", "call_local", "reliable")
func _set_results() -> void:
	## This function runs on everyone when the results screen comes up
	# Guard case for no flight that just ended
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
	_integrity = null
	_director = null
	_binding = false
	_end_remaining = -1.0
	_crew_check_in = INF
	all_cargo_loaded = false
	_lock.unlock()
	if _shade_tween != null:
		_shade_tween.kill()
	if _transition_layer != null:
		_transition_layer.visible = false
	_set_phase(Phase.LOBBY)


# ---------------- late joiners and the debug keys ----------------

@rpc("any_peer", "call_remote", "reliable")
func _request_state() -> void:
	## This function runs on the server when a computer binds its airport and asks where the round is
	# Guard case for not being the server
	if not multiplayer.is_server():
		return

	var state_to_send: int = phase # the phase to tell them
	var round_to_send: int = round_number # the round to tell them

	# the game started but the server hasn't bound the new airport yet: it is about to be the next round
	if state_to_send == Phase.LOBBY and HighLevelNetworkHandler.is_started:
		state_to_send = Phase.LOADING
		round_to_send += 1
	_apply_state.rpc_id(multiplayer.get_remote_sender_id(), state_to_send, maxi(round_to_send, 1), end_reason)


@rpc("authority", "call_remote", "reliable")
func _apply_state(server_phase: int, server_round: int, server_end_reason: int) -> void:
	## This function runs on a client with the server's phase and round, and covers a cinematic it missed
	# server_phase: the server's Phase
	# server_round: the server's round number
	# server_end_reason: why the flight ended (EndReason; only meaningful from LANDING on)
	round_number = server_round
	end_reason = server_end_reason
	_set_phase(server_phase)
	if CinematicSkipVote.is_skippable_phase(server_phase):
		skip_vote.request_state() # the votes so far, for the prompt
	if server_phase == Phase.LANDING:
		if not _landing_cinematic_active():
			_show_transition("LANDING", "Preparing the next airport")
	elif server_phase == Phase.GAME_OVER:
		if not _crash_cinematic_active():
			_show_transition("GAME OVER", end_reason_text(end_reason))


@rpc("any_peer", "call_local", "reliable") # call_local: in singleplayer the host is the server
func _request_debug_finish(reason: int) -> void:
	## This function runs on the server when the host presses Land now or Crash now on the debug panel
	# reason: the EndReason to end the flight with
	# Guard case for not being the server, or someone other than the host asking
	if not multiplayer.is_server():
		return
	if multiplayer.get_remote_sender_id() != HighLevelNetworkHandler.host_id:
		return
	finish_flight(reason)


# ---------------- phases ----------------

func _set_phase(next_phase: int) -> void:
	## This function moves the round to a new phase on this computer and tells everyone listening here
	# next_phase: the new Phase
	# Guard case for no change
	if phase == next_phase:
		return
	phase = next_phase
	print("[game loop] round %d: %s" % [round_number, phase_name(phase)])
	phase_changed.emit(phase, round_number)


static func phase_name(which: int) -> String:
	## This function gives a phase's name, for logs
	# which: the Phase
	match which:
		Phase.LOBBY: return "LOBBY"
		Phase.LOADING: return "LOADING"
		Phase.TAKEOFF: return "TAKEOFF"
		Phase.FLYING: return "FLYING"
		Phase.LANDING: return "LANDING"
		Phase.GAME_OVER: return "GAME_OVER"
		Phase.RESULTS: return "RESULTS"
	return "UNKNOWN"


# ---------------- the dark transition (when no cinematic plays) ----------------

func _make_transition_screen() -> void:
	## This function builds the full-screen shade and message, hidden until needed
	_transition_layer = CanvasLayer.new()
	_transition_layer.layer = TRANSITION_LAYER
	_transition_layer.visible = false
	add_child(_transition_layer)

	_shade = ColorRect.new()
	_transition_layer.add_child(_shade)
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shade.color = SHADE_COLOR
	UiStyles.fade(_shade)

	_message = Label.new()
	_transition_layer.add_child(_message)
	_message.set_anchors_preset(Control.PRESET_FULL_RECT)
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_message.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_message.theme_type_variation = MESSAGE_LOOK
	_message.text = ""
	UiHider.keep(_transition_layer) # part of the picture: it stays while the UI is hidden (H)


func _show_transition(title: String, detail: String) -> void:
	## This function fades the screen dark with a message and locks our player behind it
	# title: the big line
	# detail: the line under it
	# Guard case for a headless computer (no transition screen)
	if _transition_layer == null:
		return

	_lock.lock(get_parent().get_node_or_null(str(multiplayer.get_unique_id())) as CharacterBody3D)
	if _shade_tween != null:
		_shade_tween.kill()
	_transition_layer.visible = true
	_message.text = title + "\n" + detail
	_shade.color.a = 0.0
	_shade_tween = create_tween()
	_shade_tween.tween_property(_shade, "color:a", SHADE_ALPHA, SHADE_IN)


func _hide_transition() -> void:
	## This function fades the dark transition away (the player stays locked behind the results screen)
	# Guard case for a headless computer (no transition screen)
	if _transition_layer == null:
		return

	if _shade_tween != null:
		_shade_tween.kill()
	_message.text = ""
	_shade_tween = create_tween()
	_shade_tween.tween_property(_shade, "color:a", 0.0, SHADE_OUT)
	await _shade_tween.finished
	if is_instance_valid(_transition_layer):
		_transition_layer.visible = false
