extends CharacterBody2D
class_name SwimController
## 2D side-view swimming. No oxygen: the hidden 10-minute clock is the only
## pressure. The spear gun is a separate box aimed with the mouse.
##
## The spear is a tethered harpoon. It no longer reloads by itself:
##   shoot -> the fish is hooked -> the fish runs and pays out the cable
##   -> hold REEL to drag it back -> the fish is landed and the spear returns.

signal spear_result(hit: bool, label: String)

const PIXELS_PER_METER := 32.0
const SWIM_SPEED := 132.0
const SPRINT_SPEED := 225.0
const ACCEL := 3.4
const DRAG := 2.6
const SPEAR_RANGE := 360.0
const SPEAR_CONE := 0.72

const MAX_LINE := 520.0
const MIN_LINE := 46.0
const LINE_PULL := 118.0
const REEL_SPEED := 250.0
const CATCH_DIST := 62.0
const FLY_TIME := 0.12
const MISS_RETURN := 0.35

enum SpearState { READY, FLYING, HOOKED, RETURNING }

var depth := 0.0
var zone := 1
var hiding := false
var sprinting := false
var moving := false
var locked := false
var light_battery := 180.0
var carry_weight := 0.0
var carried_count := 0
var world_bounds := Rect2(-6200.0, -70.0, 12400.0, 5000.0)

var spear_state: int = SpearState.READY
var spear_ready := true
var line_length := 0.0
var hooked_fish: Node2D = null
var reeling := false

var _last_zone := 0
var _was_underwater := false
var _fly_start := Vector2.ZERO
var _fly_target := Vector2.ZERO
var _fly_timer := 0.0
var _return_timer := 0.0

@onready var visual: Node2D = $Visual
@onready var camera: Camera2D = $Camera
@onready var flashlight: PointLight2D = $SpearGun/Flashlight
@onready var gun: Node2D = $SpearGun
@onready var cable: Node2D = $SpearCable


func _ready() -> void:
	add_to_group("player")
	flashlight.visible = false
	flashlight.texture = _make_flashlight_texture()


func _unhandled_input(event: InputEvent) -> void:
	if locked:
		return
	if event.is_action_pressed("toggle_light"):
		flashlight.visible = not flashlight.visible
	if event.is_action_pressed("spear"):
		_shoot_spear()


func _physics_process(delta: float) -> void:
	if locked:
		velocity = velocity.move_toward(Vector2.ZERO, DRAG * 24.0 * delta)
		return

	depth = maxf(0.0, global_position.y / PIXELS_PER_METER)
	carry_weight = Economy.carried_weight()
	carried_count = Economy.carried.size()
	reeling = Input.is_action_pressed("reel")
	_update_spear(delta)
	_update_zone()
	_update_flashlight(delta)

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

	# A taut line drags on the diver.
	var tug := 0.0
	if spear_state == SpearState.HOOKED and hooked_fish != null:
		if global_position.distance_to(hooked_fish.global_position) > line_length * 0.9:
			tug = 0.22
	if tug > 0.0:
		speed *= 1.0 - tug

	if wish.y < -0.05 and carry_weight > 0.0:
		speed *= 0.85

	var target := wish * speed
	var rate := ACCEL if moving else DRAG
	velocity = velocity.lerp(target, 1.0 - exp(-rate * delta))
	move_and_slide()

	global_position.x = clampf(global_position.x, world_bounds.position.x, world_bounds.end.x)
	global_position.y = clampf(global_position.y, world_bounds.position.y, world_bounds.end.y)

	_update_camera(delta)

	var sprint_noise := 0.5 if sprinting else 0.0
	Threat.report_player(zone, depth, sprint_noise, hiding)


# ---------------------------------------------------------------------------
# Tethered spear
# ---------------------------------------------------------------------------

func _gun_tip() -> Vector2:
	var aim := aim_direction()
	if gun != null:
		return gun.global_position + aim * 30.0
	return global_position + aim * 30.0


func _update_spear(delta: float) -> void:
	match spear_state:
		SpearState.HOOKED:
			_update_hooked(delta)
		SpearState.FLYING:
			_update_flying(delta)
		SpearState.RETURNING:
			_return_timer = maxf(0.0, _return_timer - delta)
			if _return_timer <= 0.0:
				_reset_spear()


func _update_hooked(delta: float) -> void:
	if hooked_fish == null or not is_instance_valid(hooked_fish) or not hooked_fish.alive:
		_reset_spear()
		return

	var anchor := _gun_tip()

	# The fish keeps paying line out while it runs.
	line_length = minf(MAX_LINE, line_length + LINE_PULL * delta)

	# The player wins line back by reeling.
	if reeling:
		line_length = maxf(MIN_LINE, line_length - REEL_SPEED * delta)

	var to_fish: Vector2 = hooked_fish.global_position - anchor
	var dist: float = to_fish.length()

	# The cable is a hard limit: the fish can never get farther than the line.
	if dist > line_length and dist > 0.001:
		hooked_fish.global_position = anchor + to_fish.normalized() * line_length
		dist = line_length

	cable.update_rope(anchor, hooked_fish.global_position, line_length, delta)

	if dist <= CATCH_DIST:
		_land_fish()


func _update_flying(delta: float) -> void:
	_fly_timer += delta
	var t := clampf(_fly_timer / FLY_TIME, 0.0, 1.0)
	var tip := _fly_start.lerp(_fly_target, t)
	cable.update_rope(_gun_tip(), tip, maxf(_gun_tip().distance_to(tip), 1.0), delta)
	if t >= 1.0:
		spear_state = SpearState.RETURNING
		_return_timer = MISS_RETURN


