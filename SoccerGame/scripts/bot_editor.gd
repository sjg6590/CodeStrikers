extends Control
class_name BotEditor
## In-game Python bot code editor.
##
## Shown as a full-screen overlay when the user clicks "Edit Bot" on a slot.
## Emits code_saved(player_id, code) when the user confirms.
## The parent (TeamBuilder) stores the code back into the player dict.

signal code_saved(team: int, slot_index: int, code: String)
signal editor_closed()

# --------------------------------------------------------------------------
# Templates (embedded Python so no external files needed)
# --------------------------------------------------------------------------
const TEMPLATES := {
	"Chase Ball (Default)": """from ai.api import Action, GameState, Vec2

def decide(state: GameState) -> Action:
    me = state.me
    ball = state.ball
    pitch = state.pitch

    to_ball = ball.position - me.position
    dist_sq = to_ball.length_sq()
    move = to_ball.normalized() * 3.0 if dist_sq > 0.01 else Vec2(0.0, 0.0)

    goal_x = pitch.max_x - 5.0 if me.position.x < 0 else pitch.min_x + 5.0
    kick_target = Vec2(goal_x, 0.0) if dist_sq < 4.0 else None

    return Action(move=move, kick_target=kick_target)
""",
	"Goalkeeper": """from ai.api import Action, GameState, Vec2

def decide(state: GameState) -> Action:
    me = state.me
    ball = state.ball
    pitch = state.pitch

    defending_left = me.position.x < 0
    goal_line_x = pitch.min_x + 4.0 if defending_left else pitch.max_x - 4.0
    danger_x = -30.0 if defending_left else 30.0

    post_half = 9.0
    target_y = max(-post_half, min(post_half, ball.position.y))
    target = Vec2(goal_line_x, target_y)

    ball_in_danger = (
        (defending_left and ball.position.x < danger_x) or
        (not defending_left and ball.position.x > danger_x)
    )
    if ball_in_danger:
        target = ball.position

    to_target = target - me.position
    dist_sq = to_target.length_sq()
    move = to_target.normalized() * 3.5 if dist_sq > 0.25 else Vec2(0.0, 0.0)

    kick_target = None
    if (ball.position - me.position).length_sq() < 4.0:
        kick_target = Vec2(0.0, 0.0)

    return Action(move=move, kick_target=kick_target)
""",
	"Defender": """from ai.api import Action, GameState, Vec2

def decide(state: GameState) -> Action:
    me = state.me
    ball = state.ball
    pitch = state.pitch

    defending_left = me.position.x < 0
    home_x = pitch.min_x * 0.5 if defending_left else pitch.max_x * 0.5

    ball_in_our_half = (
        (defending_left and ball.position.x < 0) or
        (not defending_left and ball.position.x > 0)
    )
    target = ball.position if ball_in_our_half else Vec2(home_x, me.position.y)

    to_target = target - me.position
    dist_sq = to_target.length_sq()
    move = to_target.normalized() * 3.5 if dist_sq > 0.5 else Vec2(0.0, 0.0)

    kick_target = None
    if (ball.position - me.position).length_sq() < 4.0:
        kick_x = pitch.max_x - 5.0 if defending_left else pitch.min_x + 5.0
        kick_target = Vec2(kick_x, 0.0)

    return Action(move=move, kick_target=kick_target)
""",
	"Midfielder": """from ai.api import Action, GameState, Vec2

def decide(state: GameState) -> Action:
    me = state.me
    ball = state.ball
    pitch = state.pitch

    my_dist_sq = (ball.position - me.position).length_sq()
    closest_dist_sq = min(
        ((tm.position - ball.position).length_sq() for tm in state.teammates),
		default=float("inf")
    )
    i_am_closest = my_dist_sq <= closest_dist_sq

    if i_am_closest:
        target = ball.position
    else:
        target = Vec2(ball.position.x * 0.3, ball.position.y * 0.4)

    to_target = target - me.position
    dist_sq = to_target.length_sq()
    move = to_target.normalized() * 4.0 if dist_sq > 0.5 else Vec2(0.0, 0.0)

    kick_target = None
    if my_dist_sq < 4.0:
        attacking_left = me.position.x < 0
        forward_tms = [
            tm for tm in state.teammates
            if (attacking_left and tm.position.x > me.position.x) or
               (not attacking_left and tm.position.x < me.position.x)
        ]
        if forward_tms:
            kick_target = max(
                forward_tms,
                key=lambda t: t.position.x if attacking_left else -t.position.x
            ).position
        else:
            goal_x = pitch.max_x - 5.0 if attacking_left else pitch.min_x + 5.0
            kick_target = Vec2(goal_x, 0.0)

    return Action(move=move, kick_target=kick_target)
""",
	"Attacker": """from ai.api import Action, GameState, Vec2

def decide(state: GameState) -> Action:
    me = state.me
    ball = state.ball
    pitch = state.pitch

    attacking_left = me.position.x < 0
    goal_x = pitch.max_x - 3.0 if attacking_left else pitch.min_x + 3.0

    dist_to_ball_sq = (ball.position - me.position).length_sq()
    ball_ahead = (attacking_left and ball.position.x > me.position.x) or \
                 (not attacking_left and ball.position.x < me.position.x)

    if ball_ahead or dist_to_ball_sq < 100.0:
        target = ball.position
    else:
        run_x = ball.position.x + (15.0 if attacking_left else -15.0)
        run_x = max(pitch.min_x + 5.0, min(pitch.max_x - 5.0, run_x))
        target = Vec2(run_x, me.position.y * 0.5)

    to_target = target - me.position
    dist_sq = to_target.length_sq()
    move = to_target.normalized() * 5.0 if dist_sq > 0.25 else Vec2(0.0, 0.0)

    kick_target = None
    if dist_to_ball_sq < 9.0:
        goal_y = 6.0 if me.position.y < 0 else -6.0
        kick_target = Vec2(goal_x, goal_y)

    return Action(move=move, kick_target=kick_target)
""",
	"Blank": """from ai.api import Action, GameState, Vec2

def decide(state: GameState) -> Action:
    # state.me         — your player (position, velocity, speed, kick_strength)
    # state.teammates  — list of your teammates
    # state.opponents  — list of opponents
    # state.ball       — ball (position, velocity)
    # state.pitch      — pitch bounds (min_x, max_x, min_y, max_y)
    # state.tick       — current tick number
    #
    # Return Action(move=Vec2, kick_target=Vec2 or None)
    # move: desired acceleration vector
    # kick_target: world position to kick toward, or None

    return Action(move=Vec2(0.0, 0.0), kick_target=None)
""",
}

