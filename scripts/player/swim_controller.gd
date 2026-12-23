extends CharacterBody2D
class_name SwimController
## Kontrol renang Raka: thrust kaki + drag air, heading yang berbelok halus,
## dan isyarat gerak lengkap buat rig (irama kayuhan, usaha, lean, recoil).
## Tombak ditarik pake reel, oksigen habis di bawah = Ending 3.

signal oxygen_depleted

const PIXELS_PER_METER := 32.0
const ACCEL_CAPTURE_LIMIT := 2600.0

enum SpearState { READY, FLYING, HOOKED, RETURNING }

@export_group("Swimming")
@export var swim_speed := 132.0
@export var sprint_speed := 225.0
## Akselerasi kayuhan maju (px/s^2) waktu ngejar velocity target.
@export var swim_accel := 520.0
## Pengali akselerasi waktu input berlawanan arah badan: berbelok dulu, baru melesat.
@export_range(0.05, 1.0) var counter_accel_scale := 0.34
## Sprint nambah tenaga kayuhan, bukan cuma ganti angka speed.
@export var sprint_accel_bonus := 0.24
## Rem air waktu semua tombol renang dilepas (px/s^2).
@export var water_brake := 255.0
## Drag sisa waktu ngambang; bikin berhenti terasa licin, bukan nge-rem mendadak.
@export var glide_drag := 1.65
## Redaman waktu kena stun; knockback ikan tetap kebawa dulu.
@export var stun_drag := 2.35
@export var stun_turn_damp := 5.5
@export var carry_weight_slowdown := 0.06
@export var carry_min_speed_multiplier := 0.55

@export_group("Steering")
## Torso ngejar arah renang; sprint nambah kekuatan belok.
@export var body_turn_strength := 40.0
@export var body_turn_strength_fast := 56.0
@export var body_turn_damping := 12.0
@export var max_turn_rate := 9.5
## Waktu idle, badan condong 45 derajat dari garis bidik biar siap nembak.
@export var idle_stance_offset := PI * 0.25
@export var idle_turn_scale := 0.82

@export_group("Stroke")
## Kecepatan siklus kaki (Hz): ngambang, renang santai, sprint.
@export var kick_rate_tread := 0.50
@export var kick_rate_swim := 1.15
@export var kick_rate_sprint := 1.85
## Daya dorong naik-turun mengikuti fase kayuhan (0 = rata, 0.16 = 16%).
@export_range(0.0, 0.5) var stroke_surge := 0.16
@export var effort_attack := 8.0
@export var effort_release := 4.5
@export var stroke_rate_response := 6.0

@export_group("Weapon Feel")
## Tendangan balik kecil waktu nembak; rig ikut meregang menahan recoil.
@export var recoil_impulse := 42.0
@export var recoil_decay := 12.0
## Tali kencang memperlambat renang; makin kencang makin berat.
@export_range(0.0, 0.8) var tether_slowdown := 0.34
## Waktu nge-reel ikan, kayuhan sedikit dikorbankan buat narik tali.
@export_range(0.3, 1.0) var reel_move_scale := 0.88

@export_group("Harpoon")
@export var spear_range := 520.0
## Kecepatan tombak; cuma kena ikan yang dilewatinya.
@export var spear_speed := 1500.0
## Radius kena ekstra di ujung tombak.
@export var spear_hit_radius := 2.0
## Ikan dalam radius ini kabur waktu ditembak.
@export var scare_radius := 260.0
@export var max_line := 680.0
@export var min_line := 46.0
@export var line_pull := 118.0
@export var reel_speed := 250.0
@export var catch_distance := 62.0

@export_group("Oxygen")
## Detik udara di tangki penuh; upgrade nambah ini.
@export var oxygen_max := 150.0
@export var oxygen_drain_rate := 1.0
## Sprint buang udara lebih cepat.
@export var oxygen_sprint_drain := 1.35
## Makin dalam makin cepat udara habis; ini tambahan laju per meter tanpa upgrade.
@export var oxygen_depth_drain_per_m := 0.012
## Seberapa besar upgrade tangki nahan laju kedalaman (0.4 = kurangi 40% per level).
@export_range(0.0, 1.0) var oxygen_depth_relief_per_upgrade := 0.4
@export var oxygen_refill_rate := 40.0
## Di atas kedalaman ini (meter) tangki isi ulang.
@export var oxygen_refill_depth := 2.5

