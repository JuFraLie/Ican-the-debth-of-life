extends Node2D
## Runs the dive. The world itself is assembled from scene nodes in main.tscn:
## the seabed, rocks, seafloor life, boat, fish spawner, player, Sea King and
## HUD are all editable in the editor. This script only owns the run rules.

@export var world_settings: WorldSettings
@export var game_tuning: GameTuning

@export_group("Run Rules")
@export var exit_duration := 8.0
@export var hunt_grace := 40.0
@export var boat_interact_distance := 235.0
@export var boat_interact_max_depth := 5.0

@export_group("Light")
## Flat colour bands, one per band_depth_m of depth. No gradients.
@export var depth_bands: Array[Color] = [
	Color(0.16, 0.52, 0.63),
	Color(0.12, 0.43, 0.55),
	Color(0.09, 0.33, 0.45),
	Color(0.07, 0.24, 0.36),
	Color(0.08, 0.22, 0.34),
	Color(0.09, 0.22, 0.34),
	Color(0.11, 0.24, 0.36),
]
@export var surface_color := Color(0.47, 0.7, 0.82)
@export var band_depth_m := 24.0
@export var night_fade_start := 540.0
@export var night_fade_seconds := 30.0
## Brightness of the canvas at full night. Put all darkness here, not in the
## background colour, so the flashlight still lights the water.
@export_range(0.01, 1.0) var night_brightness := 0.08
## The hunt instantly forces at least this much night.
@export_range(0.0, 1.0) var hunt_min_darkness := 1.0
## Overall ambient multiplier. Lower makes the whole sea darker.
@export_range(0.1, 1.0) var ambient_brightness := 0.75

@export_group("Sun and Moon")
## Warm daylight that keeps the shallows readable.
@export var sun_color := Color(1.0, 0.95, 0.82)
@export var sun_energy := 0.5
## Cool moonlight. Switches on at the 9-minute mark or when something notices you.
@export var moon_color := Color(0.55, 0.72, 1.0)
@export var moon_energy := 0.38
## Elapsed seconds when the sun hands over to the moon (540 = the 9-minute mark).
@export var moon_time := 540.0
@export var moon_fade_seconds := 3.0

## Ambient light fades from full at the surface to this at depth_dim_end_m.
@export var depth_dim_min := 0.3
@export var depth_dim_start_m := 8.0
@export var depth_dim_end_m := 190.0

@onready var player: Node = $Player
@onready var hud: CanvasLayer = $HUD
@onready var boat: Node2D = $Boat
@onready var monster: Node2D = $SeaKing
@onready var background: Polygon2D = $Background
@onready var canvas_modulate: CanvasModulate = $CanvasModulate
@onready var sun_light: DirectionalLight2D = $SunLight
@onready var moon_light: DirectionalLight2D = $MoonLight

var _exiting := false
var _exit_progress := 0.0
var _ending := false
var _hunt_grace := 0.0
var _hunt_grace_active := false


func _ready() -> void:
	randomize()
	_apply_tuning()
	GameClock.reset_run()
	Threat.reset_run()
	Economy.reset_run()

	_configure_player()
	monster.setup(player)
	monster.caught_player.connect(_on_monster_caught)
	hud.setup(player)

	GameClock.running = false
	player.locked = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	Threat.hunt_warning.connect(_on_hunt_warning)
	Threat.hunt_started.connect(_on_hunt_started)
	hud.intro_closed.connect(_start_run)

	_update_background()


func _apply_tuning() -> void:
	if game_tuning == null:
		return
	GameClock.apply_tuning(game_tuning)
	Threat.apply_tuning(game_tuning)
	Economy.apply_tuning(game_tuning)


func _configure_player() -> void:
	if world_settings == null:
		return
	var left := world_settings.world_left
	var right := world_settings.world_right
	var top := world_settings.world_top
	var bottom := world_settings.world_bottom
	player.world_bounds = Rect2(
		left + 50.0,
		top + 28.0,
		right - left - 100.0,
		bottom - 60.0
	)

	var camera: Camera2D = player.camera
	camera.limit_left = int(left)
	camera.limit_right = int(right)
	camera.limit_top = int(top)
	camera.limit_bottom = int(bottom)
	camera.limit_smoothed = true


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
	if monster != null:
		monster.end_hunt()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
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
				"Ending 3 — Eaten",
				"Raka never reached the boat. Something rose from the dark and took him whole.\n\n"
				+ "The bill is still on the table. The sea does not negotiate."
			)
			return

	_update_boat_interaction()


