extends Node2D
## Rig cutout Raka gaya Barotrauma: torso ditarik ke arah renang, tiap sendi
## ngejar target sudut pake spring-damper, kaki flutter-kick bergantian, kepala
## ngikutin kursor, dua tangan tetap megang spear gun.

const BODY_SCALE := 0.08
const HAND_ANCHOR_FRAC := 0.86

const TORSO_TEX := preload("res://assets/player/processed/torso.png")
const PELVIS_TEX := preload("res://assets/player/processed/pelvis.png")
const HEAD_TEX := preload("res://assets/player/processed/head.png")
const LEG_UPPER_1_TEX := preload("res://assets/player/processed/leg_upper_1.png")
const LEG_LOWER_1_TEX := preload("res://assets/player/processed/leg_lower_1.png")
const LEG_UPPER_2_TEX := preload("res://assets/player/processed/leg_upper_2.png")
const LEG_LOWER_2_TEX := preload("res://assets/player/processed/leg_lower_2.png")
const ARM_UPPER_1_TEX := preload("res://assets/player/processed/arm_upper_1.png")
const ARM_UPPER_2_TEX := preload("res://assets/player/processed/arm_upper_2.png")
const ARM_LOWER_1_TEX := preload("res://assets/player/processed/arm_lower_1.png")
const ARM_LOWER_2_TEX := preload("res://assets/player/processed/arm_lower_2.png")

## Titik pegang pelatuk dan penopang laras di koordinat lokal SpearGun.
const GRIP_POINT := Vector2(10.5, 0.0)
const SUPPORT_POINT := Vector2(30.0, -4.5)

## Anatomi rig di koordinat lokal Visual saat badan lurus ke kanan.
const TORSO_POS := Vector2(-12.0, -9.0)
const WAIST_PIVOT := Vector2(-29.0, -9.0)
const PELVIS_POS := Vector2(-34.0, -9.0)
const BACK_HIP := Vector2(-38.5, -12.5)
const FRONT_HIP := Vector2(-37.5, -5.5)
const SUPPORT_SHOULDER := Vector2(-5.0, -6.0)
const GRIP_SHOULDER := Vector2(-3.0, -7.0)
const NECK_PIVOT := Vector2(3.5, -11.0)
const HEAD_OFFSET := Vector2(3.0, -1.5)

## Timing & ukuran target renang dari Barotrauma (cycle per detik, offset kaki).
const KICK_RATE_FAST := 1.85
const KICK_RATE_SLOW := 1.17
const KICK_RATE_TREAD := 0.47
const KICK_SIZE_SLOW := 0.374 / 0.89
const KICK_SIZE_FAST := 1.724 / 0.89
const KICK_SIZE_TREAD := (0.374 / 0.89) * 0.30
const LEG_REACH := 0.965
const HIP_EXTENSION := -PI * 12.0 / 180.0
const HIP_FLEXION := PI * 45.0 / 180.0
const KNEE_MIN_FLEX := PI * 5.0 / 180.0
const KNEE_MAX_FLEX := PI * 145.0 / 180.0
const LEG_STIFFNESS := 520.0
const LEG_DAMPING := 26.0

## Pegas torso, pinggang, dan kepala (nilai gaya Barotrauma yang diskalakan).
const WAIST_STIFFNESS := 180.0
const WAIST_DAMPING := 14.0
const WAIST_MAX_BEND := PI * 25.0 / 180.0
const HEAD_STIFFNESS := 230.0
const HEAD_DAMPING := 24.0
const HEAD_LIMIT := PI * 75.0 / 180.0
const FLIP_DEADZONE := 0.12

var _gun: Node2D = null
var _parent: Node = null
var _flip_sign := 1.0
var _leg_cycle := PI * 0.5
var _pelvis_angle := 0.0
var _pelvis_angular_velocity := 0.0
var _waist_bend := 0.0
var _head_angle := 0.0
var _head_angular_velocity := 0.0
var _legs: Array[Dictionary] = []
var _support_arm: Dictionary = {}
var _grip_arm: Dictionary = {}
var _pelvis_sprite: Sprite2D = null
var _head_sprite: Sprite2D = null


