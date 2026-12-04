extends Node2D
## Assembles the 2D side-view slice at runtime.

const PlayerScene := preload("res://scenes/player.tscn")
const HUDScript := preload("res://scripts/ui/hud.gd")
const BoatScript := preload("res://scripts/world/boat.gd")
const SurfaceScript := preload("res://scripts/world/water_surface.gd")
const FishScript := preload("res://scripts/world/fish.gd")

const PIXELS_PER_METER := 32.0
const EXIT_DURATION := 8.0
const HUNT_GRACE := 40.0
const WORLD_LEFT := -1850.0
const WORLD_RIGHT := 1850.0
const WORLD_TOP := -60.0
const WORLD_BOTTOM := 3060.0
const FLOOR_BOTTOM := 3200.0

const BG_SHADER := """
shader_type canvas_item;
uniform vec4 top_color : source_color = vec4(0.16, 0.48, 0.52, 1.0);
uniform vec4 bottom_color : source_color = vec4(0.01, 0.03, 0.05, 1.0);

void fragment() {
	float g = smoothstep(0.0, 1.0, UV.y);
	COLOR = vec4(mix(top_color.rgb, bottom_color.rgb, g), 1.0);
}
"""

var player: Node
var hud: CanvasLayer
var boat: Node2D

var background: ColorRect
var bg_mat: ShaderMaterial
var canvas_modulate: CanvasModulate

var _exiting := false
var _exit_progress := 0.0
var _ending := false
var _hunt_grace := 0.0
var _hunt_grace_active := false
var _fish: Array[Node] = []


func _ready() -> void:
	randomize()
	GameClock.reset_run()
	Threat.reset_run()
	Economy.reset_run()

	_build_background()
	_build_water_surface()
	_build_seabed()
	_build_ledges()
	_build_boat()
	_spawn_fish()
	_spawn_player()
	_build_hud()

	GameClock.running = false
	player.locked = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	Threat.hunt_warning.connect(_on_hunt_warning)
	Threat.hunt_started.connect(_on_hunt_started)
	player.drowned.connect(_on_drowned)
	hud.intro_closed.connect(_start_run)

	_update_background()


func _start_run() -> void:
	GameClock.reset_run()
	Threat.reset_run()
	Economy.reset_run()
	_exiting = false
	_exit_progress = 0.0
	_ending = false
	_hunt_grace_active = false
	_hunt_grace = 0.0
	GameClock.running = true
	player.locked = false
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	hud.set_gameplay_visible(true)


func _process(delta: float) -> void:
	_update_background()

	if _ending:
		return

	if _exiting:
		_update_exit(delta)
		return

	if not GameClock.running:
		return

	if _hunt_grace_active:
		_hunt_grace -= delta
		if _hunt_grace <= 0.0:
			_end_run(
				"Ending B — The Sea Keeps Him",
				"Raka waited too long. The thing from the Abyss found him before the boat.\n\n"
				+ "The bill is still on the table. The sea does not negotiate."
			)
			return

	_update_boat_interaction()


func _update_boat_interaction() -> void:
	if player.locked:
		return

	var distance: float = player.global_position.distance_to(boat.global_position)
	var can_board: bool = distance < 235.0 and player.depth < 5.0

	if not can_board:
		hud.set_prompt("")
		return

	if Threat.hunt_active:
		hud.set_prompt("[E] GET ON THE BOAT   ·   hold E to pull the cord")
		if Input.is_action_just_pressed("interact"):
			_begin_exit()
	elif not Economy.carried.is_empty():
		var count := Economy.carried.size()
		var value := Economy.carried_value()
		hud.set_prompt("[E] unload %d fish  ·  %s" % [count, Economy.format_rp(value)])
		if Input.is_action_just_pressed("interact"):
			_unload_catch()
	else:
		hud.set_prompt("[E] Climb aboard and leave")
		if Input.is_action_just_pressed("interact"):
			_begin_exit()


