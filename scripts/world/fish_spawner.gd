extends Node2D
class_name FishSpawner
## Ini yang sebar ikan ke laut waktu scene siap. Ngana bisa edit daftar ikan,
## seed, deng batas kedalaman di inspector. Matikan spawn_on_ready kalau mau
## taruh ikan satu-satu pake tangan.
##
## Tiap entry ada tag `behavior`:
##   drift, school, fast, ambush, curious, aggressive.
## Ikan school: satu pemimpin, sisanya ikut formasi di belakangnya.

@export var settings: WorldSettings
@export var fish_scene: PackedScene = preload("res://scenes/world/fish.tscn")
@export var spawn_on_ready := true
@export var spawn_seed := 44117
@export var edge_margin := 120.0
@export var min_depth_m := 3.0
## How far above the seabed a fish must stay, in metres.
@export var floor_clearance_m := 2.0

## Samua ikan di sini pake nama Indonesia, mayoritas ikan laut Sulawesi deng
## nama lokal Manado/Bunaken. Biar pasar malam terasa kayak laut torang
## sendiri, bukan laut orang sebelah.
@export_group("Roster")
## Satu entry satu spesies. Count = berapa banyak yang muncul.
@export var roster: Array[Dictionary] = [
	{"name": "Lemuru", "value": 5_000, "weight": 0.3, "zone": 1, "scale": 0.8, "speed": 46.0, "color": Color(0.42, 0.62, 0.6, 0.8), "count": 12, "behavior": "school"},
	{"name": "Baronang", "value": 10_000, "weight": 0.7, "zone": 1, "scale": 1.0, "speed": 26.0, "color": Color(0.55, 0.66, 0.55, 0.8), "count": 8, "behavior": "drift"},
	{"name": "Tenggiri", "value": 12_000, "weight": 0.8, "zone": 1, "scale": 1.0, "speed": 52.0, "color": Color(0.35, 0.5, 0.6, 0.8), "count": 8, "behavior": "fast"},
	{"name": "Kakap Merah", "value": 18_000, "weight": 1.2, "zone": 2, "scale": 1.1, "speed": 30.0, "color": Color(0.6, 0.36, 0.3, 0.85), "count": 9, "behavior": "ambush"},
	{"name": "Kerapu Lumpur", "value": 22_000, "weight": 1.5, "zone": 2, "scale": 1.2, "speed": 20.0, "color": Color(0.38, 0.45, 0.32, 0.85), "count": 9, "behavior": "ambush"},
	{"name": "Tuna Madidihang", "value": 60_000, "weight": 4.0, "zone": 2, "scale": 1.6, "speed": 60.0, "color": Color(0.32, 0.46, 0.58, 0.9), "count": 9, "behavior": "fast"},
	{"name": "Kerapu Macan", "value": 75_000, "weight": 5.0, "zone": 3, "scale": 1.8, "speed": 18.0, "color": Color(0.5, 0.42, 0.28, 0.9), "count": 7, "behavior": "ambush", "pull_multiplier": 1.6},
	{"name": "Alu-Alu", "value": 70_000, "weight": 4.2, "zone": 3, "scale": 1.7, "speed": 54.0, "color": Color(0.42, 0.5, 0.5, 0.9), "count": 7, "behavior": "curious", "pull_multiplier": 1.2},
	{"name": "Bobara", "value": 90_000, "weight": 6.0, "zone": 3, "scale": 1.9, "speed": 48.0, "color": Color(0.46, 0.54, 0.42, 0.9), "count": 7, "behavior": "aggressive"},
	{"name": "Kembung", "value": 90_000, "weight": 3.0, "zone": 4, "scale": 1.4, "speed": 34.0, "color": Color(0.62, 0.66, 0.6, 0.95), "count": 6, "behavior": "drift"},
	{"name": "Tude", "value": 100_000, "weight": 2.0, "zone": 4, "scale": 1.2, "speed": 28.0, "color": Color(0.72, 0.6, 0.3, 0.95), "count": 6, "behavior": "drift"},
	{"name": "Belut Laut", "value": 130_000, "weight": 4.0, "zone": 4, "scale": 1.8, "speed": 30.0, "color": Color(0.28, 0.24, 0.34, 0.95), "count": 5, "behavior": "ambush"},
	{"name": "Ikan Pemancing", "value": 160_000, "weight": 5.0, "zone": 4, "scale": 1.7, "speed": 22.0, "color": Color(0.2, 0.18, 0.22, 0.95), "count": 5, "behavior": "ambush"},
	{"name": "Kerapu Sunu", "value": 210_000, "weight": 8.0, "zone": 4, "scale": 2.1, "speed": 32.0, "color": Color(0.34, 0.44, 0.52, 0.95), "count": 4, "behavior": "drift", "pull_multiplier": 1.8},
	{"name": "Hiu Tutul", "value": 260_000, "weight": 9.0, "zone": 4, "scale": 2.0, "speed": 38.0, "color": Color(0.48, 0.56, 0.62, 0.95), "count": 3, "behavior": "aggressive", "pull_multiplier": 2.0, "aggro_radius": 170.0},
]

