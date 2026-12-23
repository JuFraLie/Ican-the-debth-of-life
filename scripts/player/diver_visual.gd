extends Node2D
## Rig cutout Raka ala ragdoll Happy Wheels: 11 badan kaku + 10 sendi revolute
## ber-limit, disimulasikan oleh Ragdoll2D (meter, +y ke bawah). Otot PD ngejar
## pose renang, kaki flutter-kick, kepala ngikutin kursor, dan dua tangan
## di-pin ke grip & penopang spear gun biar gun selalu kelihatan dipegang.

const RagdollScript := preload("res://scripts/player/ragdoll_2d.gd")

const PX_PER_M := 80.0
const BODY_SCALE := 0.08
const FIXED_DT := 1.0 / 60.0
const MAX_SUBSTEPS := 4
const HAND_LOCAL_Y := 0.15

const GRIP_POINT := Vector2(10.5, 0.0)
const SUPPORT_POINT := Vector2(30.0, -4.5)

## Posisi chest/pelvis canonical (menghadap kanan) yang diputar mengikuti body_angle.
const REST_CHEST_PX := Vector2(-12.0, -9.0)
const REST_PELVIS_PX := Vector2(-36.8, -9.0)
const FLIP_DEADZONE := 0.12
const ARM_UPPER_LEN := 0.30
const ARM_HAND_LEN := 0.32

## Air: gravitasi netral, drag kental, pegas akar menjaga badan di sekitar Player.
const WATER_GRAVITY_SCALE := 0.12
const WATER_LINEAR_DAMP := 4.5
const WATER_ANGULAR_DAMP := 5.0
const CHEST_POS_KP := 180.0
const CHEST_POS_KD := 22.0
const PELVIS_POS_KP := 140.0
const PELVIS_POS_KD := 20.0
const ORIENT_KP := 240.0
const ORIENT_KD := 24.0
const WAIST_KP := 110.0
const WAIST_KD := 14.0
const NECK_KP := 120.0
const NECK_KD := 14.0
const ARM_KP := 280.0
const ARM_KD := 22.0
const LEG_KP := 120.0
const LEG_KD := 12.0
const MAX_JOINT_ACCEL := 280.0
const STUN_MUSCLE := 0.07
const STUN_BLEND := 10.0
const INERTIA_FORCE_SCALE := 0.25
const MAX_ACCEL := 30.0
const JOINT_MARGIN := 0.02

## Flutter-kick: hip/knee target dalam radian relatif terhadap pose lurus.
const KICK_RATE_FAST := 1.85
const KICK_RATE_SLOW := 1.17
const KICK_RATE_TREAD := 0.47
const KICK_HIP_BASE := -0.18
const KICK_HIP_AMP_SLOW := 0.34
const KICK_HIP_AMP_FAST := 0.60
const KICK_HIP_AMP_TREAD := 0.13
const KICK_KNEE_BASE := 0.18
const KICK_KNEE_AMP_SLOW := 0.55
const KICK_KNEE_AMP_FAST := 0.95
const KICK_KNEE_AMP_TREAD := 0.25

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

var _gun: Node2D = null
var _parent: Node = null
var _doll = null
var _ids: Dictionary = {}
var _parts: Array[Dictionary] = []
var _arm_overrides: Dictionary = {}
var _body_angle := 0.0
var _flip_sign := 1.0
var _flip_xf := Transform2D.IDENTITY
var _accum := 0.0
var _leg_cycle := PI * 0.5
var _muscle_scale := 1.0
var _prev_player_vel := Vector2.ZERO
var _has_prev_vel := false
var _filter_group := -1


func _ready() -> void:
	_parent = get_parent()
	_gun = get_node_or_null("../SpearGun")
	# Jalan setelah SpearGun biar rotasi gun frame ini udah final.
	process_priority = 1
	_filter_group = -1 - (abs(get_instance_id()) % 1000)
	_body_angle = _torso_angle()
	_apply_flip(_body_angle)
	_build_rig()
	_render_rig()


func _process(delta: float) -> void:
	delta = minf(delta, 0.033)
	_body_angle = _torso_angle()
	_apply_flip(_body_angle)
	_accum = minf(_accum + delta, FIXED_DT * MAX_SUBSTEPS)
	var stepped := 0
	while _accum + 0.000001 >= FIXED_DT and stepped < MAX_SUBSTEPS:
		_control_step(FIXED_DT)
		_doll.step(FIXED_DT)
		_accum -= FIXED_DT
		stepped += 1
	_render_rig()


func get_ragdoll():
	return _doll


