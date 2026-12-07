class_name Passenger
extends Node3D
## One NPC passenger: walks a fixed route from the plane's door to their seat, sits down, and now and then says
## something in a speech bubble over their head.
## Nothing here goes over the network: the boarding manager tells every computer the same route and the same
## boarding clock, and each computer poses the passenger from that clock itself (see pose_at).
## The body is the player's own character (mesh, skeleton and animations), borrowed from the player scene so
## passengers always look and sit exactly like players do.
## In flight a passenger can be out of their seat (see passenger_escort.gd). Then the clock no longer poses them:
## they get up, walk where they are told, follow whoever leads them, and walk back and sit down by themselves,
## each computer moving them from what the server told it.
## Speech types itself out a letter at a time with a short blip in the passenger's own voice (a pitch picked
## from their name, so every computer hears the same voice). That runs locally on each computer from the same
## say() call; a dedicated server shows the whole line at once and stays quiet.

enum State { WAITING, WALKING, SITTING_DOWN, SEATED, OUT }
enum OutStep { GETTING_UP, ROAMING, LED, GOING_BACK } # what a passenger out of their seat is doing

signal blipped(character: String) # a blip played for this letter of a line being typed out

# Declaring Default/Const variables
const PLAYER_SCENE := preload("res://scenes/player/player.tscn") # where the body is borrowed from
const WALK_SPEED := 1.6 # metres per second down the aisle (players walk at 5)
const WALK_ANIM_SPEED := 0.6 # walk animation playback scale, so the steps match the slower walk
const TURN_TIME := 0.3 # seconds to turn to face a new direction at a corner of the route
const SIT_TIME := 0.6 # seconds to lower from standing in the row into the seat
const BUBBLE_TIME := 3.5 # seconds a speech bubble stays up once the line is fully typed out
const BUBBLE_FADE := 0.5 # seconds of that the bubble spends fading out
const BUBBLE_HEIGHT := 2.05 # metres above the feet for the bottom of the bubble while standing
const SEATED_BUBBLE_HEIGHT := 1.4 # metres above the seated origin, low enough to stay under the overhead bins
const OUT_BUBBLE_RAISE := 0.35 # extra metres for the speech bubble out of the seat, so it clears the "!" warning
const LED_CATCH_UP := 6.0 # how fast a led passenger closes the gap (per second, times the gap), so they keep up with a player
const ARRIVE_DIST := 0.02 # metres from a spot that counts as there
const MAX_STEP := 0.25 # longest step (seconds) a passenger out of their seat moves at once, so a jump in the clock never teleports them

# controls for typing a line out
const CHAR_TIME := 0.035 # seconds between letters
const SPACE_TIME := 0.01 # seconds after a space (no blip either)
const COMMA_PAUSE := 0.15 # seconds after a comma, semicolon or colon
const STOP_PAUSE := 0.3 # seconds after a full stop, "!" or "?"
const BLIP_GAP := 0.03 # seconds at least between two blips, so a slow frame doesn't stack them
const PITCH_MIN := 0.8 # lowest voice (pitch scale)
const PITCH_MAX := 1.35 # highest voice (pitch scale)
const VOICE_VOLUME := -8.0 # dB for the blips
const VOICE_RANGE := 18.0 # metres the blips can be heard from

# controls for the generated blip sound (until it comes from a sound file)
const BLIP_RATE := 22050 # samples per second
const BLIP_LENGTH := 0.045 # seconds per blip
const BLIP_TONE := 520.0 # Hz of the pulse wave at pitch scale 1
const BLIP_DUTY := 0.35 # 0 to 1: how much of each wave is high (0.5 = plain square)
const BLIP_LOUDNESS := 0.35 # 0 to 1 of full scale at the start (fades to 0 by the end)
const BLIP_SLOT := &"passenger_blip" # Sfx slot that replaces the generated blip once a file is there

