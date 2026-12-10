class_name NetTransport
extends RefCounted
## Makes the connections the game uses (front desk, rooms, players), so every platform talks the same way.
## WebSocket by default everywhere: browsers can't use UDP (ENet), and desktop players must reach the same servers.
## ENet stays available with --transport=enet (or ANTSY_TRANSPORT=enet) on desktop, for LAN tests; server and
## players must then all use it. Browsers always use WebSocket.
## Encryption (wss://): a server given --tls-cert=<file> and --tls-key=<file> (or ANTSY_TLS_CERT / ANTSY_TLS_KEY)
## listens with TLS. Players use wss:// for internet servers and plain ws:// for this computer or the LAN
## (--tls / --no-tls or ANTSY_TLS=1/0 override that); a web page that came over https always uses wss://.

enum Kind { WEBSOCKET, ENET }

# Declaring Default/Const variables
const HANDSHAKE_TIMEOUT := 5.0 # seconds a new WebSocket connection gets to finish its handshake
const BUFFER_SIZE := 1 << 20 # bytes buffered each way per WebSocket connection (late-join snapshots can be big)
const MAX_QUEUED := 4096 # WebSocket messages queued each way before more are refused
const HEARTBEAT := 10.0 # seconds between the server's WebSocket pings (keeps idle links open through proxies)
const DROP_AFTER_MIN := 20000 # ms a quiet ENet connection is always kept (ENet's default 5 s drops players whose game froze
								# for a moment: a window being dragged on Windows, a slow first load, a laptop hitch)
const DROP_AFTER_MAX := 40000 # ms after which a quiet ENet connection is dropped for sure


static func kind() -> Kind:
	## This function says which connection type this game uses (WebSocket unless ENet was asked for on desktop)
	# Guard case for browsers, which only have WebSocket
	if Platform.is_web():
		return Kind.WEBSOCKET
	var wanted := _setting("--transport=", "ANTSY_TRANSPORT").to_lower()
	return Kind.ENET if wanted == "enet" else Kind.WEBSOCKET


static func kind_name() -> String:
	## This function gives the connection type in words, for logs
	return "ENet (UDP)" if kind() == Kind.ENET else "WebSocket (TCP)"


static func listen(port: int) -> Array:
	## This function opens a server on a port and gives back [peer, error] (peer is null if it failed)
	# port: the port to listen on
	if kind() == Kind.ENET:
		var enet := ENetMultiplayerPeer.new()
		var enet_err := enet.create_server(port)
		return [enet if enet_err == OK else null, enet_err]

	# a certificate makes it wss://, no certificate plain ws://
	var tls: TLSOptions = null
	var cert_path := _setting("--tls-cert=", "ANTSY_TLS_CERT")
	if cert_path != "":
		tls = _server_tls(cert_path, _setting("--tls-key=", "ANTSY_TLS_KEY"))
		# Guard case for a certificate that can't be read: better to refuse than to listen without it
		if tls == null:
			return [null, ERR_FILE_CANT_OPEN]
	var ws := _new_websocket()
	var ws_err := ws.create_server(port, "*", tls)
	return [ws if ws_err == OK else null, ws_err]


static func dial(host: String, port: int) -> Array:
	## This function starts connecting to a server and gives back [peer, error] (peer is null if it failed)
	# host: the server's address or domain
	# port: the server's port
	if kind() == Kind.ENET:
		var enet := ENetMultiplayerPeer.new()
		var enet_err := enet.create_client(host, port)
		return [enet if enet_err == OK else null, enet_err]

	var ws := _new_websocket()
	var ws_err := ws.create_client(url(host, port, wants_tls(host)))
	return [ws if ws_err == OK else null, ws_err]


static func url(host: String, port: int, secure: bool) -> String:
	## This function builds a WebSocket address like ws://example.com:42069
	# host: the server's address or domain (an IPv6 address gets square brackets)
	# port: the server's port
	# secure: true for wss:// (encrypted)
	var shown_host := "[%s]" % host if host.contains(":") and not host.begins_with("[") else host
	return "%s://%s:%d" % ["wss" if secure else "ws", shown_host, port]