@export_group("Flashlight")
@export var light_battery := 180.0
@export var flashlight_energy := 1.2
@export var flashlight_low_battery := 20.0
@export var flashlight_flicker_speed := 0.02
## Lebar kerucut senter di lensa deng ujung jauh.
@export var flashlight_cone_near := 0.06
@export var flashlight_cone_far := 1.0
## Terang di tengah beam dibanding pinggirnya.
@export var flashlight_center_strength := 0.9
@export var flashlight_edge_strength := 0.15
## Seberapa cepat cahaya senter pudar; makin besar makin pendek.
@export_range(0.5, 4.0) var flashlight_falloff := 1.4
@export var flashlight_texture_width := 256
@export var flashlight_texture_height := 280

@export_group("Depths")
@export var reef_depth := 20.0
@export var dropoff_depth := 45.0
@export var abyss_depth := 85.0

@export_group("Camera")
## Posisi kamera di atas Raka waktu menyelam normal.
@export var camera_offset_y := -46.0
## Kamera naik ke langit dekat permukaan, Raka di bawah frame.
@export var camera_lookup_offset_y := -320.0
## Jarak dari permukaan tempat kamera mulai naik.
@export var camera_lookup_distance := 190.0
## Kamera ngintip ke arah renang, horizontal dan vertikal.
@export var camera_look_ahead_x := 34.0
@export var camera_look_ahead_y := 18.0
@export var camera_zoom_sprint := 0.82
@export var camera_zoom_response := 2.4

@export_group("World")
@export var world_bounds := Rect2(-6200.0, -70.0, 12400.0, 5000.0)
@export var water_surface_y := 0.0

var depth := 0.0
var zone := 1
var sprinting := false
var moving := false
var locked := false
## Arah badan (torso) dalam radian; dikejar pakai spring-damper.
var body_angle := 0.0
## Kecepatan sudut badan sekarang (rad/s); dibaca rig buat lean belok.
var turn_rate := 0.0
## Isyarat gerak buat rig/audio; semuanya dihitung di controller.
var move_input := Vector2.ZERO
var target_velocity := Vector2.ZERO
var acceleration := Vector2.ZERO
var stroke_phase := PI * 0.5
var stroke_rate := 0.50
var swim_effort := 0.0
var fire_recoil := 0.0
var reel_tension := 0.0
## Arah tarikan tali ke ikan yang kena, buat lean badan di rig.
var tether_direction := Vector2.ZERO

var _body_angular_velocity := 0.0
var _base_swim_speed := 132.0
var _base_sprint_speed := 225.0
var _base_camera_zoom := 0.85
var _stroke_rate_smooth := 0.50
var _effort_smooth := 0.0
var _recoil_smooth := 0.0
var _reel_tension_smooth := 0.0
var carry_weight := 0.0
## Noise 1.0 itu normal; gear senyap ngurangin threat.
var stealth_multiplier := 1.0
## Udara sekarang (detik); ditampilin di bar HUD.
var oxygen := 0.0
var oxygen_upgrades := 0
var _oxygen_depleted := false

var spear_state: int = SpearState.READY
var line_length := 0.0
var hooked_fish: Node2D = null
var reeling := false
var stun_timer := 0.0
var _stroke_timer := 0.0
var _reel_click_timer := 0.0
var _heartbeat_timer := 0.0
var _oxygen_warn_stage := 0
var _refilling := false
var _breath_cooldown := 0.0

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
	_base_swim_speed = swim_speed
	_base_sprint_speed = sprint_speed
	if camera != null:
		_base_camera_zoom = camera.zoom.x
	oxygen = oxygen_max
	flashlight.visible = false
	flashlight.energy = flashlight_energy
	flashlight.texture = _make_flashlight_texture()
	_anchor_flashlight_beam()


## Ikan nyerang bisa nyodok Raka dan stun sebentar.
func bump(direction: Vector2, force: float, stun: float) -> void:
	if locked:
		return
	if direction.length() > 0.001:
		velocity += direction.normalized() * force
	stun_timer = maxf(stun_timer, stun)
	moving = false
	sprinting = false
	reeling = false
	move_input = Vector2.ZERO
	target_velocity = Vector2.ZERO
	Sfx.play(&"player_hurt", randf_range(0.96, 1.04), -2.0)


