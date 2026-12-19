extends Node
class_name OceanLight
## Owns the ocean's colour and light. Game rules do not know about lighting;
## they only move the hidden clock and the threat state. This node turns those
## states into the water's mood: depth falloff, sun-to-moon handover, and the
## natural darkening of night and the hunt.

@export var world_settings: WorldSettings
@export var player_path: NodePath
@export var background_path: NodePath
@export var canvas_modulate_path: NodePath
@export var sun_light_path: NodePath
@export var moon_light_path: NodePath

@export_group("Water Colour")
## Flat colour bands, one per band_depth_m of depth. No gradients. The cool
## blue shallows separate the sea from the warm sunset sky at the horizon.
@export var depth_bands: Array[Color] = [
	Color(0.27, 0.55, 0.80),
	Color(0.23, 0.45, 0.72),
	Color(0.19, 0.36, 0.62),
	Color(0.15, 0.27, 0.51),
	Color(0.12, 0.20, 0.42),
	Color(0.09, 0.14, 0.33),
	Color(0.06, 0.09, 0.24),
]
@export var band_depth_m := 24.0
## Over this many metres the water colour eases into the next band instead of
## snapping to it at the band boundary.
@export var band_blend_m := 10.0

@export_group("Ambient Light")
## The top of the water is clamped to this depth so the surface does not blow
## out. Shallow water looks exactly like 2 m.
@export var min_light_depth := 2.0
## Ambient light fades naturally with water depth: every light_falloff_m of
## water removes most of the remaining light.
@export var light_falloff_m := 58.0
## Deep water never goes fully black; a faint blue glow remains.
@export_range(0.0, 0.5) var min_ambient := 0.035
## Overall ambient multiplier at the surface in full daylight.
@export_range(0.1, 1.0) var ambient_brightness := 0.9
## The blue-violet the ambient light fades toward in deep water.
@export var deep_water_light := Color(0.38, 0.42, 0.78)
## Warm sunset daylight that keeps the shallows readable.
@export var sun_color := Color(1.0, 0.82, 0.62)
@export var sun_energy := 0.5
## Cool moonlight.
@export var moon_color := Color(0.58, 0.66, 1.0)
@export var moon_energy := 0.38

@export_group("Day and Night")
@export var night_fade_start := 540.0
@export var night_fade_seconds := 30.0
## How dark full night gets. Darkness is still a tinted light, not black paint.
@export_range(0.0, 1.0) var night_darkness := 0.85
## The hunt darkens the sea over this many seconds so it still feels natural.
@export var hunt_darken_seconds := 2.0

var _player: Node
var _background: Polygon2D
var _canvas_modulate: CanvasModulate
var _sun_light: DirectionalLight2D
var _moon_light: DirectionalLight2D
## Smoothed 0..1 darkness so night and the hunt fade in naturally.
var _darkness := 0.0


func _ready() -> void:
	_player = get_node_or_null(player_path)
	_background = get_node_or_null(background_path) as Polygon2D
	_canvas_modulate = get_node_or_null(canvas_modulate_path) as CanvasModulate
	_sun_light = get_node_or_null(sun_light_path) as DirectionalLight2D
	_moon_light = get_node_or_null(moon_light_path) as DirectionalLight2D
	_update(0.0)


func _process(delta: float) -> void:
	_update(delta)


func _update(delta: float) -> void:
	if _player == null or _background == null or world_settings == null:
		return

	var camera: Camera2D = _player.camera
	if camera == null:
		return
	var cam_depth := maxf(0.0, camera.global_position.y / world_settings.pixels_per_meter)
	# Never light the water brighter than the 2 m level: the first couple of
	# metres otherwise wash out when the camera breaks the surface.
	var light_depth := maxf(cam_depth, min_light_depth)

	# One flat colour per depth band, but the last stretch of each band eases
	# into the next one so the water never snaps colour at a band boundary.
	var base := Color(0.27, 0.55, 0.80)
	if not depth_bands.is_empty():
		var last_band := depth_bands.size() - 1
		var band_f := clampf(light_depth / band_depth_m, 0.0, float(last_band))
		var band := int(floor(band_f))
		base = depth_bands[band]
		if band < last_band:
			var next_edge := float(band + 1) * band_depth_m
			var blend_start := next_edge - maxf(band_blend_m, 0.01)
			var t := clampf((light_depth - blend_start) / maxf(band_blend_m, 0.01), 0.0, 1.0)
			base = base.lerp(depth_bands[band + 1], smoothstep(0.0, 1.0, t))
	_background.color = base

	# Natural darkness: the sun sinks at 9:00, and the hunt drags the last light
	# away over a couple of seconds instead of snapping to black.
	var t: float = GameClock.elapsed
	var night_target := clampf((t - night_fade_start) / maxf(night_fade_seconds, 0.01), 0.0, 1.0)
	if Threat.hunt_active:
		night_target = 1.0
	if delta > 0.0:
		var fade_rate := 1.0 / maxf(hunt_darken_seconds, 0.01)
		_darkness = move_toward(_darkness, night_target, fade_rate * delta)
	else:
		_darkness = night_target
	var daylight := 1.0 - _darkness

	# Light falls off with water depth the way real light does: fast near the
	# top, slower in the deep. There is always a faint blue ambient glow left.
	var depth_light := maxf(exp(-light_depth / maxf(light_falloff_m, 0.01)), min_ambient)
	# Night removes the surface light; the moon leaves only a little.
	var surface_light := lerpf(1.0 - night_darkness, 1.0, daylight)
	var brightness := clampf(ambient_brightness * surface_light * depth_light, 0.0, 1.0)

	# Ambient light keeps its colour: warm sun, cool moon, deep blue water.
	var celestial := sun_color.lerp(moon_color, 1.0 - daylight)
	var deepness := clampf(1.0 - depth_light, 0.0, 1.0)
	var ambient := celestial.lerp(deep_water_light, deepness)
	if _canvas_modulate != null:
		_canvas_modulate.color = Color(
			ambient.r * brightness,
			ambient.g * brightness,
			ambient.b * brightness
		)

	# Sun and moon are real ambient lights, added on top of the canvas tint.
	var celestial_reach := lerpf(0.25, 1.0, depth_light)
	if _sun_light != null:
		_sun_light.color = sun_color
		_sun_light.energy = sun_energy * daylight * celestial_reach
	if _moon_light != null:
		_moon_light.color = moon_color
		_moon_light.energy = moon_energy * (1.0 - daylight) * celestial_reach


## Used by the visible sky markers so their colours match the real lights.
func daylight_amount() -> float:
	return clampf(1.0 - _darkness, 0.0, 1.0)


func sun_color_value() -> Color:
	return sun_color


func moon_color_value() -> Color:
	return moon_color
