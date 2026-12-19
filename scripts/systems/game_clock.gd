extends Node
## Jam tersembunyi: 1 detik asli = 1 menit game; 9:00 malam, 9:30 hunt.

signal phase_changed(phase: int)

enum Phase { NOON, NIGHT }

var NIGHT_TIME := 540.0
var NOON_HOUR := 12

var elapsed := 0.0
var running := false
var phase: int = Phase.NOON


func apply_tuning(tuning: GameTuning) -> void:
	if tuning == null:
		return
	NIGHT_TIME = tuning.night_time
	NOON_HOUR = tuning.noon_hour


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(true)


func reset_run() -> void:
	elapsed = 0.0
	running = false
	phase = Phase.NOON
	phase_changed.emit(phase)


func _process(delta: float) -> void:
	if not running:
		return
	elapsed += delta

	var new_phase := current_phase()
	if new_phase != phase:
		phase = new_phase
		phase_changed.emit(phase)


func current_phase() -> int:
	if Threat.hunt_active or elapsed >= NIGHT_TIME:
		return Phase.NIGHT
	return Phase.NOON


## Format jam 12:00 sampai 21:30; satu detik = satu menit game.
func clock_text() -> String:
	var total_minutes := NOON_HOUR * 60 + int(elapsed)
	var hour := (total_minutes / 60) % 24
	var minute := total_minutes % 60
	return "%02d:%02d" % [hour, minute]


func phase_name() -> String:
	match phase:
		Phase.NIGHT:
			return "night"
		_:
			return "noon"