func _update_boat_interaction() -> void:
	if player.locked:
		return

	var distance: float = player.global_position.distance_to(boat.global_position)
	var can_board: bool = distance < boat_interact_distance and player.depth < boat_interact_max_depth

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
	var percent := int(clampf(_exit_progress / exit_duration, 0.0, 1.0) * 100.0)
	hud.set_prompt("Pulling the cord...   %d%%" % percent)

	if _exit_progress >= exit_duration:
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
	var title := "Ending 2 — Not Enough"
	var body := "Raka reached the boat with %s. The bill is %s.\n\n" % [
		Economy.format_rp(money),
		Economy.format_rp(Economy.TIER_ONE),
	]
	if money >= Economy.TIER_ONE:
		title = "Ending 1 — You Got the Money"
		body = "Raka reached the boat with %s. The bill is paid.\n\n" % Economy.format_rp(money)
		body += "The surgery will happen. Behind the boat, the water broke once, then went still."
	else:
		body += "The surgery will not happen tonight."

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
	if monster != null:
		monster.end_hunt()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.set_prompt("")
	hud.show_ending(title, body)


func _on_hunt_warning() -> void:
	pass


func _on_hunt_started() -> void:
	_hunt_grace_active = true
	_hunt_grace = hunt_grace
	if monster != null:
		monster.begin_hunt()


func _on_monster_caught() -> void:
	if _ending:
		return
	_end_run(
		"Ending 3 — Eaten",
		"The Sea King came up out of the dark and took Raka whole.\n\n"
		+ "The bill is still on the table. The sea does not negotiate."
	)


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


func _update_background() -> void:
	if player == null or background == null or world_settings == null:
		return

	var cam_depth := maxf(0.0, player.camera.global_position.y / world_settings.pixels_per_meter)

	# At the 9-minute mark the run turns from day to night over night_fade_seconds.
	var t: float = GameClock.elapsed
	var night := clampf((t - night_fade_start) / night_fade_seconds, 0.0, 1.0)
	# The hunt always drags the sea into darkness, even if it woke early.
	if Threat.hunt_active:
		night = maxf(night, hunt_min_darkness)

	# The sun hands over to the moon at 9:00, or the moment something notices us.
	var moon := 0.0
	if Threat.hunt_active or Threat.warning_sent:
		moon = 1.0
	else:
		moon = clampf((t - (moon_time - moon_fade_seconds)) / maxf(moon_fade_seconds, 0.01), 0.0, 1.0)

	# One flat colour per depth band. No gradients, no shader.
	var band := int(clampf(floor(cam_depth / band_depth_m), 0.0, float(depth_bands.size() - 1)))
	var base: Color = depth_bands[band]
	if cam_depth < 0.4:
		base = surface_color
	# Keep the water colour fairly bright: darkness is applied through
	# CanvasModulate below, which does NOT dim the added light. That way the
	# flashlight keeps working when night or the hunt turns the sea black.
	background.color = base

	# Night and the hunt darken the whole canvas, but never the flashlight beam.
	var depth_dim := lerpf(1.0, depth_dim_min, smoothstep(depth_dim_start_m, depth_dim_end_m, cam_depth))
	var dim := ambient_brightness * depth_dim * lerpf(1.0, night_brightness, night)
	canvas_modulate.color = Color(dim, dim, dim)

	# Sun and moon are real ambient lights, added on top of the canvas tint.
	# They keep the world readable and give the flashlight something to cut
	# through, even in the abyss.
	var celestial := lerpf(0.55, 1.0, depth_dim)
	if sun_light != null:
		sun_light.color = sun_color
		sun_light.energy = sun_energy * (1.0 - moon) * celestial
	if moon_light != null:
		moon_light.color = moon_color
		moon_light.energy = moon_energy * moon * celestial
