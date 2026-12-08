extends GdUnitTestSuite
## A passenger's speech bubble typing its line out: letters appear one by one, punctuation pauses longer,
## spaces make no blip, a new line replaces one still typing, and each passenger's voice pitch comes from
## their name (so every computer hears the same voice). Uses a lone passenger, no airport or network.

# Declaring Default/Const variables
const PASSENGER_SCENE := preload("res://scenes/npc/passenger.tscn") # the passenger under test

# Declaring tracking variables
var _p: Passenger # the passenger talking in each test


func before_test() -> void:
	_p = _make("Passenger_3A")
	await await_idle_frame()


func after_test() -> void:
	if is_instance_valid(_p):
		_p.free()


func _make(passenger_name: String) -> Passenger:
	## This function adds a passenger with a name to the test's tree
	# passenger_name: the node name (their voice comes from it)
	var p: Passenger = PASSENGER_SCENE.instantiate()
	p.name = passenger_name
	add_child(p)
	return p


func _await_text(text: String, timeout: float = 3.0) -> void:
	## This function waits frame by frame until the bubble shows a text
	# text: the bubble text to wait for
	# timeout: seconds before giving up
	var until = Time.get_ticks_msec() + int(timeout * 1000.0)
	while _p.shown_text() != text and Time.get_ticks_msec() < until:
		await await_idle_frame()


func test_the_line_types_out_letter_by_letter() -> void:
	_p.say("Hello there, friend")
	assert_str(_p.line).is_equal("Hello there, friend")
	assert_str(_p.shown_text()).is_empty()
	assert_bool(_p.is_typing()).is_true()

	await await_millis(80)
	var part = _p.shown_text()
	assert_int(_p.bubble.visible_characters).is_equal(part.length())
	assert_int(part.length()).is_greater(0)
	assert_int(part.length()).is_less(_p.line.length())
	assert_bool(_p.line.begins_with(part)).is_true()

	await await_millis(int(Passenger.type_time(_p.line) * 1000) + 200)
	assert_str(_p.shown_text()).is_equal(_p.line)
	assert_bool(_p.is_typing()).is_false()
	assert_bool(_p.is_talking()).is_true()


func test_bbcode_tags_are_not_typed_out() -> void:
	var line = "I want %s now" % DialogueBank.item_tag("water")
	assert_str(SpeechBubble.plain_text(line)).is_equal("I want water now")
	_p.say(line)
	assert_str(_p.bubble.text).is_equal(line)
	await _await_text("I want water now")
	assert_str(_p.shown_text()).is_equal("I want water now")
	assert_int(_p.bubble.visible_characters).is_equal("I want water now".length())


func test_the_bubble_is_as_tall_as_its_text() -> void:
	_p.say("Hi")
	var one_line = _p.bubble.text_height()
	_p.say("This line goes on and on and on, long enough to wrap onto a few lines of the bubble at least")
	var lines = _p.bubble.text_height()
	assert_float(one_line).is_greater(0.0)
	assert_float(lines).is_greater(one_line * 1.5)
	assert_float(lines).is_less(SpeechBubble.HEIGHT * SpeechBubble.WORLD_PIXEL)

	# the E marker over them floats over the bubble (a lone passenger starts hidden, before boarding)
	_p.visible = true
	assert_float(_p.marker_spot().y).is_greater(_p.bubble.global_position.y + lines)


func test_a_held_line_stays_until_the_request_clears() -> void:
	_p.ask("Water?")
	await _await_text("Water?")
	await await_millis(int(Passenger.BUBBLE_TIME * 1000) + 300)
	assert_bool(_p.is_talking()).is_true()

	_p.clear_request()
	await await_millis(int(Passenger.BUBBLE_TIME * 1000) + 300)
	assert_bool(_p.is_talking()).is_false()


func test_punctuation_pauses_longer_than_letters() -> void:
	assert_float(Passenger.char_time(",")).is_greater(Passenger.char_time("a"))
	assert_float(Passenger.char_time(".")).is_greater(Passenger.char_time(","))
	assert_float(Passenger.char_time("!")).is_equal(Passenger.char_time("."))
	assert_float(Passenger.char_time("?")).is_equal(Passenger.char_time("."))
	assert_float(Passenger.char_time(" ")).is_less_equal(Passenger.char_time("a"))

	# typing really stops on the full stop for a while
	_p.say("Hi. Yes")
	await _await_text("Hi.")
	assert_str(_p.shown_text()).is_equal("Hi.")
	await await_millis(int(Passenger.STOP_PAUSE * 1000 * 0.4))
	assert_str(_p.shown_text()).is_equal("Hi.")
	await _await_text("Hi. Yes")
	assert_str(_p.shown_text()).is_equal("Hi. Yes")


func test_spaces_make_no_blip() -> void:
	assert_bool(Passenger.makes_blip(" ")).is_false()
	assert_bool(Passenger.makes_blip("a")).is_true()

	var blips: Array[String] = []
	_p.blipped.connect(func(c: String): blips.append(c))
	_p.say("a b  c")
	await _await_text("a b  c")
	assert_array(blips).is_not_empty()
	assert_array(blips).not_contains([" "])


func test_a_new_line_replaces_the_one_typing() -> void:
	_p.say("This is a long first line that takes a while to type")
	await await_millis(100)
	assert_bool(_p.is_typing()).is_true()

	_p.say("Bye!")
	assert_str(_p.line).is_equal("Bye!")
	assert_bool("Bye!".begins_with(_p.shown_text())).is_true()
	await await_millis(int(Passenger.type_time("Bye!") * 1000) + 200)
	assert_str(_p.shown_text()).is_equal("Bye!")
	assert_bool(_p.is_typing()).is_false()


func test_the_bubble_stays_up_counted_from_the_last_letter() -> void:
	_p.say("Hm.")
	await _await_text("Hm.")
	await await_millis(int((Passenger.BUBBLE_TIME - Passenger.BUBBLE_FADE) * 1000) - 200)
	assert_bool(_p.is_talking()).is_true()
	await await_millis(int(Passenger.BUBBLE_FADE * 1000) + 400)
	assert_bool(_p.is_talking()).is_false()


func test_voice_pitch_is_stable_per_passenger() -> void:
	var twin = _make("Passenger_3A_twin")
	assert_float(Passenger.pitch_for("Passenger_3A")).is_equal(Passenger.pitch_for("Passenger_3A"))
	assert_float(_p.voice_pitch()).is_equal(Passenger.pitch_for("Passenger_3A"))
	assert_float(_p.get_node("Voice").pitch_scale).is_equal_approx(_p.voice_pitch(), 0.0001)

	# every name gives a pitch in range, and passengers don't all sound the same
	var pitches = {}
	for row in 8:
		for seat in ["A", "B", "C", "D"]:
			var pitch = Passenger.pitch_for("Passenger_%d%s" % [row + 1, seat])
			assert_float(pitch).is_between(Passenger.PITCH_MIN, Passenger.PITCH_MAX)
			pitches[snappedf(pitch, 0.01)] = true
	assert_int(pitches.size()).is_greater(4)
	twin.free()


func test_the_blip_sound_is_made_once_and_shared() -> void:
	var sound = Passenger.blip_sound()
	assert_object(sound).is_not_null()
	assert_object(Passenger.blip_sound()).is_same(sound)
	assert_object(_p.get_node("Voice").stream).is_same(sound)
	assert_float(sound.get_length()).is_greater(0.0)
