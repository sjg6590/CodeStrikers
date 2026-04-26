extends Node2D
## Player scene: represents one player on the field.
## Set position via match controller; label shows lineup position (GK/LB/CB/etc).

const DEFAULT_BODY_RADIUS := 14.0

@onready var body: Polygon2D = $Body
@onready var number_label: Label = $NumberLabel

var team_id: int = 0
var position_label: String = ""
var body_radius: float = DEFAULT_BODY_RADIUS

# Team colors (left = red, right = blue)
const TEAM_COLORS: Array[Color] = [
	Color(0.9, 0.2, 0.2),
	Color(0.2, 0.3, 0.9),
]

func _ready() -> void:
	_draw_body_circle()
	_update_appearance()
	_update_label_layout()

func set_team(id: int) -> void:
	team_id = clampi(id, 0, TEAM_COLORS.size() - 1)
	_update_appearance()

func set_position_label(label: String) -> void:
	position_label = label.strip_edges()
	if position_label.is_empty():
		# Node name is set to replay player id (e.g. team_a_p3) when meta had no slot label.
		var nm := str(name).strip_edges()
		if not nm.is_empty():
			var idx := nm.rfind("_")
			if idx >= 0 and idx + 1 < nm.length():
				number_label.text = nm.substr(idx + 1).to_upper()
			else:
				number_label.text = nm.to_upper()
		else:
			number_label.text = "?"
	else:
		number_label.text = position_label
	_update_label_layout()


func set_radius(new_radius: float) -> void:
	# Keep visual radius aligned with physics radius for accurate contact perception.
	body_radius = max(2.0, new_radius)
	if body:
		_draw_body_circle()
	_update_label_layout()

func _draw_body_circle() -> void:
	var points: PackedVector2Array = PackedVector2Array()
	var steps := 24
	for i in range(steps):
		var angle := TAU * float(i) / float(steps)
		points.append(Vector2(cos(angle), sin(angle)) * body_radius)
	body.polygon = points

func _update_appearance() -> void:
	if body:
		body.color = TEAM_COLORS[team_id]


func _update_label_layout() -> void:
	if number_label == null:
		return
	number_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	number_label.size = Vector2(44, 18)
	number_label.position = Vector2(-22, -(body_radius + 18.0))
	number_label.add_theme_font_size_override("font_size", 12)
