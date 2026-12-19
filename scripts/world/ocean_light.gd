extends Node
class_name OceanLight
## Ini yang pegang warna deng cahaya laut. Aturan main seng tahu soal lampu;
## dorang cuma gerakkan jam tersembunyi deng status threat. Node ini yang ubah
## itu jadi suasana laut: warna per kedalaman, ganti matahari ke bulan, deng
## gelap alami waktu malam deng waktu hunt.

@export var world_settings: WorldSettings
@export var player_path: NodePath
@export var background_path: NodePath
@export var canvas_modulate_path: NodePath
@export var sun_light_path: NodePath
@export var moon_light_path: NodePath

@export_group("Water Colour")
## Warna datar per pita kedalaman, satu pita tiap band_depth_m. Seng ada
## gradasi di sini. Biru sejuk di permukaan bikin laut beda jelas deng langit
## sunset yang hangat di horizon.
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
## Lewat sekian meter, warna air pelan-pelan pindah ke pita berikutnya,
## seng langsung loncat di batas pita.
@export var band_blend_m := 10.0

@export_group("Ambient Light")
## Bagian atas air dikunci di kedalaman ini biar permukaan seng silau.
## Air dangkal kelihatan sama kayak 2 m.
@export var min_light_depth := 2.0
## Cahaya ambient turun alami makin dalam: tiap light_falloff_m air, sisa
## cahayanya tinggal dikit.
@export var light_falloff_m := 58.0
## Air paling dalam seng pernah hitam total; masih ada sedikit cahaya biru.
@export_range(0.0, 0.5) var min_ambient := 0.035
## Pengali ambient di permukaan waktu siang terang.
@export_range(0.1, 1.0) var ambient_brightness := 0.9
## Warna biru-ungu tempat ambient pudar di air dalam.
@export var deep_water_light := Color(0.38, 0.42, 0.78)
## Cahaya sunset hangat biar air dangkal tetap kebaca.
@export var sun_color := Color(1.0, 0.82, 0.62)
@export var sun_energy := 0.5
## Cahaya bulan yang dingin.
@export var moon_color := Color(0.58, 0.66, 1.0)
@export var moon_energy := 0.38

@export_group("Day and Night")
@export var night_fade_start := 540.0
@export var night_fade_seconds := 30.0
## Seberapa gelap malam penuh. Gelapnya tetap pakai tint, bukan cat hitam.
@export_range(0.0, 1.0) var night_darkness := 0.85
## Hunt bikin laut makin gelap dalam sekian detik, biar terasa alami.
@export var hunt_darken_seconds := 2.0

var _player: Node
var _background: Polygon2D
var _canvas_modulate: CanvasModulate
var _sun_light: DirectionalLight2D
var _moon_light: DirectionalLight2D
## Darkness 0..1 yang dihaluskan, jadi malam deng hunt masuk pelan-pelan.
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
	# Jangan kasih cahaya lebih terang dari level 2 m: beberapa meter pertama
	# biasanya jadi pucat waktu kamera naik ke permukaan.
	var light_depth := maxf(cam_depth, min_light_depth)

	# Satu warna datar per pita kedalaman, tapi ujung tiap pita pelan-pelan
	# campur ke pita berikutnya biar warna air seng loncat-loncat.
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

	# Gelap alami: matahari turun jam 9:00, deng hunt tarik sisa cahaya
	# dalam beberapa detik, seng langsung hitam.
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

	# Cahaya turun makin dalam kayak cahaya asli: cepat di atas, pelan di
	# dasar. Selalu ada sisa glow biru tipis di paling dalam.
	var depth_light := maxf(exp(-light_depth / maxf(light_falloff_m, 0.01)), min_ambient)
	# Malam buang cahaya permukaan; bulan cuma kasih sedikit.
	var surface_light := lerpf(1.0 - night_darkness, 1.0, daylight)
	var brightness := clampf(ambient_brightness * surface_light * depth_light, 0.0, 1.0)

	# Ambient tetap bawa warnanya: matahari hangat, bulan dingin, air biru dalam.
	var celestial := sun_color.lerp(moon_color, 1.0 - daylight)
	var deepness := clampf(1.0 - depth_light, 0.0, 1.0)
	var ambient := celestial.lerp(deep_water_light, deepness)
	if _canvas_modulate != null:
		_canvas_modulate.color = Color(
			ambient.r * brightness,
			ambient.g * brightness,
			ambient.b * brightness
		)

	# Matahari deng bulan jadi lampu ambient beneran, ditambah di atas tint.
	var celestial_reach := lerpf(0.25, 1.0, depth_light)
	if _sun_light != null:
		_sun_light.color = sun_color
		_sun_light.energy = sun_energy * daylight * celestial_reach
	if _moon_light != null:
		_moon_light.color = moon_color
		_moon_light.energy = moon_energy * (1.0 - daylight) * celestial_reach


## Dipake penanda langit biar warnanya sama deng lampu asli.
func daylight_amount() -> float:
	return clampf(1.0 - _darkness, 0.0, 1.0)


func sun_color_value() -> Color:
	return sun_color


func moon_color_value() -> Color:
	return moon_color
