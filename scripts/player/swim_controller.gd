extends CharacterBody2D
class_name SwimController
## 2D side-view swimming: inertia, drag, depth-based oxygen cost,
## hold-still hiding and a torch. One pixel = 1/32 metre.

signal oxygen_changed(value: float, max_value: float)
signal depth_changed(depth: float, zone: int)
signal zone_changed(zone: int)
signal drowned
signal surfaced

const PIXELS_PER_METER := 32.0
const MAX_OXYGEN := 90.0
const SWIM_SPEED := 112.0
const SPRINT_SPEED := 190.0
const ACCEL := 3.4
const DRAG := 2.6

var oxygen := MAX_OXYGEN
var max_oxygen := MAX_OXYGEN
var depth := 0.0
var zone := 1
var hiding := false
var sprinting := false
var moving := false
var locked := false
var torch_battery := 180.0
var carry_weight := 0.0
var world_bounds := Rect2(-1850.0, -60.0, 3700.0, 3040.0)

var _facing := -1.0
var _alive := true
var _was_underwater := false
var _last_zone := 0
var _last_oxygen_emit := -1.0
var _kick_time := 0.0

@onready var visual: Node2D = $Visual
@onready var camera: Camera2D = $Camera
@onready var torch: PointLight2D = $Torch


func _ready() -> void:
	add_to_group("player")
	visual.scale.x = _facing
	torch.visible = false
	torch.texture = _make_light_texture()


func _unhandled_input(event: InputEvent) -> void:
	if locked or not _alive:
		return
	if event.is_action_pressed("toggle_light"):
		torch.visible = not torch.visible


func _physics_process(delta: float) -> void:
	if locked or not _alive:
		velocity = velocity.move_toward(Vector2.ZERO, DRAG * 24.0 * delta)
		return

	depth = maxf(0.0, global_position.y / PIXELS_PER_METER)
	carry_weight = Economy.carried_weight()
	_update_zone()
	_update_oxygen(delta)
	_update_torch(delta)

	hiding = Input.is_action_pressed("hide")
	var wish := Input.get_vector("swim_left", "swim_right", "swim_up", "swim_down")
	if hiding:
		wish = Vector2.ZERO
	elif wish.length() > 1.0:
		wish = wish.normalized()

	moving = wish.length() > 0.05
	sprinting = moving and Input.is_action_pressed("sprint") and not hiding

	var speed := SWIM_SPEED
	if sprinting:
		speed = SPRINT_SPEED
	speed *= clampf(1.0 - carry_weight * 0.06, 0.55, 1.0)

	if absf(wish.x) > 0.05:
		_facing = signf(wish.x)
	if wish.y < -0.05 and carry_weight > 0.0:
		speed *= 0.85

	var target := wish * speed
	var rate := ACCEL if moving else DRAG
	velocity = velocity.lerp(target, 1.0 - exp(-rate * delta))
	move_and_slide()

	global_position.x = clampf(global_position.x, world_bounds.position.x, world_bounds.end.x)
	global_position.y = clampf(global_position.y, world_bounds.position.y, world_bounds.end.y)

	_update_visual(delta)
	_update_camera(delta)

	var sprint_noise := 0.5 if sprinting else 0.0
	Threat.report_player(zone, depth, sprint_noise, hiding)


func _update_zone() -> void:
	var next := 1
	if depth >= 60.0:
		next = 4
	elif depth >= 35.0:
		next = 3
	elif depth >= 15.0:
		next = 2

	if next != _last_zone:
		_last_zone = next
		zone = next
		zone_changed.emit(zone)
	else:
		zone = next

	if depth > 0.8 and not _was_underwater:
		_was_underwater = true
	elif depth <= 0.5 and _was_underwater:
		_was_underwater = false
		surfaced.emit()

	depth_changed.emit(depth, zone)


func _update_oxygen(delta: float) -> void:
	if depth < 0.6:
		oxygen = minf(max_oxygen, oxygen + 30.0 * delta)
	else:
		var drain := 1.0
		if hiding:
			drain = 0.7
		elif sprinting:
			drain = 2.4
		elif moving:
			drain = 1.4
		drain += depth * 0.012
		oxygen = maxf(0.0, oxygen - drain * delta)

		if oxygen <= 0.0 and _alive:
			_alive = false
			velocity = Vector2.ZERO
			drowned.emit()

	if absf(oxygen - _last_oxygen_emit) >= 0.2 or oxygen <= 0.0:
		_last_oxygen_emit = oxygen
		oxygen_changed.emit(oxygen, max_oxygen)


func _update_torch(delta: float) -> void:
	if not torch.visible:
		return
	torch_battery = maxf(0.0, torch_battery - delta)
	if torch_battery <= 0.0:
		torch.visible = false
		return
	if torch_battery < 20.0:
		torch.energy = 1.8 * (0.55 + 0.45 * sin(Time.get_ticks_msec() * 0.02))


func _update_visual(delta: float) -> void:
	_kick_time += delta * (3.0 + velocity.length() * 0.045)
	visual.scale.x = _facing
	visual.rotation = lerpf(visual.rotation, clampf(velocity.y * 0.0016, -0.22, 0.22), 1.0 - exp(-6.0 * delta))
	visual.set("kick", _kick_time)
	visual.set("swim_power", clampf(velocity.length() / SPRINT_SPEED, 0.0, 1.0))
	visual.set("hiding", hiding)


func _update_camera(delta: float) -> void:
	var look_ahead := _facing * 34.0
	camera.position.x = lerpf(camera.position.x, look_ahead, 1.0 - exp(-2.0 * delta))
	camera.position.y = lerpf(camera.position.y, -46.0, 1.0 - exp(-2.0 * delta))


func zone_name() -> String:
	match zone:
		1:
			return "SHALLOWS"
		2:
			return "REEF"
		3:
			return "DROP-OFF"
		_:
			return "ABYSS"


func oxygen_fraction() -> float:
	return clampf(oxygen / max_oxygen, 0.0, 1.0)


func is_underwater() -> bool:
	return depth > 0.5


func is_alive() -> bool:
	return _alive


func _make_light_texture() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	gradient.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 1.0),
		Color(1.0, 1.0, 1.0, 0.4),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 128
	texture.height = 128
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	return texture
