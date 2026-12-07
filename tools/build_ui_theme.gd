extends SceneTree
## Tool: rebuilds the UI themes (the pixel one at UiTheme.THEME_PATH, the classic one at UiTheme.CLASSIC_PATH)
## from UiPalette through UiTheme.build(). Run it after changing UiPalette or UiTheme, from the project folder:
##   godot --headless --path . --script res://tools/build_ui_theme.gd


# Called when the script starts.
func _init() -> void:
	DirAccess.make_dir_recursive_absolute(UiTheme.THEME_PATH.get_base_dir())
	for pixel in [true, false]:
		var path: String = UiTheme.THEME_PATH if pixel else UiTheme.CLASSIC_PATH
		var err: Error = ResourceSaver.save(UiTheme.build(pixel), path)
		if err != OK:
			push_error("Couldn't save %s: %s" % [path, error_string(err)])
			quit(1)
			return
		print("Saved ", path)
	quit()
