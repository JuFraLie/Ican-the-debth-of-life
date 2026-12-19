extends Node2D
## Placeholder Raka: satu kotak, ukuran deng warna di inspector.

@export var size := Vector2(44.0, 26.0):
	set(value):
		size = value
		queue_redraw()
@export var color := Color(0.34, 0.5, 0.58):
	set(value):
		color = value
		queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(-size * 0.5, size), color)
