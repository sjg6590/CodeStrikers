extends Node
## Match controller: advances replay at a fixed tick rate and updates field entities.
## Add as child of main scene; expects Field, Ball, and a container for players.

const TICK_DT_KEY := "tick_dt"

@export var replay_path: String = "res://data/sample_replay.json"
@export var time_scale: float = 1.0

var replay: ReplayLoader
var current_tick_index: int = 0
var tick_timer: float = 0.0
var tick_duration: float = 0.1  # 10 Hz default

# Node refs (set in _ready or by main)
var field: Node2D
var ball: Node2D
var players_container: Node
var player_scene: PackedScene
var player_instances: Dictionary = {}  # id -> Player node
var score_label: Label
var timer_label: Label
var result_label: Label
var goal_label: Label
var goal_popup_timer: float = 0.0
var _last_goal_tick_seen: int = -1
var _hud_build_requested: bool = false

signal tick_advanced(tick_index: int, tick_data: Dictionary)
signal replay_finished()
signal replay_loaded(success: bool)

func _ready() -> void:
	replay = ReplayLoader.new()
	player_scene = preload("res://scenes/player.tscn") as PackedScene
	# Resolve refs from parent if not set
	if not field:
		field = get_parent().get_node_or_null("Field")
	if not ball:
		ball = get_parent().get_node_or_null("Ball")
	if not players_container:
		players_container = get_parent().get_node_or_null("Players")
	_load_replay()

const PENDING_REPLAY_PATH := "user://pending_replay.json"

func _load_replay() -> void:
	# If we landed on the replay scene without a pending replay (e.g. wrong main scene in export),
	# redirect to team builder so the game always starts there.
	if not FileAccess.file_exists(PENDING_REPLAY_PATH):
		get_tree().call_deferred("change_scene_to_file", "res://scenes/team_builder.tscn")
		replay_loaded.emit(false)
		return
	# Load the replay we just received from the server (saved by team builder)
	var ok := replay.load_from_path(PENDING_REPLAY_PATH)
	if ok and replay.get_tick_count() > 0:
		var rate: float = replay.tick_rate_hz
		tick_duration = 1.0 / rate if rate > 0.0 else 1.0 / 60.0
		current_tick_index = 0
		tick_timer = 0.0
		_ensure_hud()
		_spawn_players()
		_apply_tick(0)
	replay_loaded.emit(ok)


func _ensure_hud() -> void:
	if score_label != null and is_instance_valid(score_label):
		return
	if _hud_build_requested:
		return
	_hud_build_requested = true
	call_deferred("_build_hud")


func _build_hud() -> void:
	if score_label != null and is_instance_valid(score_label):
		return
	var canvas := CanvasLayer.new()
	canvas.name = "HUD"
	var hud_parent: Node = get_parent() if get_parent() != null else self
	hud_parent.add_child(canvas)

	score_label = Label.new()
	score_label.position = Vector2(20, 16)
	score_label.add_theme_font_size_override("font_size", 28)
	score_label.add_theme_color_override("font_color", Color(1.0, 0.95, 0.3))
	score_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.9))
	score_label.add_theme_constant_override("shadow_offset_x", 2)
	score_label.add_theme_constant_override("shadow_offset_y", 2)
	score_label.text = "Blue 0 - 0 Red"
	canvas.add_child(score_label)

	timer_label = Label.new()
	timer_label.position = Vector2(20, 48)
	timer_label.add_theme_font_size_override("font_size", 20)
	timer_label.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
	timer_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.9))
	timer_label.add_theme_constant_override("shadow_offset_x", 2)
	timer_label.add_theme_constant_override("shadow_offset_y", 2)
	timer_label.text = "00:00"
	canvas.add_child(timer_label)

	result_label = Label.new()
	result_label.position = Vector2(20, 76)
	result_label.add_theme_font_size_override("font_size", 18)
	result_label.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
	result_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.9))
	result_label.add_theme_constant_override("shadow_offset_x", 2)
	result_label.add_theme_constant_override("shadow_offset_y", 2)
	result_label.text = ""
	canvas.add_child(result_label)

	goal_label = Label.new()
	goal_label.position = Vector2(560, 24)
	goal_label.add_theme_font_size_override("font_size", 56)
	goal_label.add_theme_color_override("font_color", Color(1.0, 0.2, 0.2))
	goal_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.95))
	goal_label.add_theme_constant_override("shadow_offset_x", 3)
	goal_label.add_theme_constant_override("shadow_offset_y", 3)
	goal_label.text = "GOAL!"
	goal_label.visible = false
	canvas.add_child(goal_label)

