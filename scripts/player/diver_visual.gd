extends Node2D
## Rig cutout Raka: 11 badan / 10 sendi (Ragdoll2D) + kontrol renang lengkap.
##
## Fisika disimulasikan di frame lokal Player (x kanan, y bawah). Semua badan
## digerakkan oleh isyarat SwimController (arah, akselerasi, belok, fase kaki,
## usaha, recoil, ketegangan tali), lalu otot PD + IK mengikuti target pose:
## dada/panggul punya lean terpisah, kepala ngikutin bidik, kaki flutter-kick
## bergantian, dan kedua tangan selalu di-pin ke grip + penopang spear gun.
## Waktu badan menghadap kiri, sprite dicerminkan lewat _flip_xf dan target
## tangan fisik dibalik lewat transform yang sama, jadi pegangan tetap pas.

const RagdollScript := preload("res://scripts/player/ragdoll_2d.gd")

const PX_PER_M := 80.0
const BODY_SCALE := 0.08
const FIXED_DT := 1.0 / 60.0
const MAX_SUBSTEPS := 4
const HAND_LOCAL_Y := 0.15

const GRIP_POINT := Vector2(10.5, 0.0)
const SUPPORT_POINT := Vector2(30.0, -4.5)
const GUN_MID_POINT := Vector2(20.25, -2.25)

## Posisi chest/pelvis di frame badan (px, origin Player), sejajar sumbu renang.
const REST_CHEST_PX := Vector2(-12.0, 0.0)
const REST_PELVIS_PX := Vector2(-36.8, 0.0)
const BASE_TORSO_ANGLE := PI * 0.5
## Jarak titik tengah pegangan di depan sendi bahu (px, frame dada).
const HOLD_FORWARD_PX := 34.0
const FLIP_DEADZONE := 0.12
## Lompatan bidik lebih dari ini dalam satu langkah (flick mouse sangat cepat)
## bikin pose tangan di-snap ke IK baru, biar sendi nggak nyangkut di limit.
const AIM_SNAP_ANGLE := 0.85
const ARM_UPPER_LEN := 0.30
const ARM_HAND_LEN := 0.32
const LEG_UPPER_LEN := 0.40
const LEG_LOWER_LEN := 0.44
const LEG_TOTAL_LEN := LEG_UPPER_LEN + LEG_LOWER_LEN

## Air: gravitasi netral, drag kental, arus relatif gerak pemain, pegas akar.
const WATER_GRAVITY_SCALE := 0.055
const WATER_LINEAR_DAMP := 4.2
const WATER_ANGULAR_DAMP := 4.8
const FLOW_DRAG_CORE := 1.55
const FLOW_DRAG_LIMB := 2.15
const INERTIA_CORE := 0.24
const INERTIA_LIMB := 0.42
const MAX_ACCEL := 32.0
## Dorongan kecil tiap kayuhan: pelvis maju, betis tertinggal di air.
const KICK_SURGE_ACCEL := 1.35
const KICK_SURGE_SHIN_SCALE := 0.55
const RECOIL_BRACE_ACCEL := 4.6
const TETHER_BRACE_ACCEL := 1.8

const CHEST_POS_KP := 118.0
const CHEST_POS_KD := 17.0
const PELVIS_POS_KP := 64.0
const PELVIS_POS_KD := 11.0
const ORIENT_KP := 145.0
const ORIENT_KD := 18.0
const PELVIS_ORIENT_SCALE := 0.62
const WAIST_KP := 104.0
const WAIST_KD := 13.0
const NECK_KP := 62.0
const NECK_KD := 10.0
const ARM_KP := 132.0
const ARM_KD := 13.0
const LEG_KP := 98.0
const LEG_KD := 11.0
const MAX_JOINT_ACCEL := 190.0
const STUN_MUSCLE := 0.06
const STUN_BLEND := 9.0
const STUN_ROOT_FLOOR := 0.10
const JOINT_MARGIN := 0.02

