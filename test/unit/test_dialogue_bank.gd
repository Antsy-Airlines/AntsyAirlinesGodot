extends GdUnitTestSuite
## The passengers' lines file and how lines are picked from it: every situation the game asks for has lines,
## a mood without its own lines falls back to the shared ones, moods are picked by weight, and request lines name
## their item in its colour (and complaints about the wrong item name both).

# Declaring Default/Const variables
const SITUATIONS := ["boarding", "seated", "flight", "stare", "request", "request_thanks", "request_wrong",
		"request_missed", "escort_up", "escort_knocked", "escort_thanks"] # every situation the game asks for lines in
const STARE_MOODS := ["aggressive", "nervous", "friendly", "awkward", "romantic"] # the moods a stare is told apart by


func test_every_situation_has_lines_for_every_mood() -> void:
	var known = Array(DialogueBank.situations())
	for situation in SITUATIONS:
		assert_array(known).contains([situation])
		for mood in DialogueBank.moods():
			assert_array(DialogueBank.lines(situation, mood)) \
					.override_failure_message("no %s lines for a %s passenger" % [situation, mood]).is_not_empty()


func test_moods_include_the_five_personalities() -> void:
	var moods = Array(DialogueBank.moods())
	for mood in STARE_MOODS:
		assert_array(moods).contains([mood])
		assert_array(DialogueBank.lines("stare", mood)).is_not_empty()


func test_a_mood_says_its_own_lines() -> void:
	for i in 20:
		assert_array(DialogueBank.lines("stare", "aggressive")).contains([DialogueBank.pick("stare", "aggressive")])


func test_an_unknown_mood_falls_back_to_the_shared_lines() -> void:
	var shared = DialogueBank.lines("seated", DialogueBank.ANY)
	assert_array(shared).is_not_empty()
	assert_array(DialogueBank.lines("seated", "grumpy-ish")).is_equal(shared)
	assert_array(shared).contains([DialogueBank.pick("seated", "")])


func test_an_unknown_situation_has_nothing_to_say() -> void:
	assert_array(DialogueBank.lines("tap dancing", "friendly")).is_empty()
	assert_str(DialogueBank.pick("tap dancing", "friendly")).is_equal("")


func test_picked_moods_are_real_and_varied() -> void:
	var moods = Array(DialogueBank.moods())
	var seen = {}
	for i in 300:
		var mood = DialogueBank.pick_mood()
		assert_array(moods).contains([mood])
		seen[mood] = true
	assert_int(seen.size()).is_greater(3)


func test_every_request_line_names_the_item() -> void:
	for mood in DialogueBank.moods():
		for line in DialogueBank.lines("request", mood):
			assert_str(line).override_failure_message("request line without {item}: %s" % line).contains(DialogueBank.ITEM_TAG)


func test_every_complaint_names_both_items() -> void:
	for mood in Array(DialogueBank.moods()) + [DialogueBank.ANY]:
		for line in DialogueBank.lines("request_wrong", mood):
			assert_str(line).override_failure_message("complaint without {item}: %s" % line).contains(DialogueBank.ITEM_TAG)
			assert_str(line).override_failure_message("complaint without {given}: %s" % line).contains(DialogueBank.GIVEN_TAG)


func test_the_item_is_named_in_its_colour() -> void:
	var line = DialogueBank.item_line("Some {item}, please", "milk")
	var tag = DialogueBank.item_tag("milk")
	assert_str(line).is_equal("Some %s, please" % tag)
	assert_str(tag).contains(UiPalette.ITEM_DRINK.to_html(false))
	assert_str(DialogueBank.item_tag("red_chips")).contains(UiPalette.ITEM_FOOD.to_html(false))
	assert_str(DialogueBank.item_tag("food")).contains(UiPalette.ITEM_FOOD.to_html(false))
	assert_str(SpeechBubble.plain_text(line)).is_equal("Some Milk, please")
	var wrong = DialogueBank.item_line("{item}, not {given}!", "milk", "red_chips")
	assert_str(SpeechBubble.plain_text(wrong)).is_equal("Milk, not Red Chips!")
	if DialogueBank.ITEM_BOLD:
		assert_str(tag).starts_with("[b]")


func test_lines_have_no_stray_brackets() -> void:
	# a "[" in a line would be read as BBCode by the speech bubble
	for situation in DialogueBank.situations():
		for mood in Array(DialogueBank.moods()) + [DialogueBank.ANY]:
			for line in DialogueBank.lines(situation, mood):
				assert_bool(line.contains("[") or line.contains("]")) \
						.override_failure_message("bracket in %s/%s: %s" % [situation, mood, line]).is_false()
