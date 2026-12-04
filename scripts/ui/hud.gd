extends CanvasLayer
## Minimal HUD: no clock, no threat bar, no big health bar.
## Oxygen is a thin wrist gauge; the sky and the radio carry the time.

signal intro_closed

const VIGNETTE_SHADER := """
shader_type canvas_item;
uniform float intensity : hint_range(0.0, 1.0) = 0.2;
uniform vec4 tint : source_color = vec4(0.0, 0.0, 0.0, 1.0);

void fragment() {
	vec2 uv = UV - 0.5;
	float d = length(uv) * 1.414;
	float v = smoothstep(0.30, 0.98, d);
	COLOR = vec4(tint.rgb, v * (0.55 + intensity * 0.45));
}
"""

const ZONE_NAMES := ["SHALLOWS", "REEF", "DROP-OFF", "ABYSS"]

var player: Node

var _root: Control
var _gameplay: Array[Control] = []
var _intro_panel: Control
var _end_panel: Control
var _end_title: Label
var _end_body: Label
var _prompt: Label
var _radio: Label
var _warning: Label
var _money: Label
var _target: Label
var _belt: Label
var _depth: Label
var _zone: Label
var _spear: Label
var _air_label: Label
var _air_status: Label
var _air_bar: ProgressBar
var _air_fill: StyleBoxFlat
var _vignette_mat: ShaderMaterial
var _debug: Label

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
	_build()
	set_gameplay_visible(false)


func setup(target_player: Node) -> void:
	player = target_player
	GameClock.phase_changed.connect(_on_phase_changed)
	Threat.hunt_warning.connect(_on_hunt_warning)
	Threat.hunt_started.connect(_on_hunt_started)
	Economy.target_reached.connect(_on_target_reached)
	Economy.money_changed.connect(_on_money_changed)
	if player != null and player.has_signal("spear_result"):
		player.spear_result.connect(_on_spear_result)


