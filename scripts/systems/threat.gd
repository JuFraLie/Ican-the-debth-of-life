extends Node
## Threat is the player's footprint in the water. It never appears as a bar:
## it only changes what the player hears and sees. The hunt itself is on a
## hidden clock: 9:30 (570 s). Swimming too deep wakes the monster early.

signal threat_changed(value: float)
signal state_changed(state: int)
signal hunt_warning
signal hunt_started

enum State { CALM, SIGNS, STALKING, ATTACK }

var HUNT_TIME := 570.0
var WARNING_LEAD := 30.0
var DEEP_HUNT_DEPTH := 100.0

var ZONE_RATES := {1: 0.0, 2: 0.2, 3: 0.6, 4: 1.5}
var HIDE_RELIEF := 2.0
var SHALLOW_DECAY := 0.3

var value := 0.0
var state: int = State.CALM
var current_zone := 1
var deepest_zone := 1
var current_depth := 0.0

var noise_rate := 0.0
var blood_input := 0.0
var carry_input := 0.0
var hiding := false
var hunt_active := false

var warning_sent := false
var _last_emitted := -1.0


func apply_tuning(tuning: GameTuning) -> void:
	if tuning == null:
		return
	HUNT_TIME = tuning.hunt_time
	WARNING_LEAD = tuning.warning_lead
	DEEP_HUNT_DEPTH = tuning.deep_hunt_depth
	ZONE_RATES = tuning.zone_rates
	HIDE_RELIEF = tuning.hide_relief
	SHALLOW_DECAY = tuning.shallow_decay


func reset_run() -> void:
	value = 0.0
	state = State.CALM
	current_zone = 1
	deepest_zone = 1
	current_depth = 0.0
	noise_rate = 0.0
	blood_input = 0.0
	carry_input = 0.0
	hiding = false
	hunt_active = false
	warning_sent = false
	_last_emitted = -1.0
	threat_changed.emit(value)
	state_changed.emit(state)


func report_player(zone: int, depth: float, sprint_noise: float, is_hiding: bool) -> void:
	current_zone = zone
	current_depth = depth
	if zone > deepest_zone:
		deepest_zone = zone
	noise_rate = sprint_noise
	hiding = is_hiding

	# Going too deep is the other way to wake the monster before 9:30.
	if depth >= DEEP_HUNT_DEPTH and not hunt_active:
		_trigger_deep_hunt()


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


## The hidden clock is fixed. Threat changes the mood, not the time.
func hunt_time() -> float:
	return HUNT_TIME


func is_stalking() -> bool:
	return state >= State.STALKING


func _process(delta: float) -> void:
	if not GameClock.running or hunt_active:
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

	# The monster always gives a short warning before the clock runs out.
	if not warning_sent and now >= HUNT_TIME - WARNING_LEAD:
		warning_sent = true
		hunt_warning.emit()

	if now >= HUNT_TIME:
		_begin_hunt()


func _trigger_deep_hunt() -> void:
	if hunt_active:
		return
	warning_sent = true
	hunt_warning.emit()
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


## Development helper used by F4.
func force_hunt() -> void:
	if hunt_active:
		return
	if not warning_sent:
		warning_sent = true
		hunt_warning.emit()
	_begin_hunt()
