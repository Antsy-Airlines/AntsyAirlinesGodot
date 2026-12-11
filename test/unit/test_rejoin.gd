extends GdUnitTestSuite
## Rejoining a lobby (a hidden browser tab, a dropped connection), on the server side without a network: a leaving
## player is remembered by their rejoin key, and joining again with it gives back their name, slot and saved state
## under the new peer id, while an unknown key makes a new player. Players the server stops hearing from are dropped.
## A direct call has sender id 0, so the joining "peer" here is 0.

# Declaring tracking variables
var _net # the HighLevelNetworkHandler autoload
var _left: Array = [] # ids player_left reported


func before_test() -> void:
	_net = HighLevelNetworkHandler
	_left = []
	_net.player_left.connect(_on_left)


func after_test() -> void:
	_net.player_left.disconnect(_on_left)
	_net._names.clear()
	_net._slots.clear()
	_net._keys.clear()
	_net._heard.clear()
	_net._away.clear()
	_net._returning.clear()
	_net.host_id = 0
	_net.player_count = 0
	_net.room_code = ""
	_net.my_slot = 0
	_net.rejoin_key = ""
	_net._in_lobby = false
	await await_idle_frame()


func _on_left(id: int) -> void:
	## This function notes a player leaving, and saves something for them like a system would
	# id: who left
	_left.append(id)
	_net.remember(id, "wallet", [500, ["pilot"], 120])


func _seat(id: int, user_name: String, slot: int, key: String) -> void:
	## This function puts a player in the room as if they had joined
	# id: their peer id
	# user_name: their name
	# slot: their spawn slot
	# key: their rejoin key
	_net._names[id] = user_name
	_net._slots[id] = slot
	_net._keys[id] = key


func test_a_leaving_player_is_remembered_by_their_key() -> void:
	_seat(7, "Ralph", 2, "abc")
	_net._on_peer_disconnected(7)
	assert_array(_left).is_equal([7])
	assert_bool(_net._names.has(7)).is_false()
	assert_dict(_net._away["abc"]).is_equal({"name": "Ralph", "slot": 2, "data": {"wallet": [500, ["pilot"], 120]}})


func test_rejoining_with_the_key_gives_back_name_slot_and_state() -> void:
	_seat(7, "Ralph", 2, "abc")
	_net._on_peer_disconnected(7)

	_net._request_join("Ralph", "abc")
	assert_str(_net._names[0]).is_equal("Ralph")
	assert_int(_net._slots[0]).is_equal(2)
	assert_str(_net._keys[0]).is_equal("abc")
	assert_array(_net.recall(0, "wallet")).is_equal([500, ["pilot"], 120])
	assert_bool(_net._away.has("abc")).is_false() # used up
	assert_str(_net.rejoin_key).is_equal("abc") # the player was told their key again


func test_rejoining_while_the_old_connection_lingers_replaces_it() -> void:
	_seat(7, "Ralph", 2, "abc")
	_seat(8, "Kush", 0, "def")

	# the server hasn't noticed peer 7 is gone; the same player joins again with their key
	_net._request_join("Ralph", "abc")
	assert_array(_left).is_equal([7])
	assert_str(_net._names[0]).is_equal("Ralph") # not "Ralph 2"
	assert_int(_net._slots[0]).is_equal(2)
	assert_array(_net.recall(0, "wallet")).is_equal([500, ["pilot"], 120])
	assert_int(_net._names.size()).is_equal(2)


func test_an_unknown_key_is_a_new_player_with_a_new_key() -> void:
	_net._request_join("Aseel", "not-a-key")
	assert_str(_net._names[0]).is_equal("Aseel")
	assert_str(_net._keys[0]).is_not_equal("not-a-key")
	assert_int(_net._keys[0].length()).is_equal(_net.KEY_BYTES * 2)
	assert_object(_net.recall(0, "wallet")).is_null()


func test_a_taken_slot_is_not_given_back() -> void:
	_seat(7, "Ralph", 2, "abc")
	_net._on_peer_disconnected(7)
	_seat(9, "Matt", 2, "ghi") # someone else got slot 2 meanwhile

	_net._request_join("Ralph", "abc")
	assert_int(_net._slots[0]).is_not_equal(2)


func test_players_the_server_stops_hearing_from_are_dropped() -> void:
	_seat(7, "Ralph", 2, "abc")
	_seat(8, "Kush", 0, "def")
	var now := Time.get_ticks_msec()
	_net._heard[7] = now - int(_net.SILENT_DROP * 1000.0) - 1000 # quiet too long
	_net._heard[8] = now

	_net._drop_silent()
	assert_array(_left).is_equal([7])
	assert_bool(_net._names.has(7)).is_false()
	assert_bool(_net._names.has(8)).is_true()
	assert_bool(_net._away.has("abc")).is_true() # they can still rejoin


func test_a_heartbeat_only_counts_for_players_who_joined() -> void:
	_net._request_heartbeat() # sender 0, who never joined
	assert_bool(_net._heard.has(0)).is_false()
	_seat(0, "Ralph", 0, "abc")
	_net._request_heartbeat()
	assert_bool(_net._heard.has(0)).is_true()


func test_the_away_list_keeps_only_the_newest() -> void:
	for i in _net.AWAY_KEEP + 3:
		_seat(100 + i, "P%d" % i, 0, "k%d" % i)
		_net._on_peer_disconnected(100 + i)
	assert_int(_net._away.size()).is_equal(_net.AWAY_KEEP)
	assert_bool(_net._away.has("k0")).is_false()
	assert_bool(_net._away.has("k%d" % (_net.AWAY_KEEP + 2))).is_true()


func test_desktop_never_counts_a_hidden_page() -> void:
	assert_float(Platform.take_hidden_seconds()).is_equal(0.0)
