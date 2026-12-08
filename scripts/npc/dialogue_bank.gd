class_name DialogueBank
extends RefCounted
## Everything NPC passengers say, read once from a JSON file (data/dialogue/passenger_lines.json) so lines can be
## written and generated without touching code.
## Lines are grouped by situation (boarding, seated, stare, request...) and then by mood. Every passenger has one
## mood for the whole game (pick_mood, weighted by the file's "mood_weights"), so they keep a personality; a mood
## without lines for a situation falls back to that situation's "any" lines.
## Request lines carry {item}, which item_line() swaps for the item's name in its colour (BBCode for the bubble).
## Everything here is static: the file is read the first time it is needed and kept.

# Declaring Default/Const variables
const PATH := "res://data/dialogue/passenger_lines.json" # the lines
const ANY := "any" # the lines every mood may say
const ITEM_TAG := "{item}" # where a request line names the item
const ITEM_BOLD := true # the item name in bold too (the pixel font's bold is harder to read; false keeps it colour only)

# Declaring tracking variables
static var _lines: Dictionary = {} # situation -> mood -> Array of lines
static var _weights: Dictionary = {} # mood -> how likely a passenger gets it
static var _loaded: bool = false # true once the file has been read


static func moods() -> PackedStringArray:
	## This function gives every mood a passenger can have
	_load()
	return PackedStringArray(_weights.keys())


static func pick_mood() -> String:
	## This function picks a mood for a new passenger, the likelier moods more often
	_load()
	var total = 0.0
	for mood in _weights:
		total += _weights[mood]
	var roll = randf() * total
	for mood in _weights:
		roll -= _weights[mood]
		if roll < 0.0:
			return mood
	# Guard case for rounding (or no moods at all)
	return _weights.keys().back() if not _weights.is_empty() else ANY


static func lines(situation: String, mood: String) -> Array:
	## This function gives every line a passenger of a mood could say in a situation (their mood's, else "any")
	# situation: like "seated" or "stare"
	# mood: like "friendly" ("" or "any" for the shared lines)
	_load()
	var by_mood: Dictionary = _lines.get(situation, {})
	var own: Array = by_mood.get(mood, [])
	return own if not own.is_empty() else by_mood.get(ANY, [])


static func pick(situation: String, mood: String) -> String:
	## This function picks one line for a passenger of a mood in a situation ("" if there are none)
	# situation: like "seated" or "stare"
	# mood: their mood
	var choices = lines(situation, mood)
	return choices.pick_random() if not choices.is_empty() else ""


static func item_line(line: String, item: String) -> String:
	## This function names the item in a request line, in its colour (and bold), as BBCode for the speech bubble
	# line: a request line with {item} in it
	# item: like "food" or "water"
	return line.replace(ITEM_TAG, item_tag(item))


static func item_tag(item: String) -> String:
	## This function gives an item's name in its colour (and bold), as BBCode
	# item: like "food" or "water"
	var tag = "[color=#%s]%s[/color]" % [UiPalette.item_color(item).to_html(false), item]
	return "[b]%s[/b]" % tag if ITEM_BOLD else tag


static func situations() -> PackedStringArray:
	## This function gives every situation the file has lines for
	_load()
	return PackedStringArray(_lines.keys())


static func _load() -> void:
	## This function reads the lines file the first time anything asks
	# Guard case for having read it already
	if _loaded:
		return
	_loaded = true
	var json := load(PATH) as JSON
	# Guard case for a missing or broken file: passengers just say nothing
	if json == null or not json.data is Dictionary:
		push_error("DialogueBank: could not read %s" % PATH)
		return
	_lines = json.data.get("lines", {})
	_weights = json.data.get("mood_weights", {})