func _unhandled_input(event: InputEvent) -> void:
	if locked or stun_timer > 0.0:
		return
	if event.is_action_pressed("toggle_light"):
		var turning_on := not flashlight.visible
		flashlight.visible = turning_on
		Sfx.play(&"light_click", 0.96 if turning_on else 1.06, -8.0)
	if event.is_action_pressed("spear"):
		_shoot_spear()


func _physics_process(delta: float) -> void:
	if locked:
		_locked_tick(delta)
		return

	if stun_timer > 0.0:
		stun_timer = maxf(0.0, stun_timer - delta)

	depth = maxf(0.0, global_position.y / PIXELS_PER_METER)
	carry_weight = Economy.carried_weight()
	reeling = Input.is_action_pressed("reel") and stun_timer <= 0.0
	_update_spear(delta)
	_update_zone()
	_update_flashlight(delta)

	var wish := Input.get_vector("swim_left", "swim_right", "swim_up", "swim_down")
	if wish.length() > 1.0:
		wish = wish.normalized()
	if stun_timer > 0.0:
		wish = Vector2.ZERO
	move_input = wish

	moving = wish.length() > 0.05
	sprinting = moving and Input.is_action_pressed("sprint")

	_update_stroke(delta, moving, sprinting)
	_update_body_heading(delta, wish)
	_integrate_swimming(delta, wish)
	_update_tether_readout(delta)
	_decay_feedback(delta)

	_update_oxygen(delta)
	_update_swim_audio(delta)
	_update_reel_audio(delta)
	_update_heartbeat(delta)
	_update_camera(delta)

	var sprint_noise := 0.5 if sprinting else 0.0
	Threat.report_player(zone, depth, sprint_noise, stealth_multiplier)


func _locked_tick(delta: float) -> void:
	moving = false
	sprinting = false
	reeling = false
	move_input = Vector2.ZERO
	target_velocity = Vector2.ZERO
	var previous_velocity := velocity
	velocity = velocity.move_toward(Vector2.ZERO, water_brake * 2.0 * delta)
	acceleration = (velocity - previous_velocity) / maxf(delta, 0.0001)
	_update_stroke(delta, false, false)
	_update_body_heading(delta, Vector2.ZERO)
	_update_tether_readout(delta)
	_decay_feedback(delta)


func _integrate_swimming(delta: float, wish: Vector2) -> void:
	var previous_velocity := velocity
	var desired := Vector2.ZERO

	if stun_timer > 0.0:
		# Lemparan ikan tetap kebawa, lalu air ngademin badan yang lemas.
		velocity = velocity.move_toward(Vector2.ZERO, water_brake * 0.7 * delta)
		velocity *= exp(-stun_drag * delta)
		target_velocity = Vector2.ZERO
	else:
		var speed := _current_swim_speed()
		desired = wish * speed
		if wish.length() > 0.05:
			desired = _apply_stroke_surge(desired)
			var heading := Vector2.from_angle(body_angle)
			var align := wish.normalized().dot(heading)
			var steer_gain := lerpf(counter_accel_scale, 1.0, smoothstep(-0.35, 0.55, align))
			var accel := swim_accel * steer_gain
			if sprinting:
				accel *= 1.0 + sprint_accel_bonus
			accel *= clampf(speed_scale(), 0.75, 1.35)
			velocity = velocity.move_toward(desired, accel * delta)
		else:
			# Glide: rem air halus + drag eksponensial biar ujungnya licin.
			velocity = velocity.move_toward(Vector2.ZERO, water_brake * delta)
			velocity *= exp(-glide_drag * delta)
		target_velocity = desired

	move_and_slide()

	var clamped_x := clampf(global_position.x, world_bounds.position.x, world_bounds.end.x)
	var clamped_y := clampf(global_position.y, world_bounds.position.y, world_bounds.end.y)
	if not is_equal_approx(clamped_x, global_position.x):
		global_position.x = clamped_x
		velocity.x = 0.0
	if not is_equal_approx(clamped_y, global_position.y):
		global_position.y = clamped_y
		velocity.y = 0.0

	# Simpan akselerasi aktual (termasuk tabrakan/batas dunia) buat inersia rig.
	acceleration = (velocity - previous_velocity) / maxf(delta, 0.0001)
	if acceleration.length() > ACCEL_CAPTURE_LIMIT:
		acceleration = acceleration.normalized() * ACCEL_CAPTURE_LIMIT


