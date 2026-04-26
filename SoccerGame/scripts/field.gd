extends Node2D
## Field scene: pitch with lines and markings.
## Center circle is drawn in code.

const CENTER_CIRCLE_RADIUS := 91.5

func _ready() -> void:
	_draw_center_circle()

func _draw_center_circle() -> void:
	var line: Line2D = $CenterCircle
	var points: PackedVector2Array = PackedVector2Array()
	var steps := 64
	for i in range(steps + 1):
		var angle := TAU * float(i) / float(steps)
		points.append(Vector2(cos(angle), sin(angle)) * CENTER_CIRCLE_RADIUS)
	line.points = points