## Pose atas/bawah badan ngikutin controller tanpa ngilangin lag pegas.
const LEAD_RESPONSE := 9.0
const PELVIS_LEAD_RESPONSE := 8.0
const SPRINT_BLEND_RESPONSE := 7.0
const EFFORT_VISUAL_RESPONSE := 10.0
const CHEST_LEAD_MIN := -0.16
const CHEST_LEAD_MAX := 0.22
const PELVIS_LEAD_LIMIT := 0.10
const TURN_LEAD_GAIN := 0.045
const AIM_LEAD_GAIN := 0.14
const ACCEL_LEAD_GAIN := 0.022
const BODY_CHEST_WAVE_M := 0.012
const BODY_PELVIS_WAVE_M := 0.018

## Flutter-kick: target titik kaki di frame lokal panggul.
## x = arah perut (turun saat badan lurus), y = ke belakang. Sudut sendi
## didapat dari IK 2 tulang supaya lutut menekuk alami saat fase angkat.
const KICK_SWAY_TREAD := 0.10
const KICK_SWAY_SLOW := 0.16
const KICK_SWAY_FAST := 0.22
const KICK_REACH_TREAD := 0.93
const KICK_REACH_SLOW := 0.942
const KICK_REACH_FAST := 0.932
const KICK_RETRACT_TREAD := 0.07
const KICK_RETRACT_SLOW := 0.05
const KICK_RETRACT_FAST := 0.095
const KICK_EXTEND_TREAD := 0.005
const KICK_EXTEND_SLOW := 0.012
const KICK_EXTEND_FAST := 0.02
const WAIST_WAVE_TREAD := 0.018
const WAIST_WAVE_SLOW := 0.035
const WAIST_WAVE_FAST := 0.055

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
var _grip_joints: Array[int] = []
var _parts: Array[Dictionary] = []
var _aim_targets: Array[Vector2] = []
## Titik tengah pegangan di frame dada (meter, local dada).
var _chest_mid_local := Vector2.ZERO
## Offset titik tangan fisik dari titik tengah gun (meter, global).
var _hold_offsets: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var _body_angle := 0.0
var _flip_sign := 1.0
var _arm_flip_sign := 1.0
var _hold_aim_angle := 0.0
var _flip_xf := Transform2D.IDENTITY
var _accum := 0.0
var _muscle_scale := 1.0
var _prev_player_vel_m := Vector2.ZERO
var _has_prev_vel := false
var _filter_group := -1

## Isyarat SwimController yang udah dihalusin buat rig.
var _stroke_phase := PI * 0.5
var _stroke_rate := 0.50
var _effort := 0.0
var _sprint_blend := 0.0
var _recoil := 0.0
var _tether := 0.0
var _tether_direction := Vector2.ZERO
var _turn_rate := 0.0
var _controller_accel_m := Vector2.ZERO
var _controller_speed_scale := 1.0
var _controller_sprinting := false
var _controller_moving := false
var _parent_velocity_m := Vector2.ZERO
var _ambient_time := 0.0
var _chest_lead := 0.0
var _pelvis_lead := 0.0


func _ready() -> void:
	_parent = get_parent()
	_gun = get_node_or_null("../SpearGun")
	# Jalan setelah SpearGun biar rotasi/roll gun frame ini udah final.
	process_priority = 1
	_filter_group = -1 - (abs(get_instance_id()) % 1000)
	_body_angle = _torso_angle()
	_apply_flip(_body_angle)
	_arm_flip_sign = _flip_sign
	_hold_aim_angle = _aim_angle()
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


## Jarak maksimum titik tangan fisik ke grip (px); harusnya selalu nol.
func get_hand_gap_px() -> float:
	if _doll == null or _grip_joints.size() < 2:
		return INF
	var worst := 0.0
	for side in 2:
		var fore = _doll.bodies[int(_ids["forearm"][side])]
		var hand: Vector2 = fore.pos + Vector2(0.0, HAND_LOCAL_Y).rotated(fore.angle)
		var target: Vector2 = _doll.joint_world_anchor(_grip_joints[side])
		worst = maxf(worst, hand.distance_to(target) * PX_PER_M)
	return worst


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


