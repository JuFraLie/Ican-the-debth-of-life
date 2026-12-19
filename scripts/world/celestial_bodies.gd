extends Node2D
## PLACEHOLDER SKY: draws the sun and moon as simple circles in the sky.
## They are fixed in the world background behind the boat, water and diver,
## and use OceanLight's real sun/moon colours. The sun arcs from high noon
## down toward the horizon on the right while the moon rises on the left and
## fades in with the night. Because they do not follow the camera, swimming
## left or right moves them across the sky like a real distant backdrop.

@export var ocean_light_path: NodePath
@export var sun_radius := 26.0
@export var moon_radius := 22.0
@export var sun_start := Vector2(80.0, -470.0)
@export var sun_end := Vector2(360.0, -90.0)
@export var moon_start := Vector2(-320.0, -90.0)
@export var moon_end := Vector2(-40.0, -430.0)

var _ocean_light: OceanLight
var _sun_color := Color(1.0, 0.82, 0.62)
var _moon_color := Color(0.58, 0.66, 1.0)
var _daylight := 1.0


func _ready() -> void:
	_ocean_light = get_node_or_null(ocean_light_path) as OceanLight


func _process(_delta: float) -> void:
	if _ocean_light != null:
		_daylight = _ocean_light.daylight_amount()
		_sun_color = _ocean_light.sun_color_value()
		_moon_color = _ocean_light.moon_color_value()
	queue_redraw()


func _draw() -> void:
	var t := clampf(GameClock.elapsed / maxf(Threat.HUNT_TIME, 1.0), 0.0, 1.0)
	var sun_pos := Vector2(
		lerpf(sun_start.x, sun_end.x, t),
		lerpf(sun_start.y, sun_end.y, t * t)
	)
	var moon_rise := 1.0 - (1.0 - t) * (1.0 - t)
	var moon_pos := Vector2(
		lerpf(moon_start.x, moon_end.x, t),
		lerpf(moon_start.y, moon_end.y, moon_rise)
	)
	var moon_alpha := 1.0 - _daylight

	if _daylight > 0.001:
		_draw_body(sun_pos, sun_radius, _sun_color, _daylight)
	if moon_alpha > 0.001:
		_draw_body(moon_pos, moon_radius, _moon_color, moon_alpha)


func _draw_body(pos: Vector2, radius: float, color: Color, alpha: float) -> void:
	var glow := Color(color.r, color.g, color.b, alpha * 0.16)
	var body := Color(color.r, color.g, color.b, alpha)
	draw_circle(pos, radius * 1.9, glow, true, -1.0, true)
	draw_circle(pos, radius, body, true, -1.0, true)
