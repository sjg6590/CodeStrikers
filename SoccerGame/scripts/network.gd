extends Node
class_name Network
## Handles all HTTP communication with the SoccerGameServer.
##
## Usage:
##   network.run_match(team_a, team_b)          # POST /match/run
##   network.fetch_replay(replay_id)             # GET /replays/{id}
##
## Signals:
##   match_ready(replay_id, replay_url)          # match finished, replay available
##   replay_downloaded(json_text)               # raw replay JSON ready to parse
##   request_failed(endpoint, error_message)    # something went wrong

signal match_ready(replay_id: String, replay_url: String)
signal replay_downloaded(json_text: String)
signal request_failed(endpoint: String, error_message: String)

const DEFAULT_BASE_URL := "http://localhost:8000"
const DEFAULT_MATCH_DURATION_SECONDS := 90.0

@export var base_url: String = DEFAULT_BASE_URL
@export var match_duration_seconds: float = DEFAULT_MATCH_DURATION_SECONDS

var _http: HTTPRequest

enum _State { IDLE, RUNNING_MATCH, FETCHING_REPLAY }
var _state: _State = _State.IDLE
var _pending_endpoint: String = ""


func _ready() -> void:
	_http = HTTPRequest.new()
	add_child(_http)
	_http.request_completed.connect(_on_request_completed)


# ---------------------------------------------------------------------------
# Public API
# ---------------------------------------------------------------------------

## POST /match/run
## team_a / team_b: Array of Dictionaries matching PlayerConfig schema.
## Minimal example: [{ "id": "p1", "speed": 6.0, "kick_strength": 14.0 }]
## Missing players are filled to 11 server-side.
func run_match(team_a: Array, team_b: Array) -> void:
	if _state != _State.IDLE:
		push_warning("Network: request already in flight, ignoring run_match call.")
		return

	var body := JSON.stringify({
		"team_a": team_a,
		"team_b": team_b,
		"duration_seconds": match_duration_seconds,
	})

	var err := _http_post("/match/run", body)
	if err != OK:
		emit_signal("request_failed", "/match/run", "HTTPRequest.request() returned error %d" % err)
	else:
		_state = _State.RUNNING_MATCH
		_pending_endpoint = "/match/run"


## GET /replays/{replay_id}
## Fetches replay JSON directly from the server.
func fetch_replay(replay_id: String) -> void:
	if _state != _State.IDLE:
		push_warning("Network: request already in flight, ignoring fetch_replay call.")
		return

	var endpoint := "/replays/%s" % replay_id
	var err := _http_get(endpoint)
	if err != OK:
		emit_signal("request_failed", endpoint, "HTTPRequest.request() returned error %d" % err)
	else:
		_state = _State.FETCHING_REPLAY
		_pending_endpoint = endpoint


# ---------------------------------------------------------------------------
# Internal helpers
# ---------------------------------------------------------------------------

func _http_get(endpoint: String) -> int:
	var url := base_url.rstrip("/") + endpoint
	return _http.request(url, [], HTTPClient.METHOD_GET)


func _http_post(endpoint: String, body: String) -> int:
	var url := base_url.rstrip("/") + endpoint
	var headers := PackedStringArray(["Content-Type: application/json"])
	return _http.request(url, headers, HTTPClient.METHOD_POST, body)


func _get_connection_error_hint(result: int) -> String:
	# Godot HTTPRequest result: 0=SUCCESS, 2=CANT_CONNECT, 3=CANT_RESOLVE, etc.
	if result == 2:  # RESULT_CANT_CONNECT
		return "Server not running. Start it from SoccerGameServer:  python main.py"
	if result == 3:  # RESULT_CANT_RESOLVE
		return "Cannot resolve server address. Check base_url (e.g. http://localhost:8000)."
	return "Connection failed (error=%d). Is the server running at %s?" % [result, base_url]


func _on_request_completed(
	result: int,
	response_code: int,
	_headers: PackedStringArray,
	body: PackedByteArray
) -> void:
	var endpoint := _pending_endpoint
	var prev_state := _state
	_state = _State.IDLE
	_pending_endpoint = ""

	# Transport-level failure (e.g. connection refused — server not running)
	if result != HTTPRequest.RESULT_SUCCESS:
		var hint := _get_connection_error_hint(result)
		emit_signal("request_failed", endpoint, hint)
		return

	# HTTP error
	if response_code < 200 or response_code >= 300:
		var raw := body.get_string_from_utf8()
		emit_signal("request_failed", endpoint,
			"HTTP %d from %s: %s" % [response_code, endpoint, raw.left(200)])
		return

	var json_text := body.get_string_from_utf8()

	match prev_state:
		_State.RUNNING_MATCH:
			_handle_match_response(json_text, endpoint)
		_State.FETCHING_REPLAY:
			emit_signal("replay_downloaded", json_text)
		_:
			push_warning("Network: unexpected response in state %d" % prev_state)


func _handle_match_response(json_text: String, endpoint: String) -> void:
	var json := JSON.new()
	if json.parse(json_text) != OK:
		emit_signal("request_failed", endpoint, "Failed to parse match response JSON.")
		return

	var data = json.get_data()
	if typeof(data) != TYPE_DICTIONARY:
		emit_signal("request_failed", endpoint, "Match response is not a JSON object.")
		return

	var replay_id: String = str(data.get("replay_id", ""))
	var replay_url: String = str(data.get("replay_url", ""))

	if replay_id.is_empty():
		emit_signal("request_failed", endpoint, "Match response missing 'replay_id'.")
		return

	emit_signal("match_ready", replay_id, replay_url)
