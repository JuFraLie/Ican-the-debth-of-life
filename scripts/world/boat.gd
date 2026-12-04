extends Node2D
## Small bobbing motion so the boat reads as a safe, living object.

var _base_y := 0.0
var _time := 0.0
var _lantern: PointLight2D


func _ready() -> void:
	_base_y = position.y
	_time = randf() * TAU
	_lantern = get_node_or_null("Lantern/LanternLight") as PointLight2D


func _process(delta: float) -> void:
	_time += delta
	position.y = _base_y + sin(_time * 1.15) * 2.6
	rotation = sin(_time * 0.85) * 0.012
	if _lantern != null:
		_lantern.energy = 1.35 + sin(_time * 7.0) * 0.05
