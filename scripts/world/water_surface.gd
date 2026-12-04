extends Node2D
## Animated surface line. The sky is the clock, so this is the visual reminder
## of where the boat and the air are.

const HALF_WIDTH := 1950.0
const SEGMENTS := 180

var _time := 0.0


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	var points := PackedVector2Array()
	for i in range(SEGMENTS + 1):
		var x := -HALF_WIDTH + (2.0 * HALF_WIDTH) * float(i) / float(SEGMENTS)
		var y := sin(x * 0.009 + _time * 1.15) * 3.6 + sin(x * 0.021 - _time * 0.7) * 1.8
		points.append(Vector2(x, y))

	draw_polyline(points, Color(0.34, 0.68, 0.82, 0.55), 2.0, true)

	var under := PackedVector2Array()
	for point in points:
		under.append(point + Vector2(0.0, 7.0))
	draw_polyline(under, Color(0.18, 0.44, 0.52, 0.25), 1.2, true)

	var glints := PackedVector2Array()
	for i in range(0, SEGMENTS + 1, 12):
		glints.append(points[i] + Vector2(0.0, 1.0))
	draw_polyline(glints, Color(0.62, 0.82, 0.86, 0.4), 1.0, true)