# controls for the food and water thought cloud
const CLOUD_ICONS := {
	"food": preload("res://assets/challenges/food.png"),
	"water": preload("res://assets/challenges/water.png"),
}
const CLOUD_CALM := Color.WHITE # plenty of time left (the cloud picture's own colours)
const CLOUD_HURRY := UiPalette.ACCENT # amber at half time
const CLOUD_LATE := UiPalette.BAD # red when time is almost up

# Getting References for everyone in the scene
@onready var bubble: WorldLabel = $Bubble # the speech bubble over the head
@onready var request: Node3D = $Request # thought cloud for food or water, with a countdown beside it
@onready var _cloud: Sprite3D = $Request/Cloud # the cloud itself (changes colour as time runs out)
@onready var _icon: Sprite3D = $Request/Icon # food or water picture inside the cloud
@onready var _time_label: WorldLabel = $Request/Time # seconds left
@onready var warning: WorldLabel = $Warning # the "!" over a passenger who left their seat, seen through the seats

# Declaring tracking variables
var seat: Seat = null # the seat this passenger walks to
var board_at: float = 0.0 # boarding-clock seconds when this passenger appears at the door
var state: int = State.WAITING # what the passenger is doing at the last update
var _route: PackedVector3Array = [] # corners of the walk, in the parent's space (door first, the spot in the row last)
var _sit: Transform3D # where the seated pose goes, in the parent's space
var _anim: AnimationPlayer # the borrowed animations
var _tint_color: Color = Color.WHITE # colour multiplied over the clothes
var _bubble_tween: Tween # the bubble's fade, if one is playing
var _last_time: float = 0.0 # the clock at the last update, so out of the seat we know how much time went by

# tracking speech
static var _blip_stream: AudioStreamWAV = null # the blip sound, made once and shared by every passenger
var line: String = "" # the whole line being said (the bubble may still be typing it out)
var _voice: AudioStreamPlayer3D = null # plays the blips (none on a dedicated server)
var _shown: int = 0 # letters of the line in the bubble so far
var _type_wait: float = 0.0 # seconds until the next letter
var _last_blip: int = -1000000 # msec (engine ticks) of the last blip, for BLIP_GAP

# tracking a passenger out of their seat
var _out: bool = false # true from getting up until they are back in the seat
var _step: int = OutStep.GETTING_UP # what they are doing while out
var _path: PackedVector3Array = [] # spots still to walk to, in the parent's space (the first one next)
var _eased: float = 0.0 # 0 to 1 through getting up or sitting down
var _ease_from: Transform3D # where sitting back down starts from
var _lead_spot: Vector3 # while led: where they should be, in the parent's space
var _lead_look: Vector3 # while led: who they face (the leader), in the parent's space


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	_borrow_body()
	bubble.visible = false
	request.visible = false
	warning.visible = false
	visible = false
	set_process(false)

	# Guard case for a dedicated server, which nobody listens to
	if HighLevelNetworkHandler.is_server_launch():
		return
	_voice = AudioStreamPlayer3D.new()
	_voice.name = "Voice"
	var file_blip: AudioStream = Sfx.stream_for(BLIP_SLOT) # an artist's blip (assets/sfx/passenger_blip.*), if there is one
	_voice.stream = file_blip if file_blip != null else blip_sound()
	_voice.pitch_scale = voice_pitch()
	_voice.volume_db = VOICE_VOLUME
	_voice.max_distance = VOICE_RANGE
	add_child(_voice)


# Called every frame while a line is being typed out.
func _process(delta: float) -> void:
	## This function types the line on by however many letters are due this frame
	# delta: seconds since the last frame
	_type_wait -= delta
	while _type_wait <= 0.0 and _shown < line.length():
		var character = line[_shown]
		_shown += 1
		bubble.text = line.left(_shown)
		_type_wait += char_time(character)
		if makes_blip(character):
			_blip(character)

	# typed out: the bubble's time starts now
	if _shown >= line.length():
		set_process(false)
		_start_fade()


