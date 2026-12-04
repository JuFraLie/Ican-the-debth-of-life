extends Node2D
## PLACEHOLDER PLAYER: one block. No animation. Replace later.

const SIZE := Vector2(44.0, 26.0)
const COLOR := Color(0.34, 0.5, 0.58)


func _draw() -> void:
	draw_rect(Rect2(-SIZE * 0.5, SIZE), COLOR)