func _current_swim_speed() -> float:
	if stun_timer > 0.0:
		return 0.0
	var speed := sprint_speed if sprinting else swim_speed
	speed *= clampf(1.0 - carry_weight * carry_weight_slowdown, carry_min_speed_multiplier, 1.0)
	if move_input.y < -0.05 and carry_weight > 0.0:
		speed *= 0.85
	var tension := _current_tether_tension()
	if tension > 0.0:
		speed *= 1.0 - tension * tether_slowdown
	if reeling and spear_state == SpearState.HOOKED and hooked_fish != null:
		speed *= reel_move_scale
	return speed


func _apply_stroke_surge(desired: Vector2) -> Vector2:
	# Dua tendangan bergantian per siklus; rata-rata tetap = speed.
	var power := 0.5 - 0.5 * cos(2.0 * stroke_phase)
	var effort_gate := 0.35 + 0.65 * clampf(_effort_smooth, 0.0, 1.0)
	var factor := 1.0 + stroke_surge * (2.0 * power - 1.0) * effort_gate
	return desired * factor


func _update_stroke(delta: float, moving_now: bool, sprinting_now: bool) -> void:
	var effort_target := 0.0
	var rate_target := kick_rate_tread
	if stun_timer > 0.0:
		effort_target = 0.0
	elif moving_now:
		effort_target = 1.0 if sprinting_now else 0.55
		rate_target = kick_rate_sprint if sprinting_now else kick_rate_swim
	elif reeling and spear_state == SpearState.HOOKED:
		effort_target = 0.22

	var effort_response := effort_attack if effort_target > _effort_smooth else effort_release
	_effort_smooth = lerpf(
		_effort_smooth, effort_target, 1.0 - exp(-effort_response * delta)
	)
	_stroke_rate_smooth = lerpf(
		_stroke_rate_smooth, rate_target, 1.0 - exp(-stroke_rate_response * delta)
	)
	if stun_timer <= 0.0:
		stroke_phase = wrapf(
			stroke_phase + TAU * _stroke_rate_smooth * delta, 0.0, TAU
		)
	swim_effort = _effort_smooth
	stroke_rate = _stroke_rate_smooth


func _decay_feedback(delta: float) -> void:
	_recoil_smooth = lerpf(_recoil_smooth, 0.0, 1.0 - exp(-recoil_decay * delta))
	if _recoil_smooth < 0.001:
		_recoil_smooth = 0.0
	fire_recoil = clampf(_recoil_smooth, 0.0, 1.0)


## Torso ngejar arah renang; waktu idle condong 45 derajat dari garis bidik.
func _update_body_heading(delta: float, wish: Vector2) -> void:
	if stun_timer > 0.0:
		_body_angular_velocity *= exp(-stun_turn_damp * delta)
		turn_rate = _body_angular_velocity
		body_angle = wrapf(body_angle + _body_angular_velocity * delta, -PI, PI)
		return

	var target_angle := body_angle
	var wants_to_swim := wish.length() > 0.05
	if wants_to_swim:
		target_angle = wish.angle()
	else:
		target_angle = _aim_stance_angle()
	var error := wrapf(target_angle - body_angle, -PI, PI)
	var strength := body_turn_strength_fast if sprinting else body_turn_strength
	strength *= speed_scale()
	if not wants_to_swim:
		strength *= idle_turn_scale
	var torque := strength * error - body_turn_damping * _body_angular_velocity
	_body_angular_velocity = clampf(
		_body_angular_velocity + torque * delta, -max_turn_rate, max_turn_rate
	)
	body_angle = wrapf(body_angle + _body_angular_velocity * delta, -PI, PI)
	turn_rate = _body_angular_velocity


func _aim_stance_angle() -> float:
	var aim_angle := aim_direction().angle()
	var a := wrapf(aim_angle + idle_stance_offset, -PI, PI)
	var b := wrapf(aim_angle - idle_stance_offset, -PI, PI)
	var da := absf(wrapf(a - body_angle, -PI, PI))
	var db := absf(wrapf(b - body_angle, -PI, PI))
	if absf(da - db) <= 0.05:
		return a if sin(a) < sin(b) else b
	return a if da < db else b


