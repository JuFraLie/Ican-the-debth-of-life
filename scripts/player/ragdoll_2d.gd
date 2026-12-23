extends RefCounted
class_name Ragdoll2D
## Ragdoll 2D ringan ala Happy Wheels/planck: badan kaku, sendi revolute dengan
## limit sudut, filter group biar part nggak tabrakan sendiri, dan joint bisa
## putus kalau reaction force lewat batas. Satuan meter, +y ke bawah.

const DENSITY := 100.0
const SOLVER_ITERS := 24
const GROUND_TOLERANCE := 0.0015


class Body:
	var name := ""
	var shape := 0 ## 0 = box, 1 = circle
	var half := Vector2.ZERO
	var radius := 0.0
	var pos := Vector2.ZERO
	var angle := 0.0
	var vel := Vector2.ZERO
	var ang_vel := 0.0
	var mass := 1.0
	var inv_mass := 1.0
	var inertia := 1.0
	var inv_inertia := 1.0
	var force := Vector2.ZERO
	var torque := 0.0
	var prev_pos := Vector2.ZERO
	var prev_angle := 0.0
	var gravity_scale := 1.0
	var linear_damp := 0.0
	var angular_damp := 0.0
	var filter_group := 0

	func point_vel(point: Vector2) -> Vector2:
		var r := point - pos
		return vel + Vector2(-ang_vel * r.y, ang_vel * r.x)

	func apply_impulse(impulse: Vector2, point: Vector2) -> void:
		var r := point - pos
		vel += impulse * inv_mass
		ang_vel += inv_inertia * (r.x * impulse.y - r.y * impulse.x)

	func apply_central_impulse(impulse: Vector2) -> void:
		vel += impulse * inv_mass

	func extent_down() -> float:
		if shape == 1:
			return pos.y + radius
		var bottom := pos.y
		for sx in [-1.0, 1.0]:
			for sy in [-1.0, 1.0]:
				var p := pos + Vector2(half.x * sx, half.y * sy).rotated(angle)
				bottom = maxf(bottom, p.y)
		return bottom

	func lowest_points() -> Array[Vector2]:
		if shape == 1:
			return [pos + Vector2(0.0, radius)]
		var points: Array[Vector2] = []
		for sx in [-1.0, 1.0]:
			for sy in [-1.0, 1.0]:
				var p := pos + Vector2(half.x * sx, half.y * sy).rotated(angle)
				if p.y >= pos.y:
					points.append(p)
		return points


class Joint:
	var a := 0
	var b := -1 ## -1 = grip ke titik dunia/kinematik (mis. gun)
	var local_a := Vector2.ZERO
	var local_b := Vector2.ZERO
	var ref_angle := 0.0
	var lower := -PI
	var upper := PI
	var limit_enabled := false
	var break_force := 0.0
	var enabled := true
	var kind := 0 ## 0 = revolute, 1 = grip
	var world_anchor := Vector2.ZERO
	var world_anchor_vel := Vector2.ZERO
	var step_impulse := Vector2.ZERO
	var limit_impulse := 0.0
	var limit_state := 0
	var reaction_force := 0.0


var bodies: Array[Body] = []
var joints: Array[Joint] = []
var gravity := Vector2(0.0, 10.0)
var ground_enabled := false
var ground_y := 3.0
var ground_friction := 0.6
var contacts: Array[Dictionary] = []
var _step_contacts: Array[Dictionary] = []


func clear() -> void:
	bodies.clear()
	joints.clear()
	contacts.clear()
	_step_contacts.clear()


func add_box(
	part_name: String,
	center: Vector2,
	half_size: Vector2,
	angle: float,
	density: float = DENSITY,
	filter_group: int = 0
) -> int:
	var body := Body.new()
	body.name = part_name
	body.shape = 0
	body.pos = center
	body.angle = angle
	body.half = half_size
	body.filter_group = filter_group
	var w := half_size.x * 2.0
	var h := half_size.y * 2.0
	body.mass = density * w * h
	body.inertia = body.mass * (w * w + h * h) / 12.0
	body.inv_mass = 1.0 / body.mass
	body.inv_inertia = 1.0 / body.inertia
	bodies.append(body)
	return bodies.size() - 1


