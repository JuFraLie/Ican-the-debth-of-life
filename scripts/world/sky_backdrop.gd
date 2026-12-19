extends Node2D
class_name SkyBackdrop
## PLACEHOLDER SKY: a smooth sunset gradient painted across the world above
## the waterline. The sky is fixed in the world and sits behind the sun, moon,
## boat and diver. It uses an unshaded canvas material and blends between an
## editable day and night gradient so the horizon stays distinct from the sea.
## A soft haze above the horizon and a short reflection sheen below it mark
## where sky and water meet.

@export var ocean_light_path: NodePath
@export var day_gradient: Gradient
@export var night_gradient: Gradient
@export var left_x := -7600.0
@export var right_x := 7600.0
## Slightly above the camera's world top so the gradient always fills the view.
@export var top_y := -760.0
@export var horizon_y := 0.0
@export var gradient_steps := 32
@export var haze_height := 120.0
@export var reflection_height := 46.0
@export_range(0.0, 1.0) var reflection_strength := 0.24

var _ocean_light: OceanLight


func _ready() -> void:
	_ocean_light = get_node_or_null(ocean_light_path) as OceanLight
	if day_gradient == null:
		day_gradient = _default_day_gradient()
	if night_gradient == null:
		night_gradient = _default_night_gradient()


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var daylight := 1.0
	if _ocean_light != null:
		daylight = _ocean_light.daylight_amount()

	var steps := maxi(gradient_steps, 2)
	for i in range(steps):
		var t0 := float(i) / float(steps)
		var t1 := float(i + 1) / float(steps)
		var y0 := lerpf(top_y, horizon_y, t0)
		var y1 := lerpf(top_y, horizon_y, t1)
		var c0 := _sample_sky(t0, daylight)
		var c1 := _sample_sky(t1, daylight)
		draw_polygon(
			PackedVector2Array([
				Vector2(left_x, y0), Vector2(right_x, y0),
				Vector2(right_x, y1), Vector2(left_x, y1),
			]),
			PackedColorArray([c0, c0, c1, c1])
		)

	# Soft atmospheric haze right above the horizon.
	if haze_height > 0.0:
		var haze := Color(1.0, 0.86, 0.68).lerp(Color(0.55, 0.60, 0.95), 1.0 - daylight)
		var haze_alpha := lerpf(0.12, 0.22, daylight)
		var haze_top := Color(haze.r, haze.g, haze.b, 0.0)
		var haze_bottom := Color(haze.r, haze.g, haze.b, haze_alpha)
		var haze_y := horizon_y - haze_height
		draw_polygon(
			PackedVector2Array([
				Vector2(left_x, haze_y), Vector2(right_x, haze_y),
				Vector2(right_x, horizon_y), Vector2(left_x, horizon_y),
			]),
			PackedColorArray([haze_top, haze_top, haze_bottom, haze_bottom])
		)

	# Short warm/cool sheen on the top of the water, fading into the sea.
	if reflection_height > 0.0 and reflection_strength > 0.0:
		var sheen := _sample_sky(1.0, daylight).lerp(Color(0.55, 0.68, 1.0), (1.0 - daylight) * 0.7)
		var sheen_alpha := reflection_strength * lerpf(0.55, 1.0, daylight)
		var sheen_top := Color(sheen.r, sheen.g, sheen.b, sheen_alpha)
		var sheen_bottom := Color(sheen.r, sheen.g, sheen.b, 0.0)
		var sheen_y := horizon_y + reflection_height
		draw_polygon(
			PackedVector2Array([
				Vector2(left_x, horizon_y), Vector2(right_x, horizon_y),
				Vector2(right_x, sheen_y), Vector2(left_x, sheen_y),
			]),
			PackedColorArray([sheen_top, sheen_top, sheen_bottom, sheen_bottom])
		)


func _sample_sky(t: float, daylight: float) -> Color:
	var day_color := day_gradient.sample(t)
	var night_color := night_gradient.sample(t)
	var color := day_color.lerp(night_color, 1.0 - daylight)
	color.a = 1.0
	return color


func _default_day_gradient() -> Gradient:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.32, 0.58, 0.80, 0.93, 1.0])
	gradient.colors = PackedColorArray([
		Color(0.10, 0.16, 0.34),
		Color(0.25, 0.28, 0.52),
		Color(0.57, 0.38, 0.58),
		Color(0.90, 0.55, 0.50),
		Color(0.99, 0.68, 0.45),
		Color(1.0, 0.82, 0.58),
	])
	return gradient


func _default_night_gradient() -> Gradient:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.32, 0.60, 0.84, 1.0])
	gradient.colors = PackedColorArray([
		Color(0.03, 0.04, 0.11),
		Color(0.06, 0.07, 0.21),
		Color(0.10, 0.10, 0.28),
		Color(0.15, 0.14, 0.36),
		Color(0.24, 0.21, 0.46),
	])
	return gradient
