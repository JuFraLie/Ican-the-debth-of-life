extends CharacterBody2D
class_name SwimController
## 2D side-view swimming. The spear gun is a separate box aimed with the mouse.
##
## The spear is a tethered harpoon. It no longer reloads by itself:
##   shoot -> the fish is hooked -> the fish runs and pays out the cable
##   -> hold REEL to drag it back -> the fish is landed and the spear returns.
## A missed spear stays out there until the player reels it back in.
##
## Oxygen drains underwater and refills near the surface. Empty tank = Ending 3.

signal oxygen_depleted

const PIXELS_PER_METER := 32.0

enum SpearState { READY, FLYING, HOOKED, RETURNING }

@export_group("Swimming")
@export var swim_speed := 132.0
@export var sprint_speed := 225.0
@export var acceleration := 3.4
@export var drag := 2.6
@export var carry_weight_slowdown := 0.06
@export var carry_min_speed_multiplier := 0.55

@export_group("Harpoon")
@export var spear_range := 520.0
## The spear is a real projectile: it travels at this speed and only hooks a
## fish it actually crosses, so fast fish need a lead shot.
@export var spear_speed := 1500.0
## Extra hit radius around the spear tip, on top of the fish's body radius.
@export var spear_hit_radius := 2.0
## Fish inside this radius of a shot scatter away from the noise.
@export var scare_radius := 260.0
@export var max_line := 680.0
@export var min_line := 46.0
@export var line_pull := 118.0
@export var reel_speed := 250.0
@export var catch_distance := 62.0

@export_group("Oxygen")
## Seconds of air in a full tank. Upgrades raise this.
@export var oxygen_max := 150.0
@export var oxygen_drain_rate := 1.0
## Sprinting burns air faster than cruising.
@export var oxygen_sprint_drain := 1.35
@export var oxygen_refill_rate := 40.0
## Above this depth (metres) the tank refills at the surface.
@export var oxygen_refill_depth := 2.5

@export_group("Flashlight")
@export var light_battery := 180.0
@export var flashlight_energy := 1.2
@export var flashlight_low_battery := 20.0
@export var flashlight_flicker_speed := 0.02
## Half-width of the cone at the lens and at the far edge, as a fraction of
## half the texture height. The cone widens smoothly from near to far.
@export var flashlight_cone_near := 0.06
@export var flashlight_cone_far := 1.0
## Brightness at the middle of the beam vs. its soft outer edge.
@export var flashlight_center_strength := 0.9
@export var flashlight_edge_strength := 0.15
## How quickly the light fades with distance. Higher = shorter useful throw.
@export_range(0.5, 4.0) var flashlight_falloff := 1.4
@export var flashlight_texture_width := 256
@export var flashlight_texture_height := 280

@export_group("Depths")
@export var reef_depth := 20.0
@export var dropoff_depth := 45.0
@export var abyss_depth := 85.0

@export_group("Camera")
## Camera centre above the diver while diving normally.
@export var camera_offset_y := -46.0
## Target when close to the surface: the camera pans up to show the sky and
## leaves the diver near the bottom of the frame. The world top stops it.
@export var camera_lookup_offset_y := -320.0
## Vertical distance below the surface swim ceiling where the camera starts
## panning up to reveal the sky.
@export var camera_lookup_distance := 190.0

@export_group("World")
@export var world_bounds := Rect2(-6200.0, -70.0, 12400.0, 5000.0)

var depth := 0.0
var zone := 1
var sprinting := false
var moving := false
var locked := false
var carry_weight := 0.0
## 1.0 is normal noise. Quiet gear lowers this and slows threat gain.
var stealth_multiplier := 1.0
## Current air, in seconds. Reads as a bar in the HUD.
var oxygen := 0.0
var _oxygen_depleted := false

var spear_state: int = SpearState.READY
var line_length := 0.0
var hooked_fish: Node2D = null
var reeling := false
var stun_timer := 0.0

var _spear_pos := Vector2.ZERO
var _spear_dir := Vector2.RIGHT
var _spear_traveled := 0.0
var _fly_target := Vector2.ZERO

@onready var camera: Camera2D = $Camera
@onready var flashlight: PointLight2D = $SpearGun/Flashlight
@onready var gun: Node2D = $SpearGun
@onready var cable: Node2D = $SpearCable


func _ready() -> void:
	add_to_group("player")
	oxygen = oxygen_max
	flashlight.visible = false
	flashlight.energy = flashlight_energy
	flashlight.texture = _make_flashlight_texture()
	_anchor_flashlight_beam()


