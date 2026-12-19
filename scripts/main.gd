extends Node2D
## Runs the dive. The world itself is assembled from scene nodes in main.tscn:
## the seabed, boat, fish spawner, player, Sea King, ocean light and HUD are all
## editable in the editor. This script only owns the run rules.

@export var world_settings: WorldSettings
@export var game_tuning: GameTuning

@export_group("Water Surface")
## World y of the water line. The player is clamped below this and can never
## break the surface, but can still swim anywhere in the water beneath it.
@export var water_surface_y := 0.0
## How far below the surface the diver is kept, in pixels. Kept small so Raka
## floats at the waterline with his head above water and body below.
@export var surface_swim_margin := 2.0

@export_group("Run Rules")
@export var exit_duration := 8.0
@export var boat_interact_distance := 235.0
@export var boat_interact_max_depth := 5.0

@onready var player: Node = $Player
@onready var hud: CanvasLayer = $HUD
@onready var boat: Node2D = $Boat
@onready var market_boat: Node2D = $MarketBoat
@onready var monster: Node2D = $SeaKing

var _exiting := false
var _exit_progress := 0.0
var _ending := false
var _shop_open := false


func _ready() -> void:
	randomize()
	_apply_tuning()

	_configure_player()
	monster.setup(player)
	monster.caught_player.connect(_on_monster_caught)
	player.oxygen_depleted.connect(_on_oxygen_depleted)
	hud.setup(player)
	hud.shop_buy.connect(_on_shop_buy)
	hud.shop_closed.connect(_on_shop_closed)
	market_boat.setup(player, hud)

	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	Threat.hunt_started.connect(_on_hunt_started)

	# The intro overlay plays first. It stops the clock and locks the diver until
	# the last beat fades into the dive.
	_prepare_intro()


func _prepare_intro() -> void:
	var intro := get_node_or_null("Intro")
	if intro == null:
		_start_run()
		return
	GameClock.running = false
	player.locked = true
	hud.set_gameplay_visible(false)
	intro.connect("finished", _on_intro_finished)
	intro.call("begin", Economy.format_rp(Economy.TIER_ONE))


func _on_intro_finished() -> void:
	_start_run()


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

	# The diver lives in the water column. The surface is a soft ceiling: Raka
	# can float at the waterline with his head above water, but cannot leave
	# the water and fly into the air.
	var swim_top := water_surface_y + surface_swim_margin
	player.world_bounds = Rect2(
		left + 50.0,
		swim_top,
		right - left - 100.0,
		bottom - swim_top - 60.0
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
	Upgrades.reset_run(player)
	_exiting = false
	_exit_progress = 0.0
	_ending = false
	_shop_open = false
	GameClock.running = true
	player.locked = false
	if player.has_method("reset_oxygen"):
		player.reset_oxygen()
	if monster != null:
		monster.end_hunt()
	if market_boat != null:
		market_boat.reset_event()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.set_gameplay_visible(true)


func _process(delta: float) -> void:
	if _ending:
		return

	if _exiting:
		_update_exit(delta)
		return

	if not GameClock.running:
		return

	if _shop_open:
		if Input.is_action_just_pressed("interact") or Input.is_action_just_pressed("ui_cancel"):
			hud.close_shop()
		return

	_update_boat_interaction()


func _update_boat_interaction() -> void:
	if player.locked:
		return

	if _market_can_trade():
		hud.set_prompt("[E] MARKET BOAT   ·   browse upgrades")
		if Input.is_action_just_pressed("interact"):
			_open_shop()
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


func _market_can_trade() -> bool:
	return (
		market_boat != null
		and is_instance_valid(market_boat)
		and market_boat.has_method("can_interact")
		and market_boat.can_interact(player)
	)


func _open_shop() -> void:
	if _shop_open:
		return
	_shop_open = true
	player.locked = true
	player.velocity = Vector2.ZERO
	hud.set_prompt("")
	hud.open_shop()
	if market_boat != null:
		market_boat.set_shop_open(true)


func _on_shop_closed() -> void:
	_shop_open = false
	if market_boat != null:
		market_boat.set_shop_open(false)
	if not _ending and not _exiting and GameClock.running:
		player.locked = false


func _on_shop_buy(id: String) -> void:
	if not _shop_open:
		return
	if Upgrades.buy(id):
		hud.refresh_shop()
		hud.set_shop_status("%s installed." % Upgrades.item_name(id))
	elif Upgrades.is_maxed(id):
		hud.set_shop_status("That one is already maxed out.")
	else:
		hud.set_shop_status("Not enough money. Unload more fish at the home boat first.")


func _unload_catch() -> void:
	var count := Economy.carried.size()
	var value := Economy.carried_value()
	if count <= 0:
		return
	Economy.deposit_all()
	hud.show_radio("Unloaded %d fish for %s." % [count, Economy.format_rp(value)], 5.0)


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
	var title := "Ending 2: Not Enough"
	var body := "Raka reached the boat with %s. The bill is %s.\n\n" % [
		Economy.format_rp(money),
		Economy.format_rp(Economy.TIER_ONE),
	]
	if money >= Economy.TIER_ONE:
		title = "Ending 1: You Got the Money"
		body = "Raka reached the boat with %s. The bill is paid.\n\n" % Economy.format_rp(money)
		body += "The operation succeeds. In the morning, Raka is beside his daughter's bed when she wakes."
	else:
		body += "Morning arrives without the money. The operation never happened."

	_end_run(title, body)


func _end_run(title: String, body: String) -> void:
	if _ending:
		return
	_ending = true
	_exiting = false
	GameClock.running = false
	if _shop_open:
		hud.close_shop()
	if player != null:
		player.locked = true
	if monster != null:
		monster.end_hunt()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.set_prompt("")
	hud.show_ending(title, body)


func _on_hunt_started() -> void:
	if _shop_open:
		hud.close_shop()
	if market_boat != null:
		market_boat.dismiss()
	if monster != null:
		monster.begin_hunt()


func _on_oxygen_depleted() -> void:
	if _ending:
		return
	_end_run(
		"Ending 3: Eaten",
		"Raka's air ran out before he reached the surface. He never saw the boat again.\n\n"
		+ "The Sea King found him in the dark. The bill is still on the table."
	)


func _on_monster_caught() -> void:
	if _ending:
		return
	_end_run(
		"Ending 3: Eaten",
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
		KEY_F3:
			if market_boat != null:
				market_boat.force_event()
			hud.show_radio("DEBUG: market boat called.")
		KEY_F4:
			Threat.force_hunt()
			hud.show_radio("DEBUG: hunt forced.")