static func wants_tls(host: String) -> bool:
	## This function says if a player should connect with wss://: always from an https web page, else as asked
	## (--tls / --no-tls, ANTSY_TLS=1/0), else yes for internet servers and no for this computer or the LAN
	# host: the server's address or domain
	if Platform.page_is_secure():
		return true
	if HighLevelNetworkHandler.has_flag("--no-tls"):
		return false
	var flag := _setting("--tls", "ANTSY_TLS")
	if flag != "":
		return flag != "0"
	return not is_local(host)


static func is_local(host: String) -> bool:
	## This function says if an address is this computer or a home/LAN network (servers there have no certificate)
	# host: the server's address or domain
	var bare := host.trim_prefix("[").trim_suffix("]").to_lower()
	if bare == "localhost" or bare == "::1" or bare.begins_with("127.") or bare.begins_with("10.") \
			or bare.begins_with("192.168."):
		return true
	# 172.16.0.0 - 172.31.255.255
	var parts := bare.split(".")
	return parts.size() == 4 and parts[0] == "172" and parts[1].is_valid_int() and parts[1].to_int() >= 16 \
		and parts[1].to_int() <= 31


static func keep_alive(peer: MultiplayerPeer, id: int) -> void:
	## This function keeps the link to a peer open through short freezes and idle times
	# peer: our connection (ENet or WebSocket; anything else is left alone)
	# id: the peer at the other end
	if peer is ENetMultiplayerPeer:
		var link := (peer as ENetMultiplayerPeer).get_peer(id)
		if link != null:
			link.set_timeout(0, DROP_AFTER_MIN, DROP_AFTER_MAX)
	# only servers ping (TCP itself rides out a frozen game; browsers can't send pings)
	elif peer is WebSocketMultiplayerPeer and peer.get_unique_id() == 1:
		var socket := (peer as WebSocketMultiplayerPeer).get_peer(id)
		if socket != null:
			socket.heartbeat_interval = HEARTBEAT


static func can_bind(port: int) -> bool:
	## This function checks if a port is free on this computer by opening it for a moment (TCP for WebSocket,
	## UDP for ENet)
	# port: the port to check
	if kind() == Kind.ENET:
		var udp := PacketPeerUDP.new()
		var udp_err := udp.bind(port)
		udp.close()
		return udp_err == OK
	var tcp := TCPServer.new()
	var tcp_err := tcp.listen(port)
	tcp.stop()
	return tcp_err == OK


static func room_args() -> PackedStringArray:
	## This function gives the front desk's connection arguments that the rooms it starts must share
	var args := PackedStringArray()
	for key in ["--transport=", "--tls-cert=", "--tls-key="]:
		var value := HighLevelNetworkHandler.get_arg(key)
		if value != "":
			args.append(key + value)
	return args


static func _new_websocket() -> WebSocketMultiplayerPeer:
	## This function makes a WebSocket connection with our buffer sizes and timeouts
	var ws := WebSocketMultiplayerPeer.new()
	ws.handshake_timeout = HANDSHAKE_TIMEOUT
	ws.inbound_buffer_size = BUFFER_SIZE
	ws.outbound_buffer_size = BUFFER_SIZE
	ws.max_queued_packets = MAX_QUEUED
	return ws


static func _server_tls(cert_path: String, key_path: String) -> TLSOptions:
	## This function loads the server's certificate and private key (PEM files), or gives null if either fails
	# cert_path: the certificate file (the full chain, e.g. Let's Encrypt's fullchain.pem)
	# key_path: the private key file
	var cert := X509Certificate.new()
	var key := CryptoKey.new()
	if cert.load(cert_path) != OK or key.load(key_path) != OK:
		push_error("Couldn't load the TLS certificate %s or key %s" % [cert_path, key_path])
		return null
	return TLSOptions.server(key, cert)


static func _setting(arg_key: String, env_key: String) -> String:
	## This function reads a setting from the command line (--key=value or a plain --flag), then the environment
	# arg_key: the argument, like "--transport=" (a key without "=" is a flag and gives "1" when present)
	# env_key: the environment variable, like "ANTSY_TRANSPORT"
	if arg_key.ends_with("="):
		var value: String = HighLevelNetworkHandler.get_arg(arg_key)
		if value != "":
			return value
	elif HighLevelNetworkHandler.has_flag(arg_key):
		return "1"
	return OS.get_environment(env_key)
