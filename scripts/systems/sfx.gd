extends Node
## SFX prosedural: semua suara efek dibikin di kode, tanpa BGM atau loop ambient.

const MIX_RATE := 22050
const POOL_SIZE := 16

var _streams: Dictionary = {}
var _builders: Dictionary = {}
var _thread: Thread = null
var _players: Array[AudioStreamPlayer] = []
var _world_players: Array[AudioStreamPlayer2D] = []
var _next_player := 0
var _next_world := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_bus()
	_create_pools()
	_register_builders()
	_thread = Thread.new()
	_thread.start(_build_all)
	set_process(true)


func _exit_tree() -> void:
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null


func _process(_delta: float) -> void:
	if _thread == null or _thread.is_alive():
		return
	var built: Dictionary = _thread.wait_to_finish()
	_thread = null
	for key in built.keys():
		if not _streams.has(key):
			_streams[key] = built[key]
	set_process(false)


func play(sound: StringName, pitch := 1.0, volume_db := -4.0) -> void:
	var stream := _stream_for(sound)
	if stream == null:
		return
	var player := _players[_next_player]
	_next_player = (_next_player + 1) % _players.size()
	player.stop()
	player.stream = stream
	player.pitch_scale = clampf(pitch, 0.4, 2.4)
	player.volume_db = volume_db
	player.play()


func play_at(sound: StringName, world_position: Vector2, pitch := 1.0, volume_db := -2.0) -> void:
	var stream := _stream_for(sound)
	if stream == null:
		return
	var player := _world_players[_next_world]
	_next_world = (_next_world + 1) % _world_players.size()
	player.stop()
	player.global_position = world_position
	player.stream = stream
	player.pitch_scale = clampf(pitch, 0.4, 2.4)
	player.volume_db = volume_db
	player.play()


func _stream_for(sound: StringName) -> AudioStream:
	var key := String(sound)
	if _streams.has(key):
		return _streams[key] as AudioStream
	var builder: Callable = _builders.get(key, Callable())
	if not builder.is_valid():
		return null
	var built: AudioStream = builder.call()
	_streams[key] = built
	return built


func _build_all() -> Dictionary:
	var built: Dictionary = {}
	for key in _builders.keys():
		var builder: Callable = _builders[key]
		built[key] = builder.call()
	return built


func _setup_bus() -> void:
	var index := AudioServer.get_bus_index("SFX")
	if index == -1:
		AudioServer.add_bus()
		index = AudioServer.bus_count - 1
		AudioServer.set_bus_name(index, "SFX")
		AudioServer.set_bus_send(index, "Master")
	if AudioServer.get_bus_effect_count(index) > 0:
		return
	var lowpass := AudioEffectLowPassFilter.new()
	lowpass.cutoff_hz = 2600.0
	lowpass.resonance = 0.3
	AudioServer.add_bus_effect(index, lowpass)
	var reverb := AudioEffectReverb.new()
	reverb.room_size = 0.68
	reverb.damping = 0.55
	reverb.wet = 0.16
	reverb.dry = 0.94
	reverb.predelay_msec = 22.0
	reverb.predelay_feedback = 0.2
	reverb.hipass = 0.12
	reverb.spread = 1.0
	AudioServer.add_bus_effect(index, reverb)


func _create_pools() -> void:
	for _i in range(POOL_SIZE):
		var player := AudioStreamPlayer.new()
		player.bus = "SFX"
		add_child(player)
		_players.append(player)
	for _i in range(POOL_SIZE):
		var world_player := AudioStreamPlayer2D.new()
		world_player.bus = "SFX"
		world_player.max_distance = 4200.0
		world_player.attenuation = 0.55
		world_player.panning_strength = 0.75
		add_child(world_player)
		_world_players.append(world_player)


func _register_builders() -> void:
	_builders = {
		"ui_click": Callable(self, "_build_ui_click"),
		"ui_open": Callable(self, "_build_ui_open"),
		"ui_close": Callable(self, "_build_ui_close"),
		"dialogue": Callable(self, "_build_dialogue"),
		"light_click": Callable(self, "_build_light_click"),
		"buy": Callable(self, "_build_buy"),
		"deny": Callable(self, "_build_deny"),
		"swim_stroke": Callable(self, "_build_swim_stroke"),
		"splash": Callable(self, "_build_splash"),
		"spear_fire": Callable(self, "_build_spear_fire"),
		"fish_hook": Callable(self, "_build_fish_hook"),
		"reel_click": Callable(self, "_build_reel_click"),
		"fish_catch": Callable(self, "_build_fish_catch"),
		"deposit": Callable(self, "_build_deposit"),
		"player_hurt": Callable(self, "_build_player_hurt"),
		"oxygen_low": Callable(self, "_build_oxygen_low"),
		"heartbeat": Callable(self, "_build_heartbeat"),
		"radio": Callable(self, "_build_radio"),
		"boat_engine": Callable(self, "_build_boat_engine"),
		"boat_escape": Callable(self, "_build_boat_escape"),
		"rope_creak": Callable(self, "_build_rope_creak"),
		"monster_roar": Callable(self, "_build_monster_roar"),
		"monster_growl": Callable(self, "_build_monster_growl"),
		"fish_dash": Callable(self, "_build_fish_dash"),
		"surface_breath": Callable(self, "_build_surface_breath"),
		"night_fall": Callable(self, "_build_night_fall"),
		"ending_good": Callable(self, "_build_ending_good"),
		"ending_not_enough": Callable(self, "_build_ending_not_enough"),
		"ending_eaten": Callable(self, "_build_ending_eaten"),
	}