func _build() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	# Tunnel vision / pressure vignette, behind the text.
	var vignette := ColorRect.new()
	vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vignette.color = Color.WHITE
	_vignette_mat = ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = VIGNETTE_SHADER
	_vignette_mat.shader = shader
	vignette.material = _vignette_mat
	_root.add_child(vignette)

	# Money, top right.
	var money_box := VBoxContainer.new()
	money_box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	money_box.offset_left = -460.0
	money_box.offset_top = 22.0
	money_box.offset_right = -28.0
	money_box.offset_bottom = 126.0
	money_box.alignment = BoxContainer.ALIGNMENT_END
	money_box.add_theme_constant_override("separation", 2)
	_root.add_child(money_box)

	_money = _make_label(money_box, "BOAT  Rp 0", 22, Color(0.93, 0.88, 0.72))
	_money.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_money.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_target = _make_label(money_box, "SURGERY  " + Economy.format_rp(Economy.TIER_ONE), 14, Color(0.68, 0.8, 0.78))
	_target.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_target.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_belt = _make_label(money_box, "BELT  empty", 13, Color(0.58, 0.72, 0.7))
	_belt.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_belt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_gameplay.append(money_box)

	# Depth, bottom left.
	var depth_box := VBoxContainer.new()
	depth_box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	depth_box.offset_left = 30.0
	depth_box.offset_top = -104.0
	depth_box.offset_right = 420.0
	depth_box.offset_bottom = -28.0
	depth_box.add_theme_constant_override("separation", 0)
	_root.add_child(depth_box)
	_depth = _make_label(depth_box, "0 m", 26, Color(0.86, 0.93, 0.91))
	_zone = _make_label(depth_box, "SHALLOWS  ·  ↑ ~0s", 13, Color(0.55, 0.72, 0.7))
	_spear = _make_label(depth_box, "SPEAR ready", 13, Color(0.75, 0.78, 0.6))
	_gameplay.append(depth_box)

	# Oxygen, bottom right: a thin wrist gauge, not a health bar.
	var air_panel := PanelContainer.new()
	air_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	air_panel.offset_left = -286.0
	air_panel.offset_top = -126.0
	air_panel.offset_right = -28.0
	air_panel.offset_bottom = -28.0
	air_panel.add_theme_stylebox_override("panel", _panel_style())
	_root.add_child(air_panel)

	var air_box := VBoxContainer.new()
	air_box.add_theme_constant_override("separation", 5)
	air_panel.add_child(air_box)

	var air_head := HBoxContainer.new()
	air_box.add_child(air_head)
	_air_label = _make_label(air_head, "AIR", 12, Color(0.64, 0.82, 0.8))
	_air_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_air_status = _make_label(air_head, "steady", 12, Color(0.55, 0.7, 0.68))
	_air_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	_air_bar = ProgressBar.new()
	_air_bar.min_value = 0.0
	_air_bar.max_value = 100.0
	_air_bar.value = 100.0
	_air_bar.show_percentage = false
	_air_bar.custom_minimum_size = Vector2(220.0, 8.0)
	_air_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.03, 0.08, 0.09, 0.9)
	bg.set_corner_radius_all(4)
	bg.content_margin_top = 2.0
	bg.content_margin_bottom = 2.0
	_air_fill = StyleBoxFlat.new()
	_air_fill.bg_color = Color(0.45, 0.86, 0.75)
	_air_fill.set_corner_radius_all(4)
	_air_bar.add_theme_stylebox_override("background", bg)
	_air_bar.add_theme_stylebox_override("fill", _air_fill)
	air_box.add_child(_air_bar)
	_gameplay.append(air_panel)

	# Interaction prompt, bottom centre.
	_prompt = _make_label(_root, "", 19, Color(0.96, 0.9, 0.72))
	_prompt.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt.offset_left = -460.0
	_prompt.offset_top = -102.0
	_prompt.offset_right = 460.0
	_prompt.offset_bottom = -58.0
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_gameplay.append(_prompt)

	# Radio, top centre.
	_radio = _make_label(_root, "", 17, Color(0.9, 0.86, 0.7))
	_radio.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_radio.offset_left = -560.0
	_radio.offset_top = 26.0
	_radio.offset_right = 560.0
	_radio.offset_bottom = 72.0
	_radio.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_radio.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_radio.visible = false
	_gameplay.append(_radio)

	# Hunt warning, centre.
	_warning = _make_label(_root, "", 30, Color(0.92, 0.42, 0.3))
	_warning.set_anchors_preset(Control.PRESET_CENTER)
	_warning.offset_left = -480.0
	_warning.offset_top = -120.0
	_warning.offset_right = 480.0
	_warning.offset_bottom = -20.0
	_warning.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_warning.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_warning.visible = false
	_gameplay.append(_warning)

	_debug = _make_label(_root, "", 12, Color(0.55, 0.95, 0.6))
	_debug.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_debug.offset_left = 26.0
	_debug.offset_top = 150.0
	_debug.offset_right = 520.0
	_debug.offset_bottom = 260.0
	_debug.visible = false

	_build_intro()
	_build_end()


