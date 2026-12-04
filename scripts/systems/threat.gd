extends Node
## Threat is the player's footprint in the water. It never appears as a bar:
## it only pulls the hunt earlier and changes what the player hears and sees.

signal threat_changed(value: float)
signal state_changed(state: int)
signal hunt_warning
signal hunt_started

enum State { CALM, SIGNS, STALKING, ATTACK }

const ZONE_RATES := {1: 0.0, 2: 0.2, 3: 0.6, 4: 1.5}
const BASE_HUNT := {1: 570.0, 2: 540.0, 3: 480.0, 4: 420.0}
const HIDE_RELIEF := 2.0
const SHALLOW_DECAY := 0.3

var value := 0.0
var state: int = State.CALM
var current_zone := 1
var deepest_zone := 1

var noise_rate := 0.0
var blood_input := 0.0
var carry_input := 0.0
var hiding := false
var hunt_active := false

var _jitter := 0.0
var warning_sent := false
var _guaranteed_hunt := INF
var _last_emitted := -1.0


func reset_run() -> void:
	value = 0.0
	state = State.CALM
	current_zone = 1
	deepest_zone = 1
	noise_rate = 0.0
	blood_input = 0.0
	carry_input = 0.0
	hiding = false
	hunt_active = false
	warning_sent = false
	_guaranteed_hunt = INF
	_last_emitted = -1.0
	_jitter = randf_range(0.0, 20.0)
	threat_changed.emit(value)
	state_changed.emit(state)


func report_player(zone: int, _depth: float, sprint_noise: float, is_hiding: bool) -> void:
	current_zone = zone
	if zone > deepest_zone:
		deepest_zone = zone
	noise_rate = sprint_noise
	hiding = is_hiding


func set_blood_input(amount: float) -> void:
	blood_input = maxf(0.0, amount)


func set_carry_input(amount: float) -> void:
	carry_input = maxf(0.0, amount)


## One-off noise spike (a spear shot, a struggle). Ignored once the hunt runs.
func pulse_threat(amount: float) -> void:
	if hunt_active:
		return
	value = clampf(value + amount, 0.0, 100.0)
	if absf(value - _last_emitted) >= 0.5:
		_last_emitted = value
		threat_changed.emit(value)
	_update_state()


## Base hunt time for the deepest zone reached, pulled earlier by Threat.
func hunt_time() -> float:
	var base: float = float(BASE_HUNT.get(deepest_zone, 570.0))
	return base - (value / 100.0) * 60.0 - _jitter


func is_stalking() -> bool:
	return state >= State.STALKING


func _process(delta: float) -> void:
	if not GameClock.running:
		return

	if hunt_active:
		return

	var gain: float = float(ZONE_RATES.get(current_zone, 0.0)) + noise_rate + blood_input + carry_input
	if hiding:
		gain -= HIDE_RELIEF

	if current_zone <= 2:
		gain -= SHALLOW_DECAY
	else:
		gain = maxf(gain, 0.0)

	value = clampf(value + gain * delta, 0.0, 100.0)
	_update_state()

	if absf(value - _last_emitted) >= 0.5:
		_last_emitted = value
		threat_changed.emit(value)

	var now := GameClock.elapsed

	# Hard rule: every hunt is preceded by at least 30 seconds of warning.
	if not warning_sent and now >= hunt_time() - 30.0:
		warning_sent = true
		_guaranteed_hunt = now + 30.0
		hunt_warning.emit()

	if warning_sent:
		var start_at := maxf(hunt_time(), _guaranteed_hunt)
		if now >= start_at:
			_begin_hunt()


func _update_state() -> void:
	var next := State.CALM
	if value >= 50.0:
		next = State.STALKING
	elif value >= 25.0:
		next = State.SIGNS

	if next != state:
		state = next
		state_changed.emit(state)


func _begin_hunt() -> void:
	if hunt_active:
		return
	hunt_active = true
	warning_sent = true
	value = 100.0
	state = State.ATTACK
	threat_changed.emit(value)
	state_changed.emit(state)
	hunt_started.emit()


## Development helper used by F4: jump straight to the hunt.
func force_hunt() -> void:
	if hunt_active:
		return
	value = 100.0
	if not warning_sent:
		warning_sent = true
		_guaranteed_hunt = GameClock.elapsed
		hunt_warning.emit()
	_begin_hunt()
