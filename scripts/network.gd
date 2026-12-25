extends Node

signal connection_changed(status: int, message: String)
signal snapshot_received(state: Dictionary)

const Geometry = preload("res://scripts/geometry.gd")
const Match = preload("res://scripts/match.gd")
const DEFAULT_PORT := 29920
const SERVER_ID := 1
const MAX_CLIENTS := 16
const SNAPSHOT_INTERVAL := 2
const CONNECT_TIMEOUT := 7.0
enum Connection { OFFLINE, CONNECTING, ONLINE }

var connection := Connection.OFFLINE
var state: Dictionary = {}

var _dedicated := false
var _maps: Array = []
var _sessions: Dictionary = {}
var _frame := 0
var _sequence := 0
var _local_pid := 0
var _connect_until := 0.0
var _idle_limit := 0.0
var _idle_time := 0.0
var _elapsed := 0.0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if "--server" in args:
		var port := _option(args, "--port", str(DEFAULT_PORT)).to_int()
		var bind_ip := _option(args, "--bind", "127.0.0.1")
		_idle_limit = maxf(0.0, _option(args, "--idle-exit", "0").to_float())
		var result := serve(bind_ip, port)
		if result != OK:
			printerr("Neon Shift: cannot listen on %s:%d (%s)" % [bind_ip, port, error_string(result)])
			get_tree().quit(1)
		return
	if "--no-ui" in args:
		return
	var view = load("res://scripts/client.gd").new(self)
	add_child(view)
	var address := _option(args, "--connect", "")
	if not address.is_empty():
		view.connect_address(address)


func _exit_tree() -> void:
	_stop_local_server()


static func _option(args: PackedStringArray, name: String, fallback: String) -> String:
	var index := args.find(name)
	if index >= 0 and index + 1 < args.size():
		return args[index + 1]
	return fallback


func serve(bind_ip: String, port: int) -> Error:
	if port <= 0 or port > 65535 or (bind_ip != "*" and not bind_ip.is_valid_ip_address()):
		return ERR_INVALID_PARAMETER
	var peer := ENetMultiplayerPeer.new()
	peer.set_bind_ip(bind_ip)
	# Default channel capacity avoids Godot 4.6's ENet server bandwidth regression.
	var result := peer.create_server(port, MAX_CLIENTS)
	if result != OK:
		return result
	_dedicated = true
	Engine.max_fps = 60
	for index in Geometry.DATA.LEVELS.size():
		_maps.append(Geometry.new(index))
	if multiplayer is SceneMultiplayer:
		multiplayer.server_relay = false
	multiplayer.peer_connected.connect(_add_session)
	multiplayer.peer_disconnected.connect(_remove_session)
	multiplayer.multiplayer_peer = peer
	print("Neon Shift server listening on %s:%d (UDP)" % [bind_ip, port])
	return OK


func _add_session(peer_id: int) -> void:
	_sessions[peer_id] = Match.new(_maps)
	_idle_time = 0.0
	print("Neon Shift: session opened for %d" % peer_id)


func _remove_session(peer_id: int) -> void:
	_sessions.erase(peer_id)
	print("Neon Shift: session closed for %d" % peer_id)


func open_connection(address: String, port: int) -> Error:
	if _dedicated or address.is_empty() or port <= 0 or port > 65535:
		return ERR_INVALID_PARAMETER
	_reset_connection()
	return _start_client(address, port)


func start_local() -> Error:
	if _dedicated:
		return ERR_INVALID_PARAMETER
	_reset_connection()
	var socket := PacketPeerUDP.new()
	var result := socket.bind(0, "127.0.0.1")
	if result != OK:
		return result
	var port := socket.get_local_port()
	socket.close()

	var arguments := PackedStringArray(["--headless"])
	if OS.has_feature("editor"):
		arguments.append_array(["--path", ProjectSettings.globalize_path("res://")])
	arguments.append_array(["--", "--server", "--port", str(port), "--idle-exit", "12"])
	_local_pid = OS.create_process(OS.get_executable_path(), arguments)
	if _local_pid <= 0:
		return ERR_CANT_FORK
	result = _start_client("127.0.0.1", port)
	if result != OK:
		_stop_local_server()
	return result