func _unload_catch() -> void:
	var count := Economy.carried.size()
	var value := Economy.carried_value()
	if count <= 0:
		return
	Economy.deposit_all()
	hud.show_radio("Unloaded %d fish for %s." % [count, Economy.format_rp(value)], 5.0)
	Threat.set_blood_input(0.0)


func _begin_exit() -> void:
	_exiting = true
	_exit_progress = 0.0
	player.locked = true
	player.velocity = Vector2.ZERO
	hud.set_prompt("Pulling the cord...   0%")


func _update_exit(delta: float) -> void:
	if not Input.is_action_pressed("interact") or _movement_pressed():
		_exiting = false
		player.locked = false
		hud.set_prompt("")
		return

	_exit_progress += delta
	var percent := int(clampf(_exit_progress / EXIT_DURATION, 0.0, 1.0) * 100.0)
	hud.set_prompt("Pulling the cord...   %d%%" % percent)

	if _exit_progress >= EXIT_DURATION:
		_complete_exit()


func _movement_pressed() -> bool:
	return (
		Input.is_action_pressed("swim_up")
		or Input.is_action_pressed("swim_down")
		or Input.is_action_pressed("swim_left")
		or Input.is_action_pressed("swim_right")
	)


func _complete_exit() -> void:
	_exiting = false
	player.locked = true
	Economy.deposit_all()

	var money := Economy.boat_money
	var title := "Ending A — Alive, But Not Enough"
	if money >= Economy.TIER_TWO:
		title = "Ending A — More Than Enough"
	elif money >= Economy.TIER_ONE:
		title = "Ending A — The Bill Is Paid"

	var body := "Raka reached the boat and pulled the cord. The engine caught.\n\n"
	body += "The hospital bill is %s. He brought back %s." % [
		Economy.format_rp(Economy.TIER_ONE),
		Economy.format_rp(money),
	]
	if money >= Economy.TIER_ONE:
		body += "\n\nThe surgery will happen. The debt is another story."
	else:
		body += "\n\nThe surgery will not happen tonight."
	if Threat.hunt_active:
		body += "\n\nBehind the boat, the water broke once, then went still."

	_end_run(title, body)


func _end_run(title: String, body: String) -> void:
	if _ending:
		return
	_ending = true
	_exiting = false
	_hunt_grace_active = false
	GameClock.running = false
	if player != null:
		player.locked = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.set_prompt("")
	hud.show_ending(title, body)


func _on_drowned() -> void:
	if _ending:
		return
	var body := (
		"Raka's air ran out in the %s at %d m.\n\n"
		% [player.zone_name(), int(player.depth)]
		+ "The sea is patient. The bill is not."
	)
	_end_run("The Water Keeps Him", body)


func _on_hunt_warning() -> void:
	pass


func _on_hunt_started() -> void:
	_hunt_grace_active = true
	_hunt_grace = HUNT_GRACE


func _unhandled_input(event: InputEvent) -> void:
	if not OS.is_debug_build():
		return
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var key_event := event as InputEventKey
	if not GameClock.running:
		return
	match key_event.physical_keycode:
		KEY_F2:
			Economy.debug_credit(100_000)
			hud.show_radio("DEBUG: +Rp 100.000 credited to the boat.")
		KEY_F4:
			Threat.force_hunt()
			hud.show_radio("DEBUG: hunt forced.")


# ---------------------------------------------------------------------------
# World building
# ---------------------------------------------------------------------------

func _build_background() -> void:
	var layer := CanvasLayer.new()
	layer.layer = -20
	add_child(layer)

	background = ColorRect.new()
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg_mat = ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = BG_SHADER
	bg_mat.shader = shader
	background.material = bg_mat
	layer.add_child(background)

	canvas_modulate = CanvasModulate.new()
	canvas_modulate.color = Color.WHITE
	add_child(canvas_modulate)


func _build_water_surface() -> void:
	var surface := Node2D.new()
	surface.set_script(SurfaceScript)
	surface.z_index = 4
	add_child(surface)


