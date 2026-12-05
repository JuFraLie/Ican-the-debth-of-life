extends Node2D
## PLACEHOLDER FISH: one block. No idle animation.
## A speared fish is hooked, not caught: it runs and drags the line until the
## player reels it in. Fish are spawned by FishSpawner, but you can also drop a
## fish.tscn into the scene and edit its exports by hand.

signal caught(fish: Node2D)

@export_group("Catch")
@export var fish_name := "Fish"
@export var base_value := 10_000
@export var weight := 1.0
@export var zone := 1
@export var body_scale := 1.0
@export var speed := 24.0
@export var tint := Color(0.45, 0.6, 0.58, 0.85)

@export_group("Movement")
@export var flee_radius := 74.0
@export var flee_speed_multiplier := 2.8
@export var run_speed := 78.0
@export var run_speed_per_stat := 1.6
@export var world_left := -6200.0
@export var world_right := 6200.0
## Horizontal patrol range. Deep fish are kept to deep water so they never
## swim through the shallow shelf in the middle of the map.
@export var min_x := -6200.0
@export var max_x := 6200.0
@export var min_y := 96.0
@export var max_y := 8000.0

@export_group("Placeholder Art")
@export var body_size := Vector2(22.0, 10.0)

var size_mult := 1.0
var alive := true
var hooked := false
var line_length := 0.0

var _direction := -1.0
var _base_y := 0.0
var _hook_player: Node = null
var _run_phase := 0.0
var _configured := false


func configure(data: Dictionary) -> void:
	fish_name = String(data.get("name", "Fish"))
	base_value = int(data.get("value", 10_000))
	weight = float(data.get("weight", 1.0))
	zone = int(data.get("zone", 1))
	body_scale = float(data.get("scale", 1.0))
	speed = float(data.get("speed", 24.0))
	tint = data.get("color", tint)
	size_mult = randf_range(0.8, 1.3)
	_direction = -1.0 if randf() < 0.5 else 1.0
	_base_y = position.y
	_configured = true
	add_to_group("fish")
	z_index = -2
	queue_redraw()


func _ready() -> void:
	if not _configured:
		size_mult = randf_range(0.8, 1.3)
		_direction = -1.0 if randf() < 0.5 else 1.0
		_base_y = position.y
		add_to_group("fish")
		z_index = -2
		queue_redraw()


func _physics_process(delta: float) -> void:
	if not alive:
		return

	if hooked:
		_run(delta)
		return

	var fleeing := false
	var player: Node = get_tree().get_first_node_in_group("player")
	if player != null and not player.hiding:
		var to_player: Vector2 = player.global_position - global_position
		if to_player.length() < flee_radius and to_player.length() > 1.0:
			_direction = signf(to_player.x)
			fleeing = true

	var current_speed := speed * (flee_speed_multiplier if fleeing else 1.0)
	position.x += _direction * current_speed * delta
	position.y = _base_y

	# Patrol inside the fish's own depth band instead of crossing the shelf.
	if position.x < min_x:
		position.x = min_x
		_direction = 1.0
	elif position.x > max_x:
		position.x = max_x
		_direction = -1.0


## A speared fish bolts away from the diver and drags the cable with it.
func _run(delta: float) -> void:
	_run_phase += delta
	if _hook_player == null or not is_instance_valid(_hook_player):
		return

	var away: Vector2 = global_position - _hook_player.global_position
	if away.length() < 1.0:
		away = Vector2.RIGHT
	var dir := away.normalized()

	# Dart straight away, with a little panic wobble.
	dir = dir.rotated(sin(_run_phase * 5.0) * 0.35)
	var current_run_speed := run_speed + speed * run_speed_per_stat
	position += dir * current_run_speed * delta

	# Never leave the ocean while thrashing.
	position.x = clampf(position.x, min_x, max_x)
	position.y = clampf(position.y, min_y, max_y)


func hook(player_node: Node) -> void:
	hooked = true
	_hook_player = player_node
	_run_phase = randf() * TAU
	z_index = 5


func catch_data() -> Dictionary:
	return {
		"name": fish_name,
		"value": Economy.catch_value(base_value, size_mult, 1.0, zone),
		"weight": weight,
		"condition": 1.0,
	}


## Legacy entry point kept for anything that still calls it directly.
func spear_hit() -> Dictionary:
	alive = false
	var data := catch_data()
	caught.emit(self)
	return data


func _draw() -> void:
	if not alive:
		return
	var size := body_size * body_scale
	draw_rect(Rect2(-size * 0.5, size), tint)
