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
## World top includes the open sky above the waterline. The camera stops here
## when Raka swims up, leaving him near the bottom of the frame under the sky.
@export var world_top := -700.0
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


## Depth in metres of the seabed at world x (deep Mariana Trench in the middle,
## high shallow shelves on the left and right).
func floor_depth(x: float) -> float:
	var ax := absf(x)
	var d := abyss_depth
	if ax < 350.0:
		d = abyss_depth + sin(x * 0.006) * abyss_wave
	elif ax < 800.0:
		var t := (ax - 350.0) / 450.0
		d = lerpf(abyss_depth, drop_depth, smoothstep(0.0, 1.0, t)) + sin(x * 0.03) * 4.0
	elif ax < 1250.0:
		var t2 := (ax - 800.0) / 450.0
		d = lerpf(drop_depth, shelf_depth, smoothstep(0.0, 1.0, t2)) + sin(x * 0.04) * 3.0
	elif ax < 1650.0:
		var t3 := (ax - 1250.0) / 400.0
		d = lerpf(shelf_depth, shallow_depth, smoothstep(0.0, 1.0, t3))
	else:
		d = shallow_depth + sin(x * 0.012) * shallow_wave
	return d


## World y of the seabed at world x.
func floor_y(x: float) -> float:
	return floor_depth(x) * pixels_per_meter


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