# --- Alat synth ---

func _buffer(duration: float) -> PackedFloat32Array:
	var buffer := PackedFloat32Array()
	buffer.resize(maxi(1, int(ceil(duration * MIX_RATE))))
	buffer.fill(0.0)
	return buffer


func _add_sweep(
	buffer: PackedFloat32Array,
	start: float,
	duration: float,
	f_start: float,
	f_end: float,
	amp: float,
	attack_frac := 0.05,
	release_frac := 0.3,
	phase := 0.0
) -> void:
	var total := buffer.size()
	var offset := int(start * MIX_RATE)
	if offset < 0 or offset >= total:
		return
	var count := mini(int(duration * MIX_RATE), total - offset)
	if count <= 0:
		return
	var current_phase := phase
	var denom := float(maxi(count - 1, 1))
	var f0 := maxf(f_start, 1.0)
	var f1 := maxf(f_end, 1.0)
	for i in range(count):
		var t := float(i) / denom
		var freq := f0 * pow(f1 / f0, t)
		current_phase += TAU * freq / float(MIX_RATE)
		var env := 1.0
		if attack_frac > 0.0001 and t < attack_frac:
			env = sin(0.5 * PI * t / attack_frac)
		if release_frac > 0.0001 and t > 1.0 - release_frac:
			env *= sin(0.5 * PI * (1.0 - t) / release_frac)
		buffer[offset + i] += sin(current_phase) * env * amp


func _add_thump(
	buffer: PackedFloat32Array,
	start: float,
	duration: float,
	f_start: float,
	f_end: float,
	amp: float,
	pitch_tau: float,
	amp_tau: float,
	attack := 0.003,
	phase := 0.0
) -> void:
	var total := buffer.size()
	var offset := int(start * MIX_RATE)
	if offset < 0 or offset >= total:
		return
	var count := mini(int(duration * MIX_RATE), total - offset)
	if count <= 0:
		return
	var current_phase := phase
	var safe_pitch := maxf(pitch_tau, 0.0001)
	var safe_amp := maxf(amp_tau, 0.0001)
	var safe_attack := maxf(attack, 0.0001)
	for i in range(count):
		var t := float(i) / float(MIX_RATE)
		var freq := f_end + (f_start - f_end) * exp(-t / safe_pitch)
		current_phase += TAU * freq / float(MIX_RATE)
		var env := (1.0 - exp(-t / safe_attack)) * exp(-t / safe_amp)
		var tail := clampf((duration - t) / 0.004, 0.0, 1.0)
		buffer[offset + i] += sin(current_phase) * env * tail * amp


func _add_noise(
	buffer: PackedFloat32Array,
	start: float,
	duration: float,
	amp: float,
	lp_start: float,
	lp_end: float,
	attack_frac: float,
	decay_power: float,
	rng: RandomNumberGenerator,
	hp_coeff := 0.0
) -> void:
	var total := buffer.size()
	var offset := int(start * MIX_RATE)
	if offset < 0 or offset >= total:
		return
	var count := mini(int(duration * MIX_RATE), total - offset)
	if count <= 0:
		return
	var denom := float(maxi(count - 1, 1))
	var lp := 0.0
	var hp_state := 0.0
	for i in range(count):
		var t := float(i) / denom
		var white := rng.randf_range(-1.0, 1.0)
		lp += (white - lp) * lerpf(lp_start, lp_end, t)
		var sample := lp
		if hp_coeff > 0.0:
			hp_state += (sample - hp_state) * hp_coeff
			sample -= hp_state
		var env := 1.0
		if attack_frac > 0.0001 and t < attack_frac:
			env = sin(0.5 * PI * t / attack_frac)
		if decay_power > 0.0:
			var tail_t := clampf((t - attack_frac) / maxf(1.0 - attack_frac, 0.0001), 0.0, 1.0)
			env *= pow(1.0 - tail_t, decay_power)
		buffer[offset + i] += sample * env * amp


func _add_noise_swell(
	buffer: PackedFloat32Array,
	start: float,
	duration: float,
	amp: float,
	lp_start: float,
	lp_peak: float,
	lp_end: float,
	attack_frac: float,
	release_frac: float,
	rng: RandomNumberGenerator,
	hp_coeff := 0.0
) -> void:
	var total := buffer.size()
	var offset := int(start * MIX_RATE)
	if offset < 0 or offset >= total:
		return
	var count := mini(int(duration * MIX_RATE), total - offset)
	if count <= 0:
		return
	var denom := float(maxi(count - 1, 1))
	var lp := 0.0
	var hp_state := 0.0
	for i in range(count):
		var t := float(i) / denom
		var white := rng.randf_range(-1.0, 1.0)
		var coeff := lerpf(lp_start, lp_peak, t * 2.0)
		if t > 0.5:
			coeff = lerpf(lp_peak, lp_end, (t - 0.5) * 2.0)
		lp += (white - lp) * coeff
		var sample := lp
		if hp_coeff > 0.0:
			hp_state += (sample - hp_state) * hp_coeff
			sample -= hp_state
		var env := 1.0
		if attack_frac > 0.0001 and t < attack_frac:
			env = sin(0.5 * PI * t / attack_frac)
		if release_frac > 0.0001 and t > 1.0 - release_frac:
			env *= sin(0.5 * PI * (1.0 - t) / release_frac)
		buffer[offset + i] += sample * env * amp


