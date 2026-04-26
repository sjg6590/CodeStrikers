extends Control
class_name TeamBuilder
## Team Builder UI
##
## Shows a player roster on the left, a formation diagram on the right,
## and lets the user drag players into 11 slots arranged in a 4-3-3.
##
## When "Start Match" is pressed, it calls Network.run_match() with
## whatever is in the two lineup arrays.
##
## Signals:
##   match_started   — emitted after network.run_match() is called
##   match_error(msg) — emitted on network failure

signal match_started()
signal match_error(msg: String)

# --------------------------------------------------------------------------
# Formation layout (4-3-3, positions relative to slot panel center)
# --------------------------------------------------------------------------
const FORMATION_433: Array = [
	# row 0 — GK
	{ "label": "GK",  "pos": Vector2(0,    190) },
	# row 1 — defenders
	{ "label": "LB",  "pos": Vector2(-180, 100) },
	{ "label": "CB",  "pos": Vector2(-60,  100) },
	{ "label": "CB",  "pos": Vector2(60,   100) },
	{ "label": "RB",  "pos": Vector2(180,  100) },
	# row 2 — midfielders
	{ "label": "LM",  "pos": Vector2(-120, 0)   },
	{ "label": "CM",  "pos": Vector2(0,    0)   },
	{ "label": "RM",  "pos": Vector2(120,  0)   },
	# row 3 — forwards
	{ "label": "LW",  "pos": Vector2(-120, -100)},
	{ "label": "ST",  "pos": Vector2(0,    -100)},
	{ "label": "RW",  "pos": Vector2(120,  -100)},
]

const SLOT_SIZE := Vector2(72, 36)

# Default player pool — replaced via set_roster()
const DEFAULT_ROSTER: Array = [
	{ "id": "p1",  "speed": 7.0, "kick_strength": 14.0 },
	{ "id": "p2",  "speed": 6.5, "kick_strength": 15.0 },
	{ "id": "p3",  "speed": 8.0, "kick_strength": 12.0 },
	{ "id": "p4",  "speed": 6.0, "kick_strength": 13.0 },
	{ "id": "p5",  "speed": 7.5, "kick_strength": 11.0 },
	{ "id": "p6",  "speed": 6.0, "kick_strength": 14.0 },
	{ "id": "p7",  "speed": 7.0, "kick_strength": 16.0 },
	{ "id": "p8",  "speed": 6.8, "kick_strength": 13.0 },
	{ "id": "p9",  "speed": 7.2, "kick_strength": 12.0 },
	{ "id": "p10", "speed": 6.5, "kick_strength": 15.0 },
	{ "id": "p11", "speed": 8.5, "kick_strength": 10.0 },
]

# --------------------------------------------------------------------------
# State
# --------------------------------------------------------------------------
var _roster_a: Array = []      # full player pool for team A
var _roster_b: Array = []      # full player pool for team B
var _lineup_a: Array = []      # 11 slots — null or player dict
var _lineup_b: Array = []      # 11 slots — null or player dict

var _slots_a: Array = []       # Button nodes for team A slots
var _slots_b: Array = []       # Button nodes for team B slots
var _roster_list_a: VBoxContainer
var _roster_list_b: VBoxContainer
var _status_label: Label
var _start_button: Button
var _network: Network
var _bot_editor: BotEditor

# Which slot is being filled: { team: 0|1, index: int } or {}
var _pending_slot: Dictionary = {}

# --------------------------------------------------------------------------
# Lifecycle
# --------------------------------------------------------------------------

func _ready() -> void:
	_roster_a = DEFAULT_ROSTER.duplicate(true)
	_roster_b = DEFAULT_ROSTER.duplicate(true)
	_lineup_a.resize(11)
	_lineup_b.resize(11)
	_lineup_a.fill(null)
	_lineup_b.fill(null)

	_build_ui()
	_connect_network()
	_connect_server_starter()
	_setup_bot_editor()


func set_roster(team: int, players: Array) -> void:
	"""Replace the player pool for a team (call before _ready or after to refresh)."""
	if team == 0:
		_roster_a = players.duplicate(true)
	else:
		_roster_b = players.duplicate(true)
	_rebuild_roster_list(team)


# --------------------------------------------------------------------------
# UI construction
# --------------------------------------------------------------------------