func _spawn_players() -> void:
	if not players_container or not player_scene:
		return
	for c in players_container.get_children():
		c.queue_free()
	player_instances.clear()
	for meta in replay.players_meta:
		var id_str: String = meta.get("id", "")
		var inst: Node2D = player_scene.instantiate() as Node2D
		players_container.add_child(inst)  # Add first so @onready (e.g. number_label) is set
		if not id_str.is_empty():
			inst.name = id_str
		inst.set_team(meta.get("team_id", 0))
		if inst.has_method("set_position_label"):
			inst.set_position_label(str(meta.get("position_label", "")))
		if inst.has_method("set_radius"):
			inst.set_radius(float(meta.get("radius_units", 14.0)))
		inst.position = Vector2.ZERO
		player_instances[id_str] = inst

func _process(delta: float) -> void:
	if not replay or replay.get_tick_count() == 0:
		return
	var total_ticks := replay.get_tick_count()
	# Time-based: advance by accumulated time
	var advanced_this_frame := false
	tick_timer += delta * time_scale
	while tick_timer >= tick_duration and current_tick_index < total_ticks:
		tick_timer -= tick_duration
		current_tick_index += 1
		advanced_this_frame = true
		if current_tick_index >= total_ticks:
			replay_finished.emit()
			current_tick_index = total_ticks - 1
			break
		_apply_tick(current_tick_index)
		tick_advanced.emit(current_tick_index, replay.get_tick(current_tick_index))
	# Fallback: if timer didn't advance (e.g. delta 0 or first frames), advance one tick per frame so replay always moves
	if not advanced_this_frame and current_tick_index < total_ticks - 1:
		current_tick_index += 1
		_apply_tick(current_tick_index)
		tick_advanced.emit(current_tick_index, replay.get_tick(current_tick_index))
		if current_tick_index >= total_ticks - 1:
			replay_finished.emit()
	# Keep last tick applied when at end
	if current_tick_index < total_ticks:
		_apply_tick(current_tick_index)
	if goal_popup_timer > 0.0:
		goal_popup_timer -= delta
		if goal_popup_timer <= 0.0 and goal_label != null:
			goal_label.visible = false

func _apply_tick(index: int) -> void:
	var tick_data := replay.get_tick(index)
	if tick_data.is_empty():
		return
	if ball:
		if ball.has_method("set_radius"):
			ball.set_radius(replay.ball_radius_units)
		ball.position = tick_data.get("ball", Vector2.ZERO)
	var players_data: Dictionary = tick_data.get("players", {})
	for pid in players_data:
		var pos: Vector2 = players_data[pid]
		if player_instances.has(pid):
			player_instances[pid].position = pos
	if tick_data.has("goal"):
		var tick_number: int = int(tick_data.get("t", index))
		if tick_number != _last_goal_tick_seen:
			_last_goal_tick_seen = tick_number
			_show_goal_popup()
			# Goal frames in replay already contain reset positions; re-apply once
			# so the kickoff reset is immediate and explicit in the viewer.
			if ball:
				ball.position = tick_data.get("ball", Vector2.ZERO)
			for pid in players_data:
				if player_instances.has(pid):
					player_instances[pid].position = players_data[pid]
	_update_hud(tick_data)


func _winner_from_scores(goals_team_a: int, goals_team_b: int) -> String:
	if goals_team_a > goals_team_b:
		return "team_a"
	if goals_team_b > goals_team_a:
		return "team_b"
	return "draw"


func _update_hud(tick_data: Dictionary) -> void:
	if score_label == null or result_label == null or timer_label == null:
		return
	var score: Dictionary = tick_data.get("score", {})
	var a: int = int(score.get("team_a", 0))
	var b: int = int(score.get("team_b", 0))
	score_label.text = "Blue %d - %d Red" % [b, a]
	var elapsed_seconds: float = float(current_tick_index) * tick_duration
	var mins: int = int(floor(elapsed_seconds / 60.0))
	var secs: int = int(elapsed_seconds) % 60
	timer_label.text = "%02d:%02d" % [mins, secs]
	if current_tick_index >= max(0, replay.get_tick_count() - 1):
		# HUD uses "Blue = team_b, Red = team_a" (see score_label). Decide winner from goals, not only metadata.result
		# (some replays may omit or default result while final_score is correct).
		var ta: int = int(score.get("team_a", 0))
		var tb: int = int(score.get("team_b", 0))
		var fa: int = int(replay.final_score.get("team_a", ta))
		var fb: int = int(replay.final_score.get("team_b", tb))
		if fa == 0 and fb == 0 and (ta != 0 or tb != 0):
			fa = ta
			fb = tb
		var winner: String = _winner_from_scores(fa, fb)
		if winner == "team_a":
			result_label.text = "Final: Red Wins"
		elif winner == "team_b":
			result_label.text = "Final: Blue Wins"
		else:
			result_label.text = "Final: Draw"
	else:
		result_label.text = ""


func _show_goal_popup() -> void:
	if goal_label == null:
		return
	goal_label.visible = true
	goal_popup_timer = 1.2

func set_replay_path(path: String) -> void:
	replay_path = path
	if replay:
		_load_replay()

func get_current_tick() -> int:
	return current_tick_index

func get_total_ticks() -> int:
	return replay.get_tick_count() if replay else 0