func _aim_vector() -> Vector2:
	if _parent != null and _parent.has_method("aim_direction"):
		var dir: Variant = _parent.call("aim_direction")
		if dir is Vector2:
			return dir as Vector2
	if _gun != null:
		return Vector2.from_angle(_gun.rotation)
	return Vector2.from_angle(_body_angle)


func _apply_flip(torso_angle: float) -> void:
	var c := cos(torso_angle)
	if c > FLIP_DEADZONE:
		_flip_sign = 1.0
	elif c < -FLIP_DEADZONE:
		_flip_sign = -1.0
	if _flip_sign < 0.0:
		# Cermin relatif arah badan, sama seperti root Visual lama.
		var rot := Transform2D(torso_angle, Vector2.ZERO)
		var rot_inv := Transform2D(-torso_angle, Vector2.ZERO)
		var refl := Transform2D(0.0, Vector2(1.0, -1.0), 0.0, Vector2.ZERO)
		_flip_xf = rot * refl * rot_inv
	else:
		_flip_xf = Transform2D.IDENTITY


func _build_rig() -> void:
	_doll = RagdollScript.new()
	var origin_base := REST_CHEST_PX - Vector2(0.0, 0.48 * PX_PER_M).rotated(BASE_TORSO_ANGLE)
	var origin_px := origin_base.rotated(_body_angle)
	_ids = _doll.build_happy_wheels(
		origin_px / PX_PER_M, BASE_TORSO_ANGLE + _body_angle, _filter_group, 0.0
	)
	for body in _doll.bodies:
		body.gravity_scale = WATER_GRAVITY_SCALE
		body.linear_damp = WATER_LINEAR_DAMP
		body.angular_damp = WATER_ANGULAR_DAMP
	# Jarak titik tengah gun nempel di dada: 34 px ke depan dari sendi bahu.
	var shoulder_anchor: Vector2 = _doll.joints[int(_ids["shoulder"][0])].local_a
	_chest_mid_local = shoulder_anchor + Vector2(0.0, -HOLD_FORWARD_PX / PX_PER_M)
	var targets := _update_gun_hold()
	_pose_physics_arms(targets)
	_add_grips(targets)
	_build_sprites()


## Titik tengah pegangan selalu 34 px di depan bahu searah dada. Posisi gun
## digeser supaya titik grip & penopang hasil transform gun (termasuk cermin
## saat menghadap kiri) jatuh pas di target tangan fisik. Offset tangan
## disimpan di frame dunia; sendi grip mengikat tangan ke titik tengah dada
## plus offset ini, jadi tangan ikut dada tanpa menahan gerakan badan.
func _update_gun_hold() -> Array[Vector2]:
	var chest = _doll.bodies[int(_ids["chest"])]
	var mid_phys_px: Vector2 = (
		chest.pos + _chest_mid_local.rotated(chest.angle)
	) * PX_PER_M
	var targets: Array[Vector2] = []
	targets.resize(2)
	if _gun != null:
		var mid_vis_px := _flip_xf.basis_xform(mid_phys_px)
		_gun.position = mid_vis_px - _gun.transform.basis_xform(GUN_MID_POINT)
		# Urutan tetap: side 0 (jauh) pegang penopang, side 1 (dekat) pegang grip.
		_hold_offsets[0] = (
			_flip_xf.basis_xform(_gun.transform.basis_xform(SUPPORT_POINT - GUN_MID_POINT))
			/ PX_PER_M
		)
		_hold_offsets[1] = (
			_flip_xf.basis_xform(_gun.transform.basis_xform(GRIP_POINT - GUN_MID_POINT))
			/ PX_PER_M
		)
		targets[0] = mid_phys_px / PX_PER_M + _hold_offsets[0]
		targets[1] = mid_phys_px / PX_PER_M + _hold_offsets[1]
	else:
		var aim := _aim_angle()
		var dir := Vector2.from_angle(aim)
		var side := Vector2(-dir.y, dir.x)
		var half_sep := side * (9.75 / PX_PER_M) - dir * (2.25 / PX_PER_M)
		_hold_offsets[0] = half_sep
		_hold_offsets[1] = -half_sep
		targets[0] = mid_phys_px / PX_PER_M + _hold_offsets[0]
		targets[1] = mid_phys_px / PX_PER_M + _hold_offsets[1]
	_aim_targets = targets
	return targets


