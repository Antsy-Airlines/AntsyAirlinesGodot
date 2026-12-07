class_name Challenge
extends Interactable
## Base for every in-flight challenge the ChallengeDirector can start (emergency door, electrical box,
## turbulence, food and water, passenger escort).
## The director only calls can_start(), start() and active_count(); each challenge overrides all three.
## Challenges that players fix emit `fixed` on the server, which the flight results count.
## A challenge is still an Interactable: players use it with E, and interact() runs on the server.


signal fixed(ids: Array, seconds: float) # server: it was fixed (who fixed it, seconds it went unfixed)


func can_start() -> bool:
	## This function says if the challenge could start right now (for the director)
	return false


func start() -> bool:
	## This function starts the challenge (server only, for the director)
	# returns: true if it started
	return false


func active_count() -> int:
	## This function says how many of this challenge are going right now, as a count (for the director)
	return 0
