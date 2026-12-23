extends Node2D
## Visual spear gun; rotates toward the mouse. Texture lives in scenes/player.tscn.
## Roll (scale.y) digeser halus dengan hysteresis biar gagang nggak melompat
## waktu bidikan lewat vertikal; target tangan ikut bergeser mulus.

const ROLL_DEADZONE := 0.12
const ROLL_RESPONSE := 24.0

var _roll_sign := 1.0


func _process(delta: float) -> void:
	var to_mouse := get_global_mouse_position() - global_position
	if to_mouse.length() > 0.5:
		rotation = to_mouse.angle()
	# Jaga grip tetap di bawah waktu ngarah ke kiri, tanpa jitter di vertikal.
	var c := cos(rotation)
	if c > ROLL_DEADZONE:
		_roll_sign = 1.0
	elif c < -ROLL_DEADZONE:
		_roll_sign = -1.0
	scale.y = lerpf(scale.y, _roll_sign, 1.0 - exp(-ROLL_RESPONSE * delta))


func aim_direction() -> Vector2:
	return Vector2.RIGHT.rotated(rotation)