func _setup_bot_editor() -> void:
	_bot_editor = BotEditor.new()
	add_child(_bot_editor)
	_bot_editor.code_saved.connect(_on_bot_code_saved)  # (team, slot_index, code)


func _build_ui() -> void:
	# Root layout: HBoxContainer splits screen into team-A | center | team-B
	var hbox := HBoxContainer.new()
	hbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hbox.add_theme_constant_override("separation", 12)
	add_child(hbox)

	hbox.add_child(_make_team_panel(0))
	hbox.add_child(_make_center_panel())
	hbox.add_child(_make_team_panel(1))


func _make_team_panel(team: int) -> Control:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var vbox := VBoxContainer.new()
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "Team A — Roster" if team == 0 else "Team B — Roster"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 16)
	vbox.add_child(title)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)

	var roster_vbox := VBoxContainer.new()
	scroll.add_child(roster_vbox)
	if team == 0:
		_roster_list_a = roster_vbox
	else:
		_roster_list_b = roster_vbox

	_rebuild_roster_list(team)

	# Formation diagram
	var form_label := Label.new()
	form_label.text = "Formation (4-3-3)"
	form_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(form_label)

	var slot_panel := Control.new()
	slot_panel.custom_minimum_size = Vector2(420, 420)
	slot_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vbox.add_child(slot_panel)

	var slots_array: Array = []
	var center := slot_panel.custom_minimum_size / 2.0
	for i in range(FORMATION_433.size()):
		var slot_data: Dictionary = FORMATION_433[i]
		var btn := Button.new()
		btn.text = slot_data["label"]
		btn.custom_minimum_size = SLOT_SIZE
		btn.position = center + slot_data["pos"] - SLOT_SIZE / 2.0
		btn.tooltip_text = "Click to assign a player"
		var slot_index := i
		var slot_team := team
		btn.pressed.connect(func(): _on_slot_pressed(slot_team, slot_index))
		slot_panel.add_child(btn)
		slots_array.append(btn)

		# "Edit Bot" button beneath the slot
		var edit_btn := Button.new()
		edit_btn.text = "🤖"
		edit_btn.tooltip_text = "Edit bot code for this slot"
		edit_btn.custom_minimum_size = Vector2(SLOT_SIZE.x, 20)
		edit_btn.position = btn.position + Vector2(0, SLOT_SIZE.y + 2)
		var eb_team := team
		var eb_index := i
		edit_btn.pressed.connect(func(): _on_edit_bot_pressed(eb_team, eb_index))
		slot_panel.add_child(edit_btn)

	if team == 0:
		_slots_a = slots_array
	else:
		_slots_b = slots_array

	return panel


func _make_center_panel() -> Control:
	var vbox := VBoxContainer.new()
	vbox.custom_minimum_size = Vector2(220, 0)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 16)

	var title := Label.new()
	title.text = "SoccerGame"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 20)
	vbox.add_child(title)

	var clear_a := Button.new()
	clear_a.text = "Clear Team A"
	clear_a.pressed.connect(func(): _clear_lineup(0))
	vbox.add_child(clear_a)

	var auto_a := Button.new()
	auto_a.text = "Auto-fill A"
	auto_a.pressed.connect(func(): _auto_fill(0))
	vbox.add_child(auto_a)

	var clear_b := Button.new()
	clear_b.text = "Clear Team B"
	clear_b.pressed.connect(func(): _clear_lineup(1))
	vbox.add_child(clear_b)

	var auto_b := Button.new()
	auto_b.text = "Auto-fill B"
	auto_b.pressed.connect(func(): _auto_fill(1))
	vbox.add_child(auto_b)

	_status_label = Label.new()
	_status_label.text = ""
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.custom_minimum_size = Vector2(140, 0)
	vbox.add_child(_status_label)

	var server_hint := Label.new()
	server_hint.text = "Start the server first: double-click CodeStrikersServer (Unix exec) in the same folder as the game, or run ./CodeStrikersServer in Terminal. Leave it running, then press Start Match."
	server_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	server_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	server_hint.custom_minimum_size = Vector2(200, 0)
	server_hint.add_theme_font_size_override("font_size", 12)
	vbox.add_child(server_hint)

	_start_button = Button.new()
	_start_button.text = "▶  Start Match"
	_start_button.add_theme_font_size_override("font_size", 18)
	_start_button.pressed.connect(_on_start_pressed)
	vbox.add_child(_start_button)

	return vbox


