@tool
class_name WorldSettings
extends Resource
## Shared world size and seabed profile. One resource is assigned to every node
## that needs it, so changing these values updates the whole dive consistently.
## Edit resources/world_settings.tres in the inspector.

@export_group("World Bounds")
## Pixels that represent one metre. Everything in the world is sized from this.
@export var pixels_per_meter := 32.0
@export var world_left := -6200.0
@export var world_right := 6200.0
@export var world_top := -70.0
@export var world_bottom := 8000.0
@export var floor_bottom := 8300.0

@export_group("Seabed Profile")
## Floor depth (metres) near the boat.
@export var shallow_depth := 14.0
## Floor depth on the first shelf.
@export var shelf_depth := 58.0
## Floor depth at the drop-off.
@export var drop_depth := 150.0
## Floor depth of the abyss.
@export var abyss_depth := 230.0
@export var shallow_wave := 0.6
@export var abyss_wave := 5.0


## Depth in metres of the seabed at world x.
func floor_depth(x: float) -> float:
	var ax := absf(x)
	var d := shallow_depth
	if ax < 900.0:
		d = shallow_depth + sin(x * 0.01) * shallow_wave
	elif ax < 1300.0:
		var t := (ax - 900.0) / 400.0
		d = lerpf(shallow_depth, shelf_depth, smoothstep(0.0, 1.0, t))
	elif ax < 1900.0:
		var t2 := (ax - 1300.0) / 600.0
		d = lerpf(shelf_depth, drop_depth, smoothstep(0.0, 1.0, t2))
	elif ax < 2800.0:
		var t3 := (ax - 1900.0) / 900.0
		d = lerpf(drop_depth, abyss_depth, smoothstep(0.0, 1.0, t3))
	else:
		d = abyss_depth + sin(x * 0.002) * abyss_wave
	return d


## World y of the seabed at world x.
func floor_y(x: float) -> float:
	return floor_depth(x) * pixels_per_meter


func depth_to_y(depth_m: float) -> float:
	return depth_m * pixels_per_meter


func y_to_depth(y: float) -> float:
	return y / pixels_per_meter


## Sampling range (metres) used when fish are scattered into each depth zone.
func zone_depth_range(zone: int) -> Vector2:
	match zone:
		1:
			return Vector2(4.0, 12.0)
		2:
			return Vector2(20.0, 36.0)
		3:
			return Vector2(45.0, 75.0)
		_:
			return Vector2(95.0, 218.0)