# --------------------------------------------------------------------------
# State
# --------------------------------------------------------------------------
var _player_id: String = ""
var _slot_team: int = 0
var _slot_index: int = 0
var _code_edit: TextEdit
var _status_label: Label
var _template_option: OptionButton
var _network: Network
var _title_label: Label

# --------------------------------------------------------------------------
# Public API
# --------------------------------------------------------------------------

func open_for_player(team: int, slot_index: int, player_id: String, current_code: String) -> void:
	_slot_team = team
	_slot_index = slot_index
	_player_id = player_id
	_title_label.text = "Bot Editor — %s (Team %s, Slot %d)" % [player_id, "A" if team == 0 else "B", slot_index + 1]
	if current_code.strip_edges().is_empty():
		_code_edit.text = TEMPLATES["Chase Ball (Default)"]
	else:
		_code_edit.text = current_code
	_set_status("")
	show()


# --------------------------------------------------------------------------
# Lifecycle
# --------------------------------------------------------------------------

func _ready() -> void:
	_build_ui()
	_network = _find_network(get_tree().root)
	hide()


# --------------------------------------------------------------------------
# UI
# --------------------------------------------------------------------------

func _build_ui() -> void:
	# Dark semi-transparent background
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.05, 0.05, 0.96)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var vbox := VBoxContainer.new()
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vbox.add_theme_constant_override("separation", 8)
	# Leave some margin
	vbox.offset_left = 40
	vbox.offset_right = -40
	vbox.offset_top = 30
	vbox.offset_bottom = -30
	add_child(vbox)

	# --- Top bar ---
	var top_bar := HBoxContainer.new()
	vbox.add_child(top_bar)

	_title_label = Label.new()
	_title_label.text = "Bot Editor"
	_title_label.add_theme_font_size_override("font_size", 18)
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(_title_label)

	var close_btn := Button.new()
	close_btn.text = "✕ Close"
	close_btn.pressed.connect(_on_close)
	top_bar.add_child(close_btn)

	# --- Template picker ---
	var tmpl_bar := HBoxContainer.new()
	vbox.add_child(tmpl_bar)

	var tmpl_label := Label.new()
	tmpl_label.text = "Load template:"
	tmpl_bar.add_child(tmpl_label)

	_template_option = OptionButton.new()
	for key in TEMPLATES.keys():
		_template_option.add_item(key)
	_template_option.item_selected.connect(_on_template_selected)
	tmpl_bar.add_child(_template_option)

	# --- API cheatsheet ---
	var hint := Label.new()
	hint.text = "state.me · state.ball · state.teammates · state.opponents · state.pitch  |  Action(move=Vec2, kick_target=Vec2|None)"
	hint.add_theme_font_size_override("font_size", 11)
	hint.modulate = Color(0.7, 0.85, 1.0)
	vbox.add_child(hint)

	# --- Code editor ---
	_code_edit = TextEdit.new()
	_code_edit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_code_edit.syntax_highlighter = null  # plain for now
	# Monospace feel via theme override — best-effort without a custom font
	_code_edit.add_theme_font_size_override("font_size", 14)
	_code_edit.wrap_mode = TextEdit.LINE_WRAPPING_NONE
	vbox.add_child(_code_edit)

	# --- Bottom bar ---
	var bot_bar := HBoxContainer.new()
	bot_bar.add_theme_constant_override("separation", 12)
	vbox.add_child(bot_bar)

	_status_label = Label.new()
	_status_label.text = ""
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bot_bar.add_child(_status_label)

	var validate_btn := Button.new()
	validate_btn.text = "✔ Validate"
	validate_btn.pressed.connect(_on_validate)
	bot_bar.add_child(validate_btn)

	var save_btn := Button.new()
	save_btn.text = "💾 Save & Close"
	save_btn.add_theme_font_size_override("font_size", 16)
	save_btn.pressed.connect(_on_save)
	bot_bar.add_child(save_btn)


