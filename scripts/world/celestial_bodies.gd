extends Node2D
## Catatan: matahari deng bulan itu cuma satu bulatan bulat di langit, ada
## bloom lembut di belakangnya biar cahayanya terasa hidup, bukan cincin
## kedua. Posisi dorang tetap di dunia, seng ikut kamera atau pemain, jadi
## waktu Raka swimming kiri-kanan, matahari/bulan lewat di langit seperti
## latar yang jauh. Warna diambil dari OceanLight. Matahari turun ke kanan,
## bulan naik di kiri, dan bulan baru muncul kalau malam so datang.

@export var ocean_light_path: NodePath
@export var sun_radius := 26.0
@export var moon_radius := 22.0
@export var sun_start := Vector2(80.0, -470.0)
@export var sun_end := Vector2(360.0, -90.0)
@export var moon_start := Vector2(-320.0, -90.0)
@export var moon_end := Vector2(-40.0, -430.0)
## Seberapa lebar bloom di sekitar bulatan. 3.2 berarti radius bloom 3.2x
## radius bulatan.
@export var bloom_scale := 3.2
@export_range(0.0, 1.0) var bloom_strength := 0.9

var _ocean_light: OceanLight
var _bloom_texture: GradientTexture2D
var _sun_color := Color(1.0, 0.82, 0.62)
var _moon_color := Color(0.58, 0.66, 1.0)
var _daylight := 1.0


func _ready() -> void:
	_ocean_light = get_node_or_null(ocean_light_path) as OceanLight
	_bloom_texture = _make_bloom_texture()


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
	# Bloom: satu tekstur radial yang halus, jadi pinggirnya melunak pelan-pelan
	# dan seng kelihatan kayak lingkaran kedua.
	if _bloom_texture != null and bloom_strength > 0.0 and bloom_scale > 1.0:
		var bloom_size := radius * bloom_scale * 2.0
		var bloom_rect := Rect2(
			pos - Vector2(bloom_size, bloom_size) * 0.5,
			Vector2(bloom_size, bloom_size)
		)
		var bloom_color := Color(color.r, color.g, color.b, alpha * bloom_strength)
		draw_texture_rect(_bloom_texture, bloom_rect, false, bloom_color)
	# Bulatan matahari/bulan cuma satu, antialiased biar rapi.
	draw_circle(pos, radius, Color(color.r, color.g, color.b, alpha), true, -1.0, true)


func _make_bloom_texture() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.25, 0.5, 0.78, 1.0])
	gradient.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 0.65),
		Color(1.0, 1.0, 1.0, 0.34),
		Color(1.0, 1.0, 1.0, 0.14),
		Color(1.0, 1.0, 1.0, 0.035),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 128
	texture.height = 128
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	return texture