func _shoot_spear() -> void:
	if locked or spear_state != SpearState.READY:
		return

	var aim := aim_direction()
	var origin := global_position + aim * 22.0
	var best = null
	var best_score := -1.0
	for node in get_tree().get_nodes_in_group("fish"):
		var fish = node
		if fish == null or not fish.alive or fish.hooked:
			continue
		var to_fish: Vector2 = fish.global_position - origin
		var dist: float = to_fish.length()
		if dist < 1.0 or dist > SPEAR_RANGE:
			continue
		var facing_dot: float = to_fish.normalized().dot(aim)
		if facing_dot < SPEAR_CONE:
			continue
		var score := facing_dot - (dist / SPEAR_RANGE) * 0.25
		if score > best_score:
			best_score = score
			best = fish

	Threat.report_player(zone, depth, 0.0, hiding)
	var anchor := _gun_tip()

	if best != null:
		hooked_fish = best
		hooked_fish.hook(self)
		line_length = clampf(anchor.distance_to(hooked_fish.global_position), MIN_LINE, MAX_LINE)
		cable.attach(anchor, hooked_fish.global_position, line_length)
		spear_state = SpearState.HOOKED
		spear_ready = false
		var data: Dictionary = hooked_fish.catch_data()
		spear_result.emit(true, "Hooked %s — hold R to reel it in" % String(data.get("name", "fish")))
		Threat.pulse_threat(3.0 + float(data.get("weight", 1.0)) * 0.5)
	else:
		_fly_start = anchor
		_fly_target = origin + aim * SPEAR_RANGE
		_fly_timer = 0.0
		spear_state = SpearState.FLYING
		spear_ready = false
		cable.attach(anchor, _fly_start, 1.0)
		spear_result.emit(false, "The spear flies wide. Reeling the empty line.")
		Threat.pulse_threat(1.5)


func _land_fish() -> void:
	if hooked_fish == null or not is_instance_valid(hooked_fish):
		_reset_spear()
		return

	var data: Dictionary = hooked_fish.catch_data()
	Economy.add_catch(data)
	carried_count = Economy.carried.size()
	carry_weight = Economy.carried_weight()
	spear_result.emit(
		true,
		"Landed %s  +%s" % [
			String(data.get("name", "Fish")),
			Economy.format_rp(int(data.get("value", 0))),
		]
	)
	Threat.pulse_threat(1.0 + float(data.get("weight", 1.0)) * 0.3)

	hooked_fish.alive = false
	hooked_fish.queue_free()
	hooked_fish = null
	cable.hide_rope()
	spear_state = SpearState.READY
	spear_ready = true
	line_length = 0.0


func _reset_spear() -> void:
	hooked_fish = null
	cable.hide_rope()
	spear_state = SpearState.READY
	spear_ready = true
	line_length = 0.0


func spear_status_text() -> String:
	match spear_state:
		SpearState.READY:
			return "SPEAR  ready"
		SpearState.FLYING:
			return "SPEAR  flying"
		SpearState.HOOKED:
			var metres := line_length / PIXELS_PER_METER
			if reeling:
				return "REELING  %.1f m  ·  hold R" % metres
			return "FISH HOOKED  %.1f m  ·  hold R to reel" % metres
		_:
			return "SPEAR  returning"


func spear_status_color() -> Color:
	match spear_state:
		SpearState.READY:
			return Color(0.7, 0.85, 0.62)
		SpearState.HOOKED:
			return Color(0.95, 0.72, 0.42)
		_:
			return Color(0.85, 0.7, 0.45)


func reload_fraction() -> float:
	if spear_state == SpearState.HOOKED:
		return clampf(1.0 - (line_length - CATCH_DIST) / (MAX_LINE - CATCH_DIST), 0.0, 1.0)
	return 1.0 if spear_state == SpearState.READY else 0.0


func aim_direction() -> Vector2:
	if gun != null and gun.has_method("aim_direction"):
		return gun.aim_direction()
	return Vector2.RIGHT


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
	else:
		zone = next

	if depth > 0.8 and not _was_underwater:
		_was_underwater = true
	elif depth <= 0.5 and _was_underwater:
		_was_underwater = false


func _update_flashlight(delta: float) -> void:
	if not flashlight.visible:
		return
	light_battery = maxf(0.0, light_battery - delta)
	if light_battery <= 0.0:
		flashlight.visible = false
		return
	if light_battery < 20.0:
		flashlight.energy = 1.5 * (0.55 + 0.45 * sin(Time.get_ticks_msec() * 0.02))


func _update_camera(delta: float) -> void:
	var look_ahead := signf(velocity.x) * 34.0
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


func is_underwater() -> bool:
	return depth > 0.5


func _make_flashlight_texture() -> ImageTexture:
	var w := 256
	var h := 128
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		var ny := (float(y) / float(h - 1)) * 2.0 - 1.0
		for x in range(w):
			var nx := float(x) / float(w - 1)
			# Narrow cone expanding from the left edge (x=0) toward +X.
			var half_width := 0.06 + nx * 0.42
			var lateral := absf(ny) / half_width
			var radial := 1.0 - clampf(lateral, 0.0, 1.0)
			var dist_fade := 1.0 - clampf(nx, 0.0, 1.0)
			var alpha := radial * radial * dist_fade
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, alpha))
	return ImageTexture.create_from_image(img)
