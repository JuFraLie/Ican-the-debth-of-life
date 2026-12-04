extends Node2D
## PLACEHOLDER FISH: one block. No animation. Replace later.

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
	add_to_group("fish")
	z_index = -2
	queue_redraw()


func _process(delta: float) -> void:
	if not alive:
		return

	var fleeing := false
	var player: Node = get_tree().get_first_node_in_group("player")
	if player != null and not player.hiding:
		var to_player: Vector2 = player.global_position - global_position
		if to_player.length() < FLEE_RADIUS and to_player.length() > 1.0:
			_direction = signf(to_player.x)
			fleeing = true

	var current_speed := speed * (2.8 if fleeing else 1.0)
	position.x += _direction * current_speed * delta
	position.y = _base_y

	if position.x < -6200.0:
		position.x = 6200.0
	elif position.x > 6200.0:
		position.x = -6200.0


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
	var s := body_scale
	draw_rect(Rect2(-11.0 * s, -5.0 * s, 22.0 * s, 10.0 * s), tint)