func setup(new_seat: Seat, route: PackedVector3Array, sit: Transform3D, start: float, tint: Color) -> void:
	## This function gives the passenger their seat and the way there (call before adding to the tree)
	# new_seat: the seat they walk to
	# route: corners of the walk in the parent's space, from the door to the standing spot in the row
	# sit: the seated transform in the parent's space
	# start: boarding-clock seconds when they appear at the door
	# tint: colour multiplied over their clothes, so passengers don't all look the same
	seat = new_seat
	_route = route
	_sit = sit
	board_at = start
	_tint_color = tint


func walk_time() -> float:
	## This function gives how long the walk from the door to the row takes, in seconds
	var total = 0.0
	for i in range(1, _route.size()):
		total += _route[i - 1].distance_to(_route[i]) / WALK_SPEED
	return total


func done_at() -> float:
	## This function gives the boarding-clock time when this passenger is fully seated
	return board_at + walk_time() + SIT_TIME


func state_at(time: float) -> int:
	## This function says what the passenger is doing at a moment of the boarding clock
	# time: boarding-clock seconds
	var t = time - board_at
	if t < 0.0:
		return State.WAITING
	if t < walk_time():
		return State.WALKING
	if t < walk_time() + SIT_TIME:
		return State.SITTING_DOWN
	return State.SEATED


func pose_at(time: float) -> Transform3D:
	## This function gives where the passenger is at a moment of the boarding clock, in the parent's space
	# time: boarding-clock seconds
	var t = maxf(time - board_at, 0.0)

	# sitting down: easing from the standing spot in the row into the seat
	var walk = walk_time()
	if t >= walk:
		var amount = clampf((t - walk) / SIT_TIME, 0.0, 1.0)
		return standing_pose().interpolate_with(_sit, smoothstep(0.0, 1.0, amount))

	# walking: finding the leg of the route we are on
	var leg = 0
	var leg_start = 0.0
	while leg < _route.size() - 2:
		var leg_time = _route[leg].distance_to(_route[leg + 1]) / WALK_SPEED
		if t < leg_start + leg_time:
			break
		leg_start += leg_time
		leg += 1

	var leg_t = t - leg_start
	var pos = _route[leg].move_toward(_route[leg + 1], leg_t * WALK_SPEED)

	# turning at the corner: from the last leg's facing to this one's
	var yaw = _leg_yaw(leg)
	if leg > 0:
		yaw = lerp_angle(_leg_yaw(leg - 1), yaw, clampf(leg_t / TURN_TIME, 0.0, 1.0))
	return Transform3D(Basis(Vector3.UP, yaw), pos)


func standing_pose() -> Transform3D:
	## This function gives standing in the row in front of the seat, facing it, in the parent's space
	return Transform3D(Basis(Vector3.UP, _leg_yaw(_route.size() - 2)), _route[_route.size() - 1])


func row_spot() -> Vector3:
	## This function gives the spot in the aisle beside this passenger's row, in the parent's space
	return _route[_route.size() - 2]


func update(time: float) -> void:
	## This function poses the passenger and picks the animation for a moment of the boarding clock
	# time: boarding-clock seconds
	var delta = clampf(time - _last_time, 0.0, MAX_STEP)
	_last_time = time

	# out of the seat they move by themselves, not from the clock
	if _out:
		_update_out(delta)
		return

	state = state_at(time)
	visible = state != State.WAITING
	warning.visible = false

	# Guard case for a passenger who hasn't reached the door yet
	if state == State.WAITING:
		return
	transform = pose_at(time)

	if state == State.WALKING:
		_play("Walk", WALK_ANIM_SPEED)
		bubble.position.y = BUBBLE_HEIGHT
	else:
		_play("sit", 1.0)
		bubble.position.y = SEATED_BUBBLE_HEIGHT


func say(text: String) -> void:
	## This function types a line out in the speech bubble, keeps it up for a few seconds, then fades it out
	# text: what the passenger says (replaces a line still being typed)
	line = text
	bubble.visible = true
	bubble.modulate.a = 1.0
	bubble.outline_modulate.a = 1.0

	# starting over, if they were already talking
	if _bubble_tween != null:
		_bubble_tween.kill()
		_bubble_tween = null

	# Guard case for a dedicated server (nobody watches it type) or nothing to type
	if HighLevelNetworkHandler.is_server_launch() or text.is_empty():
		bubble.text = text
		_shown = text.length()
		set_process(false)
		_start_fade()
		return

	bubble.text = ""
	_shown = 0
	_type_wait = 0.0
	set_process(true)


