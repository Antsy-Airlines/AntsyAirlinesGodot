extends Node
## Records the final approach on this computer so the landing cinematic can replay how the crew really flew it:
## how far off the centreline the plane was, second by second, whether the gear was down, and how it ended.
## Reads only what the Landing already shares with everyone (offset, time left, gear), so nothing new goes over
## the network. Keeps the last approach only: a go-around starts a new recording.

# Declaring Default/Const variables
const SAMPLE_EVERY := 0.1 # seconds between samples
const MAX_SAMPLES := 1200 # two minutes of approach, more than the longest one

# Declaring tracking variables
var landing: Node # the Landing under the plane
var samples: Array[Dictionary] = [] # {t, offset, gear} from the start of the last approach
var result: String = "" # "landed", "belly" or "go_around" once the wheels met the runway ("" before)
var attempts: int = 0 # approaches flown, go-arounds included
var _clock: float = 0.0 # seconds into the approach being recorded
var _next_sample: float = 0.0


func attach(to_landing: Node) -> void:
	## This function starts listening to a Landing
	landing = to_landing
	landing.approach_started.connect(_on_approach_started)
	landing.touched_down.connect(_on_touched_down)


func _on_approach_started() -> void:
	samples.clear()
	result = ""
	attempts = int(landing.get("attempts"))
	_clock = 0.0
	_next_sample = 0.0


func _on_touched_down(how: String) -> void:
	_sample() # the moment of touchdown, so the replay ends exactly where the plane did
	result = how


func _process(delta: float) -> void:
	if landing == null or not bool(landing.call("is_flying_approach")):
		return
	_clock += delta
	if _clock >= _next_sample and samples.size() < MAX_SAMPLES:
		_next_sample = _clock + SAMPLE_EVERY
		_sample()


func _sample() -> void:
	if landing == null:
		return
	samples.append({"t": _clock, "offset": float(landing.get("offset")), "gear": bool(landing.call("gear_down"))})


func has_replay() -> bool:
	## This function says if there is a finished approach to replay
	return samples.size() >= 2 and result != ""


func offset_at(progress: float) -> float:
	## This function gives how far off the centreline the plane was, from 0 (start of the approach) to 1 (touchdown)
	if samples.is_empty():
		return 0.0
	var t = clampf(progress, 0.0, 1.0) * float(samples[-1]["t"])
	if t <= float(samples[0]["t"]):
		return float(samples[0]["offset"])
	for i in range(1, samples.size()):
		var b: Dictionary = samples[i]
		if float(b["t"]) >= t:
			var a: Dictionary = samples[i - 1]
			var span = maxf(float(b["t"]) - float(a["t"]), 0.0001)
			return lerpf(float(a["offset"]), float(b["offset"]), (t - float(a["t"])) / span)
	return float(samples[-1]["offset"])


func touchdown_offset() -> float:
	return float(samples[-1]["offset"]) if not samples.is_empty() else 0.0


func gear_at(progress: float) -> bool:
	if samples.is_empty():
		return true
	var t = clampf(progress, 0.0, 1.0) * float(samples[-1]["t"])
	var down = bool(samples[0]["gear"])
	for sample in samples:
		if float(sample["t"]) > t:
			break
		down = bool(sample["gear"])
	return down
