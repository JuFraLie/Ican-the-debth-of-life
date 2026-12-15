extends Node2D
## A fish with a small behaviour set. The art is still a flat block, but the
## block now shows its size and facing so the player can read a catch at a
## glance. Spawned by FishSpawner, but a fish.tscn can also be dropped into the
## scene and edited by hand.
##
## Behaviours:
##   drift      - patrols horizontally and bobs gently.
##   school     - followers hold formation around a leader fish.
##   fast       - bursts of speed; the player has to lead the shot.
##   ambush     - holds near the seabed, bolts when the diver comes close.
##   curious    - follows the diver at a distance and flees when shot at.
##   aggressive - charges when a missed shot lands nearby, or when approached.

@export_group("Catch")
@export var fish_name := "Fish"
@export var base_value := 10_000
@export var weight := 1.0
@export var zone := 1
@export var body_scale := 1.0
@export var speed := 24.0
@export var tint := Color(0.45, 0.6, 0.58, 0.85)
@export var behavior := "drift"
## How hard this fish pulls line while hooked. Heavy fish fight harder.
@export var pull_multiplier := 1.0

@export_group("Movement")
@export var flee_radius := 74.0
@export var flee_speed_multiplier := 2.8
@export var run_speed := 78.0
@export var run_speed_per_stat := 1.6
## Horizontal patrol range. Deep fish are kept inside the trench so they never
## swim up the shallow cliff edges at the sides of the map.
@export var min_x := -6200.0
@export var max_x := 6200.0
@export var min_y := 96.0
@export var max_y := 8000.0

@export_group("Behaviour")
## Distance at which an ambush fish bolts.
@export var ambush_radius := 110.0
## Distance at which a curious fish starts following the diver.
@export var curious_radius := 340.0
## How close a curious fish wants to stay.
@export var curious_distance := 150.0
## Distance at which an aggressive fish charges on its own. 0 = only provoked.
@export var aggro_radius := 0.0
## How close a missed shot must land to provoke an aggressive fish.
@export var provoke_radius := 300.0
@export var charge_speed := 300.0
@export var charge_duration := 0.9
@export var charge_cooldown := 4.5
@export var charge_hit_distance := 44.0
@export var charge_knockback := 260.0
@export var charge_stun := 0.55

@export_group("Placeholder Art")
@export var body_size := Vector2(22.0, 10.0)

var size_mult := 1.0
var alive := true
var hooked := false

## School link. The spawner sets these for followers.
var leader: Node2D = null
var formation_offset := Vector2.ZERO

var _direction := -1.0
var _base_y := 0.0
var _hook_player: Node = null
var _run_phase := 0.0
var _configured := false

var _player: Node2D = null
var _monster: Node2D = null
var _bob_phase := 0.0
var _bob_amplitude := 4.0
var _bob_speed := 1.4
var _patrol_anchor_x := 0.0
var _flee_timer := 0.0
var _scare_origin := Vector2.ZERO
var _charge_timer := 0.0
var _cooldown := 0.0
var _burst_timer := 0.0
var _burst_fast := true


func configure(data: Dictionary) -> void:
	fish_name = String(data.get("name", "Fish"))
	base_value = int(data.get("value", 10_000))
	weight = float(data.get("weight", 1.0))
	zone = int(data.get("zone", 1))
	body_scale = float(data.get("scale", 1.0))
	speed = float(data.get("speed", 24.0))
	tint = data.get("color", tint)
	behavior = String(data.get("behavior", "drift"))
	pull_multiplier = float(data.get("pull_multiplier", 1.0))
	aggro_radius = float(data.get("aggro_radius", 0.0))
	size_mult = randf_range(0.8, 1.3)
	_direction = -1.0 if randf() < 0.5 else 1.0
	_base_y = position.y
	_patrol_anchor_x = position.x
	_bob_phase = randf() * TAU
	_configured = true
	_apply_behavior_defaults()
	add_to_group("fish")
	z_index = -2
	queue_redraw()


## The spawner sets the patrol rectangle separately so it can keep deep fish
## inside the trench and school followers inside the leader's range.
func setup_bounds(left: float, right: float, top: float, bottom: float) -> void:
	min_x = left
	max_x = right
	min_y = top
	max_y = bottom


func _ready() -> void:
	if not _configured:
		size_mult = randf_range(0.8, 1.3)
		_direction = -1.0 if randf() < 0.5 else 1.0
		_base_y = position.y
		_patrol_anchor_x = position.x
		_bob_phase = randf() * TAU
		_apply_behavior_defaults()
		add_to_group("fish")
		z_index = -2
		queue_redraw()


func _apply_behavior_defaults() -> void:
	match behavior:
		"school":
			_bob_amplitude = 5.0
			_bob_speed = 1.2
		"fast":
			_bob_amplitude = 3.0
			_bob_speed = 2.2
			_burst_timer = randf_range(0.5, 1.8)
		"ambush":
			_bob_amplitude = 2.0
			_bob_speed = 0.8
		"curious":
			_bob_amplitude = 3.0
			_bob_speed = 1.5
		"aggressive":
			_bob_amplitude = 3.0
			_bob_speed = 1.4
		_:
			_bob_amplitude = 4.0
			_bob_speed = 1.4