func _rebuild_roster_list(team: int) -> void:
	var roster: Array = _roster_a if team == 0 else _roster_b
	var vbox: VBoxContainer = _roster_list_a if team == 0 else _roster_list_b
	if vbox == null:
		return
	for c in vbox.get_children():
		c.queue_free()
	for i in range(roster.size()):
		var p: Dictionary = roster[i]
		var btn := Button.new()
		btn.text = "%s  spd:%.1f  kck:%.1f" % [p.get("id", "?"), p.get("speed", 0.0), p.get("kick_strength", 0.0)]
		btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var p_team := team
		var p_index := i
		btn.pressed.connect(func(): _on_roster_player_pressed(p_team, p_index))
		vbox.add_child(btn)


# --------------------------------------------------------------------------
# Interaction
# --------------------------------------------------------------------------

func _on_slot_pressed(team: int, slot_index: int) -> void:
	# If slot already filled, clear it
	var lineup: Array = _lineup_a if team == 0 else _lineup_b
	if lineup[slot_index] != null:
		lineup[slot_index] = null
		_refresh_slot(team, slot_index)
		_set_status("Slot cleared.")
		return
	# Otherwise enter "pick player" mode
	_pending_slot = { "team": team, "index": slot_index }
	var slot_label: String = FORMATION_433[slot_index]["label"]
	_set_status("Pick a player\nfor %s (Team %s)" % [slot_label, "A" if team == 0 else "B"])


func _on_roster_player_pressed(team: int, player_index: int) -> void:
	if _pending_slot.is_empty():
		_set_status("Click a slot first,\nthen pick a player.")
		return
	if _pending_slot["team"] != team:
		_set_status("Wrong team! Pick a\nplayer from Team %s." % ("A" if _pending_slot["team"] == 0 else "B"))
		return

	var roster: Array = _roster_a if team == 0 else _roster_b
	var lineup: Array = _lineup_a if team == 0 else _lineup_b
	var slot_index: int = _pending_slot["index"]

	lineup[slot_index] = roster[player_index].duplicate()
	_pending_slot = {}
	_refresh_slot(team, slot_index)
	_set_status("Assigned %s." % roster[player_index].get("id", "?"))


func _refresh_slot(team: int, slot_index: int) -> void:
	var lineup: Array = _lineup_a if team == 0 else _lineup_b
	var slots: Array = _slots_a if team == 0 else _slots_b
	var btn: Button = slots[slot_index]
	var pos_label: String = FORMATION_433[slot_index]["label"]
	if lineup[slot_index] != null:
		btn.text = "%s\n%s" % [pos_label, lineup[slot_index].get("id", "?")]
		btn.modulate = Color(0.6, 1.0, 0.6)  # green tint = filled
	else:
		btn.text = pos_label
		btn.modulate = Color(1, 1, 1)


func _on_edit_bot_pressed(team: int, slot_index: int) -> void:
	var lineup: Array = _lineup_a if team == 0 else _lineup_b
	var player = lineup[slot_index]
	var player_id: String = str(player.get("id", "slot_%d" % slot_index)) if player != null else "(empty slot)"
	var current_code: String = player.get("ai_source", "") if player != null else ""
	if _bot_editor:
		_bot_editor.open_for_player(team, slot_index, player_id, current_code)


func _on_bot_code_saved(team: int, slot_index: int, code: String) -> void:
	var lineup: Array = _lineup_a if team == 0 else _lineup_b
	if lineup[slot_index] == null:
		_set_status("Slot %d is empty — assign a player first." % (slot_index + 1))
		return
	lineup[slot_index]["ai_source"] = code
	var pid: String = str(lineup[slot_index].get("id", "slot_%d" % slot_index))
	_set_status("Bot saved for %s (Team %s)." % [pid, "A" if team == 0 else "B"])


func _clear_lineup(team: int) -> void:
	var lineup: Array = _lineup_a if team == 0 else _lineup_b
	for i in range(lineup.size()):
		lineup[i] = null
		_refresh_slot(team, i)
	_set_status("Team %s cleared." % ("A" if team == 0 else "B"))