func _ready() -> void:
	_parent = get_parent()
	_gun = get_node_or_null("../SpearGun")
	# Jalan setelah SpearGun biar rotasi gun frame ini udah final.
	process_priority = 1
	_build_rig()
	_pelvis_angle = _torso_angle()


func _process(delta: float) -> void:
	delta = minf(delta, 0.033)
	var torso_angle := _torso_angle()
	_apply_root(torso_angle)
	_update_waist(delta, torso_angle)
	_update_legs(delta)
	_pose_legs()
	_update_head(delta, torso_angle)
	_pose_arms(torso_angle)


func _torso_angle() -> float:
	if _parent != null:
		var angle: Variant = _parent.get("body_angle")
		if angle != null:
			return float(angle)
	if _gun != null:
		return _gun.rotation
	return 0.0


func _apply_root(torso_angle: float) -> void:
	rotation = torso_angle
	# Dead zone deket vertikal biar flip kiri/kanan nggak kedip-kedip.
	var c := cos(torso_angle)
	if c > FLIP_DEADZONE:
		_flip_sign = 1.0
	elif c < -FLIP_DEADZONE:
		_flip_sign = -1.0
	scale = Vector2(1.0, _flip_sign)


func _build_rig() -> void:
	# Tangan penopang laras digambar paling belakang.
	_support_arm = _make_arm(ARM_UPPER_1_TEX, ARM_LOWER_1_TEX)

	var back_leg := _make_leg(LEG_UPPER_1_TEX, LEG_LOWER_1_TEX, BACK_HIP, 1.0)
	_pelvis_sprite = _add_sprite(PELVIS_TEX)
	_pelvis_sprite.position = PELVIS_POS
	_pelvis_sprite.rotation = PI * 0.5
	var front_leg := _make_leg(LEG_UPPER_2_TEX, LEG_LOWER_2_TEX, FRONT_HIP, -1.0)

	var torso := _add_sprite(TORSO_TEX)
	torso.position = TORSO_POS
	torso.rotation = PI * 0.5

	_head_sprite = _add_sprite(HEAD_TEX)
	_head_sprite.position = NECK_PIVOT + HEAD_OFFSET

	# Tangan pelatuk digambar paling depan.
	_grip_arm = _make_arm(ARM_UPPER_2_TEX, ARM_LOWER_2_TEX)

	_legs.append(back_leg)
	_legs.append(front_leg)


func _add_sprite(tex: Texture2D) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = tex
	sprite.scale = Vector2(BODY_SCALE, BODY_SCALE)
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(sprite)
	return sprite


func _make_arm(upper_tex: Texture2D, lower_tex: Texture2D) -> Dictionary:
	var upper := _add_sprite(upper_tex)
	var lower := _add_sprite(lower_tex)
	lower.z_index = 2
	var horizontal := upper_tex == ARM_UPPER_2_TEX
	var upper_len := upper_tex.get_width() if horizontal else upper_tex.get_height()
	return {
		"upper": upper,
		"lower": lower,
		"horizontal": horizontal,
		"upper_len": upper_len * BODY_SCALE,
		"lower_len": lower_tex.get_height() * BODY_SCALE,
		"elbow_sign": 1.0,
	}


func _make_leg(
	upper_tex: Texture2D,
	lower_tex: Texture2D,
	hip: Vector2,
	side_sign: float
) -> Dictionary:
	var upper := _add_sprite(upper_tex)
	var lower := _add_sprite(lower_tex)
	return {
		"upper": upper,
		"lower": lower,
		"hip": hip,
		"sign": side_sign,
		"upper_len": upper_tex.get_height() * BODY_SCALE,
		"lower_len": lower_tex.get_height() * BODY_SCALE,
		"dev": 0.0,
		"dev_vel": 0.0,
		"knee": PI * 30.0 / 180.0,
		"knee_vel": 0.0,
	}