func _torso_angle() -> float:
	if _parent != null:
		var angle: Variant = _parent.get("body_angle")
		if angle != null:
			return float(angle)
	if _gun != null:
		return _gun.rotation
	return 0.0


func _aim_angle() -> float:
	if _parent != null and _parent.has_method("aim_direction"):
		var dir: Variant = _parent.call("aim_direction")
		if dir is Vector2:
			return (dir as Vector2).angle()
	if _gun != null:
		return _gun.rotation
	return _body_angle


func _apply_flip(torso_angle: float) -> void:
	var c := cos(torso_angle)
	if c > FLIP_DEADZONE:
		_flip_sign = 1.0
	elif c < -FLIP_DEADZONE:
		_flip_sign = -1.0
	if _flip_sign < 0.0:
		# Cermin horizontal relatif arah badan, sama seperti root Visual lama.
		var rot := Transform2D(torso_angle, Vector2.ZERO)
		var rot_inv := Transform2D(-torso_angle, Vector2.ZERO)
		var refl := Transform2D(0.0, Vector2(1.0, -1.0), 0.0, Vector2.ZERO)
		_flip_xf = rot * refl * rot_inv
	else:
		_flip_xf = Transform2D.IDENTITY


func _build_rig() -> void:
	_doll = RagdollScript.new()
	var origin_base := REST_CHEST_PX - Vector2(0.0, 0.48 * PX_PER_M).rotated(PI * 0.5)
	var origin_px := origin_base.rotated(_body_angle)
	_ids = _doll.build_happy_wheels(
		origin_px / PX_PER_M, PI * 0.5 + _body_angle, _filter_group, 0.0
	)
	for body in _doll.bodies:
		body.gravity_scale = WATER_GRAVITY_SCALE
		body.linear_damp = WATER_LINEAR_DAMP
		body.angular_damp = WATER_ANGULAR_DAMP
	_pose_physics_arms()
	_build_sprites()


func _gun_targets_canon() -> Array[Vector2]:
	var grip_px := GRIP_POINT
	var support_px := SUPPORT_POINT
	if _gun != null:
		grip_px = _gun.transform * GRIP_POINT
		support_px = _gun.transform * SUPPORT_POINT
	var targets: Array[Vector2] = []
	targets.append(_flip_xf.basis_xform(support_px) / PX_PER_M)
	targets.append(_flip_xf.basis_xform(grip_px) / PX_PER_M)
	return targets


func _solve_arm_pose(
	side: int, target: Vector2, chest_angle: float, shift_hand: bool
) -> Dictionary:
	var shoulder_j := int(_ids["shoulder"][side])
	var elbow_j := int(_ids["elbow"][side])
	var upper_i := int(_ids["upper_arm"][side])
	var fore_i := int(_ids["forearm"][side])
	var shoulder_pivot: Vector2 = _doll.joint_world_anchor(shoulder_j)
	var arm := _arm_ik(shoulder_pivot, target, chest_angle, shoulder_j, elbow_j)
	var shoulder_rel := _clamp_joint_target(shoulder_j, arm.x)
	var elbow_rel := _clamp_joint_target(elbow_j, arm.y)
	var upper_angle := wrapf(chest_angle + shoulder_rel, -PI, PI)
	var shoulder_joint = _doll.joints[shoulder_j]
	var elbow_joint = _doll.joints[elbow_j]
	var upper_local: Vector2 = shoulder_joint.local_b
	var upper_pos: Vector2 = shoulder_pivot - upper_local.rotated(upper_angle)
	var elbow_local: Vector2 = elbow_joint.local_a
	var elbow_pivot: Vector2 = upper_pos + elbow_local.rotated(upper_angle)
	var fore_angle := wrapf(upper_angle + elbow_rel, -PI, PI)
	var fore_local: Vector2 = elbow_joint.local_b
	var fore_pos: Vector2 = elbow_pivot - fore_local.rotated(fore_angle)
	if shift_hand:
		var hand_point: Vector2 = fore_pos + Vector2(0.0, HAND_LOCAL_Y).rotated(fore_angle)
		fore_pos += target - hand_point
	return {
		"upper": upper_i,
		"upper_pos": upper_pos,
		"upper_angle": upper_angle,
		"fore": fore_i,
		"fore_pos": fore_pos,
		"fore_angle": fore_angle,
	}


func _pose_physics_arms() -> void:
	var targets := _gun_targets_canon()
	var chest = _doll.bodies[int(_ids["chest"])]
	for side in 2:
		var pose := _solve_arm_pose(side, targets[side], chest.angle, false)
		_set_physics_pose(int(pose["upper"]), pose["upper_pos"], pose["upper_angle"])
		_set_physics_pose(int(pose["fore"]), pose["fore_pos"], pose["fore_angle"])