func _build_intro() -> void:
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.015, 0.04, 0.05, 0.9)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dim)
	_intro_panel = dim

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.add_child(center)

	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(820.0, 0.0)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 14)
	center.add_child(box)

	var title := _make_label(box, "ICAN", 56, Color(0.78, 0.9, 0.86))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var sub := _make_label(box, "The Depth of Life", 20, Color(0.55, 0.74, 0.72))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	var body := _make_label(box,
		"Raka's child needs surgery. The hospital bill is %s, due by morning.\n\n"
		% Economy.format_rp(Economy.TIER_ONE)
		+ "The sea is calm and blue at noon. One dive. One boat. "
		+ "The deeper you go, the more it pays — and the darker it gets.",
		18, Color(0.86, 0.85, 0.76))
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size = Vector2(780.0, 0.0)

	var controls := _make_label(box,
		"[WASD] swim  ·  [SPACE] / click spear  ·  [SHIFT] fast kick\n"
		+ "[H] hide   [T] torch   [E] unload / board   ·   the sky is the clock",
		14, Color(0.52, 0.68, 0.66))
	controls.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	var begin := _make_label(box, "Click or press Enter to dive", 16, Color(0.95, 0.82, 0.5))
	begin.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _build_end() -> void:
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.008, 0.02, 0.028, 0.93)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.visible = false
	_root.add_child(dim)
	_end_panel = dim

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.add_child(center)

	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(760.0, 0.0)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 18)
	center.add_child(box)

	_end_title = _make_label(box, "", 38, Color(0.9, 0.84, 0.68))
	_end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	_end_body = _make_label(box, "", 18, Color(0.8, 0.82, 0.76))
	_end_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_end_body.custom_minimum_size = Vector2(700.0, 0.0)

	var again := _make_label(box, "Press R to dive again", 15, Color(0.55, 0.72, 0.68))
	again.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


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

	var air: float = float(player.oxygen_fraction())
	_air_bar.value = air * 100.0
	_air_label.text = "AIR  %d%%" % int(round(air * 100.0))
	_air_fill.bg_color = Color(0.45, 0.86, 0.75).lerp(Color(0.9, 0.35, 0.22), clampf((0.45 - air) / 0.45, 0.0, 1.0))

	var air_status := "steady"
	if air < 0.18:
		air_status = "BURNING"
	elif air < 0.4:
		air_status = "short"
	_air_status.text = air_status
	_air_status.add_theme_color_override("font_color", Color(0.9, 0.4, 0.25) if air < 0.25 else Color(0.55, 0.7, 0.68))

	_depth.text = "%d m" % int(player.depth)
	var return_s := int(ceil(player.depth / 2.6)) + 1
	var still := "  ·  HOLDING STILL" if player.hiding else ""
	_zone.text = "%s  ·  ↑ ~%ds%s" % [ZONE_NAMES[player.zone - 1], return_s, still]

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

	if player.spear_ready:
		_spear.text = "SPEAR  ready"
		_spear.add_theme_color_override("font_color", Color(0.7, 0.85, 0.62))
	else:
		_spear.text = "SPEAR  reloading %d%%" % int(round(player.reload_fraction() * 100.0))
		_spear.add_theme_color_override("font_color", Color(0.85, 0.7, 0.45))

	# Tunnel vision: oxygen first, then the feeling of being watched.
	var urgency := clampf(1.0 - air / 0.35, 0.0, 1.0)
	var watched := 0.0
	if Threat.is_stalking():
		watched = clampf((Threat.value - 50.0) / 50.0, 0.0, 1.0)
	var pulse_speed := lerpf(2.0, 8.0, urgency)
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.001 * pulse_speed)
	var intensity := 0.2 + urgency * (0.42 + 0.3 * pulse) + watched * 0.18
	_vignette_mat.set_shader_parameter("intensity", clampf(intensity, 0.0, 1.0))

	_check_radio()

	if _debug_visible:
		_debug.text = "clock %s (%s)\nthreat %.1f  state %d  zone %d\nhunt %.1fs  jitter %.1fs\noxygen %.1f  depth %.1f  torch %.0fs\ncarried %d  boat %s" % [
			GameClock.clock_text(),
			GameClock.phase_name(),
			Threat.value,
			Threat.state,
			Threat.current_zone,
			Threat.hunt_time(),
			Threat._jitter,
			player.oxygen,
			player.depth,
			player.torch_battery,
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
	# Phase.SUNSET == 1 in game_clock.gd
	if phase == 1 and not _radio_sunset:
		_radio_sunset = true
		show_radio("The light is going. The water has turned to gold.")


func _on_hunt_warning() -> void:
	show_warning("The fish have gone quiet.", 5.0)
	show_radio("There is no sound but your own heart.")


func _on_hunt_started() -> void:
	show_warning("GET TO THE BOAT", 8.0)
	show_radio("Something is rising from the Abyss.")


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


func _make_label(parent: Node, text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0.005, 0.02, 0.025, 0.85))
	label.add_theme_constant_override("outline_size", 6)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label


func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.02, 0.06, 0.07, 0.72)
	style.border_color = Color(0.32, 0.5, 0.49, 0.5)
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	style.content_margin_left = 14.0
	style.content_margin_right = 14.0
	style.content_margin_top = 10.0
	style.content_margin_bottom = 10.0
	return style