func _build_seabed() -> void:
	var top := PackedVector2Array()
	var x := WORLD_LEFT
	while x <= WORLD_RIGHT:
		top.append(Vector2(x, _floor_y(x)))
		x += 16.0
	top.append(Vector2(WORLD_RIGHT, _floor_y(WORLD_RIGHT)))

	var polygon := top.duplicate()
	polygon.append(Vector2(WORLD_RIGHT, FLOOR_BOTTOM))
	polygon.append(Vector2(WORLD_LEFT, FLOOR_BOTTOM))

	var floor_visual := Polygon2D.new()
	floor_visual.polygon = polygon
	floor_visual.color = Color(0.075, 0.1, 0.095)
	floor_visual.z_index = 0
	add_child(floor_visual)

	var rim := Line2D.new()
	rim.points = top
	rim.width = 4.0
	rim.default_color = Color(0.19, 0.29, 0.25)
	rim.antialiased = true
	rim.z_index = 1
	add_child(rim)

	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var collision := CollisionPolygon2D.new()
	collision.polygon = polygon
	body.add_child(collision)
	add_child(body)

	_scatter_floor_rocks()


func _floor_depth(x: float) -> float:
	var ax := absf(x)
	var d := 13.5
	if ax < 480.0:
		d = 13.5 + sin(x * 0.012) * 0.6
	elif ax < 720.0:
		var t := (ax - 480.0) / 240.0
		d = lerpf(13.5, 42.0, t * t * (3.0 - 2.0 * t))
	elif ax < 1000.0:
		var t2 := (ax - 720.0) / 280.0
		d = lerpf(42.0, 82.0, t2 * t2 * (3.0 - 2.0 * t2))
	else:
		d = 82.0 + sin(x * 0.003) * 2.0 + cos(x * 0.0017) * 1.4
	return d


func _floor_y(x: float) -> float:
	return _floor_depth(x) * PIXELS_PER_METER


func _scatter_floor_rocks() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 90421
	for i in range(14):
		var x := rng.randf_range(WORLD_LEFT + 40.0, WORLD_RIGHT - 40.0)
		var y := _floor_y(x)
		# PLACEHOLDER: rocks are single blocks.
		var w := rng.randf_range(30.0, 110.0)
		var h := rng.randf_range(16.0, 58.0)
		var rock := Polygon2D.new()
		rock.polygon = _rect_polygon(Rect2(-w * 0.5, -h, w, h))
		rock.color = Color(0.055, 0.08, 0.09)
		rock.position = Vector2(x, y)
		rock.z_index = 2
		add_child(rock)


func _build_ledges() -> void:
	_add_ledge(-840.0, 30.0, 420.0, 30.0)
	_add_ledge(860.0, 22.0, 360.0, 26.0)
	_add_ledge(-1220.0, 50.0, 500.0, 34.0)
	_add_ledge(1210.0, 46.0, 460.0, 30.0)
	_add_ledge(1500.0, 64.0, 520.0, 34.0)


func _add_ledge(center_x: float, depth_m: float, width: float, thickness: float) -> void:
	var body := StaticBody2D.new()
	body.position = Vector2(center_x, depth_m * PIXELS_PER_METER)
	body.collision_layer = 1
	body.collision_mask = 0

	var shape := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(width, thickness)
	shape.shape = rectangle
	shape.position = Vector2(0.0, thickness * 0.5)
	body.add_child(shape)

	# PLACEHOLDER: ledges are plain blocks.
	var visual := Polygon2D.new()
	visual.polygon = _rect_polygon(Rect2(-width * 0.5, 0.0, width, thickness))
	visual.color = Color(0.06, 0.085, 0.11)
	visual.z_index = 0
	body.add_child(visual)

	add_child(body)