func _add_bubble(
	buffer: PackedFloat32Array,
	start: float,
	duration: float,
	f_start: float,
	f_end: float,
	amp: float
) -> void:
	var total := buffer.size()
	var offset := int(start * MIX_RATE)
	if offset < 0 or offset >= total:
		return
	var count := mini(int(duration * MIX_RATE), total - offset)
	if count <= 0:
		return
	var phase := 0.0
	var denom := float(maxi(count - 1, 1))
	var f0 := maxf(f_start, 1.0)
	var f1 := maxf(f_end, 1.0)
	for i in range(count):
		var t := float(i) / denom
		phase += TAU * f0 * pow(f1 / f0, t) / float(MIX_RATE)
		var env := sin(PI * pow(t, 0.55))
		buffer[offset + i] += (sin(phase) + 0.22 * sin(phase * 2.0)) * env * amp


func _add_growl_layer(
	buffer: PackedFloat32Array,
	start: float,
	duration: float,
	f_low: float,
	f_peak: float,
	f_fall: float,
	rough_hz: float,
	amp: float,
	rng: RandomNumberGenerator
) -> void:
	var total := buffer.size()
	var offset := int(start * MIX_RATE)
	if offset < 0 or offset >= total:
		return
	var count := mini(int(duration * MIX_RATE), total - offset)
	if count <= 0:
		return
	var denom := float(maxi(count - 1, 1))
	var phase := 0.0
	var mod_phase := 0.0
	var lp := 0.0
	var lp2 := 0.0
	for i in range(count):
		var t := float(i) / denom
		var freq: float
		if t < 0.38:
			freq = f_low * pow(f_peak / f_low, smoothstep(0.0, 1.0, t / 0.38))
		else:
			freq = f_peak * pow(f_fall / f_peak, smoothstep(0.0, 1.0, (t - 0.38) / 0.62))
		phase += TAU * freq / float(MIX_RATE)
		mod_phase += TAU * rough_hz * (1.0 - 0.16 * t) / float(MIX_RATE)
		var rough := 0.38 + 0.62 * (0.5 + 0.5 * sin(mod_phase))
		var white := rng.randf_range(-1.0, 1.0)
		lp += (white - lp) * (0.06 + 0.05 * (1.0 - t))
		lp2 += (lp - lp2) * 0.16
		var carrier := sin(phase) + 0.38 * sin(phase * 2.0 + 0.6) * rough + 0.2 * sin(phase * 3.0 + 1.1)
		var throat := lp2 * 2.2
		var env := 1.0
		if t < 0.16:
			env = sin(0.5 * PI * t / 0.16)
		if t > 0.55:
			env *= pow(1.0 - (t - 0.55) / 0.45, 1.3)
		buffer[offset + i] += (carrier * 0.42 + throat) * rough * env * amp


func _add_gull_call(
	buffer: PackedFloat32Array,
	start: float,
	duration: float,
	f_high: float,
	f_low: float,
	amp: float
) -> void:
	var total := buffer.size()
	var offset := int(start * MIX_RATE)
	if offset < 0 or offset >= total:
		return
	var count := mini(int(duration * MIX_RATE), total - offset)
	if count <= 0:
		return
	var denom := float(maxi(count - 1, 1))
	var phase := 0.0
	for i in range(count):
		var t := float(i) / denom
		var base := f_high * pow(f_low / f_high, smoothstep(0.0, 1.0, t))
		var freq := base * (1.0 + 0.025 * sin(TAU * 26.0 * duration * t))
		phase += TAU * freq / float(MIX_RATE)
		var env := sin(PI * pow(t, 0.7))
		buffer[offset + i] += (
			sin(phase) * 0.75 + sin(phase * 2.0) * 0.25 + sin(phase * 3.0) * 0.08
		) * env * amp