## A charging fish can shove the diver. The stun blocks new shots for a moment
## but never takes over the boat exit or the ending state.
func bump(direction: Vector2, force: float, stun: float) -> void:
	if locked:
		return
	if direction.length() > 0.001:
		velocity += direction.normalized() * force
	stun_timer = maxf(stun_timer, stun)


func _unhandled_input(event: InputEvent) -> void:
	if locked or stun_timer > 0.0:
		return
	if event.is_action_pressed("toggle_light"):
		flashlight.visible = not flashlight.visible
	if event.is_action_pressed("spear"):
		_shoot_spear()


func _physics_process(delta: float) -> void:
	if locked:
		velocity = velocity.move_toward(Vector2.ZERO, drag * 24.0 * delta)
		return

	if stun_timer > 0.0:
		stun_timer = maxf(0.0, stun_timer - delta)

	depth = maxf(0.0, global_position.y / PIXELS_PER_METER)
	carry_weight = Economy.carried_weight()
	reeling = Input.is_action_pressed("reel")
	_update_spear(delta)
	_update_zone()
	_update_flashlight(delta)

	var wish := Input.get_vector("swim_left", "swim_right", "swim_up", "swim_down")
	if wish.length() > 1.0:
		wish = wish.normalized()
	if stun_timer > 0.0:
		wish = Vector2.ZERO

	moving = wish.length() > 0.05
	sprinting = moving and Input.is_action_pressed("sprint")

	var speed := swim_speed
	if sprinting:
		speed = sprint_speed
	speed *= clampf(1.0 - carry_weight * carry_weight_slowdown, carry_min_speed_multiplier, 1.0)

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
	var rate := acceleration if moving else drag
	velocity = velocity.lerp(target, 1.0 - exp(-rate * delta))
	move_and_slide()

	global_position.x = clampf(global_position.x, world_bounds.position.x, world_bounds.end.x)
	global_position.y = clampf(global_position.y, world_bounds.position.y, world_bounds.end.y)

	_update_oxygen(delta)
	_update_camera(delta)

	var sprint_noise := 0.5 if sprinting else 0.0
	Threat.report_player(zone, depth, sprint_noise, stealth_multiplier)


# ---------------------------------------------------------------------------
# Market boat upgrades
# ---------------------------------------------------------------------------

func upgrade_spear(range_bonus: float, line_bonus: float) -> void:
	spear_range += range_bonus
	max_line += line_bonus


func upgrade_flashlight(energy_bonus: float, scale_bonus: float, battery_bonus: float) -> void:
	flashlight_energy += energy_bonus
	light_battery += battery_bonus
	flashlight.texture_scale += scale_bonus
	flashlight.energy = flashlight_energy
	_anchor_flashlight_beam()


func upgrade_fins(speed_bonus: float, sprint_bonus: float) -> void:
	swim_speed *= speed_bonus
	sprint_speed *= sprint_bonus


func upgrade_stealth(multiplier: float) -> void:
	stealth_multiplier = clampf(stealth_multiplier * multiplier, 0.15, 1.0)


func upgrade_reel(reel_bonus: float, line_bonus: float) -> void:
	reel_speed += reel_bonus
	max_line += line_bonus


func upgrade_oxygen(bonus: float) -> void:
	oxygen_max += bonus
	oxygen = oxygen_max


func reset_oxygen() -> void:
	oxygen = oxygen_max
	_oxygen_depleted = false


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
			_update_returning(delta)


func _update_hooked(delta: float) -> void:
	if hooked_fish == null or not is_instance_valid(hooked_fish) or not hooked_fish.alive:
		_reset_spear()
		return

	var anchor := _gun_tip()

	# The fish keeps paying line out while it runs. Heavy fish pull harder.
	var pull: float = line_pull * float(hooked_fish.pull_multiplier)
	line_length = minf(max_line, line_length + pull * delta)

	# The player wins line back by reeling.
	if reeling:
		line_length = maxf(min_line, line_length - reel_speed * delta)

	var to_fish: Vector2 = hooked_fish.global_position - anchor
	var dist: float = to_fish.length()

	# The cable is a hard limit: the fish can never get farther than the line.
	if dist > line_length and dist > 0.001:
		hooked_fish.global_position = anchor + to_fish.normalized() * line_length
		dist = line_length

	cable.update_rope(anchor, hooked_fish.global_position, line_length, delta)

	if dist <= catch_distance:
		_land_fish()


