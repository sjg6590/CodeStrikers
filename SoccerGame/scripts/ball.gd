extends Node2D
## Ball scene: the soccer ball. Position is driven by match controller.

const DEFAULT_BALL_RADIUS := 10.0

@onready var sprite: Polygon2D = $Sprite
var ball_radius: float = DEFAULT_BALL_RADIUS

func _ready() -> void:
	_draw_ball()


func set_radius(new_radius: float) -> void:
	# Keep visual radius aligned with physics radius for accurate contact perception.
	ball_radius = max(1.0, new_radius)
	if sprite:
		_draw_ball()

func _draw_ball() -> void:
	var points: PackedVector2Array = PackedVector2Array()
	var steps := 24
	for i in range(steps):
		var angle := TAU * float(i) / float(steps)
		points.append(Vector2(cos(angle), sin(angle)) * ball_radius)
	sprite.polygon = points