## Upgrade sirip ikut nguatin steering, leg, dan arm target (speed modifier).
func speed_scale() -> float:
	var base := _base_sprint_speed if sprinting else _base_swim_speed
	var current := sprint_speed if sprinting else swim_speed
	return clampf(current / maxf(base, 0.001), 0.5, 3.0)


# --- Upgrade market boat ---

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
	oxygen_upgrades += 1
	oxygen = oxygen_max
	_oxygen_warn_stage = 0


func reset_oxygen() -> void:
	oxygen = oxygen_max
	_oxygen_depleted = false
	_oxygen_warn_stage = 0
	_refilling = false
	_breath_cooldown = 0.0
	_stroke_timer = 0.0
	_reel_click_timer = 0.0
	_heartbeat_timer = 0.0


# --- Tombak pake tali ---

func _gun_tip() -> Vector2:
	var aim := aim_direction()
	if gun != null:
		return gun.global_position + aim * 42.0
	return global_position + aim * 42.0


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

	# Ikan terus tarik tali selama lari; ikan berat lebih kuat.
	var pull: float = line_pull * float(hooked_fish.pull_multiplier)
	line_length = minf(max_line, line_length + pull * delta)

	# Pemain tarik balik tali pake reel.
	if reeling:
		line_length = maxf(min_line, line_length - reel_speed * delta)

	var to_fish: Vector2 = hooked_fish.global_position - anchor
	var dist: float = to_fish.length()

	# Panjang tali batas keras; ikan seng bisa lebih jauh.
	if dist > line_length and dist > 0.001:
		hooked_fish.global_position = anchor + to_fish.normalized() * line_length
		dist = line_length

	cable.update_rope(anchor, hooked_fish.global_position, line_length, delta)

	if dist <= catch_distance:
		_land_fish()


func _current_tether_tension() -> float:
	if spear_state != SpearState.HOOKED:
		return 0.0
	if hooked_fish == null or not is_instance_valid(hooked_fish):
		return 0.0
	var dist := _gun_tip().distance_to(hooked_fish.global_position)
	return clampf((dist / maxf(line_length, 1.0) - 0.72) / 0.28, 0.0, 1.0)


func _update_tether_readout(delta: float) -> void:
	var tension_target := 0.0
	tether_direction = Vector2.ZERO
	if spear_state == SpearState.HOOKED and hooked_fish != null and is_instance_valid(hooked_fish):
		var to_fish: Vector2 = hooked_fish.global_position - _gun_tip()
		if to_fish.length_squared() > 0.0001:
			tether_direction = to_fish.normalized()
		tension_target = 0.25 + _current_tether_tension() * 0.75
		if reeling:
			tension_target = maxf(tension_target, 0.88)
	_reel_tension_smooth = lerpf(
		_reel_tension_smooth, tension_target, 1.0 - exp(-8.0 * delta)
	)
	if _reel_tension_smooth < 0.001:
		_reel_tension_smooth = 0.0
	reel_tension = clampf(_reel_tension_smooth, 0.0, 1.0)


func _update_flying(delta: float) -> void:
	var anchor := _gun_tip()
	var from := _spear_pos
	var step := spear_speed * delta
	var remaining := spear_range - _spear_traveled
	if step > remaining:
		step = maxf(remaining, 0.0)
	var to := from + _spear_dir * step

	# Dinding fisik permukaan air nahan tombak, seng bisa ke langit.
	var wall_hit = _raycast_blocker(from, to)
	if wall_hit != null:
		_spear_pos = wall_hit
		_spear_traveled += from.distance_to(_spear_pos)
		_fly_target = _spear_pos
		spear_state = SpearState.RETURNING
		cable.update_rope(anchor, _spear_pos, maxf(anchor.distance_to(_spear_pos), 1.0), delta)
		_provoke_fish(_spear_pos, 320.0)
		return

	# Kait ikan pertama yang dilewati tombak frame ini.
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
	# Moncong di atas air seng bisa nembak.
	if origin.y < water_surface_y or (origin.y <= water_surface_y and aim.y <= 0.0):
		return
	_spear_pos = origin
	_spear_dir = aim
	_spear_traveled = 0.0
	_fly_target = origin
	spear_state = SpearState.FLYING
	cable.attach(origin, origin, 1.0)

	# Tendangan balik kecil: pemain/rig berasa nembak, arah bidik tetap.
	velocity -= aim * recoil_impulse
	_recoil_smooth = 1.0
	fire_recoil = 1.0

	Threat.pulse_threat(1.5)
	_scare_fish(origin, scare_radius)
	Sfx.play(&"spear_fire", randf_range(0.96, 1.04), -3.0)


