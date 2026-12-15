extends Node2D
## The Sea King. A huge flat-shaded silhouette that hunts the diver once the
## hidden clock runs out or the diver goes too deep. It does not teleport:
## it rises from the dark and physically chases, and touches to end the run.
## All tuning lives in the inspector (scenes/world/monster.tscn).

signal caught_player

@export_group("Chase")
@export var chase_speed := 148.0
@export var surge_amount := 0.14
@export var surge_rate := 1.7
@export var turn_speed := 5.0
@export var contact_radius := 120.0
@export var spawn_offset := Vector2(-1050.0, 900.0)

@export_group("Bounds")
@export var chase_min := Vector2(-6000.0, 200.0)
@export var chase_max := Vector2(6000.0, 4980.0)
@export var spawn_min := Vector2(-5800.0, 900.0)
@export var spawn_max := Vector2(5800.0, 4900.0)

@export_group("Placeholder Art")
@export var body_size := Vector2(340.0, 170.0)
@export var body_color := Color(0.055, 0.07, 0.08)

var active := false
var target: Node2D = null

var _time := 0.0
var _caught := false


func _ready() -> void:
	add_to_group("monster")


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
	global_position = target.global_position + spawn_offset
	global_position.x = clampf(global_position.x, spawn_min.x, spawn_max.x)
	global_position.y = clampf(global_position.y, spawn_min.y, spawn_max.y)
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
	var speed := chase_speed * (1.0 + surge_amount * sin(_time * surge_rate))
	global_position += dir * speed * delta
	rotation = lerp_angle(rotation, dir.angle(), 1.0 - exp(-turn_speed * delta))

	global_position.x = clampf(global_position.x, chase_min.x, chase_max.x)
	global_position.y = clampf(global_position.y, chase_min.y, chase_max.y)

	if dist < contact_radius:
		_caught = true
		active = false
		set_physics_process(false)
		caught_player.emit()


func _draw() -> void:
	# PLACEHOLDER: one big block. No eyes, fins, or extra shapes.
	draw_rect(Rect2(-body_size * 0.5, body_size), body_color)