func _solve_arm_pose(side: int, target: Vector2, chest_angle: float) -> Dictionary:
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
	return {
		"upper": upper_i,
		"upper_pos": upper_pos,
		"upper_angle": upper_angle,
		"fore": fore_i,
		"fore_pos": fore_pos,
		"fore_angle": fore_angle,
	}


func _pose_physics_arms(targets: Array[Vector2]) -> void:
	var chest = _doll.bodies[int(_ids["chest"])]
	for side in 2:
		var pose := _solve_arm_pose(side, targets[side], chest.angle)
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


func _add_grips(targets: Array[Vector2]) -> void:
	_grip_joints.clear()
	for side in 2:
		var fore_i := int(_ids["forearm"][side])
		_grip_joints.append(_doll.add_grip_local(
			fore_i, Vector2(0.0, HAND_LOCAL_Y), targets[side], 0.0
		))


func _update_grips(targets: Array[Vector2]) -> void:
	for side in 2:
		_doll.update_grip(_grip_joints[side], targets[side])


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
	_read_controller(dt)
	_ambient_time += dt

	# Fisika badan langsung di layar lokal Player: gravitasi selalu ke bawah.
	_doll.gravity = Vector2(0.0, 10.0)
	_update_pose_leads(dt)
	_apply_water_forces()
	_apply_kick_drive()
	_apply_root_controls()
	var targets := _update_gun_hold()
	# Waktu sprite dibalik (badan lewat vertikal) atau mouse nge-flick jauh dalam
	# satu langkah, pose tangan di-snap ke solusi IK baru biar sendi nggak
	# nyangkut di limit dan badan nggak ikut kesentak grip.
	var aim := _aim_angle()
	var aim_jump := absf(wrapf(aim - _hold_aim_angle, -PI, PI))
	if _flip_sign != _arm_flip_sign or aim_jump > AIM_SNAP_ANGLE:
		_pose_physics_arms(targets)
		_arm_flip_sign = _flip_sign
	_hold_aim_angle = aim
	_update_grips(targets)
	_apply_muscles(targets)