func _set_physics_pose(body_index: int, pos: Vector2, angle: float) -> void:
	var body = _doll.bodies[body_index]
	body.pos = pos
	body.angle = angle
	body.prev_pos = pos
	body.prev_angle = angle
	body.vel = Vector2.ZERO
	body.ang_vel = 0.0


func _update_arm_overrides() -> void:
	_arm_overrides.clear()
	var targets := _gun_targets_canon()
	var chest = _doll.bodies[int(_ids["chest"])]
	for side in 2:
		var pose := _solve_arm_pose(side, targets[side], chest.angle, true)
		_arm_overrides[int(pose["upper"])] = {
			"pos": pose["upper_pos"],
			"angle": pose["upper_angle"],
		}
		_arm_overrides[int(pose["fore"])] = {
			"pos": pose["fore_pos"],
			"angle": pose["fore_angle"],
		}


func _clamp_joint_target(joint_index: int, target: float) -> float:
	var joint = _doll.joints[joint_index]
	if joint.limit_enabled:
		return clampf(target, joint.lower + JOINT_MARGIN, joint.upper - JOINT_MARGIN)
	return target


func _build_sprites() -> void:
	# Urutan z: far limbs (-1) < gun (1) < pelvis/chest/head (2) < near limbs (3).
	_add_part(int(_ids["upper_arm"][0]), ARM_UPPER_1_TEX, 0.0, -1)
	_add_part(int(_ids["forearm"][0]), ARM_LOWER_1_TEX, 0.0, -1)
	_add_part(int(_ids["thigh"][0]), LEG_UPPER_1_TEX, 0.0, -1)
	_add_part(int(_ids["shin"][0]), LEG_LOWER_1_TEX, 0.0, -1)
	_add_part(int(_ids["pelvis"]), PELVIS_TEX, 0.0, 2)
	_add_part(int(_ids["chest"]), TORSO_TEX, 0.0, 2)
	_add_part(int(_ids["head"]), HEAD_TEX, -PI * 0.5, 2)
	_add_part(int(_ids["thigh"][1]), LEG_UPPER_2_TEX, 0.0, 3)
	_add_part(int(_ids["shin"][1]), LEG_LOWER_2_TEX, 0.0, 3)
	_add_part(int(_ids["upper_arm"][1]), ARM_UPPER_2_TEX, PI * 0.5, 3)
	_add_part(int(_ids["forearm"][1]), ARM_LOWER_2_TEX, 0.0, 3)


func _add_part(body_index: int, tex: Texture2D, rot_offset: float, z: int) -> void:
	var sprite := Sprite2D.new()
	sprite.texture = tex
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	sprite.z_index = z
	add_child(sprite)
	_parts.append({
		"sprite": sprite,
		"body": body_index,
		"rot_offset": rot_offset,
	})


func _control_step(dt: float) -> void:
	var stun := 0.0
	var sprinting := false
	var moving := false
	var speed_mult := 1.0
	if _parent != null:
		var stun_val: Variant = _parent.get("stun_timer")
		if stun_val != null:
			stun = float(stun_val)
		sprinting = bool(_parent.get("sprinting"))
		moving = bool(_parent.get("moving"))
		if _parent.has_method("speed_scale"):
			speed_mult = maxf(float(_parent.call("speed_scale")), 0.5)

	var target_muscle := STUN_MUSCLE if stun > 0.0 else 1.0
	_muscle_scale = lerpf(_muscle_scale, target_muscle, 1.0 - exp(-STUN_BLEND * dt))

	# Gravitasi dunia lama dipetakan ke ruang canonical (kalau badan dicerminkan).
	_doll.gravity = _flip_xf.basis_xform(Vector2(0.0, 10.0))

	var targets := _gun_targets_canon()
	_update_kick_cycle(dt, sprinting, moving)
	_apply_inertia(dt)
	_apply_root_controls()
	_apply_muscles(targets, speed_mult)


func _update_kick_cycle(dt: float, sprinting: bool, moving: bool) -> void:
	var rate := KICK_RATE_TREAD
	if sprinting:
		rate = KICK_RATE_FAST
	elif moving:
		rate = KICK_RATE_SLOW
	_leg_cycle = wrapf(_leg_cycle + TAU * rate * dt, 0.0, TAU)


