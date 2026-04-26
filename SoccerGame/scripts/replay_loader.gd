extends RefCounted
class_name ReplayLoader
## Loads a soccer match replay from JSON.
##
## Expected JSON format:
## {
##   "tick_rate_hz": 10,
##   "players": [
##     { "id": "p1", "team_id": 0, "number": 7 },
##     { "id": "p2", "team_id": 1, "number": 11 }
##   ],
##   "ticks": [
##     {
##       "t": 0,
##       "ball": { "x": 0, "y": 0 },
##       "players": { "p1": { "x": -200, "y": 0 }, "p2": { "x": 200, "y": 0 } }
##     }
##   ]
## }
## Coordinates are in field space (origin at center).

var tick_rate_hz: float = 10.0
var players_meta: Array = []  # [{ id, team_id, number }, ...]
var ticks: Array = []         # [{ t, ball: {x,y}, players: { id: {x,y} } }, ...]
var error_message: String = ""
var final_score: Dictionary = { "team_a": 0, "team_b": 0 }
var result: Dictionary = { "winner": "draw", "is_draw": true }
var ball_radius_units: float = 10.0
const FIELD_HALF_WIDTH_UNITS := 600.0
const FIELD_HALF_HEIGHT_UNITS := 320.0

func load_from_path(path: String) -> bool:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		error_message = "Could not open file: %s" % path
		return false
	var text := file.get_as_text()
	file.close()
	return load_from_string(text)

func load_from_string(json_text: String) -> bool:
	error_message = ""
	var json := JSON.new()
	var err := json.parse(json_text)
	if err != OK:
		error_message = "JSON parse error at line %d: %s" % [json.get_error_line(), json.get_error_message()]
		return false
	var data = json.get_data()
	if typeof(data) != TYPE_DICTIONARY:
		error_message = "Root must be a JSON object."
		return false
	# Support both Godot format and SoccerGameServer format (metadata + frames, players as array)
	var metadata = data.get("metadata", {})
	var frames_or_ticks = data.get("ticks", data.get("frames", []))
	var has_server_format: bool = typeof(metadata) == TYPE_DICTIONARY and metadata.has("dt") and data.has("frames")
	if has_server_format:
		var frames_arr = data.get("frames", [])
		var dt_sec: float = float(metadata.get("dt", 1.0 / 60.0))
		tick_rate_hz = 1.0 / dt_sec if dt_sec > 0.0 else 60.0
		ticks = _parse_frames(frames_arr)
		players_meta = _players_meta_from_frames(frames_arr)
		final_score = metadata.get("final_score", { "team_a": 0, "team_b": 0 })
		result = metadata.get("result", { "winner": "draw", "is_draw": true })
		# Scale from meters to Godot units so replay matches visible field bounds:
		# x = ±600 and y = ±320 in field.tscn.
		var pitch_w: float = float(metadata.get("pitch_width", 105.0))
		var pitch_h: float = float(metadata.get("pitch_height", 68.0))
		var half_w: float = pitch_w / 2.0
		var half_h: float = pitch_h / 2.0
		var scale_x: float = FIELD_HALF_WIDTH_UNITS / half_w if half_w > 0 else 1.0
		var scale_y: float = FIELD_HALF_HEIGHT_UNITS / half_h if half_h > 0 else 1.0
		_scale_ticks(ticks, scale_x, scale_y)
		var ball_radius_m: float = float(metadata.get("ball_radius", 0.11))
		var radius_scale: float = min(scale_x, scale_y)
		ball_radius_units = ball_radius_m * radius_scale
		_scale_player_meta(radius_scale)
	else:
		tick_rate_hz = float(data.get("tick_rate_hz", 10))
		players_meta = _parse_players(data.get("players", []))
		ticks = _parse_ticks(frames_or_ticks)
		final_score = { "team_a": 0, "team_b": 0 }
		result = { "winner": "draw", "is_draw": true }
		ball_radius_units = 10.0
	return true

func _parse_players(arr: Variant) -> Array:
	var out: Array = []
	if typeof(arr) != TYPE_ARRAY:
		return out
	for p in arr:
		if typeof(p) != TYPE_DICTIONARY:
			continue
		var raw_position = p.get("position", "")
		var position_label := ""
		if raw_position != null:
			position_label = str(raw_position).strip_edges()
		out.append({
			"id": str(p.get("id", "")),
			"team_id": int(p.get("team_id", 0)),
			"position_label": position_label,
			"radius_units": 14.0,
		})
	return out

func _parse_ticks(arr: Variant) -> Array:
	var out: Array = []
	if typeof(arr) != TYPE_ARRAY:
		return out
	for tick in arr:
		if typeof(tick) != TYPE_DICTIONARY:
			continue
		var t: float = float(tick.get("t", 0))
		var ball_dict = tick.get("ball", {})
		var ball_pos := Vector2(float(ball_dict.get("x", 0)), float(ball_dict.get("y", 0)))
		var players_dict := _players_to_dict(tick.get("players", {}))
		out.append({ "t": t, "ball": ball_pos, "players": players_dict })
	return out