# --------------------------------------------------------------------------
# Handlers
# --------------------------------------------------------------------------

func _on_template_selected(index: int) -> void:
	var key: String = _template_option.get_item_text(index)
	if TEMPLATES.has(key):
		_code_edit.text = TEMPLATES[key]
		_set_status("Loaded template: %s" % key)


func _on_validate() -> void:
	if not _network:
		_set_status("⚠ No network node found.")
		return
	_set_status("Validating…")
	_do_validate_via_http()


func _do_validate_via_http() -> void:
	# Use a one-shot HTTPRequest so we don't interfere with Network's own state
	var http := HTTPRequest.new()
	add_child(http)
	http.request_completed.connect(func(result, code, _headers, body):
		http.queue_free()
		if result != HTTPRequest.RESULT_SUCCESS or code != 200:
			_set_status("⚠ Could not reach server (is it running?)")
			return
		var json := JSON.new()
		if json.parse(body.get_string_from_utf8()) != OK:
			_set_status("⚠ Bad response from server.")
			return
		var data = json.get_data()
		if data.get("ok", false):
			_set_status("✅ Syntax OK — no errors found.")
		else:
			_set_status("❌ %s" % data.get("error", "Unknown error"))
	)
	var payload := JSON.stringify({ "source": _code_edit.text })
	var base_url: String = "http://localhost:8000"
	if _network:
		base_url = _network.base_url
	http.request(
		base_url.rstrip("/") + "/bot/validate",
		PackedStringArray(["Content-Type: application/json"]),
		HTTPClient.METHOD_POST,
		payload
	)


func _on_save() -> void:
	emit_signal("code_saved", _slot_team, _slot_index, _code_edit.text)
	hide()
	emit_signal("editor_closed")


func _on_close() -> void:
	hide()
	emit_signal("editor_closed")


# --------------------------------------------------------------------------
# Helpers
# --------------------------------------------------------------------------

func _set_status(msg: String) -> void:
	if _status_label:
		_status_label.text = msg


func _find_network(node: Node) -> Network:
	if node is Network:
		return node
	for child in node.get_children():
		var found := _find_network(child)
		if found:
			return found
	return null
