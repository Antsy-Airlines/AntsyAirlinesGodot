class_name Platform
extends RefCounted
## What the computer running the game can do, so gameplay code never checks OS feature tags itself.
## The browser build ("web" feature) has no processes, no raw sockets and no quitting, and reads its settings
## from the page address (?host=...) instead of the command line.
## Copying text goes through copy_text: in a browser the game usually runs in an iframe (itch.io) that may not use the
## clipboard API, so it copies the old way (a hidden text box and the "copy" command), which iframes may still do.

# Declaring Default/Const variables
const COPY_JS := """(function (text) {
	try {
		var box = document.createElement('textarea');
		box.value = text;
		box.setAttribute('readonly', '');
		box.style.position = 'fixed';
		box.style.opacity = '0';
		document.body.appendChild(box);
		box.select();
		var copied = document.execCommand('copy');
		document.body.removeChild(box);
		var canvas = document.getElementById('canvas') || document.querySelector('canvas');
		if (canvas) { canvas.focus(); }
		return copied;
	} catch (error) {
		return false;
	}
})(%s)""" # copies %s (a JSON string) through a hidden text box, gives the keyboard back to the game, says if it worked


static func is_web() -> bool:
	## This function says if the game runs in a browser (the Web export)
	return OS.has_feature("web")


static func can_quit() -> bool:
	## This function says if a Quit button makes sense (a browser tab can't close itself)
	return not is_web()


static func copy_text(text: String) -> bool:
	## This function puts text on the clipboard and says if it got there (a browser may refuse; desktop always works)
	# text: what to copy, like the lobby code
	# Guard case for desktop builds, where Godot's own clipboard always works
	if not is_web():
		DisplayServer.clipboard_set(text)
		return true

	# the old way first: it works in an itch.io iframe, where the clipboard API is usually blocked
	var copied = JavaScriptBridge.eval(COPY_JS % JSON.stringify(text), true)
	if copied == true:
		return true

	# a last try through the clipboard API (works on a page of its own); it can't tell us if it worked
	DisplayServer.clipboard_set(text)
	return false


static func page_param(key: String) -> String:
	## This function reads ?key=value from the page address in a browser ("" if missing, or outside a browser)
	# key: the query parameter's name, like "host"
	# Guard case for desktop builds, which have no page
	if not is_web():
		return ""
	var js := "new URLSearchParams(window.location.search).get(%s) || ''" % JSON.stringify(key)
	var value = JavaScriptBridge.eval(js, true)
	return str(value) if value != null else ""


static func page_is_secure() -> bool:
	## This function says if the browser page was loaded over https (it may then only open wss:// connections)
	# Guard case for desktop builds, which have no page
	if not is_web():
		return false
	return str(JavaScriptBridge.eval("window.location.protocol", true)) == "https:"
