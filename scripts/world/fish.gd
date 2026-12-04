extends Node2D
## PLACEHOLDER FISH: rectangles only. The point is the gameplay data + behaviour,
## not the look. Replace _draw() and the shape later with real art.

signal caught(fish: Node2D)

const PIXELS_PER_METER := 32.0
const FLEE_RADIUS := 74.0
const CALM_SPEED := 24.0

var fish_name := "Fish"
var base_value := 10_000
var weight := 1.0
var zone := 1
var size_mult := 1.0
var speed := CALM_SPEED
var body_scale := 1.0
var tint := Color(0.45, 0.6, 0.58, 0.85)
var alive := true

var _direction := -1.0
var _base_y := 0.0
var _phase := 0.0
var _time := 0.0
var _flee := 0.0


func configure(data: Dictionary) -> void:
	fish_name = String(data.get("name", "Fish"))
	base_value = int(data.get("value", 10_000))
	weight = float(data.get("weight", 1.0))
	zone = int(data.get("zone", 1))
	body_scale = float(data.get("scale", 1.0))
	speed = float(data.get("speed", CALM_SPEED))
	tint = data.get("color", tint)
	size_mult = randf_range(0.8, 1.3)
	_direction = -1.0 if randf() < 0.5 else 1.0
	_base_y = position.y
	_phase = randf() * TAU
	add_to_group("fish")
	z_index = -2
	queue_redraw()


func _process(delta: float) -> void:
	if not alive:
		return
	_time += delta
	_flee = maxf(0.0, _flee - delta)

	var player: Node = get_tree().get_first_node_in_group("player")
	var fleeing := _flee > 0.0
	if player != null and not player.hiding:
		var to_player: Vector2 = player.global_position - global_position
		if to_player.length() < FLEE_RADIUS and to_player.length() > 1.0:
			_direction = signf(to_player.x)
			fleeing = true

	var current_speed := speed * (2.8 if fleeing else 1.0)
	position.x += _direction * current_speed * delta
	position.y = _base_y + sin(_time * 1.1 + _phase) * (2.0 if fleeing else 7.0)

	if position.x < -1830.0:
		position.x = 1830.0
	elif position.x > 1830.0:
		position.x = -1830.0
	queue_redraw()


## Called by the player's spear. Returns the catch record.
func spear_hit() -> Dictionary:
	alive = false
	var value: int = Economy.catch_value(base_value, size_mult, 1.0, zone)
	var data := {
		"name": fish_name,
		"value": value,
		"weight": weight,
		"condition": 1.0,
	}
	caught.emit(self)
	return data


func _draw() -> void:
	if not alive:
		return
	# One body block and one tail block. That is the whole placeholder.
	var s := body_scale
	var body := Rect2(-9.0 * s, -4.0 * s, 18.0 * s, 8.0 * s)
	draw_rect(body, tint)
	draw_rect(Rect2(-14.0 * s, -5.0 * s, 5.0 * s, 10.0 * s), tint.darkened(0.25))
	draw_rect(Rect2(7.0 * s, -1.5 * s, 2.0 * s, 3.0 * s), Color(0.02, 0.04, 0.05, 0.9))