func _update_flying(delta: float) -> void:
	var anchor := _gun_tip()
	var from := _spear_pos
	var step := spear_speed * delta
	var remaining := spear_range - _spear_traveled
	if step > remaining:
		step = maxf(remaining, 0.0)
	var to := from + _spear_dir * step

	# The seabed stops the spear. It stays there until the player reels it in.
	var floor_hit = _raycast_seabed(from, to)
	if floor_hit != null:
		_spear_pos = floor_hit
		_spear_traveled += from.distance_to(_spear_pos)
		_fly_target = _spear_pos
		spear_state = SpearState.RETURNING
		cable.update_rope(anchor, _spear_pos, maxf(anchor.distance_to(_spear_pos), 1.0), delta)
		_provoke_fish(_spear_pos, 320.0)
		return

	# Hook the first fish the spear actually crosses this frame.
	var fish := _find_spear_hit(from, to)
	if fish != null:
		_spear_pos = fish.global_position
		_hook_fish(fish, anchor)
		return

	_spear_pos = to
	_spear_traveled += from.distance_to(to)
	_fly_target = _spear_pos
	cable.update_rope(anchor, _spear_pos, maxf(anchor.distance_to(_spear_pos), 1.0), delta)

	if _spear_traveled >= spear_range - 0.01:
		spear_state = SpearState.RETURNING
		_provoke_fish(_spear_pos, 320.0)


func _update_returning(delta: float) -> void:
	var anchor := _gun_tip()
	if reeling:
		_fly_target = _fly_target.move_toward(anchor, reel_speed * delta)
	var dist := _fly_target.distance_to(anchor)
	cable.update_rope(anchor, _fly_target, maxf(dist, 1.0), delta)
	if dist <= catch_distance:
		_reset_spear()


func _shoot_spear() -> void:
	if locked or stun_timer > 0.0 or spear_state != SpearState.READY:
		return

	var aim := aim_direction()
	var origin := _gun_tip()
	_spear_pos = origin
	_spear_dir = aim
	_spear_traveled = 0.0
	_fly_target = origin
	spear_state = SpearState.FLYING
	cable.attach(origin, origin, 1.0)

	Threat.pulse_threat(1.5)
	_scare_fish(origin, scare_radius)


func _hook_fish(fish: Node2D, anchor: Vector2) -> void:
	hooked_fish = fish
	hooked_fish.hook(self)
	line_length = clampf(anchor.distance_to(fish.global_position), min_line, max_line)
	cable.attach(anchor, fish.global_position, line_length)
	spear_state = SpearState.HOOKED
	Threat.pulse_threat(3.0 + float(fish.weight) * 0.5)


## The spear only hooks what it crosses. Sweeping the segment from the last
## tip position to the new one stops fast fish from tunnelling through it.
func _find_spear_hit(from: Vector2, to: Vector2) -> Node2D:
	var best: Node2D = null
	var best_dist := INF
	for node in get_tree().get_nodes_in_group("fish"):
		if node == null or not is_instance_valid(node):
			continue
		var fish := node as Node2D
		if fish == null or not fish.alive or fish.hooked:
			continue
		var closest := Geometry2D.get_closest_point_to_segment(fish.global_position, from, to)
		var radius: float = float(fish.hit_radius()) + spear_hit_radius
		if closest.distance_to(fish.global_position) <= radius:
			var dist := from.distance_to(closest)
			if dist < best_dist:
				best_dist = dist
				best = fish
	return best


## Returns the point where the spear meets the seabed, or null if it misses.
func _raycast_seabed(from: Vector2, to: Vector2):
	var space := get_world_2d().direct_space_state
	var query := PhysicsRayQueryParameters2D.create(from, to)
	query.collision_mask = 1
	query.exclude = [get_rid()]
	var result := space.intersect_ray(query)
	if result.is_empty():
		return null
	return result.position


## A shot is loud: nearby fish scatter away from the gun.
func _scare_fish(origin: Vector2, radius: float) -> void:
	for node in get_tree().get_nodes_in_group("fish"):
		if node == null or not is_instance_valid(node):
			continue
		var fish := node as Node2D
		if fish == null:
			continue
		if fish.global_position.distance_to(origin) <= radius:
			fish.call("scare", origin, 1.5)


