extends CanvasLayer
## First-time hints: one short line at the top of the screen when a phase starts, so a new player knows what the
## phase is about (loading the cargo, then keeping the plane in one piece). Each hint shows once per airport and
## fades out after a while. The alert list (alert_hud.gd) explains each problem as it happens.

# Declaring Default/Const variables
const SHOW_TIME := 10.0 # seconds a hint stays up
const FADE_TIME := 0.6 # seconds to fade in or out
const LOADING_HINT := "Carry the crates into the plane before the timer runs out.\nHEAVY crates need two players. The cockpit lever leaves early."
const FLYING_HINT := "Keep the plane in one piece and the passengers happy.\nProblems show up in the top right: split up and fix them."

@export var takeoff: Takeoff # which phase the plane is in

# Declaring tracking variables
var _label: Label # the hint
var _shown: Array[String] = [] # hints already shown
var _tween: Tween # the fade


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# the server has no screen
	if HighLevelNetworkHandler.is_server_launch():
		set_process(false) # _process would still run once before the free, with nothing built
		queue_free()
		return
	layer = 5
	_build()


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(_delta: float) -> void:
	# Guard case for no takeoff to follow, or a cinematic playing (the hint waits until it is over)
	if takeoff == null or _cutscene_playing():
		_label.visible = false
		return
	_label.visible = true
	if takeoff.phase == Takeoff.Phase.PARKED:
		show_hint(LOADING_HINT)
	elif takeoff.phase == Takeoff.Phase.FLYING:
		show_hint(FLYING_HINT)


func show_hint(text: String) -> void:
	## This function shows a hint once: fades it in, keeps it up for SHOW_TIME, fades it out
	# text: the hint
	# Guard case for a hint already shown
	if _shown.has(text):
		return
	_shown.append(text)

	_label.text = text
	if _tween != null:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(_label, "modulate:a", 1.0, FADE_TIME)
	_tween.tween_interval(SHOW_TIME)
	_tween.tween_property(_label, "modulate:a", 0.0, FADE_TIME)


func _cutscene_playing() -> bool:
	## This function says if a cinematic has the screen right now
	var director = get_parent().get_node_or_null("CutsceneRuntime/CutsceneDirector")
	return director != null and director.playing


func showing() -> String:
	## This function gives the hint on screen right now ("" if none)
	return _label.text if _label.modulate.a > 0.0 else ""


func _build() -> void:
	## This function builds the hint line at the top middle of the screen
	_label = Label.new()
	_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_label.offset_left = -420.0
	_label.offset_right = 420.0
	_label.offset_top = -190.0 # low on the screen, above the "Press E" prompt, so it covers neither the view nor the panels
	_label.offset_bottom = -130.0
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size", 20)
	_label.add_theme_color_override("font_color", Color(1.0, 0.95, 0.85))
	_label.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.08))
	_label.add_theme_constant_override("outline_size", 8)
	_label.modulate.a = 0.0
	add_child(_label)