func _update_waist(delta: float, torso_angle: float) -> void:
	var err := wrapf(torso_angle - _pelvis_angle, -PI, PI)
	var torque := WAIST_STIFFNESS * err - WAIST_DAMPING * _pelvis_angular_velocity
	_pelvis_angular_velocity = clampf(_pelvis_angular_velocity + torque * delta, -16.0, 16.0)
	_pelvis_angle = wrapf(_pelvis_angle + _pelvis_angular_velocity * delta, -PI, PI)
	var raw_bend := wrapf(_pelvis_angle - torso_angle, -PI, PI)
	var clamped := clampf(raw_bend, -WAIST_MAX_BEND, WAIST_MAX_BEND)
	if raw_bend != clamped:
		_pelvis_angle = wrapf(torso_angle + clamped, -PI, PI)
		_pelvis_angular_velocity = 0.0
	# Rotasi anak kebalik waktu root di-flip vertical.
	_waist_bend = clamped * _flip_sign


func _update_legs(delta: float) -> void:
	var is_sprinting := false
	var is_moving := false
	var speed_mult := 1.0
	if _parent != null:
		is_sprinting = bool(_parent.get("sprinting"))
		is_moving = bool(_parent.get("moving"))
		if _parent.has_method("speed_scale"):
			speed_mult = maxf(float(_parent.call("speed_scale")), 0.5)

	var rate := KICK_RATE_TREAD
	var size := KICK_SIZE_TREAD
	if is_sprinting:
		rate = KICK_RATE_FAST
		size = KICK_SIZE_FAST
	elif is_moving:
		rate = KICK_RATE_SLOW
		size = KICK_SIZE_SLOW
	_leg_cycle = wrapf(_leg_cycle + TAU * rate * delta, 0.0, TAU)
	var strength := LEG_STIFFNESS * speed_mult

	for leg in _legs:
		var l1 := float(leg["upper_len"])
		var l2 := float(leg["lower_len"])
		var leg_len := l1 + l2
		var reach := leg_len * LEG_REACH
		var lateral := sin(_leg_cycle) * float(leg["sign"]) * leg_len * size

		# Target titik kaki ala Barotrauma, lalu kunci sudut hip & knee.
		var target_dev := atan2(lateral, reach)
		var clamped_dev := clampf(target_dev, HIP_EXTENSION, HIP_FLEXION)
		var target_vec := Vector2(-reach, lateral)
		var dist := clampf(target_vec.length(), absf(l1 - l2) + 0.01, l1 + l2 - 0.01)
		var cos_interior := (l1 * l1 + l2 * l2 - dist * dist) / (2.0 * l1 * l2)
		var target_knee := clampf(
			PI - acos(clampf(cos_interior, -1.0, 1.0)),
			KNEE_MIN_FLEX,
			KNEE_MAX_FLEX
		)

		var dev := float(leg["dev"])
		var dev_vel := float(leg["dev_vel"])
		var knee := float(leg["knee"])
		var knee_vel := float(leg["knee_vel"])

		# Ragdoll torque control: sendi ngejar target, berhenti di joint limit.
		dev_vel += (strength * (clamped_dev - dev) - LEG_DAMPING * dev_vel) * delta
		dev += dev_vel * delta
		if dev < HIP_EXTENSION:
			dev = HIP_EXTENSION
			if dev_vel < 0.0:
				dev_vel = 0.0
		elif dev > HIP_FLEXION:
			dev = HIP_FLEXION
			if dev_vel > 0.0:
				dev_vel = 0.0

		knee_vel += (strength * (target_knee - knee) - LEG_DAMPING * knee_vel) * delta
		knee += knee_vel * delta
		if knee < KNEE_MIN_FLEX:
			knee = KNEE_MIN_FLEX
			if knee_vel < 0.0:
				knee_vel = 0.0
		elif knee > KNEE_MAX_FLEX:
			knee = KNEE_MAX_FLEX
			if knee_vel > 0.0:
				knee_vel = 0.0

		leg["dev"] = dev
		leg["dev_vel"] = dev_vel
		leg["knee"] = knee
		leg["knee_vel"] = knee_vel