func _physics_process(delta: float) -> void:
	if not alive:
		return

	if hooked:
		_run(delta)
		return

	_find_refs()
	_update_timers(delta)

	# The Sea King scatters anything near it.
	if Threat.hunt_active and _monster != null and is_instance_valid(_monster):
		if global_position.distance_to(_monster.global_position) < 520.0:
			scare(_monster.global_position, 0.6)

	_maybe_flee_from_player()

	if _charge_timer > 0.0:
		_charge_step(delta)
		return
	if _flee_timer > 0.0:
		_flee_step(delta)
		return

	match behavior:
		"school":
			_school_step(delta)
		"fast":
			_fast_step(delta)
		"ambush":
			_ambush_step(delta)
		"curious":
			_curious_step(delta)
		"aggressive":
			_aggressive_step(delta)
		_:
			_drift_step(delta)


# ---------------------------------------------------------------------------
# Behaviour
# ---------------------------------------------------------------------------

func _find_refs() -> void:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node2D
	if Threat.hunt_active and (_monster == null or not is_instance_valid(_monster)):
		_monster = get_tree().get_first_node_in_group("monster") as Node2D


func _update_timers(delta: float) -> void:
	if _flee_timer > 0.0:
		_flee_timer = maxf(0.0, _flee_timer - delta)
	if _cooldown > 0.0:
		_cooldown = maxf(0.0, _cooldown - delta)
	if _charge_timer > 0.0:
		_charge_timer = maxf(0.0, _charge_timer - delta)
		if _charge_timer <= 0.0:
			# The charge missed. Pull back before trying again.
			_flee_timer = 1.2
			_scare_origin = _player.global_position if _player != null else global_position


func _maybe_flee_from_player() -> void:
	if _player == null or not is_instance_valid(_player):
		return
	if _charge_timer > 0.0 or _flee_timer > 0.0:
		return

	var dist := global_position.distance_to(_player.global_position)
	if behavior == "curious":
		if dist < 58.0:
			scare(_player.global_position, 1.0)
		return
	if behavior == "ambush":
		if dist < ambush_radius:
			scare(_player.global_position, 1.5)
		return
	if dist < _current_flee_radius():
		scare(_player.global_position, 0.7)


func _current_flee_radius() -> float:
	var radius := flee_radius
	match behavior:
		"fast":
			radius *= 1.15
		"curious":
			radius *= 0.8
		"aggressive":
			radius *= 0.65
	if _player != null and _player.sprinting:
		radius *= 1.5
	return radius


## A shot, a sprinting diver or the Sea King can scare a fish. The fish runs
## away from the origin for a moment, then goes back to its behaviour.
func scare(origin: Vector2, seconds := 1.5) -> void:
	if not alive or hooked:
		return
	_scare_origin = origin
	_flee_timer = maxf(_flee_timer, seconds)


## A missed shot can provoke an aggressive fish into charging the diver.
func provoke(origin: Vector2) -> void:
	if behavior != "aggressive" or not alive or hooked:
		return
	if _charge_timer > 0.0 or _cooldown > 0.0:
		return
	if _player == null or not is_instance_valid(_player):
		return
	if global_position.distance_to(origin) > provoke_radius:
		return
	_start_charge()


func _flee_step(delta: float) -> void:
	var away := global_position - _scare_origin
	if away.length() < 1.0:
		away = Vector2(_direction, 0.0)
	var dir := away.normalized()
	dir = dir.rotated(sin(Time.get_ticks_msec() * 0.008 + _bob_phase) * 0.18)
	var flee_speed := speed * flee_speed_multiplier
	if _silenced():
		flee_speed *= 0.55
	position += dir * flee_speed * delta
	_face(dir.x)
	_clamp_to_bounds()


func _drift_step(delta: float) -> void:
	var mult := 0.25 if _silenced() else 1.0
	_patrol(delta, mult)
	_bob(delta, mult)


func _fast_step(delta: float) -> void:
	if _silenced():
		_patrol(delta, 0.25)
		_bob(delta, 0.25)
		return
	_burst_timer -= delta
	if _burst_timer <= 0.0:
		_burst_fast = not _burst_fast
		_burst_timer = randf_range(1.6, 3.0) if _burst_fast else randf_range(0.5, 1.0)
	var mult := 2.0 if _burst_fast else 0.45
	_patrol(delta, mult)
	_bob(delta, 0.6)


func _ambush_step(delta: float) -> void:
	var t := Time.get_ticks_msec() * 0.001
	var target_x := _patrol_anchor_x + sin(t * 0.4 + _bob_phase) * 12.0
	position.x = lerpf(position.x, target_x, 1.0 - exp(-2.0 * delta))
	_bob(delta, 0.35)


