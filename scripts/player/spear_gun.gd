extends Node2D
## PLACEHOLDER SPEAR GUN: its own single block, aimed with the mouse.
## Kept as a separate node so it can be swapped for a real asset later.
## Length, thickness and colour are exported on the Player/SpearGun node.

@export var length := 34.0:
	set(value):
		length = value
		queue_redraw()
@export var thickness := 8.0:
	set(value):
		thickness = value
		queue_redraw()
@export var color := Color(0.62, 0.56, 0.4):
	set(value):
		color = value
		queue_redraw()


func _process(_delta: float) -> void:
	var to_mouse := get_global_mouse_position() - global_position
	if to_mouse.length() > 0.5:
		rotation = to_mouse.angle()


func aim_direction() -> Vector2:
	return Vector2.RIGHT.rotated(rotation)


func _draw() -> void:
	draw_rect(Rect2(0.0, -thickness * 0.5, length, thickness), color)
