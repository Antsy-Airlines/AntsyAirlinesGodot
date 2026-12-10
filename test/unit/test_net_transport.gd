extends GdUnitTestSuite
## Connections on every platform: NetTransport picks WebSocket unless ENet is asked for, builds ws:// and wss://
## addresses, probes TCP ports, and a real WebSocket server and player can connect on this computer.

# Declaring Default/Const variables
const TEST_PORT := 42175 # away from the desk (42069), rooms (42070-42089) and the net suite (42150-42160)
const CONNECT_WAIT := 3000 # ms a loopback connection gets to finish


func test_websocket_is_the_default() -> void:
	# no --transport and no ANTSY_TRANSPORT in a test run, so desktop and browser players match
	assert_int(NetTransport.kind()).is_equal(NetTransport.Kind.WEBSOCKET)
	assert_bool(Platform.is_web()).is_false()


func test_url_plain_and_secure() -> void:
	assert_str(NetTransport.url("example.com", 42069, false)).is_equal("ws://example.com:42069")
	assert_str(NetTransport.url("example.com", 42070, true)).is_equal("wss://example.com:42070")


func test_url_brackets_ipv6() -> void:
	assert_str(NetTransport.url("::1", 42069, false)).is_equal("ws://[::1]:42069")
	assert_str(NetTransport.url("[::1]", 42069, false)).is_equal("ws://[::1]:42069") # already bracketed


func test_internet_servers_use_tls_local_ones_do_not() -> void:
	assert_bool(NetTransport.wants_tls("play.rdor.net")).is_true()
	assert_bool(NetTransport.wants_tls("3.19.141.20")).is_true()
	for local in ["localhost", "127.0.0.1", "::1", "[::1]", "192.168.1.20", "10.0.0.5", "172.16.0.1", "172.31.9.9"]:
		assert_bool(NetTransport.wants_tls(local)).override_failure_message(local).is_false()
	assert_bool(NetTransport.wants_tls("172.32.0.1")).is_true() # outside the private range
	assert_bool(Platform.page_is_secure()).is_false()
	assert_str(Platform.page_param("host")).is_empty()


func test_can_bind_sees_a_tcp_port_in_use() -> void:
	var holder := TCPServer.new()
	assert_int(holder.listen(TEST_PORT)).is_equal(OK)
	assert_bool(NetTransport.can_bind(TEST_PORT)).is_false()
	holder.stop()
	assert_bool(NetTransport.can_bind(TEST_PORT)).is_true()


func test_missing_certificate_refuses_to_listen() -> void:
	# a server told to use TLS must not quietly fall back to plain ws://
	var tls = NetTransport._server_tls("user://no_such_cert.pem", "user://no_such_key.pem")
	assert_object(tls).is_null()


func test_websocket_server_and_player_connect() -> void:
	var opened: Array = NetTransport.listen(TEST_PORT)
	assert_int(opened[1]).is_equal(OK)
	var server: MultiplayerPeer = opened[0]
	assert_object(server).is_instanceof(WebSocketMultiplayerPeer)

	var dialed: Array = NetTransport.dial("127.0.0.1", TEST_PORT)
	assert_int(dialed[1]).is_equal(OK)
	var client: MultiplayerPeer = dialed[0]

	# polling both ends until the handshake is done
	var waited := 0
	while client.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED and waited < CONNECT_WAIT:
		server.poll()
		client.poll()
		await await_millis(20)
		waited += 20
	assert_int(client.get_connection_status()).is_equal(MultiplayerPeer.CONNECTION_CONNECTED)

	# the server pings its players (only the server end does)
	server.poll()
	var player_id: int = client.get_unique_id()
	NetTransport.keep_alive(server, player_id)
	assert_float((server as WebSocketMultiplayerPeer).get_peer(player_id).heartbeat_interval) \
		.is_equal(NetTransport.HEARTBEAT)

	client.close()
	server.close()
