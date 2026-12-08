extends GdUnitTestSuite
## Singleplayer end to end, with no connection: the real lobby scene starts offline, we join ourselves
## as the host through the same server path a client uses, our player spawns, and Start loads the airport.

# Getting References for the scenes under test
const LobbyScene := preload("res://scenes/levels/lobby.tscn") # the scene the title screen sends us to

# Declaring tracking variables
var _lobby: Node3D # the lobby made for the current test
var _old_scene: Node # the current scene before the test, put back after
var _saved_user: String = "" # the username in the autoload before the test


func before_test() -> void:
	_saved_user = HighLevelNetworkHandler.username
	HighLevelNetworkHandler.username = "Solo"
	HighLevelNetworkHandler.is_singleplayer = true # what the title screen's Singleplayer button sets

	# the lobby as the current scene, like SceneTransition leaves it
	_old_scene = get_tree().current_scene
	_lobby = LobbyScene.instantiate()
	get_tree().root.add_child(_lobby)
	get_tree().current_scene = _lobby
	await await_millis(300) # the self-join and the spawn are deferred


func after_test() -> void:
	# undoing what the singleplayer server set up, without the scene change _back_to_title would do
	var net = HighLevelNetworkHandler
	net.is_singleplayer = false
	net.is_started = false
	net.host_id = 0
	net.player_count = 0
	net.my_slot = 0
	net.room_code = ""
	net._names.clear()
	net._slots.clear()
	net.username = _saved_user

	get_tree().current_scene = _old_scene
	_lobby.queue_free()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await await_idle_frame()


func test_we_join_ourselves_as_the_host_with_no_connection() -> void:
	var net = HighLevelNetworkHandler
	# no socket at all: we are peer 1 on an offline peer, and the server
	assert_object(net.peer).is_null()
	assert_bool(multiplayer.multiplayer_peer is OfflineMultiplayerPeer).is_true()
	assert_bool(multiplayer.is_server()).is_true()

	# the join went through the server's checks: we are the host, alone, with no code to share
	assert_bool(net.is_host()).is_true()
	assert_int(net.player_count).is_equal(1)
	assert_int(net.my_slot).is_equal(0)
	assert_str(net.room_code).is_empty()

	# our player spawned like a multiplayer one, named by our peer id
	var me = _lobby.get_node_or_null("1")
	assert_object(me).is_not_null()
	assert_str(me.username).is_equal("Solo")


func test_start_loads_the_airport() -> void:
	HighLevelNetworkHandler.request_start()
	await await_millis(300)

	assert_bool(HighLevelNetworkHandler.is_started).is_true()
	assert_object(_lobby._airport).is_not_null()
	assert_object(_lobby.get_node_or_null("1")).is_not_null() # our player came along
