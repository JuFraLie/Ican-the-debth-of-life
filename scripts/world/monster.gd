extends Node2D
## The Sea King. A huge flat-shaded silhouette that hunts the diver once the
## hidden clock runs out or the diver goes too deep. It does not teleport:
## it rises from the dark and physically chases, and touches to end the run.

signal caught_player

const CHASE_SPEED := 148.0
const CONTACT_RADIUS := 120.0
const SPAWN_OFFSET := Vector2(-1050.0, 900.0)
const BODY_COLOR := Color(0.012, 0.02, 0.03)
const FIN_COLOR := Color(0.03, 0.045, 0.06)
const EYE_COLOR := Color(0.95, 0.62, 0.34)
const GILL_COLOR := Color(0.08, 0.11, 0.13)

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
	# Forward is +X. Everything is flat, chunky, and hand-placed.
	# Main body.
	draw_rect(Rect2(-150.0, -70.0, 300.0, 140.0), BODY_COLOR)
	# Tapered snout.
	draw_colored_polygon(
		PackedVector2Array([
			Vector2(150.0, -70.0),
			Vector2(255.0, -20.0),
			Vector2(255.0, 20.0),
			Vector2(150.0, 70.0),
		]),
		BODY_COLOR
	)
	# Tail.
	draw_colored_polygon(
		PackedVector2Array([
			Vector2(-150.0, -72.0),
			Vector2(-285.0, 0.0),
			Vector2(-150.0, 72.0),
		]),
		FIN_COLOR
	)
	# Dorsal fin.
	draw_colored_polygon(
		PackedVector2Array([
			Vector2(-90.0, -70.0),
			Vector2(10.0, -160.0),
			Vector2(95.0, -70.0),
		]),
		FIN_COLOR
	)
	# Lower fin.
	draw_colored_polygon(
		PackedVector2Array([
			Vector2(-70.0, 70.0),
			Vector2(0.0, 140.0),
			Vector2(80.0, 70.0),
		]),
		FIN_COLOR
	)
	# Gills, a few flat slashes.
	for i in range(3):
		var x := -55.0 + i * 26.0
		draw_rect(Rect2(x, -44.0, 7.0, 88.0), GILL_COLOR)
	# Eyes. The only warm thing in the dark.
	draw_rect(Rect2(168.0, -40.0, 30.0, 24.0), EYE_COLOR)
	draw_rect(Rect2(168.0, 16.0, 30.0, 24.0), EYE_COLOR)
	# Mouth.
	draw_line(Vector2(190.0, 0.0), Vector2(255.0, 0.0), Color(0.12, 0.02, 0.02), 6.0)