func _apply_inertia(dt: float) -> void:
	if _parent == null or dt <= 0.0:
		return
	var pvel: Variant = _parent.get("velocity")
	if pvel == null:
		return
	var pvel_m: Vector2 = (pvel as Vector2) / PX_PER_M
	if _has_prev_vel:
		var accel := (pvel_m - _prev_player_vel) / dt
		if accel.length() > MAX_ACCEL:
			accel = accel.normalized() * MAX_ACCEL
		var accel_canon: Vector2 = _flip_xf.basis_xform(accel)
		for i in _doll.bodies.size():
			var body = _doll.bodies[i]
			_doll.add_force(i, -accel_canon * body.mass * INERTIA_FORCE_SCALE)
	_prev_player_vel = pvel_m
	_has_prev_vel = true


func _apply_root_controls() -> void:
	var root_strength := maxf(_muscle_scale, 0.06)
	var chest_target: Vector2 = REST_CHEST_PX.rotated(_body_angle) / PX_PER_M
	var pelvis_target: Vector2 = REST_PELVIS_PX.rotated(_body_angle) / PX_PER_M
	var target_angle := wrapf(_body_angle + PI * 0.5, -PI, PI)
	var chest_i := int(_ids["chest"])
	var pelvis_i := int(_ids["pelvis"])
	_apply_root_spring(
		chest_i, chest_target, target_angle,
		CHEST_POS_KP, CHEST_POS_KD, ORIENT_KP, ORIENT_KD, root_strength
	)
	_apply_root_spring(
		pelvis_i, pelvis_target, target_angle,
		PELVIS_POS_KP, PELVIS_POS_KD, ORIENT_KP * 0.8, ORIENT_KD, root_strength
	)


func _apply_root_spring(
	body_index: int,
	target_pos: Vector2,
	target_angle: float,
	pos_kp: float,
	pos_kd: float,
	ang_kp: float,
	ang_kd: float,
	strength: float
) -> void:
	var body = _doll.bodies[body_index]
	var pos_err: Vector2 = target_pos - body.pos
	_doll.add_force(body_index, body.mass * (pos_kp * pos_err - pos_kd * body.vel) * strength)
	var ang_err: float = wrapf(target_angle - body.angle, -PI, PI)
	_doll.add_torque(
		body_index,
		body.inertia * (ang_kp * ang_err - ang_kd * body.ang_vel) * strength
	)


func _apply_muscles(targets: Array[Vector2], speed_mult: float) -> void:
	var muscle := _muscle_scale
	_muscle_joint(int(_ids["waist"]), 0.0, WAIST_KP, WAIST_KD, muscle)

	var aim_angle := _aim_angle()
	var neck_target := wrapf(aim_angle - _body_angle, -PI, PI)
	if _flip_sign < 0.0:
		neck_target = wrapf(_body_angle - aim_angle, -PI, PI)
	_muscle_joint(int(_ids["neck"]), neck_target, NECK_KP, NECK_KD, muscle)

	var chest = _doll.bodies[int(_ids["chest"])]
	for side in 2:
		var arm := _arm_ik(
			_doll.joint_world_anchor(int(_ids["shoulder"][side])),
			targets[side],
			chest.angle,
			int(_ids["shoulder"][side]),
			int(_ids["elbow"][side])
		)
		_muscle_joint(int(_ids["shoulder"][side]), arm.x, ARM_KP, ARM_KD, muscle)
		_muscle_joint(int(_ids["elbow"][side]), arm.y, ARM_KP, ARM_KD, muscle)

	var hip_amp := KICK_HIP_AMP_TREAD
	var knee_amp := KICK_KNEE_AMP_TREAD
	var hip_base := -0.06
	if _parent != null and bool(_parent.get("sprinting")):
		hip_amp = KICK_HIP_AMP_FAST
		knee_amp = KICK_KNEE_AMP_FAST
		hip_base = KICK_HIP_BASE
	elif _parent != null and bool(_parent.get("moving")):
		hip_amp = KICK_HIP_AMP_SLOW
		knee_amp = KICK_KNEE_AMP_SLOW
		hip_base = KICK_HIP_BASE
	var leg_strength := clampf(speed_mult, 0.6, 1.7) * muscle
	for side in 2:
		var phase := _leg_cycle + (PI if side == 0 else 0.0)
		var hip_target := hip_base + sin(phase) * hip_amp
		var knee_target := KICK_KNEE_BASE + (0.5 - 0.5 * cos(phase)) * knee_amp
		_muscle_joint(int(_ids["hip"][side]), hip_target, LEG_KP, LEG_KD, leg_strength)
		_muscle_joint(int(_ids["knee"][side]), knee_target, LEG_KP, LEG_KD, leg_strength)


