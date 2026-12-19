@tool
extends Polygon2D
class_name BottomFog
## A murky fog layer hugging the seabed. It fades from opaque near the floor to
## transparent above it, so the bottom of the sea reads as depth and haze.
## Visual only, and it follows the floor profile from WorldSettings.

@export var settings: WorldSettings
@export var fog_height := 170.0
@export var fog_color := Color(0.10, 0.09, 0.17, 0.45)
@export var sample_step := 120.0


func _ready() -> void:
	if settings != null and not settings.changed.is_connected(_rebuild):
		settings.changed.connect(_rebuild)
	_rebuild()


func _rebuild() -> void:
	if settings == null:
		return

	var polygon := PackedVector2Array()
	var colors := PackedColorArray()
	var top_color := Color(fog_color.r, fog_color.g, fog_color.b, 0.0)

	var x := settings.world_left
	while x < settings.world_right:
		polygon.append(Vector2(x, settings.floor_y(x)))
		colors.append(fog_color)
		x += sample_step
	polygon.append(Vector2(settings.world_right, settings.floor_y(settings.world_right)))
	colors.append(fog_color)

	var top := PackedVector2Array()
	var top_colors := PackedColorArray()
	x = settings.world_left
	while x < settings.world_right:
		top.append(Vector2(x, settings.floor_y(x) - fog_height))
		top_colors.append(top_color)
		x += sample_step
	top.append(Vector2(settings.world_right, settings.floor_y(settings.world_right) - fog_height))
	top_colors.append(top_color)

	for i in range(top.size() - 1, -1, -1):
		polygon.append(top[i])
		colors.append(top_colors[i])

	self.polygon = polygon
	self.vertex_colors = colors
	self.color = Color.WHITE
	queue_redraw()
