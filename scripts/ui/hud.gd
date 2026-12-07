extends CanvasLayer
## Presentation only. The HUD reads state from the player and the systems and
## never changes the run itself. Every label lives in scenes/ui/hud.tscn.

var player: Node

@onready var _vignette: ColorRect = $Root/Vignette
@onready var _money_box: Control = $Root/MoneyBox
@onready var _money: Label = $Root/MoneyBox/Money
@onready var _target: Label = $Root/MoneyBox/Target
@onready var _depth_box: Control = $Root/DepthBox
@onready var _depth: Label = $Root/DepthBox/Depth
@onready var _controls_box: Control = $Root/ControlsBox
@onready var _prompt: Label = $Root/Prompt
@onready var _radio: Label = $Root/Radio
@onready var _debug: Label = $Root/Debug
@onready var _belt_panel: Control = $Root/BeltPanel
@onready var _belt_title: Label = $Root/BeltPanel/Margin/Content/BeltTitle
@onready var _belt_summary: Label = $Root/BeltPanel/Margin/Content/BeltSummary
@onready var _belt_list: VBoxContainer = $Root/BeltPanel/Margin/Content/BeltScroll/BeltList
@onready var _end_panel: Control = $Root/EndPanel
@onready var _end_text: Label = $Root/EndPanel/EndText

var _gameplay: Array[Control] = []
var _vignette_mat: ShaderMaterial
var _started := true
var _ended := false
var _radio_timer := 0.0
var _debug_visible := false
var _belt_open := false
var _belt_signature := ""

var _radio_3 := false
var _radio_6 := false
var _radio_sunset := false
var _radio_target := false


func _ready() -> void:
	layer = 10
	_gameplay = [_money_box, _depth_box, _controls_box, _prompt, _radio]
	_vignette_mat = _vignette.material as ShaderMaterial
	set_gameplay_visible(true)


func setup(target_player: Node) -> void:
	player = target_player
	GameClock.phase_changed.connect(_on_phase_changed)
	Economy.target_reached.connect(_on_target_reached)


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("belt"):
		_toggle_belt()
		get_viewport().set_input_as_handled()
		return
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var key_event := event as InputEventKey
	if key_event.physical_keycode == KEY_F1:
		_debug_visible = not _debug_visible
		_debug.visible = _debug_visible
		get_viewport().set_input_as_handled()
	elif _ended and key_event.physical_keycode == KEY_R:
		get_tree().reload_current_scene()


func _process(delta: float) -> void:
	_update_radio(delta)

	if not _started or _ended or player == null:
		return

	_depth.text = "%d m" % int(player.depth)

	_money.text = "BOAT  " + Economy.format_rp(Economy.boat_money)
	var target_reached := Economy.boat_money >= Economy.TIER_ONE
	_target.text = ("SURGERY PAID" if target_reached else "SURGERY  " + Economy.format_rp(Economy.TIER_ONE))
	_target.add_theme_color_override("font_color", Color(1, 1, 1))

	if _belt_open:
		_refresh_belt()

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


func set_prompt(text: String) -> void:
	_prompt.text = text


func set_gameplay_visible(value: bool) -> void:
	for node in _gameplay:
		node.visible = value
	if not value:
		_prompt.text = ""
		_belt_panel.visible = false
		_belt_open = false


func _toggle_belt() -> void:
	if _ended or not _started:
		return
	_belt_open = not _belt_open
	_belt_panel.visible = _belt_open
	if _belt_open:
		_refresh_belt(true)


func _refresh_belt(force := false) -> void:
	var signature := ""
	for entry in Economy.carried:
		signature += "%s|%s|%s;" % [
			String(entry.get("name", "Fish")),
			float(entry.get("weight", 1.0)),
			int(entry.get("value", 0)),
		]
	if not force and signature == _belt_signature:
		return
	_belt_signature = signature

	for child in _belt_list.get_children():
		_belt_list.remove_child(child)
		child.queue_free()

	var count := Economy.carried.size()
	_belt_title.text = "BELT  ·  %d fish" % count
	if count == 0:
		_belt_summary.text = "Empty  ·  0.0 kg"
		return

	_belt_summary.text = "Total  %.1f kg  ·  %s" % [
		Economy.carried_weight(),
		Economy.format_rp(Economy.carried_value()),
	]
	for entry in Economy.carried:
		var row := Label.new()
		row.text = "%s   %.1f kg   %s" % [
			String(entry.get("name", "Fish")),
			float(entry.get("weight", 1.0)),
			Economy.format_rp(int(entry.get("value", 0))),
		]
		row.add_theme_color_override("font_color", Color(1, 1, 1))
		row.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
		row.add_theme_constant_override("outline_size", 6)
		row.add_theme_font_size_override("font_size", 16)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_belt_list.add_child(row)


func show_ending(title: String, body: String) -> void:
	_ended = true
	_started = false
	set_gameplay_visible(false)
	_radio.text = ""
	_end_text.text = "%s\n\n%s\n\nPress R to dive again" % [title, body]
	_end_panel.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _update_radio(delta: float) -> void:
	if _radio_timer <= 0.0:
		return
	_radio_timer -= delta
	_radio.modulate.a = clampf(_radio_timer / 1.5, 0.0, 1.0)
	if _radio_timer <= 0.0:
		_radio.visible = false


func _on_phase_changed(phase: int) -> void:
	# Phase.NIGHT == 1 in game_clock.gd
	if phase == 1 and not _radio_sunset:
		_radio_sunset = true
		show_radio("The light is gone. The sea is black now.", 7.0)


func _on_target_reached(tier: int) -> void:
	if tier >= 1 and not _radio_target:
		_radio_target = true
		show_radio("The surgery is paid. The sea is still paying.", 7.0)
