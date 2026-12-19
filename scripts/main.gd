extends Node2D
## Jalanin penyelaman; aturan main ada di sini, dunia dirakit di main.tscn.

@export var world_settings: WorldSettings
@export var game_tuning: GameTuning

@export_group("Water Surface")
## Posisi y garis air; Raka ditahan di bawah ini.
@export var water_surface_y := 0.0
## Jarak Raka dari permukaan (piksel) biar ngambang di garis air.
@export var surface_swim_margin := 2.0

@export_group("Run Rules")
@export var exit_duration := 8.0
@export var boat_interact_distance := 235.0
@export var boat_interact_max_depth := 5.0

@onready var player: Node = $Player
@onready var water_barrier: StaticBody2D = $WaterBarrier
@onready var hud: CanvasLayer = $HUD
@onready var boat: Node2D = $Boat
@onready var market_boat: Node2D = $MarketBoat
@onready var monster: Node2D = $SeaKing

var _exiting := false
var _exit_progress := 0.0
var _exit_creak_timer := 0.0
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

	# Intro main dulu; jam deng Raka dikunci sampai dialog habis.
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
	player.water_surface_y = water_surface_y
	if water_barrier != null:
		water_barrier.position = Vector2(0.0, water_surface_y - 2.0)
	if world_settings == null:
		return
	var left := world_settings.world_left
	var right := world_settings.world_right
	var top := world_settings.world_top
	var bottom := world_settings.world_bottom

	# Permukaan itu plafon lembut; Raka seng bisa terbang ke udara.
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
	_exit_creak_timer = 0.0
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
	Sfx.play(&"splash", randf_range(0.96, 1.04), -7.0)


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
	Sfx.play(&"ui_open", 1.0, -7.0)


func _on_shop_closed() -> void:
	_shop_open = false
	if market_boat != null:
		market_boat.set_shop_open(false)
	Sfx.play(&"ui_close", 1.0, -8.0)
	if not _ending and not _exiting and GameClock.running:
		player.locked = false


func _on_shop_buy(id: String) -> void:
	if not _shop_open:
		return
	if Upgrades.buy(id):
		hud.refresh_shop()
		hud.set_shop_status("%s installed." % Upgrades.item_name(id))
		Sfx.play(&"buy", randf_range(0.97, 1.03), -4.0)
	elif Upgrades.is_maxed(id):
		hud.set_shop_status("That one is already maxed out.")
		Sfx.play(&"deny", 0.94, -6.0)
	else:
		hud.set_shop_status("Not enough money. Unload more fish at the home boat first.")
		Sfx.play(&"deny", 1.0, -5.0)


func _unload_catch() -> void:
	var count := Economy.carried.size()
	var value := Economy.carried_value()
	if count <= 0:
		return
	Economy.deposit_all()
	Sfx.play(&"deposit", randf_range(0.97, 1.04), -3.0)
	hud.show_radio("Unloaded %d fish for %s." % [count, Economy.format_rp(value)], 5.0)


func _begin_exit() -> void:
	_exiting = true
	_exit_progress = 0.0
	_exit_creak_timer = 0.94
	player.locked = true
	player.velocity = Vector2.ZERO
	hud.set_prompt("Pulling the cord...   0%")
	Sfx.play(&"rope_creak", 0.95, -5.0)


func _update_exit(delta: float) -> void:
	if not Input.is_action_pressed("interact") or _movement_pressed():
		_exiting = false
		player.locked = false
		hud.set_prompt("")
		return

	_exit_progress += delta
	var percent := int(clampf(_exit_progress / exit_duration, 0.0, 1.0) * 100.0)
	hud.set_prompt("Pulling the cord...   %d%%" % percent)
	_exit_creak_timer -= delta
	if _exit_creak_timer <= 0.0:
		Sfx.play(&"rope_creak", randf_range(0.9, 1.12), -6.0)
		_exit_creak_timer = 0.94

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
	Sfx.play(&"boat_escape", randf_range(0.97, 1.03), -7.0)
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
		body += "The operation succeeds. In the morning, Raka is beside his sister's bed when she wakes."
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
	if title.begins_with("Ending 1"):
		Sfx.play(&"ending_good", 1.0, -4.0)
	elif title.begins_with("Ending 2"):
		Sfx.play(&"ending_not_enough", 1.0, -4.0)
	else:
		Sfx.play(&"ending_eaten", 1.0, -2.0)
	hud.show_ending(title, body)


func _on_hunt_started() -> void:
	if _shop_open:
		hud.close_shop()
	if market_boat != null:
		market_boat.dismiss()
	if monster != null:
		monster.begin_hunt()


func _monster_name() -> String:
	if monster != null:
		var value: Variant = monster.get("display_name")
		if value != null:
			var text := String(value)
			if not text.is_empty():
				return text
	return "Ikan Raja Laut (Latimeria menadoensis)"


func _on_oxygen_depleted() -> void:
	if _ending:
		return
	_end_run(
		"Ending 3: Eaten",
		"Raka's air ran out before he reached the surface. He never saw the boat again.\n\n"
		+ ("%s found him in the dark. The bill is still on the table." % _monster_name())
	)


func _on_monster_caught() -> void:
	if _ending:
		return
	_end_run(
		"Ending 3: Eaten",
		("%s came up out of the dark and took Raka whole.\n\n" % _monster_name())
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