func _start_client(host: String, port: int) -> Error:
	if not multiplayer.connected_to_server.is_connected(_connected):
		multiplayer.connected_to_server.connect(_connected)
		multiplayer.connection_failed.connect(_connection_failed)
		multiplayer.server_disconnected.connect(_server_disconnected)

	var peer := ENetMultiplayerPeer.new()
	var result := peer.create_client(host, port, 3)
	if result != OK:
		return result
	multiplayer.multiplayer_peer = peer
	_connect_until = _elapsed + CONNECT_TIMEOUT
	_set_connection(Connection.CONNECTING, "Подключение к %s:%d" % [host, port])
	return OK


func disconnect_client() -> void:
	_reset_connection()
	_set_connection(Connection.OFFLINE, "Соединение закрыто")


func _reset_connection() -> void:
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
	state = {}
	_sequence = 0
	_stop_local_server()


func _stop_local_server() -> void:
	if _local_pid > 0 and OS.is_process_running(_local_pid):
		OS.kill(_local_pid)
	_local_pid = 0


func _connected() -> void:
	_set_connection(Connection.ONLINE, "Сервер подключён")


func _connection_failed() -> void:
	_set_connection(Connection.OFFLINE, "Сервер не ответил")
	_reset_connection.call_deferred()


func _server_disconnected() -> void:
	_set_connection(Connection.OFFLINE, "Связь с сервером потеряна")
	_reset_connection.call_deferred()


func _set_connection(status: int, message: String) -> void:
	connection = status
	connection_changed.emit(status, message)


func _physics_process(delta: float) -> void:
	_elapsed += delta
	if _dedicated:
		_frame += 1
		for peer_id in _sessions:
			var session: Match = _sessions[peer_id]
			session.advance(delta)
			if _frame % SNAPSHOT_INTERVAL == 0:
				_receive_snapshot.rpc_id(peer_id, session.snapshot())
		if _idle_limit > 0.0 and _sessions.is_empty():
			_idle_time += delta
			if _idle_time >= _idle_limit:
				get_tree().quit()
	elif connection != Connection.OFFLINE and state.is_empty() and _elapsed >= _connect_until:
		_connection_failed()


func send_input(direction: Vector2, angle: float, fire: bool) -> void:
	if connection == Connection.ONLINE and not state.is_empty():
		_sequence += 1
		_receive_input.rpc_id(SERVER_ID, int(state.epoch), _sequence, direction, angle, fire)


func send_action(action: int, aim := -PI / 2.0) -> void:
	if connection == Connection.ONLINE and not state.is_empty():
		_receive_action.rpc_id(SERVER_ID, int(state.epoch), action, aim)


@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func _receive_input(epoch: int, sequence: int, direction: Vector2, angle: float, fire: bool) -> void:
	if not _dedicated:
		return
	var session: Match = _sessions.get(multiplayer.get_remote_sender_id())
	if session != null:
		session.submit_input(epoch, sequence, direction, angle, fire)


@rpc("any_peer", "call_remote", "reliable", 0)
func _receive_action(epoch: int, action: int, aim: float) -> void:
	if not _dedicated:
		return
	var session: Match = _sessions.get(multiplayer.get_remote_sender_id())
	if session != null:
		session.submit_action(epoch, action, aim)


@rpc("authority", "call_remote", "unreliable_ordered", 2)
func _receive_snapshot(incoming: Dictionary) -> void:
	if _dedicated or (not state.is_empty() and incoming.tick <= state.tick):
		return
	state = incoming
	snapshot_received.emit(state)