func is_typing() -> bool:
	## This function says if the bubble is still typing its line out
	return is_processing()


func voice_pitch() -> float:
	## This function gives this passenger's voice pitch (from their name, so it is the same on every computer)
	return pitch_for(name)


static func pitch_for(seed_text: String) -> float:
	## This function turns a name into a voice pitch between PITCH_MIN and PITCH_MAX
	# seed_text: the passenger's name
	var amount = float(posmod(seed_text.hash(), 1000)) / 999.0
	return lerpf(PITCH_MIN, PITCH_MAX, amount)


static func char_time(character: String) -> float:
	## This function gives the seconds to wait after typing a letter (longer after punctuation)
	# character: the letter just typed
	match character:
		" ":
			return SPACE_TIME
		",", ";", ":":
			return COMMA_PAUSE
		".", "!", "?":
			return STOP_PAUSE
	return CHAR_TIME


static func makes_blip(character: String) -> bool:
	## This function says if typing a letter makes a blip (spaces and line breaks don't)
	# character: the letter typed
	return not character.strip_edges().is_empty()


static func type_time(text: String) -> float:
	## This function gives the seconds a line takes to type out, up to its last letter
	# text: the line
	var total = 0.0
	for i in maxi(text.length() - 1, 0):
		total += char_time(text[i])
	return total


static func blip_sound() -> AudioStream:
	## This function gives the blip sound: a short fading pulse wave, made in code once and shared
	# Guard case for already having made it
	if _blip_stream != null:
		return _blip_stream
	var count = int(BLIP_RATE * BLIP_LENGTH)
	var data = PackedByteArray()
	data.resize(count * 2)
	for i in count:
		var phase = fmod(i * BLIP_TONE / BLIP_RATE, 1.0)
		var high = 1.0 if phase < BLIP_DUTY else -1.0
		var fade = 1.0 - float(i) / count
		data.encode_s16(i * 2, int(high * fade * BLIP_LOUDNESS * 32767.0))
	_blip_stream = AudioStreamWAV.new()
	_blip_stream.format = AudioStreamWAV.FORMAT_16_BITS
	_blip_stream.mix_rate = BLIP_RATE
	_blip_stream.stereo = false
	_blip_stream.data = data
	return _blip_stream


func _blip(character: String) -> void:
	## This function plays one blip for a typed letter (the one player restarts), unless one played too recently
	# character: the letter typed
	var now = Time.get_ticks_msec()
	# Guard case for no voice (dedicated server) or a blip too soon after the last one
	if _voice == null or now - _last_blip < int(BLIP_GAP * 1000.0):
		return
	_last_blip = now
	_voice.play()
	blipped.emit(character)


func _start_fade() -> void:
	## This function keeps the finished line up for BUBBLE_TIME, fading out over the end of it
	if _bubble_tween != null:
		_bubble_tween.kill()
	_bubble_tween = create_tween()
	_bubble_tween.tween_interval(BUBBLE_TIME - BUBBLE_FADE)
	_bubble_tween.tween_property(bubble, "modulate:a", 0.0, BUBBLE_FADE)
	_bubble_tween.parallel().tween_property(bubble, "outline_modulate:a", 0.0, BUBBLE_FADE)
	_bubble_tween.tween_callback(bubble.hide)


func is_talking() -> bool:
	## This function says if the speech bubble is up
	return bubble.visible