func _read_controller(dt: float) -> void:
	var stun := 0.0
	var effort_target := 0.0
	var recoil_target := 0.0
	var tether_target := 0.0
	var tether_dir := Vector2.ZERO
	var vel_px := Vector2.ZERO
	var have_accel := false
	_controller_sprinting = false
	_controller_moving = false
	_controller_speed_scale = 1.0
	_turn_rate = 0.0
	_controller_accel_m = Vector2.ZERO

	if _parent != null:
		var stun_value: Variant = _parent.get("stun_timer")
		if stun_value != null:
			stun = float(stun_value)
		var sprint_value: Variant = _parent.get("sprinting")
		if sprint_value != null:
			_controller_sprinting = bool(sprint_value)
		var moving_value: Variant = _parent.get("moving")
		if moving_value != null:
			_controller_moving = bool(moving_value)
		if _parent.has_method("speed_scale"):
			_controller_speed_scale = maxf(float(_parent.call("speed_scale")), 0.5)
		var vel_value: Variant = _parent.get("velocity")
		if vel_value is Vector2:
			vel_px = vel_value as Vector2
		var turn_value: Variant = _parent.get("turn_rate")
		if turn_value != null:
			_turn_rate = float(turn_value)
		var recoil_value: Variant = _parent.get("fire_recoil")
		if recoil_value != null:
			recoil_target = float(recoil_value)
		var tension_value: Variant = _parent.get("reel_tension")
		if tension_value != null:
			tether_target = float(tension_value)
		var tether_dir_value: Variant = _parent.get("tether_direction")
		if tether_dir_value is Vector2:
			tether_dir = tether_dir_value as Vector2
		var phase_value: Variant = _parent.get("stroke_phase")
		if phase_value != null:
			_stroke_phase = float(phase_value)
		var rate_value: Variant = _parent.get("stroke_rate")
		if rate_value != null:
			_stroke_rate = float(rate_value)
		var effort_value: Variant = _parent.get("swim_effort")
		if effort_value != null:
			effort_target = float(effort_value)
		else:
			effort_target = 1.0 if _controller_sprinting else (0.55 if _controller_moving else 0.0)
		var accel_value: Variant = _parent.get("acceleration")
		if accel_value is Vector2:
			_controller_accel_m = (accel_value as Vector2) / PX_PER_M
			have_accel = true

	if not _has_parent_phase():
		_stroke_phase = wrapf(_stroke_phase + TAU * _stroke_rate * dt, 0.0, TAU)

	_parent_velocity_m = vel_px / PX_PER_M
	if not have_accel:
		if _has_prev_vel and dt > 0.0:
			_controller_accel_m = (_parent_velocity_m - _prev_player_vel_m) / dt
		_prev_player_vel_m = _parent_velocity_m
		_has_prev_vel = true
	if _controller_accel_m.length() > MAX_ACCEL:
		_controller_accel_m = _controller_accel_m.normalized() * MAX_ACCEL

	if stun > 0.0:
		effort_target = 0.0
		_controller_sprinting = false
		_controller_moving = false

	var target_muscle := STUN_MUSCLE if stun > 0.0 else 1.0
	_muscle_scale = lerpf(
		_muscle_scale, target_muscle, 1.0 - exp(-STUN_BLEND * dt)
	)
	_effort = lerpf(
		_effort, clampf(effort_target, 0.0, 1.0), 1.0 - exp(-EFFORT_VISUAL_RESPONSE * dt)
	)
	var sprint_target := 1.0 if _controller_sprinting else 0.0
	_sprint_blend = lerpf(
		_sprint_blend, sprint_target, 1.0 - exp(-SPRINT_BLEND_RESPONSE * dt)
	)
	_recoil = clampf(recoil_target, 0.0, 1.0)
	_tether = clampf(tether_target, 0.0, 1.0)
	_tether_direction = _tether_direction.lerp(
		tether_dir, 1.0 - exp(-8.0 * dt)
	)
	if tether_dir == Vector2.ZERO and _tether_direction.length() < 0.01:
		_tether_direction = Vector2.ZERO
	elif _tether_direction.length_squared() > 0.0001:
		_tether_direction = _tether_direction.normalized()


func _has_parent_phase() -> bool:
	if _parent == null:
		return false
	return _parent.get("stroke_phase") != null