func _add_engine(
	buffer: PackedFloat32Array,
	duration: float,
	rate_start: float,
	rate_end: float,
	progress_frac: float,
	fade_in_s: float,
	fade_out_s: float,
	rng: RandomNumberGenerator
) -> void:
	var count := mini(int(duration * MIX_RATE), buffer.size())
	var phase := 0.0
	var lp_a := 0.0
	var lp_b := 0.0
	var lp_c := 0.0
	for i in range(count):
		var t := float(i) / float(MIX_RATE)
		var x := clampf(t / maxf(duration, 0.001), 0.0, 1.0)
		var rate := lerpf(rate_start, rate_end, smoothstep(0.0, progress_frac, x))
		phase += rate / float(MIX_RATE)
		var beat: float = phase - floorf(phase)
		var puff := exp(-beat * 6.0)
		var white := rng.randf_range(-1.0, 1.0)
		lp_a += (white - lp_a) * 0.06
		lp_b += (lp_a - lp_b) * 0.04
		lp_c += (white - lp_c) * 0.012
		var chug := sin(TAU * phase * 3.0) * puff * 0.42
		chug += sin(TAU * phase * 1.5) * 0.15
		chug += lp_b * (1.4 + 2.6 * puff)
		chug += lp_c * 2.0
		var env := smoothstep(0.0, fade_in_s, t) * smoothstep(0.0, fade_out_s, duration - t)
		env *= 0.88 + 0.12 * sin(t * 7.3 + 0.5)
		buffer[i] += chug * env


func _wav(buffer: PackedFloat32Array, peak := 0.86, fade_ms := 3.0) -> AudioStreamWAV:
	var count := buffer.size()
	var mean := 0.0
	for i in range(count):
		mean += buffer[i]
	mean /= float(maxi(count, 1))
	var top := 0.0
	for i in range(count):
		var value := buffer[i] - mean
		buffer[i] = value
		if absf(value) > top:
			top = absf(value)
	var fade_in := clampi(int(0.0003 * MIX_RATE), 1, maxi(1, count / 2))
	for i in range(fade_in):
		buffer[i] *= float(i) / float(fade_in)
	var fade_out := clampi(int(fade_ms * 0.001 * MIX_RATE), 1, maxi(1, count / 2))
	for i in range(fade_out):
		buffer[count - 1 - i] *= float(i) / float(fade_out)
	var scale := peak / maxf(top, 0.0001)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in range(count):
		var sample := clampf(buffer[i] * scale, -1.0, 1.0)
		data.encode_s16(i * 2, int(round(sample * 32767.0)))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = data
	return wav


# --- Pembuat suara ---

func _build_ui_click() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 101
	var buf := _buffer(0.09)
	_add_noise(buf, 0.0, 0.028, 1.8, 0.8, 0.5, 0.05, 3.2, rng)
	_add_thump(buf, 0.0, 0.055, 1900.0, 900.0, 0.45, 0.008, 0.012, 0.001)
	_add_thump(buf, 0.0, 0.07, 210.0, 95.0, 0.35, 0.012, 0.024, 0.002)
	return _wav(buf, 0.8)


func _build_ui_open() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 102
	var buf := _buffer(0.25)
	_add_thump(buf, 0.0, 0.05, 520.0, 260.0, 0.4, 0.012, 0.016, 0.002)
	_add_noise_swell(buf, 0.015, 0.2, 2.4, 0.04, 0.26, 0.08, 0.08, 0.32, rng)
	_add_thump(buf, 0.05, 0.08, 330.0, 190.0, 0.25, 0.02, 0.03, 0.004)
	return _wav(buf, 0.78)


func _build_ui_close() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 103
	var buf := _buffer(0.21)
	_add_noise_swell(buf, 0.0, 0.17, 2.2, 0.22, 0.12, 0.04, 0.05, 0.45, rng)
	_add_thump(buf, 0.12, 0.07, 240.0, 120.0, 0.35, 0.015, 0.022, 0.002)
	return _wav(buf, 0.75)


func _build_dialogue() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 104
	var buf := _buffer(0.09)
	_add_noise(buf, 0.0, 0.022, 1.2, 0.6, 0.45, 0.02, 3.0, rng)
	_add_thump(buf, 0.0, 0.07, 900.0, 600.0, 0.32, 0.008, 0.014, 0.001)
	_add_thump(buf, 0.0, 0.07, 180.0, 110.0, 0.2, 0.01, 0.02, 0.002)
	return _wav(buf, 0.68)


func _build_light_click() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 105
	var buf := _buffer(0.085)
	_add_noise(buf, 0.0, 0.015, 1.7, 0.85, 0.55, 0.02, 3.2, rng)
	_add_thump(buf, 0.0, 0.035, 2800.0, 2200.0, 0.5, 0.004, 0.006, 0.0005)
	_add_thump(buf, 0.012, 0.05, 1500.0, 900.0, 0.3, 0.006, 0.012, 0.0008)
	return _wav(buf, 0.7)


func _build_buy() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 106
	var buf := _buffer(0.62)
	_add_noise(buf, 0.0, 0.02, 1.8, 0.8, 0.5, 0.02, 3.0, rng)
	_add_thump(buf, 0.0, 0.06, 2100.0, 1600.0, 0.35, 0.005, 0.012, 0.001)
	_add_noise(buf, 0.085, 0.02, 1.5, 0.8, 0.5, 0.02, 3.0, rng)
	_add_thump(buf, 0.085, 0.06, 1700.0, 1200.0, 0.3, 0.005, 0.013, 0.001)
	_add_thump(buf, 0.18, 0.18, 150.0, 65.0, 0.6, 0.025, 0.055, 0.004)
	_add_noise(buf, 0.18, 0.12, 2.0, 0.22, 0.07, 0.01, 2.4, rng)
	_add_sweep(buf, 0.2, 0.3, 300.0, 430.0, 0.16, 0.1, 0.5)
	_add_bubble(buf, 0.28, 0.07, 620.0, 900.0, 0.12)
	return _wav(buf, 0.82)


