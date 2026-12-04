extends Node2D
class_name SpearCable
## The spear line. A small verlet rope with real sag and tension.
## One end is pinned to the spear gun, the other to the spear tip / hooked fish.
## Nothing here is animated by hand: the rope is simulated every frame.

const SEGMENTS := 18
const GRAVITY := 70.0
const DAMPING := 0.9
const ITERATIONS := 4

const ROPE_COLOR := Color(0.82, 0.75, 0.55, 0.95)
const SPEAR_COLOR := Color(0.72, 0.66, 0.5)

var active := false
var length := 0.0

var _points: PackedVector2Array = PackedVector2Array()
var _prev: PackedVector2Array = PackedVector2Array()
var _line: Line2D
var _tip_angle := 0.0
var _tip_pos := Vector2.ZERO
var _show_tip := true


func _ready() -> void:
	top_level = true
	z_index = 9
	position = Vector2.ZERO
	_line = Line2D.new()
	_line.width = 1.8
	_line.default_color = ROPE_COLOR
	_line.joint_mode = Line2D.LINE_JOINT_ROUND
	_line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	_line.end_cap_mode = Line2D.LINE_CAP_ROUND
	add_child(_line)
	visible = false
	_tip_pos = Vector2.ZERO


func attach(start: Vector2, end: Vector2, total_length: float) -> void:
	active = true
	visible = true
	length = maxf(total_length, 1.0)
	_show_tip = true
	_points.resize(SEGMENTS + 1)
	_prev.resize(SEGMENTS + 1)
	for i in range(SEGMENTS + 1):
		var p := start.lerp(end, float(i) / float(SEGMENTS))
		_points[i] = p
		_prev[i] = p
	_tip_pos = end
	_update_line()
	queue_redraw()


func update_rope(start: Vector2, end: Vector2, total_length: float, delta: float) -> void:
	if not active:
		attach(start, end, total_length)
		return

	length = maxf(total_length, 1.0)
	_tip_pos = end
	_tip_angle = (end - start).angle()

	var n := SEGMENTS
	var seg := length / float(n)
	var dist := start.distance_to(end)

	# A taut line is a straight line. A slack line falls and bows underwater.
	if dist >= length - 1.5:
		for i in range(n + 1):
			var p := start.lerp(end, float(i) / float(n))
			_points[i] = p
			_prev[i] = p
	else:
		var gravity := GRAVITY * delta * delta
		for i in range(1, n):
			var p: Vector2 = _points[i]
			var velocity: Vector2 = (p - _prev[i]) * DAMPING
			_prev[i] = p
			_points[i] = p + velocity + Vector2(0.0, gravity)

		_points[0] = start
		_points[n] = end

		for _iter in range(ITERATIONS):
			_points[0] = start
			for i in range(n):
				var a: Vector2 = _points[i]
				var b: Vector2 = _points[i + 1]
				var d: Vector2 = b - a
				var dl: float = d.length()
				if dl > 0.001:
					var diff: float = (dl - seg) / dl * 0.5
					_points[i] = a + d * diff
					_points[i + 1] = b - d * diff
			_points[n] = end

	_update_line()
	queue_redraw()


func hide_rope() -> void:
	active = false
	visible = false
	_line.points = PackedVector2Array()


func _update_line() -> void:
	if _line != null:
		_line.points = _points


func _draw() -> void:
	if not active or not _show_tip or _points.size() < 2:
		return
	var a: Vector2 = _points[_points.size() - 2]
	var b: Vector2 = _points[_points.size() - 1]
	var ang: float = (b - a).angle() if b.distance_to(a) > 0.01 else _tip_angle
	draw_set_transform(b, ang, Vector2.ONE)
	draw_rect(Rect2(-24.0, -2.0, 24.0, 4.0), SPEAR_COLOR)
	draw_colored_polygon(
		PackedVector2Array([
			Vector2(0.0, -5.0),
			Vector2(14.0, 0.0),
			Vector2(0.0, 5.0),
		]),
		SPEAR_COLOR
	)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
