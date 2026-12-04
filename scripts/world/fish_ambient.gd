extends Node2D
## PLACEHOLDER ART: ambient fish are moving blocks. Replace with real fish later.

var direction := -1.0
var speed := 20.0
var base_y := 0.0
var phase := 0.0
var body_scale := 1.0
var tint := Color(0.5, 0.72, 0.7, 0.55)

var _time := 0.0


func setup(y: float, dir: float, spd: float, scale_factor: float, color: Color) -> void:
	base_y = y
	position.y = y
	direction = dir
	speed = spd
	body_scale = scale_factor
	tint = color
	phase = randf() * TAU
	scale.x = direction


func _process(delta: float) -> void:
	_time += delta
	var current_speed := speed
	if Threat.is_stalking():
		current_speed = maxf(speed, 85.0)
	position.x += direction * current_speed * delta
	position.y = base_y + sin(_time * 0.9 + phase) * 6.0
	if position.x < -1880.0:
		position.x = 1880.0
	elif position.x > 1880.0:
		position.x = -1880.0
	queue_redraw()


func _draw() -> void:
	var s := body_scale
	draw_rect(Rect2(-7.0 * s, -3.0 * s, 13.0 * s, 6.0 * s), tint)
	draw_rect(Rect2(-11.0 * s, -2.0 * s, 4.0 * s, 4.0 * s), tint.darkened(0.2))
	draw_rect(Rect2(4.0 * s, -1.5 * s, 2.0 * s, 2.0 * s), Color(0.02, 0.05, 0.05, 0.8))