func _build_deny() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 107
	var buf := _buffer(0.32)
	_add_thump(buf, 0.0, 0.18, 170.0, 85.0, 0.65, 0.02, 0.045, 0.003)
	_add_noise(buf, 0.0, 0.08, 1.5, 0.18, 0.08, 0.01, 2.5, rng)
	_add_thump(buf, 0.12, 0.16, 145.0, 75.0, 0.55, 0.02, 0.045, 0.003)
	_add_noise(buf, 0.12, 0.07, 1.3, 0.18, 0.08, 0.01, 2.5, rng)
	return _wav(buf, 0.82)


func _build_swim_stroke() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 201
	var buf := _buffer(0.46)
	# Kibasan air pelan, tanpa dentum berat.
	_add_noise_swell(buf, 0.0, 0.42, 2.0, 0.02, 0.12, 0.035, 0.2, 0.5, rng, 0.05)
	_add_noise(buf, 0.03, 0.2, 1.1, 0.34, 0.08, 0.1, 1.8, rng, 0.06)
	_add_noise(buf, 0.16, 0.16, 0.7, 0.2, 0.07, 0.12, 1.6, rng, 0.08)
	# Gelembung bloop yang naik pelan.
	_add_bubble(buf, 0.05, 0.12, 160.0, 340.0, 0.34)
	_add_bubble(buf, 0.12, 0.075, 260.0, 540.0, 0.18)
	_add_bubble(buf, 0.19, 0.06, 380.0, 720.0, 0.11)
	_add_bubble(buf, 0.265, 0.055, 300.0, 600.0, 0.08)
	_add_bubble(buf, 0.335, 0.045, 420.0, 780.0, 0.05)
	return _wav(buf, 0.62, 5.0)


func _build_splash() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 202
	var buf := _buffer(0.86)
	_add_noise(buf, 0.0, 0.34, 2.6, 0.36, 0.09, 0.025, 2.3, rng, 0.04)
	_add_noise_swell(buf, 0.04, 0.7, 1.5, 0.04, 0.11, 0.025, 0.12, 0.55, rng, 0.05)
	_add_noise(buf, 0.18, 0.3, 1.8, 0.24, 0.06, 0.04, 1.9, rng, 0.07)
	_add_thump(buf, 0.0, 0.28, 112.0, 52.0, 0.24, 0.04, 0.09, 0.008)
	_add_bubble(buf, 0.05, 0.13, 170.0, 360.0, 0.24)
	_add_bubble(buf, 0.11, 0.08, 330.0, 640.0, 0.15)
	_add_bubble(buf, 0.2, 0.07, 430.0, 780.0, 0.12)
	_add_bubble(buf, 0.3, 0.06, 620.0, 1000.0, 0.09)
	_add_bubble(buf, 0.4, 0.075, 350.0, 620.0, 0.08)
	_add_bubble(buf, 0.54, 0.06, 480.0, 800.0, 0.05)
	return _wav(buf, 0.82, 4.0)


func _build_spear_fire() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 203
	var buf := _buffer(0.5)
	_add_noise(buf, 0.0, 0.024, 2.0, 0.75, 0.5, 0.02, 3.0, rng)
	_add_thump(buf, 0.0, 0.06, 2200.0, 1200.0, 0.42, 0.004, 0.01, 0.0008)
	_add_thump(buf, 0.0, 0.25, 190.0, 78.0, 0.7, 0.025, 0.05, 0.003)
	_add_noise(buf, 0.004, 0.3, 2.8, 0.32, 0.04, 0.015, 2.5, rng)
	_add_noise_swell(buf, 0.04, 0.36, 1.7, 0.04, 0.26, 0.05, 0.18, 0.45, rng)
	_add_sweep(buf, 0.04, 0.26, 360.0, 170.0, 0.12, 0.05, 0.6)
	_add_bubble(buf, 0.1, 0.055, 340.0, 620.0, 0.09)
	_add_bubble(buf, 0.17, 0.05, 460.0, 780.0, 0.07)
	_add_bubble(buf, 0.24, 0.06, 300.0, 560.0, 0.05)
	return _wav(buf, 0.92)


func _build_fish_hook() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 204
	var buf := _buffer(0.44)
	_add_thump(buf, 0.0, 0.22, 210.0, 82.0, 0.7, 0.02, 0.055, 0.003)
	_add_noise(buf, 0.0, 0.09, 2.2, 0.22, 0.08, 0.01, 2.2, rng)
	_add_thump(buf, 0.0, 0.08, 1600.0, 1050.0, 0.26, 0.006, 0.018, 0.001)
	_add_sweep(buf, 0.015, 0.25, 470.0, 760.0, 0.22, 0.03, 0.7)
	_add_sweep(buf, 0.015, 0.2, 940.0, 1320.0, 0.08, 0.03, 0.75)
	_add_bubble(buf, 0.07, 0.05, 480.0, 820.0, 0.09)
	_add_bubble(buf, 0.17, 0.05, 390.0, 680.0, 0.06)
	return _wav(buf, 0.86)


