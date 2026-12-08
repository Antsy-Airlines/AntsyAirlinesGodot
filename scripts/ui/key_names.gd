class_name KeyNames
extends RefCounted
## Names of the keys bound to input actions, for prompts and the controls list ("SPACE", "E", "WASD").
## Read from the InputMap, so the text stays right if a binding changes.


static func of(action: StringName, fallback: String = "?") -> String:
	## This function gives the name of the first key bound to an action, upper case, like "SPACE"
	# action: the input action, like &"interact"
	# fallback: the text when the action has no key
	# Guard case for an action the project doesn't have
	if not InputMap.has_action(action):
		return fallback
	for event in InputMap.action_get_events(action):
		var key := event as InputEventKey
		if key != null:
			var code := key.keycode if key.keycode != KEY_NONE else key.physical_keycode
			return OS.get_keycode_string(code).to_upper()
	return fallback


static func joined(actions: Array[StringName]) -> String:
	## This function gives several actions' keys run together, like "WASD" for the four move actions
	# actions: the input actions, in order
	var text := ""
	for action in actions:
		text += of(action)
	return text
