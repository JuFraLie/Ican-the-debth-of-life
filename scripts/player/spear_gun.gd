extends Node2D
## Visual spear gun; rotates toward the mouse. Texture lives in scenes/player.tscn.

func _process(_delta: float) -> void:
	var to_mouse := get_global_mouse_position() - global_position
	if to_mouse.length() > 0.5:
		rotation = to_mouse.angle()
	# Jaga grip tetap di bawah waktu ngarah ke kiri.
	scale.y = -1.0 if cos(rotation) < 0.0 else 1.0


func aim_direction() -> Vector2:
	return Vector2.RIGHT.rotated(rotation)
