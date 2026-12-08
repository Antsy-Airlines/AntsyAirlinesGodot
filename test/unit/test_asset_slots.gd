extends GdUnitTestSuite
## Asset slots: Sfx sound slots stay silent until their file exists and play once it does, and PropVisual keeps
## its placeholder until a model exists and shows the model once it does. Every UI button clicks once when pressed.

# Getting References for the scenes under test
const FIXTURE_DIR := "res://test/fixtures/sfx" # holds test_beep.wav, a tiny tone
const MODEL_DIR := "res://assets/terrain" # holds mountain3D.glb, a model that is always in the repo
const LightCrate := preload("res://scenes/props/cargo_crate.tscn") # crate with a PropVisual around its meshes

# Declaring tracking variables
var _root: Node3D # holds what each test adds, freed after it


func before_test() -> void:
	_root = Node3D.new()
	get_tree().root.add_child(_root)


func after_test() -> void:
	Sfx.base_dir = Sfx.BASE_DIR
	_root.free()
	await await_idle_frame()


# ---------------- Sfx ----------------

func test_a_missing_slot_plays_nothing() -> void:
	Sfx.base_dir = FIXTURE_DIR
	assert_bool(Sfx.has_slot(&"no_such_sound")).is_false()
	assert_object(Sfx.play(&"no_such_sound", Vector3.ZERO)).is_null()
	assert_object(Sfx.play_ui(&"no_such_sound")).is_null()
	assert_object(Sfx.loop(&"no_such_sound", _root)).is_null()
	Sfx.stop(null) # stopping a loop that never started is fine
	assert_int(_root.get_child_count()).is_equal(0)


func test_a_slot_with_a_file_plays() -> void:
	Sfx.base_dir = FIXTURE_DIR
	assert_bool(Sfx.has_slot(&"test_beep")).is_true()

	var at = Vector3(3, 1, -2)
	var player = Sfx.play(&"test_beep", at)
	assert_object(player).is_not_null()
	assert_object(player.stream).is_not_null()
	assert_vector(player.global_position).is_equal(at)
	assert_object(Sfx.play_ui(&"test_beep")).is_not_null()


func test_a_slot_is_looked_up_in_the_base_dir() -> void:
	# the fixture isn't in assets/sfx, so it is silent there, and changing the folder forgets the old answer
	assert_bool(Sfx.has_slot(&"test_beep")).is_false()
	Sfx.base_dir = FIXTURE_DIR
	assert_bool(Sfx.has_slot(&"test_beep")).is_true()


func test_a_loop_plays_on_its_node_until_stopped() -> void:
	Sfx.base_dir = FIXTURE_DIR
	var player = Sfx.loop(&"test_beep", _root)
	assert_object(player).is_not_null()
	assert_object(player.get_parent()).is_same(_root)

	Sfx.stop(player)
	await await_idle_frame()
	assert_bool(is_instance_valid(player)).is_false()


func test_a_kept_sound_stops_only_while_it_still_plays_its_slot() -> void:
	Sfx.base_dir = FIXTURE_DIR
	var player = Sfx.play_ui(&"test_beep")
	assert_bool(Sfx.is_playing(player, &"test_beep")).is_true()
	assert_bool(Sfx.is_playing(null, &"test_beep")).is_false()

	# another slot's name means the player moved on: it is left alone
	Sfx.stop_if_playing(player, &"no_such_sound")
	assert_bool(player.playing).is_true()

	Sfx.stop_if_playing(player, &"test_beep")
	assert_bool(player.playing).is_false()
	Sfx.stop_if_playing(null, &"test_beep") # a sound that never started is fine


func test_a_fade_out_quiets_stops_and_puts_the_volume_back() -> void:
	# the takeoff roar is long enough to still be playing through the fade
	var player = Sfx.play_ui(&"takeoff", -3.0)
	assert_bool(Sfx.is_playing(player, &"takeoff")).is_true()

	Sfx.fade_out(player, &"takeoff", 0.3)
	await await_millis(150)
	assert_bool(player.playing).is_true()
	assert_float(player.volume_db).is_less(-3.0)

	await await_millis(300)
	assert_bool(player.playing).is_false()
	assert_float(player.volume_db).is_equal(-3.0) # ready for the next sound on this shared player


func test_a_fade_out_leaves_a_player_that_moved_on_alone() -> void:
	var player = Sfx.play_ui(&"takeoff")
	Sfx.fade_out(player, &"takeoff", 0.2)

	# the pool hands the player to another sound mid-fade
	var other: AudioStream = Sfx.stream_for(&"cabin_noise")
	player.stream = other
	player.volume_db = 2.0
	player.play()
	await await_millis(350)
	assert_object(player.stream).is_same(other)
	assert_bool(player.playing).is_true()
	assert_float(player.volume_db).is_equal(2.0)
	player.stop()