func show_request(item: String, time_left: float, time_limit: float) -> void:
	## This function shows the thought cloud with what they want and how long they will still wait
	# item: "food" or "water"
	# time_left: seconds before they give up
	# time_limit: seconds they wait in total
	request.visible = true
	_icon.texture = CLOUD_ICONS.get(item)
	_time_label.text = "%ds" % ceili(time_left)

	# white while there is time, amber at half time, red near the end
	var left = clampf(time_left / maxf(time_limit, 0.01), 0.0, 1.0)
	var color = CLOUD_LATE.lerp(CLOUD_HURRY, left * 2.0)
	if left > 0.5:
		color = CLOUD_HURRY.lerp(CLOUD_CALM, (left - 0.5) * 2.0)
	_cloud.modulate = color
	_time_label.modulate = color


func clear_request() -> void:
	## This function hides the thought cloud (they got what they wanted, or gave up)
	request.visible = false


func has_request() -> bool:
	## This function says if they are waiting for food or water
	return request.visible


# ---------------- out of their seat ----------------

func get_up() -> void:
	## This function has the passenger stand up out of their seat into their row (runs on every computer)
	_out = true
	state = State.OUT
	_step = OutStep.GETTING_UP
	_path = PackedVector3Array()
	_eased = 0.0
	transform = _sit
	visible = true


func walk_to(from: Vector3, to: Vector3) -> void:
	## This function has a passenger out of their seat walk from one spot to another, then stand there
	# from: where they start, as the server sees it (so every computer agrees again)
	# to: where they stop, in the parent's space
	# Guard case for a passenger in their seat
	if not _out:
		return
	position = from
	_path = PackedVector3Array([to])
	_step = OutStep.ROAMING


func stand_at(pos: Vector3) -> void:
	## This function has a passenger out of their seat stop and stand at a spot (when they are let go)
	# pos: where they stand, as the server sees it, in the parent's space
	# Guard case for a passenger in their seat
	if not _out:
		return
	position = pos
	_path = PackedVector3Array()
	_step = OutStep.ROAMING


func follow(spot: Vector3, look: Vector3) -> void:
	## This function has a passenger out of their seat be led: they move to a spot and face their leader (call every frame)
	# spot: where they should be, in the parent's space
	# look: the leader, in the parent's space
	# Guard case for a passenger in their seat
	if not _out:
		return
	_step = OutStep.LED
	_lead_spot = spot
	_lead_look = look


func sit_back() -> void:
	## This function has a passenger out of their seat walk into their row and sit down again
	# Guard case for a passenger in their seat
	if not _out:
		return
	_path = PackedVector3Array([row_spot(), standing_pose().origin])
	_step = OutStep.GOING_BACK
	_eased = 0.0


func is_out() -> bool:
	## This function says if the passenger is out of their seat (sitting back down counts until they are in it)
	return _out


func is_led() -> bool:
	## This function says if someone is leading the passenger right now
	return _out and _step == OutStep.LED


func is_wandering() -> bool:
	## This function says if the passenger is up and about on their own (not getting up, led or sitting back down)
	return _out and _step == OutStep.ROAMING


func _update_out(delta: float) -> void:
	## This function moves a passenger out of their seat on by one frame, and shows the warning while nobody helps them
	# delta: seconds since the last update
	match _step:
		OutStep.GETTING_UP:
			# easing up out of the seat into the row, then they are up and about
			_eased = minf(_eased + delta / SIT_TIME, 1.0)
			transform = _sit.interpolate_with(standing_pose(), smoothstep(0.0, 1.0, _eased))
			_play("sit", 1.0)
			if _eased >= 1.0:
				_step = OutStep.ROAMING
		OutStep.ROAMING:
			_walk_path(delta)
		OutStep.LED:
			# keeping up with the leader: the further behind, the faster they go
			var gap = position.distance_to(_lead_spot)
			position = position.move_toward(_lead_spot, maxf(WALK_SPEED, gap * LED_CATCH_UP) * delta)
			_turn_toward(_lead_look, delta)
			_play("Walk" if gap > ARRIVE_DIST else "Idle", 1.0)
		OutStep.GOING_BACK:
			_go_back(delta)

	bubble.position.y = BUBBLE_HEIGHT + OUT_BUBBLE_RAISE
	warning.visible = _step == OutStep.GETTING_UP or _step == OutStep.ROAMING