func _build_boat() -> void:
	boat = Node2D.new()
	boat.name = "Boat"
	boat.set_script(BoatScript)
	boat.position = Vector2(0.0, -8.0)
	boat.z_index = 8

	# PLACEHOLDER: boat is three rectangles and one light.
	var wood := Color(0.2, 0.13, 0.08)
	var wood_light := Color(0.32, 0.21, 0.12)
	var wood_dark := Color(0.11, 0.07, 0.045)

	var hull := Polygon2D.new()
	hull.polygon = _rect_polygon(Rect2(-104.0, -8.0, 208.0, 40.0))
	hull.color = wood
	boat.add_child(hull)

	var rim := Polygon2D.new()
	rim.polygon = _rect_polygon(Rect2(-104.0, -8.0, 208.0, 8.0))
	rim.color = wood_light
	boat.add_child(rim)

	var cabin := Polygon2D.new()
	cabin.polygon = _rect_polygon(Rect2(-30.0, -46.0, 62.0, 38.0))
	cabin.color = wood_dark
	boat.add_child(cabin)

	var lantern := Node2D.new()
	lantern.name = "Lantern"
	lantern.position = Vector2(1.0, -50.0)
	boat.add_child(lantern)

	var lamp := Polygon2D.new()
	lamp.polygon = _rect_polygon(Rect2(-5.0, -5.0, 10.0, 10.0))
	lamp.color = Color(1.0, 0.72, 0.34, 0.95)
	lantern.add_child(lamp)

	var light := PointLight2D.new()
	light.name = "LanternLight"
	light.color = Color(1.0, 0.68, 0.32)
	light.energy = 1.35
	light.texture_scale = 2.4
	light.texture = _make_light_texture()
	lantern.add_child(light)

	add_child(boat)


## Playable fish roster. Values are the GDD base prices; depth bonus is applied
## by Economy.catch_value() using the fish's zone.
const FISH_TABLE := [
	{"name": "Sardine", "value": 5_000, "weight": 0.3, "zone": 1, "scale": 0.8, "speed": 46.0, "color": Color(0.42, 0.62, 0.6, 0.8), "count": 3},
	{"name": "Rabbitfish", "value": 10_000, "weight": 0.7, "zone": 1, "scale": 1.0, "speed": 26.0, "color": Color(0.55, 0.66, 0.55, 0.8), "count": 2},
	{"name": "Mackerel", "value": 12_000, "weight": 0.8, "zone": 1, "scale": 1.0, "speed": 52.0, "color": Color(0.35, 0.5, 0.6, 0.8), "count": 2},
	{"name": "Red snapper", "value": 18_000, "weight": 1.2, "zone": 2, "scale": 1.1, "speed": 30.0, "color": Color(0.6, 0.36, 0.3, 0.85), "count": 2},
	{"name": "Small grouper", "value": 22_000, "weight": 1.5, "zone": 2, "scale": 1.2, "speed": 20.0, "color": Color(0.38, 0.45, 0.32, 0.85), "count": 2},
	{"name": "Yellowfin tuna", "value": 60_000, "weight": 4.0, "zone": 2, "scale": 1.6, "speed": 60.0, "color": Color(0.32, 0.46, 0.58, 0.9), "count": 3},
	{"name": "Tiger grouper", "value": 75_000, "weight": 5.0, "zone": 3, "scale": 1.8, "speed": 18.0, "color": Color(0.5, 0.42, 0.28, 0.9), "count": 2},
	{"name": "Barracuda", "value": 70_000, "weight": 4.2, "zone": 3, "scale": 1.7, "speed": 54.0, "color": Color(0.42, 0.5, 0.5, 0.9), "count": 2},
	{"name": "Giant trevally", "value": 90_000, "weight": 6.0, "zone": 3, "scale": 1.9, "speed": 48.0, "color": Color(0.46, 0.54, 0.42, 0.9), "count": 2},
]


func _spawn_fish() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 44117
	for entry in FISH_TABLE:
		var count: int = int(entry.get("count", 1))
		for i in range(count):
			var zone: int = int(entry.get("zone", 1))
			var depth_range := _zone_depth_range(zone)
			var x := rng.randf_range(WORLD_LEFT + 120.0, WORLD_RIGHT - 120.0)
			var y := rng.randf_range(depth_range.x, depth_range.y) * PIXELS_PER_METER
			var max_y := _floor_y(x) - 60.0
			if y > max_y:
				y = max_y
			if y < 3.0 * PIXELS_PER_METER:
				y = 3.0 * PIXELS_PER_METER
			var fish := Node2D.new()
			fish.set_script(FishScript)
			fish.position = Vector2(x, y)
			add_child(fish)
			fish.configure(entry)
			_fish.append(fish)


