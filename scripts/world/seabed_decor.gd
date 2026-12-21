@tool
extends Node2D
class_name SeabedDecor
## Scatter rock deng rumput laut di dasar sesuai profil WorldSettings.

@export var settings: WorldSettings
@export_group("Textures")
@export var rock_a: Texture2D
@export var rock_b: Texture2D
@export var rock_c: Texture2D
@export var rock_d: Texture2D
@export var seaweed_a: Texture2D
@export var seaweed_b: Texture2D
@export var seaweed_c: Texture2D
@export_group("Scatter")
@export var decor_seed := 28041
## Dasar jurang tepat di bawah boat; dekor di sini yang pertama dilihat pemain.
@export var trench_rock_count := 6
@export var trench_seaweed_count := 9
## Rak dangkal kiri dan kanan.
@export var shelf_rock_count := 24
@export var shelf_seaweed_count := 40
## Batu yang ditanam di dinding jurang; cuma sebagian kecil yang nongol.
@export var wall_rock_count := 120
## Porsi batu dinding yang kelihatan (sisanya ketutup polygon dasar laut).
@export_range(0.05, 0.9) var wall_show_min := 0.1
@export_range(0.05, 0.9) var wall_show_max := 0.42
@export var edge_margin := 160.0
## Beda tinggi dasar kiri-kanan yang masih dianggap cukup datar buat pijakan.
@export var max_slope_rise := 64.0
## Jarak minimal puncak dekor dari garis air.
@export var water_clearance := 88.0
@export_group("Sway")
@export var sway_amplitude := 0.026
@export var sway_speed := 0.8

var _seaweeds: Array[Dictionary] = []
var _time := 0.0


func _ready() -> void:
	if settings != null and not settings.changed.is_connected(_rebuild):
		settings.changed.connect(_rebuild)
	_rebuild()


func _process(delta: float) -> void:
	if Engine.is_editor_hint() or _seaweeds.is_empty():
		return
	_time += delta
	for entry in _seaweeds:
		var sprite: Sprite2D = entry["sprite"]
		if not is_instance_valid(sprite):
			continue
		sprite.rotation = float(entry["base"]) + sin(
			_time * float(entry["speed"]) + float(entry["phase"])
		) * sway_amplitude * float(entry["amp"])


func _rebuild() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_seaweeds.clear()
	if settings == null:
		return

	var rng := RandomNumberGenerator.new()
	rng.seed = decor_seed
	_scatter_seaweed(rng, trench_seaweed_count, true)
	_scatter_seaweed(rng, shelf_seaweed_count, false)
	_scatter_rock(rng, trench_rock_count, true)
	_scatter_rock(rng, shelf_rock_count, false)
	_scatter_wall_rock(rng, 1.0)
	_scatter_wall_rock(rng, -1.0)


func _scatter_seaweed(rng: RandomNumberGenerator, count: int, trench: bool) -> void:
	var textures: Array[Texture2D] = [seaweed_a, seaweed_b, seaweed_c]
	for _i in range(count):
		var tex := _pick_texture(rng, textures)
		if tex == null:
			continue
		var x := _pick_ground_x(rng, trench)
		if is_nan(x):
			continue
		var base_scale := rng.randf_range(0.09, 0.19)
		if tex == seaweed_b:
			base_scale = rng.randf_range(0.14, 0.27)
		elif tex == seaweed_c:
			base_scale = rng.randf_range(0.1, 0.21)
		var scale_value := _fit_scale(tex, x, base_scale)
		var deepness := clampf((settings.floor_depth(x) - 12.0) / 150.0, 0.0, 1.0)
		var tint := Color(0.52, 0.68, 0.55, 0.92).lerp(Color(0.32, 0.46, 0.48, 0.84), deepness)
		tint = _vary(tint, rng)
		var sprite := _make_sprite(tex, x, scale_value, rng.randf() < 0.5, tint, 2.0)
		var base_rotation := rng.randf_range(-0.055, 0.055)
		sprite.rotation = base_rotation
		_seaweeds.append({
			"sprite": sprite,
			"base": base_rotation,
			"phase": rng.randf_range(0.0, TAU),
			"speed": rng.randf_range(0.55, 0.95) * sway_speed,
			"amp": rng.randf_range(0.7, 1.25),
		})