func _school_step(delta: float) -> void:
	if leader == null or not is_instance_valid(leader) or not leader.alive or leader.hooked:
		leader = null
		_drift_step(delta)
		return

	var target: Vector2 = leader.global_position + formation_offset
	var to_target := target - global_position
	var dist := to_target.length()
	if dist > 1.0:
		var follow_speed := speed * (1.8 if dist > 48.0 else 1.0)
		if _silenced():
			follow_speed *= 0.3
		position += to_target / dist * minf(follow_speed * delta, dist)
		_face(to_target.x)
	_clamp_to_bounds()


func _curious_step(delta: float) -> void:
	if _silenced():
		_drift_step(delta)
		return
	if _player == null or not is_instance_valid(_player):
		_drift_step(delta)
		return

	var to_player := _player.global_position - global_position
	var dist := to_player.length()
	if dist > curious_radius:
		_drift_step(delta)
		return

	var dir := to_player / maxf(dist, 0.001)
	_face(dir.x)
	var move := Vector2.ZERO
	if dist > curious_distance + 24.0:
		move = dir * speed * 1.1
	elif dist < curious_distance - 24.0:
		move = -dir * speed * 0.8
	else:
		move = dir.rotated(PI * 0.5) * speed * 0.35
	position += move * delta
	_clamp_to_bounds()


func _aggressive_step(delta: float) -> void:
	if _player != null and is_instance_valid(_player) and aggro_radius > 0.0 and _cooldown <= 0.0:
		if global_position.distance_to(_player.global_position) < aggro_radius:
			_start_charge()
			return
	_drift_step(delta)


func _charge_step(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		_charge_timer = 0.0
		return

	var to_player := _player.global_position - global_position
	var dist := to_player.length()
	if dist < 1.0:
		_hit_player(Vector2(_direction, 0.0))
		return

	var dir := to_player / dist
	_face(dir.x)
	position += dir * minf(charge_speed * delta, dist)
	_clamp_to_bounds()

	if global_position.distance_to(_player.global_position) <= charge_hit_distance:
		_hit_player(dir)


func _hit_player(dir: Vector2) -> void:
	if _player != null and _player.has_method("bump"):
		_player.bump(dir, charge_knockback, charge_stun)
	_charge_timer = 0.0
	_flee_timer = 1.5
	_scare_origin = _player.global_position if _player != null else global_position


func _start_charge() -> void:
	if _player == null or not is_instance_valid(_player):
		return
	_charge_timer = charge_duration
	_cooldown = charge_cooldown
	_flee_timer = 0.0
	_face(_player.global_position.x - global_position.x)


func _patrol(delta: float, mult: float) -> void:
	position.x += _direction * speed * mult * delta
	if position.x <= min_x:
		position.x = min_x
		_face(1.0)
	elif position.x >= max_x:
		position.x = max_x
		_face(-1.0)


func _bob(delta: float, mult: float) -> void:
	var t := Time.get_ticks_msec() * 0.001
	var target := _base_y + sin(t * _bob_speed + _bob_phase) * _bob_amplitude * mult
	position.y = lerpf(position.y, target, 1.0 - exp(-4.0 * delta))
	position.y = clampf(position.y, min_y, max_y)


func _silenced() -> bool:
	return Threat.warning_sent and not Threat.hunt_active


func _face(x: float) -> void:
	if absf(x) < 0.01:
		return
	var next := signf(x)
	if next != _direction:
		_direction = next
		queue_redraw()


func _clamp_to_bounds() -> void:
	position.x = clampf(position.x, min_x, max_x)
	position.y = clampf(position.y, min_y, max_y)


# ---------------------------------------------------------------------------
# Hooked
# ---------------------------------------------------------------------------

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
	_face(dir.x)

	# Never leave the ocean while thrashing.
	_clamp_to_bounds()


func hook(player_node: Node) -> void:
	hooked = true
	_hook_player = player_node
	_run_phase = randf() * TAU
	_flee_timer = 0.0
	_charge_timer = 0.0
	z_index = 5


func catch_data() -> Dictionary:
	return {
		"name": fish_name,
		"value": Economy.catch_value(base_value, size_mult, 1.0, zone),
		"weight": weight,
		"condition": 1.0,
	}


func hit_radius() -> float:
	var size := body_size * body_scale * size_mult
	return maxf(size.x, size.y) * 0.5 + 4.0


func _draw() -> void:
	if not alive:
		return
	var size := body_size * body_scale * size_mult
	var half := size * 0.5
	var tail_len := maxf(half.x * 0.7, 5.0)
	var tail := PackedVector2Array([
		Vector2(-_direction * half.x, 0.0),
		Vector2(-_direction * (half.x + tail_len), -half.y * 0.75),
		Vector2(-_direction * (half.x + tail_len), half.y * 0.75),
	])
	draw_colored_polygon(tail, tint.darkened(0.25))
	draw_rect(Rect2(-half, size), tint)
	var eye_pos := Vector2(_direction * half.x * 0.55, -half.y * 0.15)
	draw_circle(eye_pos, maxf(1.0, half.y * 0.14), Color(0.04, 0.05, 0.06, 0.85))
