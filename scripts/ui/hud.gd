extends CanvasLayer
## Minimal HUD: no clock, no threat bar, no big health bar.
## Oxygen is a thin wrist gauge; the sky and the radio carry the time.
## Every label and panel now lives in scenes/ui/hud.tscn so it can be moved,
## restyled and retitled in the editor without touching this script.

signal intro_closed

const ZONE_NAMES := ["SHALLOWS", "REEF", "DROP-OFF", "ABYSS"]

var player: Node

@onready var _root: Control = $Root
@onready var _vignette: ColorRect = $Root/Vignette
@onready var _money_box: Control = $Root/MoneyBox
@onready var _money: Label = $Root/MoneyBox/Money
@onready var _target: Label = $Root/MoneyBox/Target
@onready var _belt: Label = $Root/MoneyBox/Belt
@onready var _depth_box: Control = $Root/DepthBox
@onready var _depth: Label = $Root/DepthBox/Depth
@onready var _zone: Label = $Root/DepthBox/Zone
@onready var _spear: Label = $Root/DepthBox/Spear
@onready var _prompt: Label = $Root/Prompt
@onready var _radio: Label = $Root/Radio
@onready var _warning: Label = $Root/Warning
@onready var _debug: Label = $Root/Debug
@onready var _intro_panel: Control = $Root/IntroPanel
@onready var _intro_body: Label = $Root/IntroPanel/Center/IntroBox/Body
@onready var _end_panel: Control = $Root/EndPanel
@onready var _end_title: Label = $Root/EndPanel/Center/EndBox/EndTitle
@onready var _end_body: Label = $Root/EndPanel/Center/EndBox/EndBody

var _gameplay: Array[Control] = []
var _vignette_mat: ShaderMaterial
var _started := false
var _ended := false
var _intro_open := true
var _radio_timer := 0.0
var _warning_timer := 0.0
var _debug_visible := false

var _radio_3 := false
var _radio_6 := false
var _radio_sunset := false
var _radio_target := false


func _ready() -> void:
	layer = 10
	_gameplay = [_money_box, _depth_box, _prompt, _radio, _warning]
	_vignette_mat = _vignette.material as ShaderMaterial
	set_gameplay_visible(false)


func setup(target_player: Node) -> void:
	player = target_player
	_intro_body.text = (
		"Raka's child needs surgery. The hospital bill is %s, due by morning.\n\n"
		% Economy.format_rp(Economy.TIER_ONE)
		+ "Noon is warm and blue. One dive. One boat. But the clock is hidden, "
		+ "the light drains at 9:00, and at 9:30 something comes up from the dark."
	)
	GameClock.phase_changed.connect(_on_phase_changed)
	Threat.hunt_warning.connect(_on_hunt_warning)
	Threat.hunt_started.connect(_on_hunt_started)
	Economy.target_reached.connect(_on_target_reached)
	Economy.money_changed.connect(_on_money_changed)
	if player != null and player.has_signal("spear_result"):
		player.spear_result.connect(_on_spear_result)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var key_event := event as InputEventKey
		if key_event.physical_keycode == KEY_F1:
			_debug_visible = not _debug_visible
			_debug.visible = _debug_visible
			get_viewport().set_input_as_handled()
			return
		if _ended and key_event.physical_keycode == KEY_R:
			get_tree().reload_current_scene()
			return

	if _intro_open:
		var start := false
		if event is InputEventMouseButton and event.pressed:
			start = true
		elif event is InputEventKey and event.pressed and not event.echo:
			var key_event := event as InputEventKey
			start = key_event.physical_keycode == KEY_ENTER or key_event.physical_keycode == KEY_SPACE
		if start:
			_intro_open = false
			_intro_panel.visible = false
			_started = true
			set_gameplay_visible(true)
			intro_closed.emit()
			get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_update_radio(delta)
	_update_warning(delta)

	if not _started or _ended or player == null:
		return

	_depth.text = "%d m" % int(player.depth)
	var still := "  ·  HOLDING STILL" if player.hiding else ""
	_zone.text = "%s%s" % [ZONE_NAMES[player.zone - 1], still]

	_money.text = "BOAT  " + Economy.format_rp(Economy.boat_money)
	var target_reached := Economy.boat_money >= Economy.TIER_ONE
	_target.text = ("SURGERY PAID" if target_reached else "SURGERY  " + Economy.format_rp(Economy.TIER_ONE))
	_target.add_theme_color_override("font_color", Color(0.55, 0.85, 0.65) if target_reached else Color(0.68, 0.8, 0.78))

	if Economy.carried.is_empty():
		_belt.text = "BELT  empty"
	else:
		_belt.text = "BELT  %s  ·  %d fish  ·  %.1f kg" % [
			Economy.format_rp(Economy.carried_value()),
			Economy.carried.size(),
			Economy.carried_weight(),
		]

	_spear.text = player.spear_status_text()
	_spear.add_theme_color_override("font_color", player.spear_status_color())

	# Cozy at the top, oppressive at the bottom. Kept weak and flat.
	var depth_pressure := clampf(player.depth / 140.0, 0.0, 1.0)
	var watched := 0.0
	if Threat.is_stalking():
		watched = clampf((Threat.value - 50.0) / 50.0, 0.0, 1.0)
	var intensity := depth_pressure * 0.45 + watched * 0.15
	if Threat.hunt_active:
		intensity += 0.12
	if _vignette_mat != null:
		_vignette_mat.set_shader_parameter("intensity", clampf(intensity, 0.0, 1.0))

	_check_radio()

	if _debug_visible:
		_debug.text = "clock %s (%s)\nthreat %.1f  state %d  zone %d\nhunt at %.0fs  now %.0fs\ndepth %.1f  light %.0fs\ncarried %d  boat %s" % [
			GameClock.clock_text(),
			GameClock.phase_name(),
			Threat.value,
			Threat.state,
			Threat.current_zone,
			Threat.hunt_time(),
			GameClock.elapsed,
			player.depth,
			player.light_battery,
			Economy.carried.size(),
			Economy.format_rp(Economy.boat_money),
		]