func _build_reel_click() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 205
	var buf := _buffer(0.075)
	_add_noise(buf, 0.0, 0.016, 1.8, 0.85, 0.5, 0.02, 3.2, rng)
	_add_thump(buf, 0.0, 0.06, 1900.0, 1350.0, 0.55, 0.004, 0.008, 0.0006)
	_add_thump(buf, 0.0, 0.06, 940.0, 680.0, 0.3, 0.007, 0.014, 0.0008)
	_add_thump(buf, 0.0, 0.05, 230.0, 140.0, 0.22, 0.01, 0.02, 0.002)
	return _wav(buf, 0.76)


func _build_fish_catch() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 206
	var buf := _buffer(0.58)
	_add_thump(buf, 0.0, 0.25, 165.0, 72.0, 0.55, 0.03, 0.065, 0.004)
	_add_noise(buf, 0.0, 0.12, 2.4, 0.3, 0.1, 0.015, 2.2, rng)
	_add_noise(buf, 0.09, 0.2, 1.9, 0.24, 0.08, 0.06, 1.8, rng)
	_add_noise(buf, 0.22, 0.12, 1.3, 0.16, 0.06, 0.04, 1.6, rng)
	_add_bubble(buf, 0.03, 0.06, 420.0, 760.0, 0.13)
	_add_bubble(buf, 0.11, 0.05, 560.0, 900.0, 0.1)
	_add_bubble(buf, 0.2, 0.07, 350.0, 640.0, 0.09)
	_add_bubble(buf, 0.31, 0.06, 480.0, 820.0, 0.07)
	_add_bubble(buf, 0.4, 0.05, 620.0, 980.0, 0.045)
	return _wav(buf, 0.86)


func _build_deposit() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 207
	var buf := _buffer(0.78)
	_add_noise(buf, 0.0, 0.16, 2.2, 0.28, 0.09, 0.02, 2.1, rng)
	_add_thump(buf, 0.0, 0.2, 150.0, 62.0, 0.45, 0.025, 0.05, 0.004)
	_add_noise(buf, 0.05, 0.12, 1.1, 0.18, 0.06, 0.04, 1.5, rng)
	_add_thump(buf, 0.16, 0.25, 2640.0, 2600.0, 0.26, 0.004, 0.045, 0.0008)
	_add_thump(buf, 0.16, 0.2, 3970.0, 3950.0, 0.15, 0.004, 0.03, 0.0008)
	_add_thump(buf, 0.225, 0.23, 3120.0, 3100.0, 0.21, 0.004, 0.04, 0.0008)
	_add_thump(buf, 0.225, 0.18, 4680.0, 4660.0, 0.12, 0.004, 0.028, 0.0008)
	_add_thump(buf, 0.31, 0.22, 2360.0, 2340.0, 0.17, 0.004, 0.045, 0.0008)
	_add_thump(buf, 0.31, 0.18, 3520.0, 3500.0, 0.1, 0.004, 0.03, 0.0008)
	_add_bubble(buf, 0.38, 0.05, 450.0, 720.0, 0.05)
	return _wav(buf, 0.86)


func _build_player_hurt() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 208
	var buf := _buffer(0.68)
	_add_thump(buf, 0.0, 0.38, 135.0, 42.0, 0.9, 0.055, 0.1, 0.004)
	_add_noise(buf, 0.0, 0.14, 2.6, 0.26, 0.07, 0.006, 2.3, rng)
	_add_sweep(buf, 0.01, 0.2, 210.0, 105.0, 0.32, 0.06, 0.6)
	_add_noise_swell(buf, 0.05, 0.45, 2.0, 0.08, 0.22, 0.06, 0.1, 0.55, rng)
	_add_bubble(buf, 0.08, 0.06, 390.0, 720.0, 0.12)
	_add_bubble(buf, 0.16, 0.05, 520.0, 880.0, 0.1)
	_add_bubble(buf, 0.25, 0.07, 330.0, 620.0, 0.085)
	_add_bubble(buf, 0.35, 0.06, 460.0, 790.0, 0.06)
	return _wav(buf, 0.94)


func _build_oxygen_low() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 209
	var buf := _buffer(0.72)
	_add_noise_swell(buf, 0.0, 0.5, 1.3, 0.12, 0.3, 0.1, 0.03, 0.5, rng)
	_add_sweep(buf, 0.03, 0.14, 1040.0, 1020.0, 0.34, 0.08, 0.3)
	_add_sweep(buf, 0.03, 0.14, 2080.0, 2040.0, 0.05, 0.08, 0.3)
	_add_sweep(buf, 0.2, 0.16, 1040.0, 1010.0, 0.3, 0.08, 0.35)
	_add_sweep(buf, 0.2, 0.16, 2080.0, 2020.0, 0.045, 0.08, 0.35)
	_add_bubble(buf, 0.4, 0.06, 380.0, 700.0, 0.07)
	return _wav(buf, 0.8)


