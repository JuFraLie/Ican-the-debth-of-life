@tool
extends Node2D
class_name RockScatter
## Natural seabed rocks. Visual only, rooted to the floor. Rocks are built from
## irregular silhouettes instead of rectangles so the seafloor reads as real
## terrain. Edit the seed, count and colours in the inspector.

@export var settings: WorldSettings
@export var scatter_seed := 90421
@export var count := 92
@export var edge_margin := 60.0
@export var min_size := Vector2(50.0, 20.0)
@export var max_size := Vector2(190.0, 170.0)
@export var fill_color := Color(0.16, 0.19, 0.2)
@export var rim_color := Color(0.2, 0.25, 0.27, 0.9)

var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	if settings != null and not settings.changed.is_connected(queue_redraw):
		settings.changed.connect(queue_redraw)
	queue_redraw()


func _draw() -> void:
	if settings == null:
		return

	_rng.seed = scatter_seed
	for i in range(count):
		var x := _rng.randf_range(settings.world_left + edge_margin, settings.world_right - edge_margin)
		var floor_y := settings.floor_y(x)
		var w := _rng.randf_range(min_size.x, max_size.x)
		var h := _rng.randf_range(min_size.y, max_size.y)
		_draw_rock(Vector2(x, floor_y), w, h)

		# A few pebbles around the base of the bigger rocks.
		if h > 70.0:
			for p in range(_rng.randi_range(2, 5)):
				var px := x + _rng.randf_range(-w * 0.9, w * 0.9)
				var pfloor := settings.floor_y(px)
				var pw := _rng.randf_range(6.0, 20.0)
				var ph := _rng.randf_range(3.0, 10.0)
				_draw_rock(Vector2(px, pfloor), pw, ph)


func _draw_rock(base: Vector2, width: float, height: float) -> void:
	var points := PackedVector2Array()
	var ridge := PackedVector2Array()
	points.append(Vector2(base.x - width * 0.5, base.y + 4.0))

	var steps := 8
	var phase := _rng.randf_range(0.0, TAU)
	for j in range(1, steps):
		var t := float(j) / float(steps)
		# Two overlapping lobes make a lumpy, non-repeating silhouette.
		var lobe := sin(t * PI) * (0.62 + 0.38 * sin(t * PI * 2.0 + phase))
		var jitter := _rng.randf_range(0.72, 1.08)
		var top := base.y - height * maxf(lobe, 0.18) * jitter
		var side := base.x - width * 0.5 + t * width
		side += _rng.randf_range(-width * 0.04, width * 0.04)
		var point := Vector2(side, top)
		points.append(point)
		ridge.append(point)

	points.append(Vector2(base.x + width * 0.5, base.y + 4.0))
	draw_colored_polygon(points, fill_color)

	# A thin lighter ridge catches the flat light on top of the rock.
	if ridge.size() >= 2:
		draw_polyline(ridge, rim_color, maxf(2.0, height * 0.02), true)
