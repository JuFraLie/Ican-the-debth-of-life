extends Node2D
## PLACEHOLDER SKY: draws the sun and moon as simple circles above the water.
## They sit in the world background behind the boat and diver, partially
## tucked off the top edge at the surface, so they naturally leave the screen
## when Raka dives. The circles use OceanLight's real sun/moon colours and an
## unshaded material so CanvasModulate does not dim them.

@export var player_path: NodePath
@export var ocean_light_path: NodePath
@export var sun_radius := 24.0
@export var moon_radius := 20.0
@export var sky_y := -62.0
@export var sun_travel := 320.0
@export var moon_travel := 320.0

var _player: Node
var _camera: Camera2D
var _ocean_light: OceanLight
var _sun_color := Color(1.0, 0.82, 0.62)
var _moon_color := Color(0.58, 0.66, 1.0)
var _daylight := 1.0


func _ready() -> void:
	_player = get_node_or_null(player_path)
	if _player != null:
		_camera = _player.get("camera") as Camera2D
	_ocean_light = get_node_or_null(ocean_light_path) as OceanLight


func _process(_delta: float) -> void:
	if _camera == null and _player != null and is_instance_valid(_player):
		_camera = _player.get("camera") as Camera2D
	if _camera != null:
		global_position.x = _camera.get_screen_center_position().x

	if _ocean_light != null:
		_daylight = _ocean_light.daylight_amount()
		_sun_color = _ocean_light.sun_color_value()
		_moon_color = _ocean_light.moon_color_value()
	queue_redraw()


func _draw() -> void:
	var t := clampf(GameClock.elapsed / maxf(GameClock.NIGHT_TIME, 1.0), 0.0, 1.0)
	var sun_pos := Vector2(lerpf(0.0, sun_travel, t), lerpf(sky_y - 2.0, sky_y + 18.0, t))
	var moon_pos := Vector2(lerpf(-moon_travel, 0.0, t), lerpf(sky_y + 18.0, sky_y - 2.0, t))
	var moon_alpha := 1.0 - _daylight

	if _daylight > 0.001:
		_draw_body(sun_pos, sun_radius, _sun_color, _daylight)
	if moon_alpha > 0.001:
		_draw_body(moon_pos, moon_radius, _moon_color, moon_alpha)


func _draw_body(pos: Vector2, radius: float, color: Color, alpha: float) -> void:
	var glow := Color(color.r, color.g, color.b, alpha * 0.12)
	var body := Color(color.r, color.g, color.b, alpha)
	draw_circle(pos, radius * 1.8, glow, true, -1.0, true)
	draw_circle(pos, radius, body, true, -1.0, true)