func _muscle_joint(
	joint_index: int,
	target: float,
	kp: float,
	kd: float,
	strength: float
) -> void:
	if joint_index < 0 or joint_index >= _doll.joints.size():
		return
	var joint = _doll.joints[joint_index]
	if not joint.enabled or joint.b < 0:
		return
	var wanted := target
	if joint.limit_enabled:
		wanted = clampf(wanted, joint.lower + JOINT_MARGIN, joint.upper - JOINT_MARGIN)
	var a = _doll.bodies[joint.a]
	var b = _doll.bodies[joint.b]
	var rel: float = _doll.relative_angle(joint_index)
	var rel_vel: float = b.ang_vel - a.ang_vel
	var err := wrapf(wanted - rel, -PI, PI)
	var inv_i: float = a.inv_inertia + b.inv_inertia
	if inv_i <= 0.0:
		return
	var i_eff := 1.0 / inv_i
	var torque := strength * i_eff * (kp * err - kd * rel_vel)
	var max_torque := i_eff * MAX_JOINT_ACCEL
	_doll.add_torque(joint.a, -clampf(torque, -max_torque, max_torque))
	_doll.add_torque(joint.b, clampf(torque, -max_torque, max_torque))


func _arm_ik(
	shoulder: Vector2,
	target: Vector2,
	chest_angle: float,
	shoulder_j: int,
	elbow_j: int
) -> Vector2:
	var to_target := target - shoulder
	var raw_dist := to_target.length()
	var dir := to_target / raw_dist if raw_dist > 0.0001 else Vector2.RIGHT
	var min_reach := absf(ARM_UPPER_LEN - ARM_HAND_LEN) + 0.005
	var max_reach := ARM_UPPER_LEN + ARM_HAND_LEN - 0.005
	var dist := clampf(raw_dist, min_reach, max_reach)
	var cos_alpha := clampf(
		(ARM_UPPER_LEN * ARM_UPPER_LEN + dist * dist - ARM_HAND_LEN * ARM_HAND_LEN)
		/ (2.0 * ARM_UPPER_LEN * dist),
		-1.0,
		1.0
	)
	var alpha := acos(cos_alpha)
	var belly := Vector2(-sin(_body_angle), cos(_body_angle))
	var clamped_target := shoulder + dir * dist
	var best_shoulder := 0.0
	var best_elbow := 0.0
	var best_violation := INF
	var best_align := -INF
	for side_sign in [-1.0, 1.0]:
		var upper_dir_angle: float = dir.angle() + alpha * float(side_sign)
		var elbow: Vector2 = shoulder + Vector2.from_angle(upper_dir_angle) * ARM_UPPER_LEN
		var upper_body_angle: float = upper_dir_angle - PI * 0.5
		var fore_body_angle: float = (clamped_target - elbow).angle() - PI * 0.5
		var shoulder_rel := wrapf(upper_body_angle - chest_angle, -PI, PI)
		var elbow_rel := wrapf(fore_body_angle - upper_body_angle, -PI, PI)
		var violation := (
			_joint_limit_violation(shoulder_j, shoulder_rel)
			+ _joint_limit_violation(elbow_j, elbow_rel)
		)
		var align := (elbow - shoulder).dot(belly)
		if violation < best_violation - 0.0001 or (
			absf(violation - best_violation) <= 0.0001 and align > best_align
		):
			best_violation = violation
			best_align = align
			best_shoulder = shoulder_rel
			best_elbow = elbow_rel
	return Vector2(best_shoulder, best_elbow)


func _joint_limit_violation(joint_index: int, angle: float) -> float:
	var joint = _doll.joints[joint_index]
	if not joint.limit_enabled:
		return 0.0
	if angle < joint.lower:
		return joint.lower - angle
	if angle > joint.upper:
		return angle - joint.upper
	return 0.0


func _render_rig() -> void:
	if _doll == null:
		return
	_update_arm_overrides()
	for part in _parts:
		var body_index := int(part["body"])
		var body = _doll.bodies[body_index]
		var body_angle: float = body.angle
		var body_pos: Vector2 = body.pos
		if _arm_overrides.has(body_index):
			var override: Dictionary = _arm_overrides[body_index]
			body_angle = float(override["angle"])
			body_pos = override["pos"]
		var xf := Transform2D(
			body_angle + float(part["rot_offset"]),
			body_pos * PX_PER_M
		)
		xf.x *= BODY_SCALE
		xf.y *= BODY_SCALE
		var sprite: Sprite2D = part["sprite"]
		sprite.transform = _flip_xf * xf