func _build_heartbeat() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 210
	var buf := _buffer(0.68)
	_add_thump(buf, 0.0, 0.24, 82.0, 43.0, 0.88, 0.03, 0.075, 0.008)
	_add_thump(buf, 0.16, 0.24, 72.0, 38.0, 0.62, 0.03, 0.07, 0.01)
	_add_noise_swell(buf, 0.0, 0.6, 1.4, 0.012, 0.035, 0.02, 0.12, 0.5, rng)
	_add_noise(buf, 0.0, 0.15, 1.0, 0.05, 0.03, 0.02, 2.0, rng)
	_add_noise(buf, 0.16, 0.15, 0.8, 0.05, 0.03, 0.02, 2.0, rng)
	return _wav(buf, 0.9)


func _build_radio() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 211
	var buf := _buffer(0.38)
	_add_noise(buf, 0.0, 0.28, 2.2, 0.55, 0.28, 0.08, 1.3, rng, 0.06)
	_add_noise(buf, 0.0, 0.04, 1.8, 0.7, 0.5, 0.05, 2.5, rng)
	_add_thump(buf, 0.0, 0.04, 1700.0, 1100.0, 0.35, 0.003, 0.008, 0.0005)
	_add_noise(buf, 0.07, 0.015, 1.4, 0.6, 0.4, 0.1, 2.5, rng)
	_add_noise(buf, 0.13, 0.018, 1.2, 0.6, 0.4, 0.1, 2.5, rng)
	_add_noise(buf, 0.19, 0.012, 1.4, 0.6, 0.4, 0.1, 2.5, rng)
	_add_noise(buf, 0.27, 0.025, 1.6, 0.5, 0.3, 0.05, 2.5, rng)
	_add_thump(buf, 0.28, 0.04, 1300.0, 900.0, 0.3, 0.004, 0.01, 0.0005)
	return _wav(buf, 0.78)


func _build_boat_engine() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 212
	var buf := _buffer(2.4)
	_add_engine(buf, 2.4, 23.0, 13.0, 0.85, 0.22, 0.6, rng)
	_add_noise_swell(buf, 0.0, 2.3, 0.7, 0.02, 0.04, 0.02, 0.18, 0.4, rng)
	return _wav(buf, 0.86)


func _build_boat_escape() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 213
	var buf := _buffer(2.7)
	_add_engine(buf, 2.7, 14.0, 40.0, 0.55, 0.12, 0.7, rng)
	_add_noise_swell(buf, 0.7, 1.9, 2.4, 0.04, 0.24, 0.1, 0.25, 0.5, rng)
	_add_noise_swell(buf, 0.0, 2.6, 0.8, 0.02, 0.06, 0.02, 0.15, 0.4, rng)
	return _wav(buf, 0.9)


func _build_rope_creak() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 214
	var buf := _buffer(0.82)
	var count := buf.size()
	var denom := float(maxi(count - 1, 1))
	var phase := 0.0
	var lp := 0.0
	for i in range(count):
		var t := float(i) / denom
		var freq := lerpf(105.0, 160.0, t) + 16.0 * sin(TAU * 8.5 * t)
		phase += TAU * freq / float(MIX_RATE)
		var white := rng.randf_range(-1.0, 1.0)
		lp += (white - lp) * 0.1
		var slip := 0.25 + 0.75 * (0.5 + 0.5 * sin(TAU * 7.5 * t + 0.6))
		var env := pow(sin(PI * t), 0.8)
		buf[i] += (sin(phase) * 0.34 + sin(phase * 2.0 + 0.4) * 0.14 + lp * 1.5) * slip * env
	return _wav(buf, 0.72)


func _build_monster_roar() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 215
	var buf := _buffer(2.4)
	_add_noise_swell(buf, 0.0, 2.35, 3.4, 0.02, 0.03, 0.014, 0.12, 0.55, rng)
	_add_growl_layer(buf, 0.14, 1.85, 52.0, 92.0, 40.0, 30.0, 0.8, rng)
	_add_growl_layer(buf, 0.22, 1.7, 28.0, 50.0, 22.0, 15.0, 0.7, rng)
	_add_noise_swell(buf, 0.12, 1.9, 1.3, 0.04, 0.13, 0.05, 0.16, 0.5, rng)
	_add_sweep(buf, 0.1, 1.0, 28.0, 54.0, 0.28, 0.3, 0.35)
	_add_sweep(buf, 1.0, 1.1, 54.0, 27.0, 0.28, 0.05, 0.7)
	_add_bubble(buf, 0.1, 0.08, 300.0, 520.0, 0.06)
	_add_bubble(buf, 0.35, 0.06, 260.0, 460.0, 0.05)
	_add_bubble(buf, 0.95, 0.07, 280.0, 500.0, 0.055)
	return _wav(buf, 0.95, 8.0)


func _build_monster_growl() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 216
	var buf := _buffer(1.55)
	_add_noise_swell(buf, 0.0, 1.5, 2.8, 0.018, 0.03, 0.012, 0.1, 0.5, rng)
	_add_growl_layer(buf, 0.06, 1.3, 34.0, 58.0, 25.0, 19.0, 0.82, rng)
	_add_noise_swell(buf, 0.05, 1.2, 0.9, 0.035, 0.11, 0.04, 0.15, 0.55, rng)
	_add_sweep(buf, 0.05, 0.9, 30.0, 46.0, 0.24, 0.25, 0.45)
	_add_bubble(buf, 0.25, 0.06, 290.0, 500.0, 0.05)
	return _wav(buf, 0.9, 6.0)


