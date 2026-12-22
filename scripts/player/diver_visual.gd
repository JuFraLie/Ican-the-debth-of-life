extends Node2D
## Cutout rig Raka dari potongan gambar; selalu pegang spear gun.
## Posisi tangan dikunci ke grip dan laras gun, jadi badan ikut arah aim.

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

## Titik grip pelatuk dan penopang laras di koordinat lokal Player.
const GRIP_POINT := Vector2(10.5, 0.0)
const SUPPORT_POINT := Vector2(30.0, -4.5)

var _time := 0.0
var _legs: Array[Dictionary] = []
var _gun: Node2D = null
var _parent: Node = null


func _ready() -> void:
	_parent = get_parent()
	_gun = get_node_or_null("../SpearGun")
	# Jalan setelah SpearGun biar rotasi badan seng telat satu frame.
	process_priority = 1
	_build_rig()


func _process(delta: float) -> void:
	_animate_legs(delta)
	if _gun != null:
		rotation = _gun.rotation
		scale.y = -1.0 if cos(_gun.rotation) < 0.0 else 1.0


func _build_rig() -> void:
	# Tangan belakang (penopang laras) digambar paling belakang.
	var support_shoulder := Vector2(-5.0, -6.0)
	var support_upper := _add_sprite(ARM_UPPER_1_TEX)
	var support_upper_len := ARM_UPPER_1_TEX.get_height() * BODY_SCALE
	var support_lower := _add_sprite(ARM_LOWER_1_TEX)
	support_lower.z_index = 2
	var support_lower_len := ARM_LOWER_1_TEX.get_height() * BODY_SCALE
	_pose_arm(
		support_upper, support_upper_len,
		support_lower, support_lower_len,
		support_shoulder, SUPPORT_POINT
	)

	# Kaki belakang.
	var back_leg := _make_leg(
		LEG_UPPER_1_TEX, LEG_LOWER_1_TEX,
		Vector2(-38.0, -12.5), 0.0, 2.45, 0.13, 0.26
	)

	var pelvis := _add_sprite(PELVIS_TEX)
	pelvis.position = Vector2(-34.0, -9.0)
	pelvis.rotation = PI * 0.5

	# Kaki depan.
	var front_leg := _make_leg(
		LEG_UPPER_2_TEX, LEG_LOWER_2_TEX,
		Vector2(-37.0, -5.5), PI, 2.55, 0.14, 0.3
	)

	var torso := _add_sprite(TORSO_TEX)
	torso.position = Vector2(-12.0, -9.0)
	torso.rotation = PI * 0.5

	var head := _add_sprite(HEAD_TEX)
	head.position = Vector2(6.5, -12.5)

	# Tangan depan (pelatuk) digambar di depan badan.
	var grip_shoulder := Vector2(-3.0, -7.0)
	var grip_upper := _add_sprite(ARM_UPPER_2_TEX)
	var grip_upper_len := ARM_UPPER_2_TEX.get_width() * BODY_SCALE
	var grip_lower := _add_sprite(ARM_LOWER_2_TEX)
	grip_lower.z_index = 2
	var grip_lower_len := ARM_LOWER_2_TEX.get_height() * BODY_SCALE
	_pose_arm(
		grip_upper, grip_upper_len,
		grip_lower, grip_lower_len,
		grip_shoulder, GRIP_POINT
	)

	_legs.append(back_leg)
	_legs.append(front_leg)


func _add_sprite(tex: Texture2D) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = tex
	sprite.scale = Vector2(BODY_SCALE, BODY_SCALE)
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(sprite)
	return sprite


func _make_leg(
	upper_tex: Texture2D,
	lower_tex: Texture2D,
	hip: Vector2,
	phase: float,
	speed: float,
	amp: float,
	bend: float
) -> Dictionary:
	var upper := _add_sprite(upper_tex)
	var lower := _add_sprite(lower_tex)
	return {
		"upper": upper,
		"lower": lower,
		"hip": hip,
		"phase": phase,
		"speed": speed,
		"amp": amp,
		"bend": bend,
		"upper_len": upper_tex.get_height() * BODY_SCALE,
		"lower_len": lower_tex.get_height() * BODY_SCALE,
	}


func _pose_arm(
	upper: Sprite2D,
	upper_len: float,
	lower: Sprite2D,
	lower_len: float,
	shoulder: Vector2,
	target: Vector2
) -> void:
	var hand_len := lower_len * HAND_ANCHOR_FRAC
	var elbow := _two_bone_ik(shoulder, target, upper_len, hand_len, 1.0)
	if upper.texture == ARM_UPPER_2_TEX:
		# Tekstur lengan atas horizontal: sumbu +X dari bahu ke siku.
		var upper_dir := (elbow - shoulder).normalized()
		upper.rotation = upper_dir.angle()
		upper.position = shoulder + upper_dir * upper_len * 0.5
	else:
		var upper_dir := (elbow - shoulder).normalized()
		upper.rotation = upper_dir.angle() - PI * 0.5
		upper.position = shoulder + upper_dir * upper_len * 0.5
	var lower_dir := (target - elbow).normalized()
	lower.rotation = lower_dir.angle() - PI * 0.5
	lower.position = elbow + lower_dir * lower_len * 0.5


func _two_bone_ik(
	shoulder: Vector2,
	target: Vector2,
	l1: float,
	l2: float,
	bend_sign: float
) -> Vector2:
	var offset := target - shoulder
	var dist := clampf(offset.length(), absf(l1 - l2) + 0.01, l1 + l2 - 0.01)
	var dir := offset.normalized()
	var along := (l1 * l1 - l2 * l2 + dist * dist) / (2.0 * dist)
	var height := sqrt(maxf(0.0, l1 * l1 - along * along))
	var perp := Vector2(-dir.y, dir.x) * bend_sign
	return shoulder + dir * along + perp * height


func _place_vertical(sprite: Sprite2D, origin: Vector2, dir: Vector2, length: float) -> void:
	sprite.rotation = dir.angle() - PI * 0.5
	sprite.position = origin + dir * length * 0.5


func _animate_legs(delta: float) -> void:
	var speed_mult := 1.0
	if _parent != null:
		if bool(_parent.get("sprinting")):
			speed_mult = 2.1
		elif bool(_parent.get("moving")):
			speed_mult = 1.45
	_time += delta * speed_mult
	for entry in _legs:
		var phase: float = _time * float(entry["speed"]) + float(entry["phase"])
		var swing := sin(phase * TAU) * float(entry["amp"])
		var thigh_angle := PI + swing
		var bend := float(entry["bend"]) * (0.5 + 0.5 * sin(phase * TAU - 1.1))
		var shin_angle := thigh_angle - bend
		var hip: Vector2 = entry["hip"]
		var upper_dir := Vector2.from_angle(thigh_angle)
		var upper_len := float(entry["upper_len"])
		# Sedikit overlap biar celah lutut ketutup.
		var knee := hip + upper_dir * upper_len * 0.94
		var lower_dir := Vector2.from_angle(shin_angle)
		_place_vertical(entry["upper"], hip, upper_dir, upper_len)
		_place_vertical(entry["lower"], knee, lower_dir, float(entry["lower_len"]))
