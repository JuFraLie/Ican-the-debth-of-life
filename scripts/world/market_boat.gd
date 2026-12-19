extends Node2D
## Event permukaan acak: market boat manggil Raka lewat radio, datang dekat,
## nunggu sebentar, terus pergi. Pemain cuma bisa belanja waktu berdiri di
## permukaan dekat boat itu.
##
## Event dijadwalkan sekali per run. Kalau Ikan Raja Laut mulai hunt waktu
## boat masih di sekitar, pedagangnya langsung cabut.

enum State { HIDDEN, ARRIVING, WAITING, LEAVING }

@export_group("Event")
## Peluang market boat mampir di run ini. Tombol debug F3 paksa satu.
@export_range(0.0, 1.0) var event_chance := 0.85
@export var min_delay := 120.0
@export var max_delay := 410.0
@export var wait_time := 55.0
@export var approach_speed := 95.0
@export var leave_speed := 160.0
## Boat duduk di garis air di y ini.
@export var surface_y := -8.0
## Seberapa jauh di samping boat mulai mendekat.
@export var approach_offset := 720.0
## Dekat boat rumah (x = 0), pedagang berhenti sejauh ini di samping biar
## seng parkir di atas boat Raka.
@export var home_clearance := 650.0
@export var interact_distance := 280.0
@export var interact_max_depth := 6.0

@export_group("Bobbing")
@export var bob_height := 2.0
@export var bob_speed := 1.6

var _state: int = State.HIDDEN
var _countdown := -1.0
var _wait_left := 0.0
var _target_x := 0.0
var _exit_x := 0.0
var _direction := -1.0
var _bob_time := 0.0
var _shop_open := false
var _player: Node2D = null
var _hud: CanvasLayer = null


func _ready() -> void:
	visible = false
	position.y = surface_y


func setup(player_node: Node2D, hud_node: CanvasLayer) -> void:
	_player = player_node
	_hud = hud_node
	position.y = surface_y


func reset_event() -> void:
	_state = State.HIDDEN
	_shop_open = false
	_countdown = -1.0
	_wait_left = 0.0
	visible = false
	position.y = surface_y
	if randf() > event_chance:
		return
	_countdown = randf_range(min_delay, max_delay)


func _process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		return

	if _state == State.HIDDEN:
		if not GameClock.running or Threat.hunt_active or _countdown <= 0.0:
			return
		_countdown -= delta
		if _countdown <= 0.0:
			_announce()
		return

	if not GameClock.running:
		return

	_bob_time += delta
	match _state:
		State.ARRIVING:
			_move_to_target(delta)
		State.WAITING:
			_hold(delta)
		State.LEAVING:
			_leave_step(delta)


func can_interact(player_node: Node2D) -> bool:
	if _state != State.WAITING or not visible:
		return false
	if player_node == null or Threat.hunt_active:
		return false
	if player_node.depth >= interact_max_depth:
		return false
	return global_position.distance_to(player_node.global_position) <= interact_distance


func set_shop_open(value: bool) -> void:
	_shop_open = value


## Helper debug: langsung datangkan boat.
func force_event() -> void:
	if _state != State.HIDDEN or _player == null:
		return
	_announce()


## Hunt bikin pedagang kabur, walaupun Raka lagi belanja.
func dismiss() -> void:
	if _state == State.ARRIVING or _state == State.WAITING:
		_leave(true)


func _announce() -> void:
	if _player == null or not is_instance_valid(_player):
		return

	var player_x := _player.global_position.x
	var side := signf(player_x)
	if absf(player_x) < 1.0:
		side = 1.0

	# Berhenti di samping boat rumah, jangan parkir di atasnya.
	_target_x = player_x
	if absf(player_x) < home_clearance:
		_target_x = home_clearance * side

	_direction = -side
	position = Vector2(_target_x + side * approach_offset, surface_y)
	_state = State.ARRIVING
	_bob_time = 0.0
	visible = true

	var where := "above you"
	if _target_x > player_x + 40.0:
		where = "off your right"
	elif _target_x < player_x - 40.0:
		where = "off your left"
	_radio("Radio: Market boat here. Gear for sale at the surface, %s." % where, 8.0)


func _move_to_target(delta: float) -> void:
	position.x = move_toward(position.x, _target_x, approach_speed * delta)
	_bob()
	if absf(position.x - _target_x) <= 0.5:
		position.x = _target_x
		_state = State.WAITING
		_wait_left = wait_time
		_radio("Market boat: I'm holding here. Come alongside if you want to buy.", 5.0)


func _hold(delta: float) -> void:
	_bob()
	if _shop_open:
		return
	_wait_left -= delta
	if _wait_left <= 0.0:
		_leave(false)


func _leave(urgent: bool) -> void:
	if _state == State.LEAVING or _state == State.HIDDEN:
		return
	_state = State.LEAVING
	_exit_x = position.x + _direction * 1800.0
	if urgent:
		_radio("Market boat: I'm not staying out here for that. Good luck.", 5.0)
	else:
		_radio("Market boat: Tide's turning. I'm heading out.", 4.0)


func _leave_step(delta: float) -> void:
	position.x = move_toward(position.x, _exit_x, leave_speed * delta)
	_bob()
	if absf(position.x - _exit_x) <= 1.0:
		_state = State.HIDDEN
		visible = false
		_countdown = -1.0


func _bob() -> void:
	position.y = surface_y + sin(_bob_time * bob_speed) * bob_height


func _radio(text: String, seconds: float) -> void:
	if _hud != null and is_instance_valid(_hud):
		_hud.call("show_radio", text, seconds)