func _build_fish_dash() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 217
	var buf := _buffer(0.32)
	_add_noise_swell(buf, 0.0, 0.28, 2.0, 0.03, 0.2, 0.04, 0.18, 0.45, rng)
	_add_thump(buf, 0.02, 0.16, 105.0, 55.0, 0.28, 0.03, 0.06, 0.01)
	_add_bubble(buf, 0.12, 0.05, 420.0, 760.0, 0.07)
	return _wav(buf, 0.78)


func _build_surface_breath() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 218
	var buf := _buffer(0.92)
	_add_noise_swell(buf, 0.02, 0.34, 1.8, 0.16, 0.45, 0.08, 0.08, 0.55, rng, 0.06)
	_add_noise_swell(buf, 0.36, 0.48, 2.1, 0.07, 0.2, 0.05, 0.05, 0.3, rng)
	_add_bubble(buf, 0.4, 0.06, 480.0, 820.0, 0.1)
	_add_bubble(buf, 0.47, 0.05, 620.0, 980.0, 0.085)
	_add_bubble(buf, 0.55, 0.07, 360.0, 640.0, 0.075)
	_add_bubble(buf, 0.63, 0.05, 540.0, 860.0, 0.055)
	_add_bubble(buf, 0.71, 0.06, 410.0, 700.0, 0.04)
	return _wav(buf, 0.8)


func _build_night_fall() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 219
	var buf := _buffer(2.1)
	_add_noise_swell(buf, 0.0, 2.05, 4.0, 0.01, 0.02, 0.008, 0.35, 0.55, rng)
	_add_sweep(buf, 0.05, 1.9, 38.0, 27.0, 0.34, 0.3, 0.55)
	_add_noise_swell(buf, 0.1, 1.7, 0.9, 0.03, 0.09, 0.03, 0.18, 0.45, rng)
	_add_bubble(buf, 0.2, 0.07, 320.0, 560.0, 0.05)
	_add_bubble(buf, 0.52, 0.06, 390.0, 680.0, 0.04)
	return _wav(buf, 0.86, 6.0)


func _build_ending_good() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 301
	var buf := _buffer(2.25)
	_add_noise_swell(buf, 0.0, 2.15, 2.8, 0.035, 0.15, 0.035, 0.28, 0.55, rng)
	_add_noise_swell(buf, 0.25, 1.85, 1.5, 0.08, 0.22, 0.03, 0.12, 0.6, rng)
	_add_gull_call(buf, 0.45, 0.28, 1750.0, 1150.0, 0.09)
	_add_gull_call(buf, 0.82, 0.34, 1620.0, 1020.0, 0.075)
	_add_gull_call(buf, 1.32, 0.24, 1850.0, 1250.0, 0.055)
	return _wav(buf, 0.8, 5.0)


func _build_ending_not_enough() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 302
	var buf := _buffer(2.25)
	_add_noise_swell(buf, 0.0, 2.15, 1.8, 0.38, 0.32, 0.25, 0.18, 0.3, rng, 0.05)
	_add_noise_swell(buf, 0.0, 2.15, 2.5, 0.012, 0.018, 0.01, 0.2, 0.3, rng)
	for _i in range(26):
		var start := rng.randf_range(0.08, 1.9)
		var freq := rng.randf_range(900.0, 2300.0)
		var amp := rng.randf_range(0.06, 0.16)
		_add_thump(buf, start, rng.randf_range(0.025, 0.05), freq, freq * 0.72, amp, 0.008, 0.012, 0.0008)
	return _wav(buf, 0.76, 5.0)


func _build_ending_eaten() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 303
	var buf := _buffer(2.25)
	_add_thump(buf, 0.0, 0.5, 120.0, 34.0, 0.9, 0.07, 0.16, 0.004)
	_add_noise(buf, 0.0, 0.24, 2.8, 0.24, 0.05, 0.005, 2.2, rng)
	_add_growl_layer(buf, 0.0, 1.5, 46.0, 74.0, 25.0, 24.0, 0.72, rng)
	_add_noise_swell(buf, 0.0, 2.1, 3.4, 0.018, 0.03, 0.012, 0.08, 0.55, rng)
	_add_noise_swell(buf, 0.12, 1.8, 1.5, 0.05, 0.16, 0.04, 0.1, 0.55, rng)
	_add_bubble(buf, 0.3, 0.07, 330.0, 600.0, 0.09)
	_add_bubble(buf, 0.55, 0.05, 450.0, 780.0, 0.07)
	_add_bubble(buf, 0.86, 0.08, 300.0, 540.0, 0.07)
	_add_bubble(buf, 1.2, 0.06, 390.0, 690.0, 0.05)
	_add_bubble(buf, 1.55, 0.07, 280.0, 500.0, 0.04)
	return _wav(buf, 0.94, 6.0)
