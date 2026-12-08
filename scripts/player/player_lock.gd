class_name PlayerLock
extends RefCounted
## Player lock: stops one player moving, looking around and interacting while a cinematic, a full-screen
## transition or a menu (the item picker) is up, and remembers how they were so the last unlock() puts exactly that back.
## Locks stack: several systems may lock the same player at once (the picker is open when a cutscene starts), and the
## player only comes back when every one of them has unlocked, in any order.
## Local to this computer: it only pauses our own player's processing, nothing is sent over the network.

# Declaring tracking variables
static var _held: Dictionary = {} # player instance id -> {count: locks on it, saved: how it was before the first}
var _player: CharacterBody3D # the player this lock holds (null when it holds nothing)


func is_locked() -> bool:
	## This function says if this lock holds a player right now
	return is_instance_valid(_player)


static func is_player_locked(player: Node) -> bool:
	## This function says if any lock holds a player
	# player: the player to check
	return player != null and _held.has(player.get_instance_id())


func lock(player: CharacterBody3D) -> void:
	## This function stops a player moving, looking around and interacting (the first lock on them remembers how they were)
	# player: the player to lock (null is skipped)
	# Guard case for this lock holding someone already, or no player
	if is_locked() or player == null:
		return

	_forget_freed()
	_player = player
	var key = player.get_instance_id() # player instance id
	# Guard case for a player another lock already stopped: just counting this one
	if _held.has(key):
		_held[key].count += 1
		return

	_held[key] = {count = 1, saved = _stop(player)}


func unlock() -> void:
	## This function lets go of the player; the last lock to let go gives them back what they had before the first
	# Guard case for nothing held
	if _player == null:
		return

	var player = _player
	_player = null
	# Guard case for a player that is gone (freed with the scene): forgetting what was saved for them
	if not is_instance_valid(player):
		_forget_freed()
		return

	var key = player.get_instance_id() # player instance id
	# Guard case for a player no lock holds (already given back)
	if not _held.has(key):
		return
	_held[key].count -= 1
	if _held[key].count > 0:
		return
	_restore(player, _held[key].saved)
	_held.erase(key)


static func _stop(player: CharacterBody3D) -> Dictionary:
	## This function stops a player's physics, mouse look and interacting
	# player: the player to stop
	# returns: how each of those was before, for _restore
	var saved = {physics = player.is_physics_processing()} # how the player was before
	player.set_physics_process(false)

	var pivot := player.get_node_or_null("CameraPivot")
	if pivot != null:
		saved.camera_input = pivot.is_processing_unhandled_input()
		pivot.set_process_unhandled_input(false)

	var interactor := player.get_node_or_null("Interactor") as Interactor
	if interactor != null:
		saved.interactor_process = interactor.is_processing()
		saved.interactor_input = interactor.is_processing_unhandled_input()
		interactor.set_process(false)
		interactor.set_process_unhandled_input(false)
		interactor.clear_prompt() # it stops updating the hint, so the last one would stay on screen
	return saved


static func _restore(player: CharacterBody3D, saved: Dictionary) -> void:
	## This function gives a player back what _stop took
	# player: the player to give it back to
	# saved: what _stop returned
	player.set_physics_process(saved.physics)
	var pivot := player.get_node_or_null("CameraPivot")
	if pivot != null and saved.has("camera_input"):
		pivot.set_process_unhandled_input(saved.camera_input)
	var interactor := player.get_node_or_null("Interactor")
	if interactor != null and saved.has("interactor_process"):
		interactor.set_process(saved.interactor_process)
		interactor.set_process_unhandled_input(saved.interactor_input)


static func _forget_freed() -> void:
	## This function drops what was saved for players that no longer exist
	for key in _held.keys():
		if not is_instance_id_valid(key):
			_held.erase(key)
