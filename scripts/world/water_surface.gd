extends Node2D
## PLACEHOLDER surface: one flat animated line. The sky is the clock, so this is
## only the visual reminder of where the boat and the air are.

const HALF_WIDTH := 1950.0
const SEGMENTS := 60

var _time := 0.0


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	var points := PackedVector2Array()
	for i in range(SEGMENTS + 1):
		var x := -HALF_WIDTH + (2.0 * HALF_WIDTH) * float(i) / float(SEGMENTS)
		var y := sin(x * 0.009 + _time * 1.1) * 3.0
		points.append(Vector2(x, y))
	draw_polyline(points, Color(0.35, 0.7, 0.85, 0.6), 2.0, true)
