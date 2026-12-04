extends Node2D
## PLACEHOLDER DIVER: a plain block with one flapping fin and a nose.
## Replace this whole script/scene when real art exists.

var kick := 0.0
var swim_power := 0.0
var hiding := false

const BODY := Color(0.16, 0.26, 0.33)
const FIN := Color(0.24, 0.38, 0.44)
const MASK := Color(0.62, 0.82, 0.86)


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var swing := sin(kick) * (2.0 + swim_power * 4.0)
	if hiding:
		swing *= 0.2

	# Fins (two small blocks).
	draw_rect(Rect2(-29.0, -8.0 + swing, 9.0, 5.0), FIN)
	draw_rect(Rect2(-29.0, 3.0 - swing, 9.0, 5.0), FIN)

	# Body.
	draw_rect(Rect2(-21.0, -10.0, 42.0, 20.0), BODY)

	# Mask block.
	draw_rect(Rect2(18.0, -7.0, 13.0, 14.0), FIN)
	draw_rect(Rect2(25.0, -3.0, 4.0, 4.0), MASK)

	# Nose marker for facing.
	draw_rect(Rect2(31.0, -1.0, 6.0, 3.0), MASK)