func _update_pose_leads(dt: float) -> void:
	var body_dir := Vector2.from_angle(_body_angle)
	var side := Vector2(-body_dir.y, body_dir.x)
	var aim_err := wrapf(_aim_angle() - _body_angle, -PI, PI)
	var aim_lead := clampf(sin(aim_err) * AIM_LEAD_GAIN, -0.14, 0.14)
	var turn_lead := clampf(_turn_rate * TURN_LEAD_GAIN, -0.15, 0.15)
	var lateral_accel := _controller_accel_m.dot(side)
	var accel_lead := clampf(lateral_accel * ACCEL_LEAD_GAIN, -0.10, 0.10)
	var chest_target := clampf(
		turn_lead + aim_lead + accel_lead, CHEST_LEAD_MIN, CHEST_LEAD_MAX
	)

	var drive := clampf(_effort, 0.0, 1.0)
	var wave_amp := lerpf(WAIST_WAVE_TREAD, WAIST_WAVE_SLOW, smoothstep(0.0, 0.55, drive))
	wave_amp = lerpf(wave_amp, WAIST_WAVE_FAST, _sprint_blend)
	var wave := sin(_stroke_phase * 2.0) * wave_amp * drive
	var pelvis_target := clampf(
		-turn_lead * 0.45 + wave, -PELVIS_LEAD_LIMIT, PELVIS_LEAD_LIMIT
	)
	_chest_lead = lerpf(
		_chest_lead, chest_target, 1.0 - exp(-LEAD_RESPONSE * dt)
	)
	_pelvis_lead = lerpf(
		_pelvis_lead, pelvis_target, 1.0 - exp(-PELVIS_LEAD_RESPONSE * dt)
	)


func _is_core_body(index: int) -> bool:
	return (
		index == int(_ids["chest"])
		or index == int(_ids["pelvis"])
		or index == int(_ids["head"])
	)


func _apply_water_forces() -> void:
	# Arus + inersia relatif gerak Player. Badan inti lebih berat/tenang,
	# lengan-betis lebih ketinggalan waktu mulai/berhenti/belok.
	for i in _doll.bodies.size():
		var body = _doll.bodies[i]
		var core := _is_core_body(i)
		var flow_k := FLOW_DRAG_CORE if core else FLOW_DRAG_LIMB
		var inertia_k := INERTIA_CORE if core else INERTIA_LIMB
		var flow_force: Vector2 = -_parent_velocity_m * flow_k * body.mass
		var inertia_force: Vector2 = -_controller_accel_m * inertia_k * body.mass
		_doll.add_force(i, flow_force + inertia_force)

	if _recoil > 0.001 or _tether > 0.001:
		var aim_dir := _aim_vector()
		var pull_dir := _tether_direction
		if pull_dir == Vector2.ZERO:
			pull_dir = aim_dir
		var brace := (
			pull_dir * (TETHER_BRACE_ACCEL * _tether)
			- aim_dir * (RECOIL_BRACE_ACCEL * _recoil)
		)
		var chest_i := int(_ids["chest"])
		var pelvis_i := int(_ids["pelvis"])
		_doll.add_force(chest_i, brace * _doll.bodies[chest_i].mass)
		_doll.add_force(pelvis_i, brace * _doll.bodies[pelvis_i].mass)


func _apply_kick_drive() -> void:
	if _effort <= 0.001 or _muscle_scale < 0.2:
		return
	var pulse := 0.5 - 0.5 * cos(2.0 * _stroke_phase)
	var drive := (
		_effort * _muscle_scale * (0.30 + 0.70 * pulse)
		* KICK_SURGE_ACCEL * (1.0 + 0.35 * _sprint_blend)
	)
	var forward := Vector2.from_angle(_body_angle)
	var pelvis_i := int(_ids["pelvis"])
	_doll.add_force(pelvis_i, forward * drive * _doll.bodies[pelvis_i].mass)
	for side in 2:
		var shin_i := int(_ids["shin"][side])
		_doll.add_force(
			shin_i, -forward * drive * KICK_SURGE_SHIN_SCALE * _doll.bodies[shin_i].mass
		)