func _go_back(delta: float) -> void:
	## This function walks a passenger into their row, then eases them down into the seat and ends their time out
	# delta: seconds since the last update
	# walking into the row first
	if not _path.is_empty():
		_walk_path(delta)
		if _path.is_empty():
			_ease_from = transform
		return

	# sitting down, then the clock poses them again (they are past their boarding, so seated)
	_eased = minf(_eased + delta / SIT_TIME, 1.0)
	transform = _ease_from.interpolate_with(_sit, smoothstep(0.0, 1.0, _eased))
	_play("sit", 1.0)
	if _eased >= 1.0:
		_out = false
		state = State.SEATED
		warning.visible = false
		bubble.position.y = SEATED_BUBBLE_HEIGHT


func _walk_path(delta: float) -> void:
	## This function walks toward the next spot of the path at the boarding walk speed, or stands still with none left
	# delta: seconds since the last update
	# Guard case for having arrived
	if _path.is_empty():
		_play("Idle", 1.0)
		return

	var next = _path[0]
	_turn_toward(next, delta)
	position = position.move_toward(next, WALK_SPEED * delta)
	_play("Walk", WALK_ANIM_SPEED)
	if position.distance_to(next) <= ARRIVE_DIST:
		_path.remove_at(0)


func _turn_toward(point: Vector3, delta: float) -> void:
	## This function turns the passenger a little toward a spot on the floor (the rig faces +Z)
	# point: what to face, in the parent's space
	# delta: seconds since the last update
	var dir = point - position
	# Guard case for standing on the spot already (no direction to face)
	if Vector2(dir.x, dir.z).length() < ARRIVE_DIST:
		return
	var yaw = lerp_angle(transform.basis.get_euler().y, atan2(dir.x, dir.z), clampf(delta / TURN_TIME, 0.0, 1.0))
	transform.basis = Basis(Vector3.UP, yaw)


func _leg_yaw(leg: int) -> float:
	## This function gives the facing (yaw) along one leg of the route; the rig faces +Z, like the player's
	# leg: 0 for the leg from the door
	var dir = _route[leg + 1] - _route[leg]
	return atan2(dir.x, dir.z)


func _play(anim_name: StringName, speed: float) -> void:
	## This function plays an animation unless it is already playing
	# anim_name: like "Walk" or "sit"
	# speed: playback scale
	_anim.speed_scale = speed
	if _anim.current_animation != anim_name:
		_anim.play(anim_name)


func _borrow_body() -> void:
	## This function takes the character mesh and animations out of a player scene and keeps them for this passenger
	var player = PLAYER_SCENE.instantiate()
	var mesh: Node3D = player.get_node("CharacterMesh")
	_anim = player.get_node("AnimationPlayer")

	# the head turner follows a seated player's camera, which a passenger doesn't have
	mesh.get_node("Armature/Skeleton3D/HeadLook").free()

	# moving them over keeps the animation's root path (../CharacterMesh) working
	for part in [mesh, _anim]:
		player.remove_child(part)
		add_child(part)
		_own(part)
	player.free()

	_tint(mesh.get_node("Armature/Skeleton3D/character"), _tint_color)


func _own(node: Node) -> void:
	## This function makes this passenger the owner of a borrowed part and everything under it
	# node: the part
	node.owner = self
	for child in node.get_children():
		_own(child)


func _tint(mesh: MeshInstance3D, tint: Color) -> void:
	## This function colours this passenger's copy of the character material (other characters keep theirs)
	# mesh: the character mesh
	# tint: colour multiplied over the texture
	for i in mesh.get_surface_override_material_count():
		var mat = mesh.get_active_material(i)
		if mat is BaseMaterial3D:
			mat = mat.duplicate()
			mat.albedo_color = mat.albedo_color * tint
			mesh.set_surface_override_material(i, mat)


func _on_footstep() -> void:
	## This function is called by the walk animation on each step (players play a sound; passengers stay quiet)
	pass
