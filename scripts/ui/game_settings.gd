extends Node
## Game settings (autoload "GameSettings"): mouse sensitivity, master / music / effects volume and fullscreen.
## They load from user://settings.cfg at start, apply straight away, and save whenever they change.
## make_panel() builds the settings window used by the title screen and the in-game Esc menu.

signal changed # a setting changed (already applied and saved)

# Declaring Default/Const variables
const SAVE_PATH := "user://settings.cfg"
const PANEL_STYLE := preload("res://scenes/ui/hud_panel_style.tres")
const TITLE_COLOR := Color(0.98, 0.66, 0.22) # the HUD amber
const MIN_SENSITIVITY := 0.25
const MAX_SENSITIVITY := 3.0

# Declaring tracking variables
var sensitivity: float = 1.0 # times the camera's own mouse sensitivity
var master_volume: float = 1.0 # 0 to 1
var music_volume: float = 1.0 # 0 to 1, under master
var sfx_volume: float = 1.0 # 0 to 1, under master
var fullscreen: bool = false
var save_path: String = SAVE_PATH # tests point this somewhere else


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	load_settings()
	apply()


func load_settings() -> void:
	## This function reads the settings file, keeping defaults for anything missing
	var cfg = ConfigFile.new()
	if cfg.load(save_path) != OK:
		return
	sensitivity = clampf(float(cfg.get_value("controls", "sensitivity", sensitivity)), MIN_SENSITIVITY, MAX_SENSITIVITY)
	master_volume = clampf(float(cfg.get_value("audio", "master", master_volume)), 0.0, 1.0)
	music_volume = clampf(float(cfg.get_value("audio", "music", music_volume)), 0.0, 1.0)
	sfx_volume = clampf(float(cfg.get_value("audio", "sfx", sfx_volume)), 0.0, 1.0)
	fullscreen = bool(cfg.get_value("video", "fullscreen", fullscreen))


func save_settings() -> void:
	## This function writes the settings file
	var cfg = ConfigFile.new()
	cfg.set_value("controls", "sensitivity", sensitivity)
	cfg.set_value("audio", "master", master_volume)
	cfg.set_value("audio", "music", music_volume)
	cfg.set_value("audio", "sfx", sfx_volume)
	cfg.set_value("video", "fullscreen", fullscreen)
	cfg.save(save_path)


func apply() -> void:
	## This function puts the settings into effect: bus volumes and the window mode
	_set_bus("Master", master_volume)
	_set_bus("Music", music_volume)
	_set_bus("SFX", sfx_volume)
	# Guard case for a server or a test run, which has no window to change
	if DisplayServer.get_name() == "headless" or HighLevelNetworkHandler.is_server_launch():
		return
	var mode = DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != mode and not (mode == DisplayServer.WINDOW_MODE_WINDOWED and DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_MAXIMIZED):
		DisplayServer.window_set_mode(mode)


func set_value(key: String, value: Variant) -> void:
	## This function changes one setting, applies it and saves
	# key: "sensitivity", "master_volume", "music_volume", "sfx_volume" or "fullscreen"
	match key:
		"sensitivity": sensitivity = clampf(float(value), MIN_SENSITIVITY, MAX_SENSITIVITY)
		"master_volume": master_volume = clampf(float(value), 0.0, 1.0)
		"music_volume": music_volume = clampf(float(value), 0.0, 1.0)
		"sfx_volume": sfx_volume = clampf(float(value), 0.0, 1.0)
		"fullscreen": fullscreen = bool(value)
		_:
			push_warning("No setting called %s" % key)
			return
	apply()
	save_settings()
	changed.emit()


static func _set_bus(bus_name: String, volume: float) -> void:
	## This function sets a bus to a 0 to 1 volume (0 mutes it)
	var index = AudioServer.get_bus_index(bus_name)
	if index == -1:
		return
	AudioServer.set_bus_mute(index, volume <= 0.001)
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(volume, 0.001)))


# ---------------- the settings window ----------------

func make_panel() -> Control:
	## This function builds a settings window (a full-screen dim with a card in the middle); free it to close it.
	## It emits tree_exited when closed with its Done button.
	var root = Control.new()
	root.name = "SettingsPanel"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP

	var dim = ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)

	var center = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)

	var card = PanelContainer.new()
	var style = PANEL_STYLE.duplicate()
	if style is StyleBoxFlat:
		style.bg_color.a = 0.98 # solid, so the screen behind doesn't show through the sliders
		style.content_margin_left = 22.0
		style.content_margin_right = 22.0
		style.content_margin_top = 16.0
		style.content_margin_bottom = 16.0
	card.add_theme_stylebox_override("panel", style)
	center.add_child(card)

	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	box.custom_minimum_size = Vector2(360, 0)
	card.add_child(box)

	var title = Label.new()
	title.text = "Settings"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", TITLE_COLOR)
	box.add_child(title)

	_add_slider(box, "Mouse sensitivity", "sensitivity", MIN_SENSITIVITY, MAX_SENSITIVITY, sensitivity, "%.2fx")
	_add_slider(box, "Master volume", "master_volume", 0.0, 1.0, master_volume, "%d%%", true)
	_add_slider(box, "Music volume", "music_volume", 0.0, 1.0, music_volume, "%d%%", true)
	_add_slider(box, "Effects volume", "sfx_volume", 0.0, 1.0, sfx_volume, "%d%%", true)

	var full = CheckButton.new()
	full.name = "Fullscreen"
	full.text = "Fullscreen"
	full.button_pressed = fullscreen
	full.toggled.connect(func(on): set_value("fullscreen", on))
	box.add_child(full)

	var done = Button.new()
	done.name = "Done"
	done.text = "Done"
	done.add_theme_font_size_override("font_size", 18)
	done.pressed.connect(root.queue_free)
	box.add_child(done)
	return root


func _add_slider(box: VBoxContainer, label_text: String, key: String, low: float, high: float, value: float, fmt: String, percent: bool = false) -> void:
	## This function adds one labelled slider that changes a setting as it moves
	var row = HBoxContainer.new()
	box.add_child(row)
	var label = Label.new()
	label.text = label_text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var readout = Label.new()
	row.add_child(readout)

	var slider = HSlider.new()
	slider.name = key
	slider.min_value = low
	slider.max_value = high
	slider.step = 0.01
	slider.value = value
	slider.custom_minimum_size = Vector2(340, 20)
	var show = func(v: float): readout.text = fmt % (roundi(v * 100.0) if percent else v)
	show.call(value)
	slider.value_changed.connect(func(v):
		show.call(v)
		set_value(key, v))
	box.add_child(slider)