func test_every_button_clicks_once_even_after_moving() -> void:
	var button = Button.new()
	_root.add_child(button)
	var click = Sfx._on_button_pressed.bind(button) # what Sfx hooks to the button
	assert_bool(button.pressed.is_connected(click)).is_true()

	# moving it re-adds it to the tree; it must not be hooked up twice
	var other = Control.new()
	_root.add_child(other)
	button.reparent(other)
	var hooks = button.pressed.get_connections().filter(func(c): return c.callable == click)
	assert_int(hooks.size()).is_equal(1)


func test_the_new_slots_have_files() -> void:
	for slot in [&"request_failed", &"electrical_repair", &"flight_success", &"flight_fail", &"plane_impact", &"crash_impact"]:
		assert_bool(Sfx.has_slot(slot)).override_failure_message("no file for %s" % slot).is_true()


func test_the_cabin_noise_is_an_ogg_imported_as_a_loop() -> void:
	var stream = Sfx.stream_for(&"cabin_noise")
	assert_object(stream).is_instanceof(AudioStreamOggVorbis)
	assert_bool(stream.loop).is_true()

# ---------------- PropVisual ----------------

func _visual(prop_name: String, dir: String) -> PropVisual:
	## This function makes a PropVisual with a box placeholder and adds it to the tree
	# prop_name: the model's file name without .glb
	# dir: where to look for it
	var placeholder = MeshInstance3D.new()
	placeholder.mesh = BoxMesh.new()
	var visual = PropVisual.wrap(prop_name, placeholder)
	visual.base_dir = dir
	_root.add_child(visual)
	return visual


func test_prop_keeps_its_placeholder_without_a_model() -> void:
	var visual = _visual("no_such_prop", MODEL_DIR)
	assert_bool(visual.has_model()).is_false()
	assert_int(visual.get_child_count()).is_equal(1)
	assert_bool(visual.get_child(0).visible).is_true()


func test_prop_shows_its_model_when_there_is_one() -> void:
	var visual = _visual("mountain3D", MODEL_DIR)
	assert_bool(visual.has_model()).is_true()
	assert_object(visual.model.get_parent()).is_same(visual)
	assert_bool(visual.get_child(0).visible).is_false() # the placeholder hides
	assert_bool(visual.model.visible).is_true()


func test_crates_show_their_models_at_the_collider_size() -> void:
	for pair in [[LightCrate, "crate", 0.8], [preload("res://scenes/props/heavy_crate.tscn"), "heavy_crate", 1.2]]:
		var crate = pair[0].instantiate()
		_root.add_child(crate)
		var visual: PropVisual = crate.get_node("Visual")
		assert_str(visual.prop_name).is_equal(pair[1])
		assert_bool(visual.has_model()).is_true()
		assert_bool(visual.get_node("Box").visible).is_false() # the placeholder hides
		var shown: AABB = visual.shown_bounds()
		assert_float(shown.size.y).is_equal_approx(pair[2], 0.01) # as tall as the collider box
		assert_object(crate.get_node_or_null("Shape")).is_not_null() # the collider stays outside the visual


func test_food_water_and_toolkit_are_prop_visuals() -> void:
	var made: Array[PropVisual] = [GalleyCounter.make_item("red_chips"), GalleyCounter.make_item("water"), Toolkit.make_case()]
	assert_str(made[0].prop_name).is_equal("red_chips")
	assert_str(made[1].prop_name).is_equal("water")
	assert_str(made[2].prop_name).is_equal("toolkit")
	for visual in made:
		_root.add_child(visual) # freed with the test root
		assert_bool(visual.has_model()).is_true() # assets/props has all three


func test_a_model_is_fitted_inside_its_placeholder() -> void:
	var visual = _visual("mountain3D", MODEL_DIR)
	var room = AABB(Vector3(-0.5, -0.5, -0.5), Vector3.ONE) # the 1 m box placeholder, centred
	var shown = visual.shown_bounds()
	# inside the box (with a hair of rounding), touching it on at least one axis, standing on its bottom, centred
	assert_bool(room.grow(0.001).encloses(shown)).is_true()
	assert_float(maxf(shown.size.x, maxf(shown.size.y, shown.size.z))).is_equal_approx(1.0, 0.001)
	assert_float(shown.position.y).is_equal_approx(-0.5, 0.001)
	assert_float(shown.get_center().x).is_equal_approx(0.0, 0.001)
	assert_float(shown.get_center().z).is_equal_approx(0.0, 0.001)


func test_fit_off_shows_the_model_as_exported() -> void:
	var placeholder = MeshInstance3D.new()
	placeholder.mesh = BoxMesh.new()
	var visual = PropVisual.wrap("mountain3D", placeholder)
	visual.base_dir = MODEL_DIR
	visual.fit = false
	_root.add_child(visual)
	assert_that(visual.model.transform).is_equal(Transform3D.IDENTITY)