## Server format: frames have "tick" and "players" as array of { id, x, y, team_id, ... }
func _parse_frames(arr: Variant) -> Array:
	var out: Array = []
	if typeof(arr) != TYPE_ARRAY:
		return out
	for frame in arr:
		if typeof(frame) != TYPE_DICTIONARY:
			continue
		var t: float = float(frame.get("t", frame.get("tick", 0)))
		var ball_dict = frame.get("ball", {})
		var ball_pos := Vector2(float(ball_dict.get("x", 0)), float(ball_dict.get("y", 0)))
		var players_dict := _players_to_dict(frame.get("players", {}))
		var frame_score = frame.get("score", [0, 0])
		var score_dict := { "team_a": 0, "team_b": 0 }
		if typeof(frame_score) == TYPE_ARRAY and frame_score.size() >= 2:
			score_dict = { "team_a": int(frame_score[0]), "team_b": int(frame_score[1]) }
		out.append({ "t": t, "ball": ball_pos, "players": players_dict, "score": score_dict })
	return out


func _position_label_from_server_player(p: Dictionary) -> String:
	# Server sends formation slot as "position" (GK/LB/…). JSON null must not win over default "".
	var raw: Variant = p.get("position", "")
	if raw == null:
		raw = p.get("lineup_position", "")
	if raw == null:
		return _fallback_position_label(str(p.get("id", "")))
	var s := str(raw).strip_edges()
	if s.is_empty():
		return _fallback_position_label(str(p.get("id", "")))
	return s


func _fallback_position_label(player_id: String) -> String:
	if player_id.is_empty():
		return "?"
	var idx := player_id.rfind("_")
	if idx >= 0 and idx + 1 < player_id.length():
		return player_id.substr(idx + 1).to_upper()
	return player_id.to_upper()


## Build players_meta from first frame's players array (server format: id, team_id string, etc.)
func _players_meta_from_frames(frames_arr: Variant) -> Array:
	var out: Array = []
	if typeof(frames_arr) != TYPE_ARRAY or frames_arr.is_empty():
		return out
	var first = frames_arr[0]
	if typeof(first) != TYPE_DICTIONARY:
		return out
	var raw_players = first.get("players", [])
	if typeof(raw_players) != TYPE_ARRAY:
		return out
	for p in raw_players:
		if typeof(p) != TYPE_DICTIONARY:
			continue
		var id_str := str(p.get("id", ""))
		if id_str.is_empty():
			continue
		var team_val = p.get("team_id", "team_a")
		var team_id_int: int = 0
		if typeof(team_val) == TYPE_STRING:
			team_id_int = 1 if str(team_val) == "team_b" else 0
		else:
			team_id_int = int(team_val)
		var radius_m: float = float(p.get("r", 0.3))
		var position_label := _position_label_from_server_player(p)
		out.append({
			"id": id_str,
			"team_id": team_id_int,
			"position_label": position_label,
			"radius_m": radius_m,
		})
	return out


func _scale_player_meta(scale_factor: float) -> void:
	for i in range(players_meta.size()):
		var p = players_meta[i]
		if typeof(p) != TYPE_DICTIONARY:
			continue
		var radius_m: float = float(p.get("radius_m", 0.3))
		p["radius_units"] = radius_m * scale_factor
		players_meta[i] = p

## Scale all positions in ticks (meters -> Godot units) for server replays
func _scale_ticks(tick_array: Array, scale_x: float, scale_y: float) -> void:
	if scale_x == 1.0 and scale_y == 1.0:
		return
	for tick in tick_array:
		if typeof(tick) != TYPE_DICTIONARY:
			continue
		var ball_pos: Vector2 = tick.get("ball", Vector2.ZERO)
		tick["ball"] = Vector2(ball_pos.x * scale_x, ball_pos.y * scale_y)
		var players_dict: Dictionary = tick.get("players", {})
		for pid in players_dict:
			var p: Vector2 = players_dict[pid]
			players_dict[pid] = Vector2(p.x * scale_x, p.y * scale_y)
		tick["players"] = players_dict

## Normalize players to id -> Vector2 dict (handles both dict and array formats)
func _players_to_dict(raw_players: Variant) -> Dictionary:
	var players_dict: Dictionary = {}
	if typeof(raw_players) == TYPE_DICTIONARY:
		for pid in raw_players:
			var pos_dict = raw_players[pid]
			if typeof(pos_dict) == TYPE_DICTIONARY:
				players_dict[str(pid)] = Vector2(float(pos_dict.get("x", 0)), float(pos_dict.get("y", 0)))
	elif typeof(raw_players) == TYPE_ARRAY:
		for p in raw_players:
			if typeof(p) == TYPE_DICTIONARY:
				var id_str := str(p.get("id", ""))
				if not id_str.is_empty():
					players_dict[id_str] = Vector2(float(p.get("x", 0)), float(p.get("y", 0)))
	return players_dict

func get_tick_count() -> int:
	return ticks.size()

func get_tick(index: int) -> Dictionary:
	if index < 0 or index >= ticks.size():
		return {}
	return ticks[index]
