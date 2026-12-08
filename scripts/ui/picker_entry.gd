class_name PickerEntry
extends RefCounted
## One choice in an ItemPicker grid: what it is (id), what its cell says, and how to build the 3D model it shows.
## The picker knows nothing about what the choices mean; whoever opens it builds the entries (the galley from its
## menu, a shop from its stock) and gets the chosen id back through ItemPicker.chosen.

# Declaring tracking variables
var id: String = "" # what ItemPicker.chosen sends back, like "milk"
var label: String = "" # the name under the picture
var detail: String = "" # an optional second line, like a price ("" = none)
var enabled: bool = true # false: shown greyed out and can't be chosen (e.g. too expensive)
var description: String = "" # optional longer text shown under the grid while the cell is pointed at ("" = none)
var good: bool = false # true: the cell has a green border (e.g. an upgrade already owned)
var make_visual: Callable # returns a new Node3D to show, bottom at its origin (a PropVisual frames best)


static func make(entry_id: String, entry_label: String, visual: Callable, entry_detail: String = "", is_enabled: bool = true, entry_description: String = "") -> PickerEntry:
	## This function builds an entry
	# entry_id: what choosing it sends back
	# entry_label: the name under the picture
	# visual: returns a new Node3D to show
	# entry_detail: an optional second line, like a price ("" = none)
	# is_enabled: false to grey it out
	# entry_description: optional longer text shown under the grid while it is pointed at
	var entry = PickerEntry.new()
	entry.id = entry_id
	entry.label = entry_label
	entry.make_visual = visual
	entry.detail = entry_detail
	entry.enabled = is_enabled
	entry.description = entry_description
	return entry
