@tool
extends Node2D
class_name WaterSurface
## Garis datar permukaan laut. Ngana bisa ubah panjang atau warnanya di inspector.

@export var length := 12500.0:
	set(value):
		length = value
		queue_redraw()
@export var thickness := 2.0:
	set(value):
		thickness = value
		queue_redraw()
@export var fill_color := Color(0.78, 0.88, 0.94, 0.55):
	set(value):
		fill_color = value
		queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(-length * 0.5, -thickness * 0.5, length, thickness), fill_color)