func add_circle(
	part_name: String,
	center: Vector2,
	radius: float,
	angle: float = 0.0,
	density: float = DENSITY,
	filter_group: int = 0
) -> int:
	var body := Body.new()
	body.name = part_name
	body.shape = 1
	body.pos = center
	body.angle = angle
	body.radius = radius
	body.filter_group = filter_group
	body.mass = density * PI * radius * radius
	body.inertia = body.mass * radius * radius * 0.5
	body.inv_mass = 1.0 / body.mass
	body.inv_inertia = 1.0 / body.inertia
	bodies.append(body)
	return bodies.size() - 1


func add_revolute(
	body_a: int,
	body_b: int,
	world_anchor: Vector2,
	lower: float,
	upper: float,
	break_force: float = 0.0
) -> int:
	var joint := Joint.new()
	joint.a = body_a
	joint.b = body_b
	joint.kind = 0
	joint.lower = lower
	joint.upper = upper
	joint.limit_enabled = lower > -PI + 0.0001 or upper < PI - 0.0001
	joint.break_force = break_force
	var a := bodies[body_a]
	var b := bodies[body_b]
	joint.local_a = (world_anchor - a.pos).rotated(-a.angle)
	joint.local_b = (world_anchor - b.pos).rotated(-b.angle)
	joint.ref_angle = wrapf(b.angle - a.angle, -PI, PI)
	joints.append(joint)
	return joints.size() - 1


func add_grip(
	body_a: int,
	world_anchor: Vector2,
	break_force: float = 0.0,
	anchor_vel: Vector2 = Vector2.ZERO
) -> int:
	var joint := Joint.new()
	joint.a = body_a
	joint.b = -1
	joint.kind = 1
	joint.break_force = break_force
	var a := bodies[body_a]
	joint.local_a = (world_anchor - a.pos).rotated(-a.angle)
	joint.world_anchor = world_anchor
	joint.world_anchor_vel = anchor_vel
	joints.append(joint)
	return joints.size() - 1


## Grip ke titik lokal tertentu di badan (mis. titik tangan di lengan bawah).
func add_grip_local(
	body_a: int,
	local_anchor: Vector2,
	world_anchor: Vector2,
	break_force: float = 0.0,
	anchor_vel: Vector2 = Vector2.ZERO
) -> int:
	var joint_index := add_grip(body_a, world_anchor, break_force, anchor_vel)
	joints[joint_index].local_a = local_anchor
	return joint_index


func update_grip(joint_index: int, world_anchor: Vector2, anchor_vel: Vector2 = Vector2.ZERO) -> void:
	if joint_index < 0 or joint_index >= joints.size():
		return
	var joint := joints[joint_index]
	joint.world_anchor = world_anchor
	joint.world_anchor_vel = anchor_vel


func body_anchor_world(joint_index: int, use_b: bool) -> Vector2:
	var joint := joints[joint_index]
	var body := bodies[joint.b if use_b else joint.a]
	var local := joint.local_b if use_b else joint.local_a
	return body.pos + local.rotated(body.angle)


func joint_world_anchor(joint_index: int) -> Vector2:
	var joint := joints[joint_index]
	if joint.b < 0:
		return joint.world_anchor
	return body_anchor_world(joint_index, false)


func relative_angle(joint_index: int) -> float:
	var joint := joints[joint_index]
	if joint.b < 0:
		return 0.0
	return wrapf(
		bodies[joint.b].angle - bodies[joint.a].angle - joint.ref_angle,
		-PI,
		PI
	)


func clear_forces() -> void:
	for body in bodies:
		body.force = Vector2.ZERO
		body.torque = 0.0


func add_force(body_index: int, force: Vector2) -> void:
	bodies[body_index].force += force


func add_torque(body_index: int, torque: float) -> void:
	bodies[body_index].torque += torque


func add_force_at(body_index: int, force: Vector2, world_point: Vector2) -> void:
	var body := bodies[body_index]
	body.force += force
	var r := world_point - body.pos
	body.torque += r.x * force.y - r.y * force.x