func _scatter_rock(rng: RandomNumberGenerator, count: int, trench: bool) -> void:
	var textures: Array[Texture2D] = [rock_a, rock_b, rock_c, rock_d]
	for _i in range(count):
		var tex := _pick_texture(rng, textures)
		if tex == null:
			continue
		var x := _pick_ground_x(rng, trench)
		if is_nan(x):
			continue
		var base_scale := rng.randf_range(0.065, 0.135)
		if tex == rock_c or tex == rock_d:
			base_scale = rng.randf_range(0.06, 0.125)
		var scale_value := _fit_scale(tex, x, base_scale)
		var deepness := clampf((settings.floor_depth(x) - 12.0) / 150.0, 0.0, 1.0)
		var tint := Color(0.62, 0.74, 0.82, 0.94).lerp(Color(0.42, 0.5, 0.66, 0.86), deepness)
		tint = _vary(tint, rng)
		var sprite := _make_sprite(tex, x, scale_value, rng.randf() < 0.5, tint, 5.0)
		sprite.rotation = rng.randf_range(-0.09, 0.09)


## Tanam batu di dinding jurang. Sprite diputar ngikutin normal dinding dan
## ditaruh di belakang polygon Seabed biar bagian dalamnya ketutup tanah.
func _scatter_wall_rock(rng: RandomNumberGenerator, side: float) -> void:
	var textures: Array[Texture2D] = [rock_a, rock_b, rock_c, rock_d]
	for _i in range(wall_rock_count):
		var tex := _pick_texture(rng, textures)
		if tex == null:
			continue
		var x := side * rng.randf_range(380.0, 1610.0)
		var base_scale := rng.randf_range(0.06, 0.125)
		var scale_value := _fit_scale(tex, x, base_scale)
		var deepness := clampf((settings.floor_depth(x) - 12.0) / 150.0, 0.0, 1.0)
		var tint := Color(0.66, 0.76, 0.83, 0.95).lerp(Color(0.46, 0.53, 0.67, 0.9), deepness)
		tint = _vary(tint, rng)
		var normal := _wall_normal(x)
		var rotation_value := atan2(normal.x, -normal.y) + rng.randf_range(-0.14, 0.14)
		var radius := float(tex.get_height()) * 0.5 * scale_value
		var show := rng.randf_range(wall_show_min, wall_show_max)
		var surface := Vector2(x, settings.floor_y(x))
		var sprite := Sprite2D.new()
		sprite.texture = tex
		sprite.centered = true
		sprite.position = surface + normal * radius * (2.0 * show - 1.0)
		sprite.scale = Vector2(scale_value, scale_value)
		sprite.flip_h = rng.randf() < 0.5
		sprite.rotation = rotation_value
		sprite.modulate = tint
		sprite.z_index = -1
		add_child(sprite)


## Normal yang nunjuk dari dinding ke arah air (tengah jurang).
func _wall_normal(x: float) -> Vector2:
	var eps := 16.0
	var slope := (settings.floor_y(x + eps) - settings.floor_y(x - eps)) / (2.0 * eps)
	return Vector2(slope, -1.0).normalized()


func _vary(color: Color, rng: RandomNumberGenerator) -> Color:
	var shade := rng.randf_range(0.9, 1.0)
	return Color(color.r * shade, color.g * shade, color.b * shade, color.a)


func _pick_texture(rng: RandomNumberGenerator, textures: Array[Texture2D]) -> Texture2D:
	var valid: Array[Texture2D] = []
	for tex in textures:
		if tex != null:
			valid.append(tex)
	if valid.is_empty():
		return null
	return valid[rng.randi_range(0, valid.size() - 1)]


## Cari x yang dasar lautnya cukup datar biar dekor duduk wajar.
func _pick_ground_x(rng: RandomNumberGenerator, trench: bool) -> float:
	if trench:
		for _attempt in range(40):
			var x := rng.randf_range(-320.0, 330.0)
			if _is_flat_enough(x):
				return x
		return 0.0
	var left_edge := 1750.0
	var right_edge := settings.world_right - edge_margin
	for _attempt in range(28):
		var x := rng.randf_range(left_edge, right_edge)
		if rng.randf() < 0.5:
			x = -x
		if _is_flat_enough(x):
			return x
	return right_edge


func _is_flat_enough(x: float) -> bool:
	return absf(settings.floor_y(x + 40.0) - settings.floor_y(x - 40.0)) <= max_slope_rise


func _fit_scale(tex: Texture2D, x: float, base_scale: float) -> float:
	var available := maxf(settings.floor_y(x) - water_clearance, float(tex.get_height()) * 0.08)
	return minf(base_scale, available / float(tex.get_height()))


func _make_sprite(
	tex: Texture2D,
	x: float,
	scale_value: float,
	flip: bool,
	tint: Color,
	sink: float
) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = tex
	sprite.centered = false
	# Origin di tengah-bawah supaya batang menancap di dasar dan goyangan dari akar.
	sprite.offset = Vector2(-float(tex.get_width()) * 0.5, -float(tex.get_height()))
	sprite.position = Vector2(x, settings.floor_y(x) + sink)
	sprite.scale = Vector2(scale_value, scale_value)
	sprite.flip_h = flip
	sprite.modulate = tint
	sprite.z_index = 1
	add_child(sprite)
	return sprite
