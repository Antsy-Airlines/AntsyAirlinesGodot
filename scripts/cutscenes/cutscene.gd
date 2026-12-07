class_name Cutscene
extends RefCounted
## Cutscene: what CutsceneDirector.play() plays, and the rules it plays by. It is either a list of camera shots
## (make them with the director's make_*_shot) or a motion (a callable placing the camera every frame), and it says
## how it can be skipped:
##   NONE: it always plays to the end.
##   LOCAL: our own skip key ends it on this computer only (the intro, a death).
##   CREW_VOTE: only the crew's CinematicSkipVote ends it (the takeoff, the landing and the crash, which everyone
##   watches together).
## Make one with Cutscene.from_shots() or Cutscene.from_motion(), then set the flags if the defaults don't fit.
## Anything that would show on screen as a pop (building a stage, hiding the live plane, pausing the scenery) goes in
## prepare: the director calls it once the gameplay view has faded to black, so the world keeps moving until then.

enum Skip { NONE, LOCAL, CREW_VOTE }

# Declaring Default/Const variables
const SKIP_ACTION := &"skip_cutscene" # the input action that skips (LOCAL) or votes to skip (CREW_VOTE): Space

# Declaring tracking variables
var shots: Array[Dictionary] = [] # the camera shots, in order (empty for a motion)
var seconds: float = 0.0 # how long a motion lasts (unused for shots)
var frame_update: Callable # a motion's per-frame update, given 0..1 progress (invalid for shots)
var skip: int = Skip.NONE # how it can be skipped
var lock_player: bool = true # keep our player still (no moving, looking, interacting) while it plays
var keep_locked: bool = false # leave our player locked after it ends (behind the results screen); the director lets go when it leaves the tree
var leave_black: bool = false # end on a black screen instead of fading back to the gameplay camera
var prepare: Callable # optional: called with this cutscene once the screen is black, before the first frame; returns false to call it off (it may also set seconds)


static func from_shots(shot_list: Array[Dictionary], skip_mode: int = Skip.NONE) -> Cutscene:
	## This function makes a cutscene out of camera shots
	# shot_list: the shots, from CutsceneDirector.make_shot / make_local_shot / make_point_shot
	# skip_mode: how it can be skipped (Skip)
	# returns: the cutscene, to hand to CutsceneDirector.play()
	var cutscene := Cutscene.new()
	cutscene.shots = shot_list
	cutscene.skip = skip_mode
	return cutscene


static func from_motion(duration: float, update: Callable, skip_mode: int = Skip.NONE) -> Cutscene:
	## This function makes a cutscene out of a motion: update is called every frame with the progress (0..1)
	# duration: seconds it lasts
	# update: places the camera (and any props) for a progress
	# skip_mode: how it can be skipped (Skip)
	# returns: the cutscene, to hand to CutsceneDirector.play()
	var cutscene := Cutscene.new()
	cutscene.seconds = duration
	cutscene.frame_update = update
	cutscene.skip = skip_mode
	return cutscene


static func skip_key_name() -> String:
	## This function gives the name of the skip key, like "SPACE", for the prompts
	for event in InputMap.action_get_events(SKIP_ACTION):
		var key := event as InputEventKey
		if key != null:
			var code := key.keycode if key.keycode != KEY_NONE else key.physical_keycode
			return OS.get_keycode_string(code).to_upper()
	return "SPACE"


func is_motion() -> bool:
	## This function says if this is a motion (rather than a list of shots)
	return frame_update.is_valid()


func is_empty() -> bool:
	## This function says if there is nothing to play
	return shots.is_empty() and not is_motion()