func step(dt: float) -> void:
	if dt <= 0.0:
		return
	for joint in joints:
		joint.step_impulse = Vector2.ZERO
		joint.reaction_force = 0.0
	for body in bodies:
		if body.gravity_scale != 0.0:
			body.force += gravity * body.mass * body.gravity_scale
		body.vel += body.force * body.inv_mass * dt
		body.ang_vel += body.torque * body.inv_inertia * dt
		if body.linear_damp > 0.0:
			body.vel *= 1.0 / (1.0 + body.linear_damp * dt)
		if body.angular_damp > 0.0:
			body.ang_vel *= 1.0 / (1.0 + body.angular_damp * dt)
		body.force = Vector2.ZERO
		body.torque = 0.0
		body.prev_pos = body.pos
		body.prev_angle = body.angle
		body.pos += body.vel * dt
		body.angle += body.ang_vel * dt
	for _i in SOLVER_ITERS:
		for joint in joints:
			_solve_joint_position(joint)
		if ground_enabled:
			_solve_ground_position_iter()
	for _i in 6:
		for joint in joints:
			_enforce_joint_limit(joint)
	for body in bodies:
		body.vel = (body.pos - body.prev_pos) / dt
		body.ang_vel = wrapf(body.angle - body.prev_angle, -PI, PI) / dt
		body.angle = wrapf(body.angle, -PI, PI)
	if ground_enabled:
		_apply_ground_velocity_response(dt)
	_break_joints(dt)


func _solve_joint_position(joint: Joint) -> void:
	if not joint.enabled:
		return
	var a := bodies[joint.a]
	if joint.kind == 1:
		var pa := a.pos + joint.local_a.rotated(a.angle)
		var ra := pa - a.pos
		var c := joint.world_anchor - pa
		if c.length_squared() <= 1e-12:
			return
		var k11 := a.inv_mass + a.inv_inertia * ra.y * ra.y
		var k12 := -a.inv_inertia * ra.x * ra.y
		var k22 := a.inv_mass + a.inv_inertia * ra.x * ra.x
		var impulse := _solve_2x2(k11, k12, k22, c)
		joint.step_impulse += impulse
		a.pos += impulse * a.inv_mass
		a.angle += a.inv_inertia * (ra.x * impulse.y - ra.y * impulse.x)
		return
	var b := bodies[joint.b]
	var pa := a.pos + joint.local_a.rotated(a.angle)
	var pb := b.pos + joint.local_b.rotated(b.angle)
	var c := pb - pa
	if c.length_squared() > 1e-12:
		var ra := pa - a.pos
		var rb := pb - b.pos
		var k11 := (
			a.inv_mass + b.inv_mass
			+ a.inv_inertia * ra.y * ra.y + b.inv_inertia * rb.y * rb.y
		)
		var k12 := -(a.inv_inertia * ra.x * ra.y + b.inv_inertia * rb.x * rb.y)
		var k22 := (
			a.inv_mass + b.inv_mass
			+ a.inv_inertia * ra.x * ra.x + b.inv_inertia * rb.x * rb.x
		)
		var impulse := _solve_2x2(k11, k12, k22, -c)
		joint.step_impulse += impulse
		a.pos -= impulse * a.inv_mass
		a.angle -= a.inv_inertia * (ra.x * impulse.y - ra.y * impulse.x)
		b.pos += impulse * b.inv_mass
		b.angle += b.inv_inertia * (rb.x * impulse.y - rb.y * impulse.x)
	if joint.limit_enabled:
		var angle := wrapf(b.angle - a.angle - joint.ref_angle, -PI, PI)
		var inv_i := a.inv_inertia + b.inv_inertia
		if inv_i <= 0.0:
			return
		if angle < joint.lower:
			var corr := (joint.lower - angle) * 0.8
			a.angle -= corr * a.inv_inertia / inv_i
			b.angle += corr * b.inv_inertia / inv_i
		elif angle > joint.upper:
			var corr := (joint.upper - angle) * 0.8
			a.angle -= corr * a.inv_inertia / inv_i
			b.angle += corr * b.inv_inertia / inv_i


