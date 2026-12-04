extends Node2D
## PLACEHOLDER ART: a plain block diver. Replace this scene/script later.

var kick := 0.0
var swim_power := 0.0
var hiding := false


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var body := Color(0.13, 0.22, 0.28)
	var edge := Color(0.36, 0.52, 0.58)
	var block := Color(0.2, 0.32, 0.38)
	var swing := sin(kick) * (3.0 + swim_power * 5.0)
	if hiding:
		swing *= 0.2

	# Fins: two small blocks that flap.
	draw_rect(Rect2(-34.0, -9.0 + swing, 10.0, 5.0), block)
	draw_rect(Rect2(-34.0, 4.0 - swing, 10.0, 5.0), block)

	# Body block.
	draw_rect(Rect2(-24.0, -11.0, 46.0, 22.0), body)
	draw_rect(Rect2(-24.0, -11.0, 46.0, 22.0), edge, false, 2.0)

	# Head / mask block.
	draw_rect(Rect2(22.0, -8.0, 14.0, 14.0), block)
	draw_rect(Rect2(22.0, -8.0, 14.0, 14.0), edge, false, 1.5)
	draw_rect(Rect2(29.0, -4.0, 4.0, 4.0), Color(0.65, 0.85, 0.9))

	# Direction nose.
	draw_colored_polygon(PackedVector2Array([
		Vector2(36.0, -1.0),
		Vector2(44.0, 1.0),
		Vector2(36.0, 3.0),
	]), edge)
