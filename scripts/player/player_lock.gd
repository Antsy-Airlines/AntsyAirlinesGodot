class_name PlayerLock
extends RefCounted
## Player lock: stops one player moving, looking around and interacting while a cinematic or a full-screen
## transition plays, and remembers how they were so unlock() puts exactly that back.
## Local to this computer: it only pauses our own player's processing, nothing is sent over the network.

# Declaring tracking variables
var _player: CharacterBody3D # the locked player (null when nothing is locked)
var _physics_was_on := true # the player's physics before the lock
var _camera_input_was_on := true # the camera pivot's mouse input before the lock
var _interactor_process_was_on := true # the Interactor's processing before the lock
var _interactor_input_was_on := true # the Interactor's input before the lock


func is_locked() -> bool:
	## This function says if a player is locked right now
	return is_instance_valid(_player)


func lock(player: CharacterBody3D) -> void:
	## This function stops a player moving, looking around and interacting, remembering how they were
	# player: the player to lock (null is skipped)
	# Guard case for something locked already, or no player
	if is_locked() or player == null:
		return

	_player = player
	_physics_was_on = player.is_physics_processing()
	player.set_physics_process(false)

	var pivot := player.get_node_or_null("CameraPivot")
	if pivot != null:
		_camera_input_was_on = pivot.is_processing_unhandled_input()
		pivot.set_process_unhandled_input(false)

	var interactor := player.get_node_or_null("Interactor") as Interactor
	if interactor != null:
		_interactor_process_was_on = interactor.is_processing()
		_interactor_input_was_on = interactor.is_processing_unhandled_input()
		interactor.set_process(false)
		interactor.set_process_unhandled_input(false)
		interactor.clear_prompt() # it stops updating the hint, so the last one would stay on screen


func unlock() -> void:
	## This function gives the locked player back what they had before the lock
	# Guard case for nothing locked (or a player that is gone)
	if not is_locked():
		_player = null
		return

	_player.set_physics_process(_physics_was_on)
	var pivot := _player.get_node_or_null("CameraPivot")
	if pivot != null:
		pivot.set_process_unhandled_input(_camera_input_was_on)
	var interactor := _player.get_node_or_null("Interactor")
	if interactor != null:
		interactor.set_process(_interactor_process_was_on)
		interactor.set_process_unhandled_input(_interactor_input_was_on)
	_player = null