func _enforce_joint_limit(joint: Joint) -> void:
	if not joint.enabled or not joint.limit_enabled or joint.b < 0:
		return
	var a := bodies[joint.a]
	var b := bodies[joint.b]
	var angle := wrapf(b.angle - a.angle - joint.ref_angle, -PI, PI)
	var inv_i := a.inv_inertia + b.inv_inertia
	if inv_i <= 0.0:
		return
	if angle < joint.lower:
		var corr := joint.lower - angle
		a.angle -= corr * a.inv_inertia / inv_i
		b.angle += corr * b.inv_inertia / inv_i
	elif angle > joint.upper:
		var corr := joint.upper - angle
		a.angle -= corr * a.inv_inertia / inv_i
		b.angle += corr * b.inv_inertia / inv_i


func _solve_ground_position_iter() -> void:
	var normal := Vector2(0.0, -1.0)
	for body in bodies:
		if body.shape == 1:
			var p := body.pos + Vector2(0.0, body.radius)
			if p.y > ground_y:
				_apply_ground_position(body, p, normal)
		else:
			for sx in [-1.0, 1.0]:
				for sy in [-1.0, 1.0]:
					var p := body.pos + Vector2(body.half.x * sx, body.half.y * sy).rotated(body.angle)
					if p.y > ground_y:
						_apply_ground_position(body, p, normal)


func _apply_ground_position(body: Body, contact_point: Vector2, normal: Vector2) -> void:
	var r := contact_point - body.pos
	var rn := r.x * normal.y - r.y * normal.x
	var inv := body.inv_mass + body.inv_inertia * rn * rn
	if inv <= 0.0:
		return
	var depth := contact_point.y - ground_y
	var lambda := depth / inv
	body.pos += normal * (lambda * body.inv_mass)
	body.angle += body.inv_inertia * rn * lambda


func _apply_ground_velocity_response(dt: float) -> void:
	var normal := Vector2(0.0, -1.0)
	var tangent := Vector2(1.0, 0.0)
	for body in bodies:
		var points: Array[Vector2] = []
		if body.shape == 1:
			var bottom := body.pos + Vector2(0.0, body.radius)
			if bottom.y >= ground_y - GROUND_TOLERANCE:
				points.append(bottom)
		else:
			for sx in [-1.0, 1.0]:
				for sy in [-1.0, 1.0]:
					var p := body.pos + Vector2(body.half.x * sx, body.half.y * sy).rotated(body.angle)
					if p.y >= ground_y - GROUND_TOLERANCE:
						points.append(p)
		var support := body.mass * absf(gravity.dot(normal)) * dt
		for point in points:
			var r := point - body.pos
			var v := body.point_vel(point)
			var vn := v.dot(normal)
			var normal_impulse := 0.0
			if vn < 0.0:
				var rn := r.x * normal.y - r.y * normal.x
				var inv := body.inv_mass + body.inv_inertia * rn * rn
				normal_impulse = -vn / inv
				body.apply_impulse(normal * normal_impulse, point)
			v = body.point_vel(point)
			var vt := v.dot(tangent)
			if absf(vt) > 0.0001:
				var rt := r.x * tangent.y - r.y * tangent.x
				var inv_t := body.inv_mass + body.inv_inertia * rt * rt
				var max_f := ground_friction * maxf(normal_impulse, support)
				var jt := clampf(-vt / inv_t, -max_f, max_f)
				body.apply_impulse(tangent * jt, point)


func _break_joints(dt: float) -> void:
	for joint in joints:
		if not joint.enabled:
			continue
		joint.reaction_force = joint.step_impulse.length() / (dt * dt)
		if joint.break_force > 0.0 and joint.reaction_force > joint.break_force:
			joint.enabled = false


