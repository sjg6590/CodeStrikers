extends Node
## Autoload: in exported builds, starts the bundled SoccerGameServer process and kills it when the game exits.
## Only runs when not in the editor. Waits for the server to respond to /health before signalling ready.

signal server_ready()
signal server_failed(reason: String)

const SERVER_EXE_NAME_WINDOWS := "CodeStrikersServer.exe"
const SERVER_EXE_NAME_OTHER := "CodeStrikersServer"
const HEALTH_URL := "http://127.0.0.1:8000/health"
const HEALTH_HOST := "127.0.0.1"
const HEALTH_PORT := 8000
const POLL_INTERVAL := 0.5
const INITIAL_DELAY := 2.0  # Wait this long before first health check (give server time to bind)
const TIMEOUT_SECONDS := 20.0
const TCP_FALLBACK_AFTER_SECONDS := 5.0  # If HTTP never succeeds, try raw TCP to detect server

var _server_pid: int = -1
var _http: HTTPRequest
var _poll_timer: float = 0.0
var _elapsed: float = 0.0
var _signalled: bool = false
var _request_in_flight: bool = false  # Only one health check at a time (HTTPRequest doesn't support overlapping)
var _tcp_fallback_done: bool = false
var _tcp: StreamPeerTCP = null  # Used for TCP fallback check
var _tcp_start_time: float = 0.0
var _port_was_in_use_on_start: bool = false


func _ready() -> void:
	if OS.has_feature("editor"):
		# In editor, don't start a server; assume user runs it manually or it's already running
		call_deferred("emit_signal", "server_ready")
		return

	# Defer so autoload runs after the main scene's _ready() can connect to server_ready / server_failed.
	# Otherwise synchronous server_failed.emit() here is often missed and the UI stays on "Starting server…".
	call_deferred("_begin_export_server")


func _begin_export_server() -> void:
	# If localhost:8000 is already occupied, don't launch a duplicate process.
	# We'll poll /health and either use the existing server or fail with a clear message.
	if await _port_has_listener(HEALTH_HOST, HEALTH_PORT):
		_server_pid = 0
		_port_was_in_use_on_start = true
	else:
		var exe_path := _find_server_exe()
		if exe_path.is_empty():
			server_failed.emit("Server executable not found. Put CodeStrikersServer (or .exe on Windows) next to the game.")
			return

		_server_pid = _start_server(exe_path)
		if _server_pid < 0:
			server_failed.emit("Could not start server process.")
			return

	_http = HTTPRequest.new()
	add_child(_http)
	_http.request_completed.connect(_on_health_response)
	_elapsed = 0.0
	_signalled = false
	_request_in_flight = false
	_poll_timer = INITIAL_DELAY  # Wait for server to bind before first health check


func _process(delta: float) -> void:
	if _signalled:
		return
	if OS.has_feature("editor"):
		return
	# Not started yet (deferred _begin_export_server) or failed before HTTP was created.
	if _http == null:
		return
	_elapsed += delta
	if _elapsed > TIMEOUT_SECONDS:
		_signalled = true
		if _port_was_in_use_on_start:
			server_failed.emit("Port %d is already in use by another app. Close it and relaunch CodeStrikers." % HEALTH_PORT)
		else:
			server_failed.emit("Server took too long to start.")
		return
	# If HTTP has failed for a while, try raw TCP (macOS sometimes blocks HTTPRequest to localhost)
	if not _tcp_fallback_done and _elapsed >= TCP_FALLBACK_AFTER_SECONDS and not _request_in_flight:
		_tcp_fallback_done = true
		_tcp = StreamPeerTCP.new()
		_tcp.connect_to_host(HEALTH_HOST, HEALTH_PORT)
		_tcp_start_time = _elapsed
	# Poll TCP fallback (non-blocking)
	if _tcp != null:
		var status := _tcp.get_status()
		if status == StreamPeerTCP.STATUS_CONNECTED:
			_tcp.disconnect_from_host()
			_tcp = null
			_signalled = true
			server_ready.emit()
			return
		if status == StreamPeerTCP.STATUS_ERROR or status == StreamPeerTCP.STATUS_NONE:
			_tcp = null
		elif _elapsed - _tcp_start_time > 2.0:
			_tcp = null  # Give up after 2s
	# Only start a new request when the previous one finished (HTTPRequest allows only one at a time)
	if _request_in_flight:
		return
	_poll_timer -= delta
	if _poll_timer <= 0.0:
		_poll_timer = POLL_INTERVAL
		_request_in_flight = true
		var err := _http.request(HEALTH_URL)
		if err != OK:
			_request_in_flight = false


func _on_health_response(result: int, response_code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	_request_in_flight = false
	if _signalled:
		return
	if result == HTTPRequest.RESULT_SUCCESS and response_code == 200:
		_signalled = true
		server_ready.emit()


func _find_server_exe() -> String:
	var exe_path := OS.get_executable_path()
	var base_dir := exe_path.get_base_dir()
	# On macOS, executable is inside MyGame.app/Contents/MacOS/; server should sit next to .app
	if OS.get_name() == "macOS" and ".app" in exe_path:
		var idx := exe_path.find(".app")
		base_dir = exe_path.substr(0, idx).get_base_dir()
	var exe_name := SERVER_EXE_NAME_WINDOWS if OS.get_name() == "Windows" else SERVER_EXE_NAME_OTHER
	var candidate := base_dir.path_join(exe_name)
	if FileAccess.file_exists(candidate):
		return candidate
	return ""


func _start_server(exe_path: String) -> int:
	# Run the server executable directly. On macOS, going through /bin/sh can cause the
	# child (CodeStrikersServer) to be blocked by Gatekeeper/quarantine when the game
	# launches it; running the binary directly avoids that. The server uses
	# sys.executable's parent for paths when frozen, so CWD is not required.
	var args := PackedStringArray([])
	return OS.create_process(exe_path, args)


func _port_has_listener(host: String, port: int) -> bool:
	var tcp := StreamPeerTCP.new()
	var err := tcp.connect_to_host(host, port)
	if err != OK:
		return false
	# Let the main loop advance so CONNECTING can resolve (no OS.delay_msec on the main thread).
	for _i in range(40):
		var status := tcp.get_status()
		if status == StreamPeerTCP.STATUS_CONNECTED:
			tcp.disconnect_from_host()
			return true
		if status == StreamPeerTCP.STATUS_ERROR or status == StreamPeerTCP.STATUS_NONE:
			return false
		await get_tree().process_frame
	return false




func _exit_tree() -> void:
	_kill_server()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_kill_server()


func _kill_server() -> void:
	if _server_pid > 0:
		OS.kill(_server_pid)
		_server_pid = -1