func _hook_fish(fish: Node2D, anchor: Vector2) -> void:
	hooked_fish = fish
	hooked_fish.hook(self)
	line_length = clampf(anchor.distance_to(fish.global_position), min_line, max_line)
	cable.attach(anchor, fish.global_position, line_length)
	spear_state = SpearState.HOOKED
	Threat.pulse_threat(3.0 + float(fish.weight) * 0.5)
	Sfx.play_at(&"fish_hook", fish.global_position, randf_range(0.95, 1.06), -3.0)


## Tombak cuma kait yang dilewati; cek segmen biar ikan cepat seng lolos.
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


## Titik tombak kena dasar atau permukaan air, atau null kalau meleset.
func _raycast_blocker(from: Vector2, to: Vector2):
	var space := get_world_2d().direct_space_state
	var query := PhysicsRayQueryParameters2D.create(from, to)
	query.collision_mask = 3
	query.exclude = [get_rid()]
	var result := space.intersect_ray(query)
	if result.is_empty():
		return null
	return result.position


## Tembakan berisik; ikan dekat kabur dari gun.
func _scare_fish(origin: Vector2, radius: float) -> void:
	for node in get_tree().get_nodes_in_group("fish"):
		if node == null or not is_instance_valid(node):
			continue
		var fish := node as Node2D
		if fish == null:
			continue
		if fish.global_position.distance_to(origin) <= radius:
			fish.call("scare", origin, 1.5)


## Tembakan meleset bisa mancing ikan aggressive di sekitar situ.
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
	Sfx.play(&"fish_catch", randf_range(0.96, 1.06), -5.0)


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
	_breath_cooldown = maxf(0.0, _breath_cooldown - delta)
	if depth <= oxygen_refill_depth:
		if not _refilling and _breath_cooldown <= 0.0 and oxygen < oxygen_max - 1.0:
			Sfx.play(&"surface_breath", randf_range(0.97, 1.04), -9.0)
			_breath_cooldown = 1.5
		_refilling = true
		oxygen = minf(oxygen_max, oxygen + oxygen_refill_rate * delta)
		if oxygen >= oxygen_max * 0.5:
			_oxygen_warn_stage = 0
		return

	_refilling = false
	var drain: float = oxygen_drain_rate * oxygen_depth_multiplier()
	if sprinting:
		drain *= oxygen_sprint_drain
	oxygen = maxf(0.0, oxygen - drain * delta)
	var ratio := oxygen / maxf(oxygen_max, 1.0)
	if _oxygen_warn_stage == 0 and ratio <= 0.35:
		_oxygen_warn_stage = 1
		Sfx.play(&"oxygen_low", 0.96, -6.0)
	elif _oxygen_warn_stage == 1 and ratio <= 0.15:
		_oxygen_warn_stage = 2
		Sfx.play(&"oxygen_low", 1.05, -4.5)
	if oxygen <= 0.0:
		_oxygen_depleted = true
		oxygen_depleted.emit()


## Laju buangan udara karena makin dalam; upgrade tangki nahan sebagian.
func oxygen_depth_multiplier() -> float:
	var meters := maxf(0.0, depth - oxygen_refill_depth)
	var relief := clampf(
		float(oxygen_upgrades) * oxygen_depth_relief_per_upgrade,
		0.0,
		0.8
	)
	return 1.0 + meters * oxygen_depth_drain_per_m * (1.0 - relief)


func _update_swim_audio(delta: float) -> void:
	if not moving or stun_timer > 0.0:
		_stroke_timer = minf(_stroke_timer, 0.12)
		return
	_stroke_timer -= delta
	if _stroke_timer > 0.0:
		return
	# Makin dalam, kibasan air makin pelan dan sayup.
	var depth_quiet := clampf((depth - 8.0) / 82.0, 0.0, 1.0)
	var stroke_db := lerpf(-16.0, -21.0, depth_quiet)
	# Bunyi kayuhan ngikutin fase kaki: satu kibasan tiap setengah siklus.
	var beat := clampf(1.0 / maxf(stroke_rate * 2.0, 0.6), 0.25, 0.58)
	if sprinting:
		_stroke_timer = beat
		Sfx.play(&"swim_stroke", randf_range(0.98, 1.1), stroke_db + 4.5)
	else:
		_stroke_timer = beat
		Sfx.play(&"swim_stroke", randf_range(0.9, 1.04), stroke_db)