## Bangun karakter 11 badan + 10 sendi persis spec Happy Wheels (satuan meter,
## 100 px = 1 m, tinggi 1,74 m). origin/angle dipakai buat naruh pose awal.
func build_happy_wheels(
	origin: Vector2 = Vector2.ZERO,
	spawn_angle: float = 0.0,
	filter_group: int = -1,
	break_force: float = 3000.0
) -> Dictionary:
	clear()
	var xf := Transform2D(spawn_angle, origin)
	var rad := PI / 180.0

	var head := _spawn_circle("head", xf, Vector2(0.0, 0.14), 0.14, filter_group)
	var chest := _spawn_box("chest", xf, Vector2(0.0, 0.48), Vector2(0.15, 0.20), filter_group)
	var pelvis := _spawn_box("pelvis", xf, Vector2(0.0, 0.79), Vector2(0.14, 0.11), filter_group)

	var upper_arm: Array[int] = []
	var forearm: Array[int] = []
	var thigh: Array[int] = []
	var shin: Array[int] = []
	for side in 2:
		var suffix := "_far" if side == 0 else "_near"
		upper_arm.append(_spawn_box(
			"upper_arm" + suffix, xf, Vector2(0.0, 0.49), Vector2(0.055, 0.15), filter_group
		))
		forearm.append(_spawn_box(
			"forearm" + suffix, xf, Vector2(0.0, 0.81), Vector2(0.045, 0.17), filter_group
		))
		thigh.append(_spawn_box(
			"thigh" + suffix, xf, Vector2(0.0, 1.10), Vector2(0.07, 0.20), filter_group
		))
		shin.append(_spawn_box(
			"shin" + suffix, xf, Vector2(0.0, 1.52), Vector2(0.06, 0.22), filter_group
		))

	var waist := _pin_spec(pelvis, chest, xf, 0.68, -20.0 * rad, 45.0 * rad, break_force)
	var neck := _pin_spec(chest, head, xf, 0.28, -30.0 * rad, 40.0 * rad, break_force)
	var shoulder: Array[int] = []
	var elbow: Array[int] = []
	var hip: Array[int] = []
	var knee: Array[int] = []
	for side in 2:
		shoulder.append(_pin_spec(
			chest, upper_arm[side], xf, 0.34, -180.0 * rad, 60.0 * rad, break_force
		))
		elbow.append(_pin_spec(
			upper_arm[side], forearm[side], xf, 0.64, -140.0 * rad, 0.0 * rad, break_force
		))
		hip.append(_pin_spec(
			pelvis, thigh[side], xf, 0.90, -120.0 * rad, 30.0 * rad, break_force
		))
		knee.append(_pin_spec(
			thigh[side], shin[side], xf, 1.30, 0.0 * rad, 140.0 * rad, break_force
		))

	return {
		"head": head,
		"chest": chest,
		"pelvis": pelvis,
		"upper_arm": upper_arm,
		"forearm": forearm,
		"thigh": thigh,
		"shin": shin,
		"waist": waist,
		"neck": neck,
		"shoulder": shoulder,
		"elbow": elbow,
		"hip": hip,
		"knee": knee,
	}


func _spawn_box(
	part_name: String,
	xf: Transform2D,
	spec_center: Vector2,
	half_size: Vector2,
	filter_group: int
) -> int:
	var pos := xf * spec_center
	return add_box(part_name, pos, half_size, xf.get_rotation(), DENSITY, filter_group)


func _spawn_circle(
	part_name: String,
	xf: Transform2D,
	spec_center: Vector2,
	radius: float,
	filter_group: int
) -> int:
	var pos := xf * spec_center
	return add_circle(part_name, pos, radius, xf.get_rotation(), DENSITY, filter_group)


func _pin_spec(
	body_a: int,
	body_b: int,
	xf: Transform2D,
	spec_y: float,
	lower: float,
	upper: float,
	break_force: float
) -> int:
	return add_revolute(body_a, body_b, xf * Vector2(0.0, spec_y), lower, upper, break_force)


func _solve_2x2(k11: float, k12: float, k22: float, rhs: Vector2) -> Vector2:
	var det := k11 * k22 - k12 * k12
	if absf(det) < 1e-12:
		return Vector2.ZERO
	return Vector2(
		(k22 * rhs.x - k12 * rhs.y) / det,
		(-k12 * rhs.x + k11 * rhs.y) / det
	)