## A missed shot can provoke an aggressive fish near where the spear lands.
func _provoke_fish(origin: Vector2, radius: float) -> void:
	for node in get_tree().get_nodes_in_group("fish"):
		if node == null or not is_instance_valid(node):
			continue
		var fish := node as Node2D
		if fish == null:
			continue
		if fish.global_position.distance_to(origin) <= radius:
			fish.call("provoke", origin)


func _land_fish() -> void:
	if hooked_fish == null or not is_instance_valid(hooked_fish):
		_reset_spear()
		return

	var data: Dictionary = hooked_fish.catch_data()
	Economy.add_catch(data)
	carry_weight = Economy.carried_weight()
	Threat.pulse_threat(1.0 + float(data.get("weight", 1.0)) * 0.3)

	hooked_fish.alive = false
	hooked_fish.queue_free()
	hooked_fish = null
	cable.hide_rope()
	spear_state = SpearState.READY
	line_length = 0.0


func _reset_spear() -> void:
	hooked_fish = null
	cable.hide_rope()
	spear_state = SpearState.READY
	line_length = 0.0
	_spear_traveled = 0.0


func aim_direction() -> Vector2:
	if gun != null and gun.has_method("aim_direction"):
		return gun.aim_direction()
	return Vector2.RIGHT


func _update_zone() -> void:
	var next := 1
	if depth >= abyss_depth:
		next = 4
	elif depth >= dropoff_depth:
		next = 3
	elif depth >= reef_depth:
		next = 2

	zone = next


func _update_oxygen(delta: float) -> void:
	if _oxygen_depleted:
		return
	if depth <= oxygen_refill_depth:
		oxygen = minf(oxygen_max, oxygen + oxygen_refill_rate * delta)
		return

	var drain: float = oxygen_drain_rate
	if sprinting:
		drain *= oxygen_sprint_drain
	oxygen = maxf(0.0, oxygen - drain * delta)
	if oxygen <= 0.0:
		_oxygen_depleted = true
		oxygen_depleted.emit()


func _update_flashlight(delta: float) -> void:
	if not flashlight.visible:
		return
	light_battery = maxf(0.0, light_battery - delta)
	if light_battery <= 0.0:
		flashlight.visible = false
		return
	if light_battery < flashlight_low_battery:
		flashlight.energy = flashlight_energy * (0.55 + 0.45 * sin(Time.get_ticks_msec() * flashlight_flicker_speed))


func _update_camera(delta: float) -> void:
	var look_ahead := signf(velocity.x) * 34.0
	camera.position.x = lerpf(camera.position.x, look_ahead, 1.0 - exp(-2.0 * delta))
	var below_top := maxf(0.0, global_position.y - world_bounds.position.y)
	var near_surface := 1.0 - clampf(below_top / maxf(camera_lookup_distance, 0.001), 0.0, 1.0)
	var target_y := lerpf(camera_offset_y, camera_lookup_offset_y, smoothstep(0.0, 1.0, near_surface))
	camera.position.y = lerpf(camera.position.y, target_y, 1.0 - exp(-2.0 * delta))


func _anchor_flashlight_beam() -> void:
	# PointLight2D draws its texture centred on `offset`. Put the bright left
	# edge of the cone at the gun muzzle so none of the beam is wasted behind
	# the diver. Increase the Flashlight node's texture_scale for more range.
	var texture_size := flashlight.texture.get_size()
	flashlight.offset = Vector2(texture_size.x * flashlight.texture_scale * 0.5, 0.0)


func _make_flashlight_texture() -> ImageTexture:
	var w := flashlight_texture_width
	var h := flashlight_texture_height
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		var ny := (float(y) / float(h - 1)) * 2.0 - 1.0
		for x in range(w):
			var nx := float(x) / float(w - 1)
			# The cone starts narrow at the lens and widens toward the far edge.
			var half_width := lerpf(flashlight_cone_near, flashlight_cone_far, nx)
			var lateral := clampf(absf(ny) / maxf(half_width, 0.001), 0.0, 1.0)
			# Soft round beam: bright in the middle, zero outside the cone rim.
			var cone := 1.0 - lateral
			var angular := lerpf(flashlight_edge_strength, flashlight_center_strength, smoothstep(0.0, 0.7, cone)) * cone
			# Real flashlights lose strength steadily as the beam travels.
			var dist_fade := pow(1.0 - nx, flashlight_falloff)
			var alpha := clampf(angular * dist_fade, 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, alpha))
	return ImageTexture.create_from_image(img)