func _apply_root_controls() -> void:
	var root_strength := maxf(_muscle_scale, STUN_ROOT_FLOOR)
	var body_dir := Vector2.from_angle(_body_angle)
	var side := Vector2(-body_dir.y, body_dir.x)
	var effort_gate := clampf(_effort, 0.0, 1.0) * _muscle_scale
	var wave := sin(_stroke_phase * 2.0)
	var idle_breath := sin(_ambient_time * 1.6) * 0.0008 * (1.0 - effort_gate)
	var chest_offset := (
		side * (BODY_CHEST_WAVE_M * wave * effort_gate + idle_breath)
	)
	var pelvis_offset := (
		side * (-BODY_PELVIS_WAVE_M * wave * effort_gate - idle_breath)
	)
	var chest_target: Vector2 = REST_CHEST_PX.rotated(_body_angle) / PX_PER_M + chest_offset
	var pelvis_target: Vector2 = REST_PELVIS_PX.rotated(_body_angle) / PX_PER_M + pelvis_offset
	var chest_angle := wrapf(
		_body_angle + BASE_TORSO_ANGLE + _chest_lead, -PI, PI
	)
	var pelvis_angle := wrapf(
		_body_angle + BASE_TORSO_ANGLE + _pelvis_lead, -PI, PI
	)
	var chest_i := int(_ids["chest"])
	var pelvis_i := int(_ids["pelvis"])
	_apply_root_spring(
		chest_i, chest_target, chest_angle,
		CHEST_POS_KP, CHEST_POS_KD, ORIENT_KP, ORIENT_KD, root_strength
	)
	_apply_root_spring(
		pelvis_i, pelvis_target, pelvis_angle,
		PELVIS_POS_KP, PELVIS_POS_KD,
		ORIENT_KP * PELVIS_ORIENT_SCALE, ORIENT_KD * PELVIS_ORIENT_SCALE,
		root_strength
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


func _apply_muscles(targets: Array[Vector2]) -> void:
	var muscle := _muscle_scale

	# Pinggang: dada memimpin belok/bidik, panggul ngikut dengan gelombang tendangan.
	var waist_target := clampf(_chest_lead - _pelvis_lead, -0.34, 0.34)
	_muscle_joint(int(_ids["waist"]), waist_target, WAIST_KP, WAIST_KD, muscle)

	# Leher: kepala jaga bidikan, dengan cermin waktu badan menghadap kiri.
	var chest = _doll.bodies[int(_ids["chest"])]
	var aim_angle := _aim_angle()
	var head_target_angle := aim_angle + BASE_TORSO_ANGLE
	if _flip_sign < 0.0:
		head_target_angle = 2.0 * _body_angle + BASE_TORSO_ANGLE - aim_angle
	var neck_target := wrapf(head_target_angle - chest.angle, -PI, PI)
	_muscle_joint(int(_ids["neck"]), neck_target, NECK_KP, NECK_KD, muscle)

	# Lengan: dua tangan di-pin ke gun; otot bahu/siku nahan recoil & tarikan tali.
	var arm_strength := muscle * (
		1.0 + 0.32 * _recoil + 0.16 * _tether + 0.08 * _sprint_blend
	)
	for side in 2:
		var shoulder_j := int(_ids["shoulder"][side])
		var elbow_j := int(_ids["elbow"][side])
		var arm := _arm_ik(
			_doll.joint_world_anchor(shoulder_j),
			targets[side],
			chest.angle,
			shoulder_j,
			elbow_j
		)
		_muscle_joint(shoulder_j, arm.x, ARM_KP, ARM_KD, arm_strength)
		_muscle_joint(elbow_j, arm.y, ARM_KP, ARM_KD, arm_strength)

	# Gaya kaki: lembut waktu ngambang, panjang waktu renang, dalam waktu sprint.
	var drive := clampf(_effort, 0.0, 1.0)
	var swim_blend := smoothstep(0.0, 0.55, drive)
	var sway_amp := lerpf(KICK_SWAY_TREAD, KICK_SWAY_SLOW, swim_blend)
	sway_amp = lerpf(sway_amp, KICK_SWAY_FAST, _sprint_blend)
	var reach_frac := lerpf(KICK_REACH_TREAD, KICK_REACH_SLOW, swim_blend)
	reach_frac = lerpf(reach_frac, KICK_REACH_FAST, _sprint_blend)
	var retract := lerpf(KICK_RETRACT_TREAD, KICK_RETRACT_SLOW, swim_blend)
	retract = lerpf(retract, KICK_RETRACT_FAST, _sprint_blend)
	var extend := lerpf(KICK_EXTEND_TREAD, KICK_EXTEND_SLOW, swim_blend)
	extend = lerpf(extend, KICK_EXTEND_FAST, _sprint_blend)

	var leg_strength := muscle * clampf(_controller_speed_scale, 0.6, 1.7)
	leg_strength *= 0.62 + 0.38 * maxf(drive, 0.25)
	leg_strength *= 1.0 + 0.20 * _sprint_blend + 0.10 * _tether
	for side in 2:
		var phase := _stroke_phase + (PI if side == 0 else 0.0)
		var swing := sin(phase)
		var power := maxf(swing, 0.0)
		var recovery := maxf(-swing, 0.0)
		var sway := swing * sway_amp
		var reach := LEG_TOTAL_LEN * (reach_frac + extend * power - retract * recovery)
		reach -= LEG_TOTAL_LEN * 0.018 * _tether * recovery
		var leg_angles := _leg_ik(Vector2(sway, reach))
		_muscle_joint(int(_ids["hip"][side]), leg_angles.x, LEG_KP, LEG_KD, leg_strength)
		_muscle_joint(int(_ids["knee"][side]), leg_angles.y, LEG_KP, LEG_KD, leg_strength)


func _leg_ik(target_local: Vector2) -> Vector2:
	# target_local: x = sisi perut (bawah saat lurus), y = ke belakang.
	var dist := clampf(
		target_local.length(),
		absf(LEG_UPPER_LEN - LEG_LOWER_LEN) + 0.005,
		LEG_UPPER_LEN + LEG_LOWER_LEN - 0.005
	)
	var dir := target_local.normalized() if target_local.length() > 0.0001 else Vector2(0.0, 1.0)
	var along := (
		LEG_UPPER_LEN * LEG_UPPER_LEN - LEG_LOWER_LEN * LEG_LOWER_LEN + dist * dist
	) / (2.0 * dist)
	var height := sqrt(maxf(0.0, LEG_UPPER_LEN * LEG_UPPER_LEN - along * along))
	var perp := Vector2(-dir.y, dir.x)
	# Lutut menekuk ke sisi perut (x positif) supaya sudut knee 0..140 derajat.
	var knee_local := dir * along - perp * height
	var foot_local := dir * dist
	var thigh_dir := knee_local.normalized()
	var shin_dir := (foot_local - knee_local).normalized()
	var hip_rel := atan2(-thigh_dir.x, thigh_dir.y)
	var shin_rel := atan2(-shin_dir.x, shin_dir.y)
	var knee_rel := wrapf(shin_rel - hip_rel, -PI, PI)
	return Vector2(hip_rel, knee_rel)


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
	var wanted := _clamp_joint_target(joint_index, target)
	var a = _doll.bodies[joint.a]
	var b = _doll.bodies[joint.b]
	var rel: float = _doll.relative_angle(joint_index)
	var rel_vel: float = b.ang_vel - a.ang_vel
	# Sendhi ber-limit nggak boleh muter lewat jalur luar limit; kalau error
	# di-wrap bisa dorongan otot malah nyangkut di batas sendi.
	var err := wanted - rel
	if not joint.limit_enabled:
		err = wrapf(err, -PI, PI)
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
	var belly := Vector2.from_angle(chest_angle)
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
	for part in _parts:
		var body_index := int(part["body"])
		var body = _doll.bodies[body_index]
		var local_xf := Transform2D(
			body.angle + float(part["rot_offset"]),
			body.pos * PX_PER_M
		)
		local_xf.x *= BODY_SCALE
		local_xf.y *= BODY_SCALE
		var sprite: Sprite2D = part["sprite"]
		sprite.transform = _flip_xf * local_xf