var _fish: Array[Node] = []


func _ready() -> void:
	if spawn_on_ready:
		spawn()


func spawn() -> Array[Node]:
	_fish.clear()
	if settings == null or fish_scene == null:
		return _fish

	var rng := RandomNumberGenerator.new()
	rng.seed = spawn_seed
	for entry in roster:
		var count: int = int(entry.get("count", 1))
		var behavior := String(entry.get("behavior", "drift"))
		if behavior == "school" and count > 1:
			_spawn_school(entry, count, rng)
		else:
			for _i in range(count):
				var point := _find_spawn_point(entry, rng)
				_spawn_fish(entry, float(point["x"]), float(point["y"]), point["bounds"])
	return _fish


## One leader patrols normally; the followers hold a small ring around it.
func _spawn_school(entry: Dictionary, count: int, rng: RandomNumberGenerator) -> void:
	var point := _find_spawn_point(entry, rng)
	var bounds: Vector2 = point["bounds"]
	var leader := _spawn_fish(entry, float(point["x"]), float(point["y"]), bounds)
	if leader == null:
		return

	for i in range(1, count):
		var angle := TAU * float(i) / float(maxi(count - 1, 1))
		var radius := rng.randf_range(24.0, 64.0)
		var offset := Vector2(cos(angle) * radius, sin(angle) * radius * 0.45)
		var x := clampf(leader.position.x + offset.x, bounds.x, bounds.y)
		var y := clampf(
			leader.position.y + offset.y,
			min_depth_m * settings.pixels_per_meter,
			settings.floor_y(x) - 40.0
		)
		var follower := _spawn_fish(entry, x, y, bounds)
		if follower != null:
			follower.set("leader", leader)
			follower.set("formation_offset", offset)


func _spawn_fish(entry: Dictionary, x: float, y: float, bounds: Vector2) -> Node2D:
	var fish: Node2D = fish_scene.instantiate()
	fish.position = Vector2(x, y)
	add_child(fish)
	fish.call(
		"setup_bounds",
		bounds.x,
		bounds.y,
		min_depth_m * settings.pixels_per_meter,
		settings.floor_y(x) - 40.0
	)
	fish.call("configure", entry)
	_fish.append(fish)
	return fish


## Finds water deep enough for a fish and, for ambush species, nudges the
## spawn depth down toward the seabed without leaving the species' zone.
func _find_spawn_point(entry: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var zone: int = int(entry.get("zone", 1))
	var depth_range := settings.zone_depth_range(zone)
	var behavior := String(entry.get("behavior", "drift"))
	var x := 0.0
	var depth_m := 0.0
	var found := false

	for _attempt in range(24):
		x = rng.randf_range(settings.world_left + edge_margin, settings.world_right - edge_margin)
		depth_m = rng.randf_range(depth_range.x, depth_range.y)
		if behavior == "ambush":
			depth_m = minf(depth_m, settings.floor_depth(x) - floor_clearance_m - 1.0)
		depth_m = maxf(depth_m, min_depth_m)
		if settings.floor_depth(x) >= depth_m + floor_clearance_m:
			found = true
			break

	if not found:
		x = 0.0
		depth_m = clampf(
			rng.randf_range(depth_range.x, depth_range.y),
			min_depth_m,
			settings.floor_depth(x) - floor_clearance_m
		)

	return {
		"x": x,
		"y": depth_m * settings.pixels_per_meter,
		"bounds": _patrol_bounds(depth_m),
	}


## Horizontal range a fish can patrol at this depth without leaving the water.
func _patrol_bounds(depth_m: float) -> Vector2:
	var outer_margin := edge_margin
	var left := settings.world_left + outer_margin
	var right := settings.world_right - outer_margin
	var required := depth_m + floor_clearance_m

	# Shallow fish can cross the whole map above the shelf.
	if required <= settings.shallow_depth:
		return Vector2(left, right)

	# If even the map edges are deep enough, the fish may roam the whole map.
	if settings.floor_depth(left) >= required and settings.floor_depth(right) >= required:
		return Vector2(left, right)

	# The trench is deepest at the centre, so deep fish stay inside it.
	var limit := maxf(_depth_limit_x(required) - 80.0, 0.0)
	return Vector2(maxf(left, -limit), minf(right, limit))


## Furthest |x| from the centre where the seabed is still at least target_depth.
func _depth_limit_x(target_depth: float) -> float:
	var lo := 0.0
	var hi := settings.world_right
	for _i in range(40):
		var mid := (lo + hi) * 0.5
		if settings.floor_depth(mid) >= target_depth:
			lo = mid
		else:
			hi = mid
	return lo
