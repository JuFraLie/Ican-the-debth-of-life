extends Node
## Threat itu jejak Raka di air. Seng pernah muncul jadi bar: cuma ngubah apa
## yang pemain dengar deng lihat. Hunt-nya ikut jam tersembunyi: 9:30 (570 s).
## Menyelam terlalu dalam bikin Ikan Raja Laut bangun lebih cepat.

signal hunt_started

enum State { CALM, SIGNS, STALKING, ATTACK }

var HUNT_TIME := 570.0
var WARNING_LEAD := 30.0
var DEEP_HUNT_DEPTH := 100.0

var ZONE_RATES := {1: 0.0, 2: 0.2, 3: 0.6, 4: 1.5}
var SHALLOW_DECAY := 0.3

var value := 0.0
var state: int = State.CALM
var current_zone := 1
var noise_rate := 0.0
var stealth_multiplier := 1.0
var hunt_active := false
var warning_sent := false


func apply_tuning(tuning: GameTuning) -> void:
	if tuning == null:
		return
	HUNT_TIME = tuning.hunt_time
	WARNING_LEAD = tuning.warning_lead
	DEEP_HUNT_DEPTH = tuning.deep_hunt_depth
	ZONE_RATES = tuning.zone_rates
	SHALLOW_DECAY = tuning.shallow_decay


func reset_run() -> void:
	value = 0.0
	state = State.CALM
	current_zone = 1
	noise_rate = 0.0
	stealth_multiplier = 1.0
	hunt_active = false
	warning_sent = false


## Dipanggil tiap physics frame sama Raka. Gear yang senyap ngasih nilai
## stealth di bawah 1.0, jadi seluruh jejak threat Raka melambat.
func report_player(zone: int, depth: float, sprint_noise: float, stealth := 1.0) -> void:
	current_zone = zone
	noise_rate = sprint_noise
	stealth_multiplier = clampf(stealth, 0.05, 1.0)

	# Menyelam terlalu dalam itu cara lain buat bangunin Ikan Raja Laut sebelum 9:30.
	if depth >= DEEP_HUNT_DEPTH and not hunt_active:
		_trigger_deep_hunt()


## Lonjakan suara sekali jalan (tembakan tombak, ngelawan ikan). Diabaikan
## kalau hunt so jalan.
func pulse_threat(amount: float) -> void:
	if hunt_active:
		return
	value = clampf(value + amount, 0.0, 100.0)
	_update_state()


## Jam tersembunyi tetap. Threat cuma ngubah suasana, bukan waktunya.
func hunt_time() -> float:
	return HUNT_TIME


func is_stalking() -> bool:
	return state >= State.STALKING


func _process(delta: float) -> void:
	if not GameClock.running or hunt_active:
		return

	var gain: float = (float(ZONE_RATES.get(current_zone, 0.0)) + noise_rate) * stealth_multiplier
	if current_zone <= 2:
		gain -= SHALLOW_DECAY
	else:
		gain = maxf(gain, 0.0)

	value = clampf(value + gain * delta, 0.0, 100.0)
	_update_state()

	var now := GameClock.elapsed

	# Kasih tanda sedikit sebelum jam tersembunyi habis.
	if not warning_sent and now >= HUNT_TIME - WARNING_LEAD:
		warning_sent = true

	if now >= HUNT_TIME:
		_begin_hunt()


func _trigger_deep_hunt() -> void:
	if hunt_active:
		return
	warning_sent = true
	_begin_hunt()


func _update_state() -> void:
	var next := State.CALM
	if value >= 50.0:
		next = State.STALKING
	elif value >= 25.0:
		next = State.SIGNS
	state = next


func _begin_hunt() -> void:
	if hunt_active:
		return
	hunt_active = true
	warning_sent = true
	value = 100.0
	state = State.ATTACK
	hunt_started.emit()


## Helper debug buat F4.
func force_hunt() -> void:
	if hunt_active:
		return
	warning_sent = true
	_begin_hunt()
