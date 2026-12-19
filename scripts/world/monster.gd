extends Node2D
## Ikan Raja Laut (Latimeria menadoensis): silhouette pemburu dari kegelapan.

signal caught_player

@export_group("Identity")
## Nama yang tampil di ending deng dokumentasi.
@export var display_name := "Ikan Raja Laut (Latimeria menadoensis)"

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
var _growl_timer := 0.0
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
	_growl_timer = randf_range(3.4, 4.6)
	Sfx.play_at(&"monster_roar", global_position, randf_range(0.94, 1.02), 0.0)
	set_physics_process(true)


func end_hunt() -> void:
	active = false
	visible = false
	_growl_timer = 0.0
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
	# Serangan pelan-pelan, seng meluncur mulus terus.
	var speed := chase_speed * (1.0 + surge_amount * sin(_time * surge_rate))
	global_position += dir * speed * delta
	rotation = lerp_angle(rotation, dir.angle(), 1.0 - exp(-turn_speed * delta))

	global_position.x = clampf(global_position.x, chase_min.x, chase_max.x)
	global_position.y = clampf(global_position.y, chase_min.y, chase_max.y)

	_growl_timer -= delta
	if _growl_timer <= 0.0:
		_growl_timer = randf_range(3.8, 6.0)
		Sfx.play_at(&"monster_growl", global_position, randf_range(0.9, 1.06), 0.0)

	if dist < contact_radius:
		_caught = true
		active = false
		set_physics_process(false)
		caught_player.emit()


func _draw() -> void:
	# Placeholder satu balok gede dulu.
	draw_rect(Rect2(-body_size * 0.5, body_size), body_color)