func _update_reel_audio(delta: float) -> void:
	var reeling_now := reeling and (spear_state == SpearState.HOOKED or spear_state == SpearState.RETURNING)
	if not reeling_now:
		_reel_click_timer = 0.0
		return
	_reel_click_timer -= delta
	if _reel_click_timer > 0.0:
		return
	var pitch := randf_range(0.94, 1.08)
	if spear_state == SpearState.HOOKED and hooked_fish != null:
		pitch *= 0.92
	Sfx.play(&"reel_click", pitch, -8.0)
	_reel_click_timer = clampf(20.0 / maxf(reel_speed, 60.0), 0.055, 0.10)


func _update_heartbeat(delta: float) -> void:
	if not GameClock.running:
		return
	var urgency := 0.0
	var oxygen_ratio := oxygen / maxf(oxygen_max, 1.0)
	if oxygen_ratio <= 0.25 and not _refilling:
		urgency = maxf(urgency, 0.55 + (0.25 - oxygen_ratio) * 1.8)
	if Threat.hunt_active:
		var close := 0.45
		var monster_node := get_tree().get_first_node_in_group("monster") as Node2D
		if monster_node != null and is_instance_valid(monster_node):
			close = clampf(1.0 - global_position.distance_to(monster_node.global_position) / 1300.0, 0.1, 1.0)
		urgency = maxf(urgency, 0.6 + close * 0.4)
	elif Threat.is_stalking():
		urgency = maxf(urgency, 0.28)
	if urgency <= 0.0:
		_heartbeat_timer = 0.0
		return
	_heartbeat_timer -= delta
	if _heartbeat_timer <= 0.0:
		Sfx.play(&"heartbeat", lerpf(1.0, 1.14, urgency), lerpf(-11.0, -3.0, urgency))
		_heartbeat_timer = lerpf(1.05, 0.52, urgency)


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
	var speed_norm := maxf(_base_sprint_speed, 1.0)
	var vx := clampf(velocity.x / speed_norm, -1.0, 1.0)
	var vy := clampf(velocity.y / speed_norm, -1.0, 1.0)
	var look := Vector2(vx * camera_look_ahead_x, vy * camera_look_ahead_y)
	camera.position.x = lerpf(camera.position.x, look.x, 1.0 - exp(-3.2 * delta))
	var below_top := maxf(0.0, global_position.y - world_bounds.position.y)
	var near_surface := 1.0 - clampf(below_top / maxf(camera_lookup_distance, 0.001), 0.0, 1.0)
	var base_y := lerpf(camera_offset_y, camera_lookup_offset_y, smoothstep(0.0, 1.0, near_surface))
	camera.position.y = lerpf(camera.position.y, base_y + look.y, 1.0 - exp(-2.6 * delta))

	var zoom_target := camera_zoom_sprint if sprinting else _base_camera_zoom
	var zoom := lerpf(camera.zoom.x, zoom_target, 1.0 - exp(-camera_zoom_response * delta))
	camera.zoom = Vector2(zoom, zoom)


func _anchor_flashlight_beam() -> void:
	# Offset PointLight2D di tengah; taruh ujung terang di moncong gun.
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
			# Kerucut sempit di lensa lalu melebar ke ujung.
			var half_width := lerpf(flashlight_cone_near, flashlight_cone_far, nx)
			var lateral := clampf(absf(ny) / maxf(half_width, 0.001), 0.0, 1.0)
			# Beam bulat lembut: terang di tengah, nol di pinggir.
			var cone := 1.0 - lateral
			var angular := lerpf(flashlight_edge_strength, flashlight_center_strength, smoothstep(0.0, 0.7, cone)) * cone
			# Senter makin redup makin jauh.
			var dist_fade := pow(1.0 - nx, flashlight_falloff)
			var alpha := clampf(angular * dist_fade, 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, alpha))
	return ImageTexture.create_from_image(img)
