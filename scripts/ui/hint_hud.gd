extends CanvasLayer
## First-time hints: one short line at the top of the screen when a phase starts, so a new player knows what the
## phase is about (loading the cargo, then keeping the plane in one piece). Each hint shows once per airport and
## fades out after a while. The alert list (alert_hud.gd) explains each problem as it happens.

# Declaring Default/Const variables
const HudStyle := preload("res://scripts/ui/hud_style.gd") # the HUD look
const SHOW_TIME := 10.0 # seconds a hint stays up
const FADE_TIME := 0.6 # seconds to fade in or out
const LOADING_HINT := "Carry the crates into the plane before the timer runs out.\nHEAVY crates need two players. The cockpit lever leaves early."
const FLYING_HINT := "Keep the plane in one piece and the passengers happy.\nProblems show up in the top right: split up and fix them."

@export var takeoff: Node # which phase the plane is in

# Declaring tracking variables
var _sign: PanelContainer # the overhead sign the hint is on, with a seatbelt-sign icon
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
		_sign.visible = false
		return
	_sign.visible = true
	if takeoff.phase == takeoff.Phase.PARKED:
		show_hint(LOADING_HINT)
	elif takeoff.phase == takeoff.Phase.FLYING:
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
	_tween.tween_property(_sign, "modulate:a", 1.0, FADE_TIME)
	_tween.tween_interval(SHOW_TIME)
	_tween.tween_property(_sign, "modulate:a", 0.0, FADE_TIME)


func _cutscene_playing() -> bool:
	## This function says if a cinematic has the screen right now
	var director = get_parent().get_node_or_null("CutsceneRuntime/CutsceneDirector")
	return director != null and director.playing


func showing() -> String:
	## This function gives the hint on screen right now ("" if none)
	return _label.text if _sign.modulate.a > 0.0 else ""


func _build() -> void:
	## This function builds the hint: a lit overhead sign low in the middle of the screen, like the seatbelt sign
	_sign = PanelContainer.new()
	_sign.add_theme_stylebox_override("panel", HudStyle.board_panel())
	_sign.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_sign.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_sign.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_sign.offset_left = -330.0
	_sign.offset_right = 330.0
	_sign.offset_top = -200.0 # low on the screen, above the "Press E" prompt, so it covers neither the view nor the panels
	_sign.offset_bottom = -124.0
	_sign.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sign.modulate.a = 0.0
	_sign.add_to_group("hud_panel") # edge arrows keep clear of it
	add_child(_sign)

	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sign.add_child(row)
	var seatbelt = HudStyle.icon_rect("seatbelt", 40.0, HudStyle.AMBER)
	seatbelt.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(seatbelt)

	_label = HudStyle.label("", 18, HudStyle.TEXT)
	_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(_label)
