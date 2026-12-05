extends Node2D
class_name FishSpawner
## Scatters the fish roster into the ocean on ready. Edit the roster, seed and
## depth ranges here in the inspector. Set spawn_on_ready off if you want to
## place every fish by hand instead.

@export var settings: WorldSettings
@export var fish_scene: PackedScene = preload("res://scenes/world/fish.tscn")
@export var spawn_on_ready := true
@export var spawn_seed := 44117
@export var edge_margin := 120.0
@export var min_depth_m := 3.0
## How far above the seabed a fish must stay, in metres.
@export var floor_clearance_m := 2.0

@export_group("Roster")
## One entry per species. Count is how many of that species spawn.
@export var roster: Array[Dictionary] = [
	{"name": "Sardine", "value": 5_000, "weight": 0.3, "zone": 1, "scale": 0.8, "speed": 46.0, "color": Color(0.42, 0.62, 0.6, 0.8), "count": 12},
	{"name": "Rabbitfish", "value": 10_000, "weight": 0.7, "zone": 1, "scale": 1.0, "speed": 26.0, "color": Color(0.55, 0.66, 0.55, 0.8), "count": 8},
	{"name": "Mackerel", "value": 12_000, "weight": 0.8, "zone": 1, "scale": 1.0, "speed": 52.0, "color": Color(0.35, 0.5, 0.6, 0.8), "count": 8},
	{"name": "Red snapper", "value": 18_000, "weight": 1.2, "zone": 2, "scale": 1.1, "speed": 30.0, "color": Color(0.6, 0.36, 0.3, 0.85), "count": 9},
	{"name": "Small grouper", "value": 22_000, "weight": 1.5, "zone": 2, "scale": 1.2, "speed": 20.0, "color": Color(0.38, 0.45, 0.32, 0.85), "count": 9},
	{"name": "Yellowfin tuna", "value": 60_000, "weight": 4.0, "zone": 2, "scale": 1.6, "speed": 60.0, "color": Color(0.32, 0.46, 0.58, 0.9), "count": 9},
	{"name": "Tiger grouper", "value": 75_000, "weight": 5.0, "zone": 3, "scale": 1.8, "speed": 18.0, "color": Color(0.5, 0.42, 0.28, 0.9), "count": 7},
	{"name": "Barracuda", "value": 70_000, "weight": 4.2, "zone": 3, "scale": 1.7, "speed": 54.0, "color": Color(0.42, 0.5, 0.5, 0.9), "count": 7},
	{"name": "Giant trevally", "value": 90_000, "weight": 6.0, "zone": 3, "scale": 1.9, "speed": 48.0, "color": Color(0.46, 0.54, 0.42, 0.9), "count": 7},
	{"name": "Hollow fish", "value": 190_000, "weight": 3.0, "zone": 4, "scale": 1.4, "speed": 34.0, "color": Color(0.62, 0.66, 0.6, 0.95), "count": 6},
	{"name": "Lantern fish", "value": 210_000, "weight": 2.0, "zone": 4, "scale": 1.2, "speed": 28.0, "color": Color(0.72, 0.6, 0.3, 0.95), "count": 6},
	{"name": "Gulper eel", "value": 280_000, "weight": 4.0, "zone": 4, "scale": 1.8, "speed": 30.0, "color": Color(0.28, 0.24, 0.34, 0.95), "count": 5},
	{"name": "Abyssal angler", "value": 340_000, "weight": 5.0, "zone": 4, "scale": 1.7, "speed": 22.0, "color": Color(0.2, 0.18, 0.22, 0.95), "count": 5},
	{"name": "Coelacanth", "value": 460_000, "weight": 8.0, "zone": 4, "scale": 2.1, "speed": 32.0, "color": Color(0.34, 0.44, 0.52, 0.95), "count": 4},
	{"name": "Ghost shark", "value": 560_000, "weight": 9.0, "zone": 4, "scale": 2.0, "speed": 38.0, "color": Color(0.48, 0.56, 0.62, 0.95), "count": 3},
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
		for i in range(count):
			var zone: int = int(entry.get("zone", 1))
			var depth_range := settings.zone_depth_range(zone)
			var depth_m := rng.randf_range(depth_range.x, depth_range.y)
			var required_floor := depth_m + floor_clearance_m

			# Find water deep enough for this fish. The middle of the map is a
			# shallow shelf, so deep fish must spawn toward the drop-off/abyss.
			var x := 0.0
			var found := false
			for attempt in range(24):
				x = rng.randf_range(settings.world_left + edge_margin, settings.world_right - edge_margin)
				if settings.floor_depth(x) >= required_floor:
					found = true
					break
			if not found:
				x = settings.world_right - edge_margin

			var y := depth_m * settings.pixels_per_meter
			y = maxf(y, min_depth_m * settings.pixels_per_meter)

			var fish := fish_scene.instantiate()
			fish.position = Vector2(x, y)
			fish.world_left = settings.world_left
			fish.world_right = settings.world_right
			var bounds := _patrol_bounds(depth_m, x)
			fish.min_x = bounds.x
			fish.max_x = bounds.y
			fish.min_y = min_depth_m * settings.pixels_per_meter
			fish.max_y = settings.floor_y(x) - 40.0
			add_child(fish)
			fish.configure(entry)
			_fish.append(fish)
	return _fish


## Horizontal range a fish can patrol at this depth without leaving the water.
func _patrol_bounds(depth_m: float, x: float) -> Vector2:
	var outer_margin := edge_margin
	var left := settings.world_left + outer_margin
	var right := settings.world_right - outer_margin

	# The middle of the map is shallow, so deep fish are fenced into the side
	# where the seabed is below them. Shallow fish can roam the whole map.
	if settings.floor_depth(0.0) >= depth_m + floor_clearance_m:
		return Vector2(left, right)

	var limit := _depth_limit_x(depth_m + floor_clearance_m) + 80.0
	if x >= 0.0:
		left = maxf(left, limit)
	else:
		right = minf(right, -limit)
	return Vector2(left, right)


func _depth_limit_x(target_depth: float) -> float:
	# The floor profile is symmetric, so only the positive side is searched.
	var lo := 0.0
	var hi := settings.world_right
	for i in range(40):
		var mid := (lo + hi) * 0.5
		if settings.floor_depth(mid) >= target_depth:
			hi = mid
		else:
			lo = mid
	return hi