func _pose_legs() -> void:
	var bend := _waist_bend
	_pelvis_sprite.position = WAIST_PIVOT + (PELVIS_POS - WAIST_PIVOT).rotated(bend)
	_pelvis_sprite.rotation = PI * 0.5 + bend
	for leg in _legs:
		var hip_base: Vector2 = leg["hip"]
		var hip := WAIST_PIVOT + (hip_base - WAIST_PIVOT).rotated(bend)
		var thigh_angle := PI - float(leg["dev"]) + bend
		var dir_upper := Vector2.from_angle(thigh_angle)
		var l1 := float(leg["upper_len"])
		var l2 := float(leg["lower_len"])
		var upper: Sprite2D = leg["upper"]
		var lower: Sprite2D = leg["lower"]
		upper.position = hip + dir_upper * l1 * 0.5
		upper.rotation = thigh_angle - PI * 0.5
		var knee_pos := hip + dir_upper * l1 * 0.95
		var shin_angle := thigh_angle + float(leg["knee"])
		var dir_lower := Vector2.from_angle(shin_angle)
		lower.position = knee_pos + dir_lower * l2 * 0.5
		lower.rotation = shin_angle - PI * 0.5


func _update_head(delta: float, torso_angle: float) -> void:
	var target := 0.0
	if _gun != null:
		var aim_player := _gun.transform.basis_xform(Vector2.RIGHT).normalized()
		var aim_local := _player_to_rig(aim_player * 100.0, torso_angle).normalized()
		target = clampf(aim_local.angle(), -HEAD_LIMIT, HEAD_LIMIT)
	_head_angular_velocity += (
		HEAD_STIFFNESS * (target - _head_angle) - HEAD_DAMPING * _head_angular_velocity
	) * delta
	_head_angle = clampf(_head_angle + _head_angular_velocity * delta, -HEAD_LIMIT, HEAD_LIMIT)
	if absf(_head_angle) >= HEAD_LIMIT and absf(_head_angle - target) > 0.001:
		_head_angular_velocity = 0.0
	_head_sprite.position = NECK_PIVOT + HEAD_OFFSET.rotated(_head_angle)
	_head_sprite.rotation = _head_angle


func _pose_arms(torso_angle: float) -> void:
	if _gun == null:
		return
	var gun_xf: Transform2D = _gun.transform
	var grip_player := gun_xf.basis_xform(GRIP_POINT) + gun_xf.origin
	var support_player := gun_xf.basis_xform(SUPPORT_POINT) + gun_xf.origin
	_pose_arm(_support_arm, SUPPORT_SHOULDER, _player_to_rig(support_player, torso_angle))
	_pose_arm(_grip_arm, GRIP_SHOULDER, _player_to_rig(grip_player, torso_angle))


func _pose_arm(arm: Dictionary, shoulder: Vector2, target: Vector2) -> void:
	var upper_len := float(arm["upper_len"])
	var lower_len := float(arm["lower_len"])
	var hand_len := lower_len * HAND_ANCHOR_FRAC
	var to_target := target - shoulder
	if to_target.length() > 8.0 and absf(to_target.normalized().x) > 0.05:
		arm["elbow_sign"] = 1.0 if to_target.x > 0.0 else -1.0
	var elbow := _two_bone_ik(
		shoulder, target, upper_len, hand_len, float(arm["elbow_sign"])
	)
	var upper_dir := (elbow - shoulder).normalized()
	var lower_dir := (target - elbow).normalized()
	var upper: Sprite2D = arm["upper"]
	var lower: Sprite2D = arm["lower"]
	if bool(arm["horizontal"]):
		upper.rotation = upper_dir.angle()
	else:
		upper.rotation = upper_dir.angle() - PI * 0.5
	upper.position = shoulder + upper_dir * upper_len * 0.5
	lower.rotation = lower_dir.angle() - PI * 0.5
	lower.position = elbow + lower_dir * lower_len * 0.5


func _player_to_rig(point: Vector2, torso_angle: float) -> Vector2:
	var rotated := point.rotated(-torso_angle)
	return Vector2(rotated.x, rotated.y * _flip_sign)


func _two_bone_ik(
	shoulder: Vector2,
	target: Vector2,
	l1: float,
	l2: float,
	bend_sign: float
) -> Vector2:
	var offset := target - shoulder
	var raw := offset.length()
	var dist := clampf(raw, absf(l1 - l2) + 0.01, l1 + l2 - 0.01)
	var dir := offset.normalized() if raw > 0.001 else Vector2.RIGHT
	var along := (l1 * l1 - l2 * l2 + dist * dist) / (2.0 * dist)
	var height := sqrt(maxf(0.0, l1 * l1 - along * along))
	var perp := Vector2(-dir.y, dir.x) * bend_sign
	return shoulder + dir * along + perp * height
