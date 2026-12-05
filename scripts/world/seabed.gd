@tool
extends StaticBody2D
class_name Seabed
## Builds the dark seabed polygon from the shared WorldSettings resource.
## It draws in the editor so you can see the floor while placing things, and
## creates its collision only when the game runs.

@export var settings: WorldSettings
@export var sample_step := 110.0
@export var fill_color := Color(0.14, 0.17, 0.18)
@export_flags_2d_physics var collision_layer_bits := 1

var _polygon := PackedVector2Array()
var _shape: CollisionPolygon2D


func _ready() -> void:
	if settings != null and not settings.changed.is_connected(_rebuild):
		settings.changed.connect(_rebuild)
	_rebuild()


func _rebuild() -> void:
	if settings == null:
		return

	var top := PackedVector2Array()
	var x := settings.world_left
	while x <= settings.world_right:
		top.append(Vector2(x, settings.floor_y(x)))
		x += sample_step
	top.append(Vector2(settings.world_right, settings.floor_y(settings.world_right)))

	_polygon = top.duplicate()
	_polygon.append(Vector2(settings.world_right, settings.floor_bottom))
	_polygon.append(Vector2(settings.world_left, settings.floor_bottom))

	if not Engine.is_editor_hint():
		collision_layer = collision_layer_bits
		collision_mask = 0
		_ensure_collision()

	queue_redraw()


func _ensure_collision() -> void:
	if _shape == null:
		_shape = get_node_or_null("Collision") as CollisionPolygon2D
	if _shape == null:
		_shape = CollisionPolygon2D.new()
		_shape.name = "Collision"
		add_child(_shape)
	_shape.polygon = _polygon


func floor_depth(x: float) -> float:
	return settings.floor_depth(x) if settings != null else 0.0


func floor_y(x: float) -> float:
	return settings.floor_y(x) if settings != null else 0.0


func _draw() -> void:
	if _polygon.size() >= 3:
		draw_colored_polygon(_polygon, fill_color)