func _zone_depth_range(zone: int) -> Vector2:
	match zone:
		1:
			return Vector2(4.0, 13.0)
		2:
			return Vector2(17.0, 33.0)
		_:
			return Vector2(37.0, 58.0)


func _spawn_player() -> void:
	player = PlayerScene.instantiate()
	player.position = Vector2(170.0, 44.0)
	player.z_index = 6
	player.world_bounds = Rect2(WORLD_LEFT + 50.0, -42.0, WORLD_RIGHT - WORLD_LEFT - 100.0, WORLD_BOTTOM - 60.0)
	add_child(player)

	var camera: Camera2D = player.camera
	camera.limit_left = int(WORLD_LEFT)
	camera.limit_right = int(WORLD_RIGHT)
	camera.limit_top = int(WORLD_TOP)
	camera.limit_bottom = int(WORLD_BOTTOM)
	camera.limit_smoothed = true


func _build_hud() -> void:
	hud = HUDScript.new()
	add_child(hud)
	hud.setup(player)


func _update_background() -> void:
	if player == null or bg_mat == null:
		return

	var cam_depth := maxf(0.0, player.camera.global_position.y / PIXELS_PER_METER)
	var underwater := cam_depth > 0.4

	var t: float = GameClock.elapsed
	var dusk := clampf((t - 330.0) / 150.0, 0.0, 1.0)
	var night := clampf((t - 480.0) / 90.0, 0.0, 1.0)

	var sky_top: Color = Color(0.18, 0.4, 0.65).lerp(Color(0.35, 0.16, 0.14), dusk).lerp(Color(0.006, 0.012, 0.03), night)
	var sky_bottom: Color = Color(0.48, 0.68, 0.82).lerp(Color(0.82, 0.34, 0.15), dusk).lerp(Color(0.02, 0.03, 0.07), night)

	var top := sky_top
	var bottom := sky_bottom

	if underwater:
		var d := clampf(cam_depth / 88.0, 0.0, 1.0)
		top = Color(0.06, 0.28, 0.45).lerp(Color(0.004, 0.012, 0.028), d)
		bottom = top.darkened(0.62)
		top = top.lerp(Color(0.36, 0.18, 0.1), dusk * (1.0 - d) * 0.45)
		bottom = bottom.lerp(Color(0.14, 0.06, 0.05), dusk * (1.0 - d) * 0.3)
		top = top.lerp(Color(0.02, 0.04, 0.08), night * 0.7)
		bottom = bottom.lerp(Color(0.002, 0.006, 0.015), night * 0.8)

	bg_mat.set_shader_parameter("top_color", top)
	bg_mat.set_shader_parameter("bottom_color", bottom)

	var day := lerpf(0.88, 0.1, night)
	var deep := clampf(cam_depth / 50.0, 0.0, 1.0)
	var deep_curve := deep * deep * (3.0 - 2.0 * deep)
	var modulate := Color(1.0, 1.0, 1.0).lerp(Color(0.08, 0.12, 0.18), deep_curve)
	var abyss := clampf((cam_depth - 50.0) / 35.0, 0.0, 1.0)
	modulate = modulate.lerp(Color(0.035, 0.05, 0.075), abyss * 0.55)
	modulate = modulate * day
	canvas_modulate.color = modulate


func _make_light_texture() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	gradient.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 1.0),
		Color(1.0, 1.0, 1.0, 0.35),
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


func _rect_polygon(rect: Rect2) -> PackedVector2Array:
	return PackedVector2Array([
		rect.position,
		Vector2(rect.end.x, rect.position.y),
		rect.end,
		Vector2(rect.position.x, rect.end.y),
	])