func _check_radio() -> void:
	if not _radio_3 and GameClock.elapsed >= 180.0:
		_radio_3 = true
		show_radio("Radio: Her fever is up again. The doctor says we cannot wait long.")
	if not _radio_6 and GameClock.elapsed >= 360.0:
		_radio_6 = true
		show_radio("Radio: They need the money by morning. Do you hear me?")


func show_radio(text: String, seconds := 6.0) -> void:
	_radio.text = text
	_radio.modulate = Color(1, 1, 1, 1)
	_radio.visible = true
	_radio_timer = seconds


func show_warning(text: String, seconds := 4.0) -> void:
	_warning.text = text
	_warning.visible = true
	_warning.modulate = Color(1, 1, 1, 1)
	_warning_timer = seconds


func set_prompt(text: String) -> void:
	_prompt.text = text


func set_gameplay_visible(value: bool) -> void:
	for node in _gameplay:
		node.visible = value
	if not value:
		_prompt.text = ""
		_warning.visible = false


func show_ending(title: String, body: String) -> void:
	_ended = true
	_started = false
	set_gameplay_visible(false)
	_warning.text = ""
	_radio.text = ""
	_end_title.text = title
	_end_body.text = body
	_end_panel.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _update_radio(delta: float) -> void:
	if _radio_timer > 0.0:
		_radio_timer -= delta
		_radio.modulate.a = clampf(_radio_timer / 1.5, 0.0, 1.0)
		if _radio_timer <= 0.0:
			_radio.visible = false


func _update_warning(delta: float) -> void:
	if _warning_timer > 0.0:
		_warning_timer -= delta
		if _warning_timer <= 0.0:
			_warning.visible = false


func _on_phase_changed(phase: int) -> void:
	# Phase.NIGHT == 1 in game_clock.gd
	if phase == 1 and not _radio_sunset:
		_radio_sunset = true
		show_radio("The light is gone. The sea is black now.", 7.0)


func _on_hunt_warning() -> void:
	show_warning("You are not alone.", 4.0)
	show_radio("A shadow moves at the edge of your light. It knows you are here.")


func _on_hunt_started() -> void:
	show_warning("SOMETHING NOTICED YOU", 7.0)
	show_radio("It sees you. Don't look back. Get to the boat. Now.")


func _on_target_reached(tier: int) -> void:
	if tier >= 1 and not _radio_target:
		_radio_target = true
		show_radio("The surgery is paid. The sea is still paying.", 7.0)


func _on_money_changed(_total: int) -> void:
	pass


func _on_spear_result(hit: bool, label: String) -> void:
	if hit:
		show_radio(label, 3.5)
	elif not Threat.is_stalking():
		show_radio(label, 2.0)