func _auto_fill(team: int) -> void:
	var roster: Array = _roster_a if team == 0 else _roster_b
	var lineup: Array = _lineup_a if team == 0 else _lineup_b
	var used := 0
	for i in range(lineup.size()):
		if used >= roster.size():
			break
		lineup[i] = roster[used].duplicate()
		_refresh_slot(team, i)
		used += 1
	_set_status("Team %s auto-filled." % ("A" if team == 0 else "B"))


# --------------------------------------------------------------------------
# Start match
# --------------------------------------------------------------------------

func _on_start_pressed() -> void:
	# Validate both lineups are fully filled
	for i in range(_lineup_a.size()):
		if _lineup_a[i] == null:
			_set_status("Team A: slot %d (%s)\nis empty." % [i + 1, FORMATION_433[i]["label"]])
			return
	for i in range(_lineup_b.size()):
		if _lineup_b[i] == null:
			_set_status("Team B: slot %d (%s)\nis empty." % [i + 1, FORMATION_433[i]["label"]])
			return

	_start_button.disabled = true
	_set_status("Sending match\nto server…")

	if _network:
		# Ensure unique, deterministic ids per team so replay mapping never collides.
		var payload_a := _build_team_payload(_lineup_a, "team_a")
		var payload_b := _build_team_payload(_lineup_b, "team_b")
		_network.run_match(payload_a, payload_b)
	else:
		_set_status("No Network node\nattached!")
		_start_button.disabled = false


func _build_team_payload(lineup: Array, team_prefix: String) -> Array:
	var out: Array = []
	for i in range(lineup.size()):
		var p: Dictionary = (lineup[i] as Dictionary).duplicate(true)
		var base_id: String = str(p.get("id", "player_%d" % (i + 1))).strip_edges()
		if base_id.is_empty():
			base_id = "player_%d" % (i + 1)
		# Prefix with team to avoid duplicate ids like p1 on both teams.
		p["id"] = "%s_%s" % [team_prefix, base_id]
		p["position"] = str(FORMATION_433[i]["label"])
		out.append(p)
	return out


# --------------------------------------------------------------------------
# Server starter (bundled server auto-launch in exports)
# --------------------------------------------------------------------------

func _connect_server_starter() -> void:
	var starter = get_node_or_null("/root/ServerStarter")
	if starter and starter.has_signal("server_ready"):
		starter.server_ready.connect(_on_server_ready)
		starter.server_failed.connect(_on_server_failed)
		if not OS.has_feature("editor"):
			_set_status("Starting server…")
			if _start_button:
				_start_button.disabled = true


func _on_server_ready() -> void:
	_set_status("")
	if _start_button:
		_start_button.disabled = false


func _on_server_failed(reason: String) -> void:
	_set_status("Server: %s\n(You can still try Start Match if the server is running elsewhere.)" % reason.left(60))
	if _start_button:
		_start_button.disabled = false


# --------------------------------------------------------------------------
# Network wiring
# --------------------------------------------------------------------------

func _connect_network() -> void:
	# Try to find a Network node in the parent tree
	_network = _find_network(get_tree().root)
	if _network:
		_network.match_ready.connect(_on_match_ready)
		_network.replay_downloaded.connect(_on_replay_downloaded)
		_network.request_failed.connect(_on_network_error)


func _find_network(node: Node) -> Network:
	if node is Network:
		return node
	for child in node.get_children():
		var found := _find_network(child)
		if found:
			return found
	return null


func _on_match_ready(replay_id: String, _replay_url: String) -> void:
	_set_status("Downloading replay…")
	if _network:
		_network.fetch_replay(replay_id)


func _on_replay_downloaded(json_text: String) -> void:
	# Save to user:// so MatchController can pick it up after scene switch
	var file := FileAccess.open("user://pending_replay.json", FileAccess.WRITE)
	if file == null:
		_set_status("Failed to save replay.")
		_start_button.disabled = false
		return
	file.store_string(json_text)
	file.close()
	emit_signal("match_started")
	get_tree().change_scene_to_file("res://scenes/main.tscn")


func _on_network_error(endpoint: String, error_msg: String) -> void:
	_set_status("Error:\n%s" % error_msg.left(80))
	push_warning("TeamBuilder network error [%s]: %s" % [endpoint, error_msg])
	_start_button.disabled = false
	emit_signal("match_error", error_msg)


# --------------------------------------------------------------------------
# Helpers
# --------------------------------------------------------------------------

func _set_status(msg: String) -> void:
	if _status_label:
		_status_label.text = msg
