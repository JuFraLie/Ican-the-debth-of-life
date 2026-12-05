@tool
extends Node2D
class_name SeafloorLife
## Natural seafloor growth: kelp strands and coral heads rooted to the seabed.
## Purely decorative (no collision), so the diver can swim through kelp and past
## coral just like on a real reef. Everything is deterministic from life_seed.

@export var settings: WorldSettings
@export var life_seed := 7331
@export var edge_margin := 80.0

@export_group("Kelp")
@export var kelp_count := 70
@export var kelp_min_depth := 8.0
@export var kelp_max_depth := 85.0
@export var kelp_min_height := 60.0
@export var kelp_max_height := 220.0
@export var kelp_color := Color(0.16, 0.34, 0.22, 0.85)
@export var kelp_tip_color := Color(0.26, 0.5, 0.3, 0.85)

@export_group("Coral")
@export var coral_count := 46
@export var coral_min_depth := 6.0
@export var coral_max_depth := 42.0
@export var coral_palette: Array[Color] = [
	Color(0.7, 0.38, 0.34, 0.85),
	Color(0.64, 0.5, 0.32, 0.85),
	Color(0.48, 0.58, 0.4, 0.85),
	Color(0.55, 0.35, 0.48, 0.85),
]

var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	if settings != null and not settings.changed.is_connected(queue_redraw):
		settings.changed.connect(queue_redraw)
	queue_redraw()


func _draw() -> void:
	if settings == null:
		return

	_rng.seed = life_seed
	_draw_kelp()
	_rng.seed = life_seed + 977
	_draw_coral()


func _draw_kelp() -> void:
	var remaining := kelp_count
	var tries := kelp_count * 4
	for i in range(tries):
		if remaining <= 0:
			break
		var x := _rng.randf_range(settings.world_left + edge_margin, settings.world_right - edge_margin)
		var depth := settings.floor_depth(x)
		if depth < kelp_min_depth or depth > kelp_max_depth:
			continue
		remaining -= 1
		var base := Vector2(x, settings.floor_y(x))
		_draw_kelp_clump(base)


func _draw_kelp_clump(base: Vector2) -> void:
	var blades := _rng.randi_range(2, 5)
	var phase := _rng.randf_range(0.0, TAU)
	for b in range(blades):
		var height := _rng.randf_range(kelp_min_height, kelp_max_height)
		var sway := _rng.randf_range(8.0, 26.0)
		var offset := _rng.randf_range(-16.0, 16.0)
		var points := PackedVector2Array()
		var steps := 7
		for s in range(steps + 1):
			var t := float(s) / float(steps)
			var wave := sin(t * 3.4 + phase + b * 0.7) * sway * t
			points.append(Vector2(base.x + offset + wave, base.y - height * t))
		draw_polyline(points, kelp_color, _rng.randf_range(2.5, 4.5), true)
		# A brighter tip so the blades read against the dark water.
		var tip := points[points.size() - 1]
		draw_circle(tip, _rng.randf_range(2.0, 4.0), kelp_tip_color)


func _draw_coral() -> void:
	var remaining := coral_count
	var tries := coral_count * 4
	for i in range(tries):
		if remaining <= 0:
			break
		var x := _rng.randf_range(settings.world_left + edge_margin, settings.world_right - edge_margin)
		var depth := settings.floor_depth(x)
		if depth < coral_min_depth or depth > coral_max_depth:
			continue
		remaining -= 1
		var base := Vector2(x, settings.floor_y(x))
		_draw_coral_clump(base)


func _draw_coral_clump(base: Vector2) -> void:
	if coral_palette.is_empty():
		return

	var color: Color = coral_palette[_rng.randi_range(0, coral_palette.size() - 1)]
	var heads := _rng.randi_range(4, 9)
	var spread := _rng.randf_range(18.0, 52.0)
	var height := _rng.randf_range(20.0, 62.0)

	# A few short stems first, then the round coral heads on top.
	for h in range(heads):
		var ox := _rng.randf_range(-spread * 0.5, spread * 0.5)
		var oy := -_rng.randf_range(0.0, height)
		var size := _rng.randf_range(4.0, 11.0)
		var head := Vector2(base.x + ox, base.y + oy)
		draw_line(base + Vector2(ox * 0.35, 0.0), head, color.darkened(0.28), 2.5, true)
		draw_circle(head, size, color)
