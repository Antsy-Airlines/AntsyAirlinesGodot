extends GdUnitTestSuite
## World text in the real airport: every floating sign (a billboard WorldLabel: area signs, galley counters, the
## heavy crate tag, the toolkit sign) is sharp, so the pixelated 3D view (PixelView) doesn't break up its letters.

# Getting References for the helpers
const TestWorld := preload("res://test/helpers/test_world.gd") # current scene with the airport

# Declaring tracking variables
var _world # fresh airport for each test


func before_test() -> void:
	_world = TestWorld.new()
	await await_millis(100) # decor and markers are made in _ready, some deferred


func after_test() -> void:
	_world.close()
	await await_idle_frame()


func _labels(node: Node) -> Array:
	## This function lists every WorldLabel under a node
	# node: where to look
	var found = []
	for child in node.find_children("*", "Label3D", true, false):
		if child is WorldLabel:
			found.append(child)
	return found


func test_every_floating_sign_is_sharp() -> void:
	var signs = _labels(_world.airport).filter(func(l): return l.billboard != BaseMaterial3D.BILLBOARD_DISABLED)
	assert_array(signs).is_not_empty()
	for label in signs:
		assert_bool(label.sharp).override_failure_message("%s (\"%s\") is pixelated with the 3D" % [
				_world.airport.get_path_to(label), label.text]).is_true()
		assert_int(label.layers).is_equal(PixelView.SHARP_LAYER)


func test_the_loading_area_and_galley_signs_are_among_them() -> void:
	var texts = _labels(_world.airport).filter(func(l): return l.sharp).map(func(l): return l.text.to_upper())
	assert_bool(texts.any(func(t): return t.contains("HEAVY"))).override_failure_message("no sharp HEAVY tag").is_true()
	assert_bool(texts.any(func(t): return t.contains("TOOLKIT"))).override_failure_message("no sharp TOOLKIT sign").is_true()
