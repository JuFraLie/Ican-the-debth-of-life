extends Node2D
## The Sea King. A huge flat-shaded silhouette that hunts the diver once the
## hidden clock runs out or the diver goes too deep. It does not teleport:
## it rises from the dark and physically chases, and touches to end the run.

signal caught_player

const CHASE_SPEED := 148.0
const CONTACT_RADIUS := 120.0
const SPAWN_OFFSET := Vector2(-1050.0, 900.0)
const BODY_COLOR := Color(0.055, 0.07, 0.08)

var active := false
var target: Node2D = null

var _time := 0.0
var _caught := false


func setup(target_node: Node2D) -> void:
	target = target_node
	visible = false
	set_physics_process(false)


func begin_hunt() -> void:
	if target == null:
		return
	active = true
	_caught = false
	visible = true
	_time = 0.0
	global_position = target.global_position + SPAWN_OFFSET
	global_position.x = clampf(global_position.x, -5800.0, 5800.0)
	global_position.y = clampf(global_position.y, 900.0, 4900.0)
	rotation = (target.global_position - global_position).angle()
	set_physics_process(true)


func end_hunt() -> void:
	active = false
	visible = false
	set_physics_process(false)


func _physics_process(delta: float) -> void:
	if not active or target == null or _caught:
		return
	if not is_instance_valid(target):
		return

	_time += delta
	var to_player: Vector2 = target.global_position - global_position
	var dist: float = to_player.length()
	if dist < 1.0:
		return

	var dir := to_player / dist
	# A slow surge, not a smooth glide.
	var speed := CHASE_SPEED * (1.0 + 0.14 * sin(_time * 1.7))
	global_position += dir * speed * delta
	rotation = lerp_angle(rotation, dir.angle(), 1.0 - exp(-5.0 * delta))

	global_position.x = clampf(global_position.x, -6000.0, 6000.0)
	global_position.y = clampf(global_position.y, 200.0, 4980.0)

	if dist < CONTACT_RADIUS:
		_caught = true
		active = false
		set_physics_process(false)
		caught_player.emit()


func _draw() -> void:
	# PLACEHOLDER: one big block. No eyes, fins, or extra shapes.
	draw_rect(Rect2(-170.0, -85.0, 340.0, 170.0), BODY_COLOR)
