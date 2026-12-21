extends CanvasLayer
## HUD cuma tampilan; semua label ada di scenes/ui/hud.tscn.

signal shop_buy(id: String)
signal shop_closed

const COLOR_TEXT := Color(0.97, 0.92, 0.85)
const COLOR_ACCENT := Color(0.98, 0.76, 0.46)
const COLOR_INK := Color(0.15, 0.13, 0.11)
const COLOR_INK_MUTED := Color(0.42, 0.38, 0.33)
const COLOR_ACCENT_INK := Color(0.6, 0.32, 0.12)
const ENDING_ART := {
	1: preload("res://assets/ending/ending 1.jpeg"),
	2: preload("res://assets/ending/ending 2.png"),
	3: preload("res://assets/ending/ending 3.jpeg"),
}

var player: Node

@onready var _vignette: ColorRect = $Root/Vignette
@onready var _money_box: Control = $Root/MoneyBox
@onready var _money: Label = $Root/MoneyBox/Money
@onready var _target: Label = $Root/MoneyBox/Target
@onready var _depth_box: Control = $Root/DepthBox
@onready var _depth: Label = $Root/DepthBox/Depth
@onready var _oxygen_box: Control = $Root/OxygenBox
@onready var _oxygen_bar: Control = $Root/OxygenBox/OxygenBar
@onready var _oxygen_fill: ColorRect = $Root/OxygenBox/OxygenBar/Fill
@onready var _controls_box: Control = $Root/ControlsBox
@onready var _prompt: Label = $Root/Prompt
@onready var _radio: Label = $Root/Radio
@onready var _greed_prompt: Label = $Root/GreedPrompt
@onready var _debug: Label = $Root/Debug
@onready var _belt_panel: Control = $Root/BeltPanel
@onready var _belt_title: Label = $Root/BeltPanel/Margin/Content/BeltTitlePlate/BeltTitle
@onready var _belt_summary: Label = $Root/BeltPanel/Margin/Content/BeltSummaryMargin/BeltSummary
@onready var _belt_list: VBoxContainer = $Root/BeltPanel/Margin/Content/BeltScroll/BeltList
@onready var _shop_panel: Control = $Root/ShopPanel
@onready var _shop_money: Label = $Root/ShopPanel/ShopMargin/Content/ShopMoneyMargin/ShopMoney
@onready var _shop_status: Label = $Root/ShopPanel/ShopMargin/Content/ShopStatusMargin/ShopStatus
@onready var _shop_list: VBoxContainer = $Root/ShopPanel/ShopMargin/Content/ShopScroll/ShopList
@onready var _shop_close: Button = $Root/ShopPanel/ShopMargin/Content/ShopClose
@onready var _end_panel: Control = $Root/EndPanel
@onready var _end_art: TextureRect = $Root/EndPanel/EndingArt
@onready var _end_right_fade: TextureRect = $Root/EndPanel/EndingRightFade
@onready var _end_fade: TextureRect = $Root/EndPanel/EndingFade
@onready var _end_paper: Control = $Root/EndPanel/Paper
@onready var _end_margin: MarginContainer = $Root/EndPanel/Paper/Margin
@onready var _end_content: VBoxContainer = $Root/EndPanel/Paper/Margin/Content
@onready var _end_title_plate: PanelContainer = $Root/EndPanel/Paper/Margin/Content/TitlePlate
@onready var _end_title: Label = $Root/EndPanel/Paper/Margin/Content/TitlePlate/EndTitle
@onready var _end_body_margin: MarginContainer = $Root/EndPanel/Paper/Margin/Content/BodyMargin
@onready var _end_body: Label = $Root/EndPanel/Paper/Margin/Content/BodyMargin/EndBody
@onready var _end_hint: Label = $Root/EndPanel/Paper/Margin/Content/EndHint

var _gameplay: Array[Control] = []
var _vignette_mat: ShaderMaterial
var _started := true
var _ended := false
var _radio_timer := 0.0
var _debug_visible := false
var _belt_open := false
var _belt_signature := ""
var _shop_open := false

var _radio_3 := false
var _radio_6 := false
var _radio_sunset := false
var _radio_target := false


func _ready() -> void:
	layer = 10
	_gameplay = [_money_box, _depth_box, _oxygen_box, _controls_box, _prompt, _radio, _greed_prompt]
	_vignette_mat = _vignette.material as ShaderMaterial
	_shop_panel.visible = false
	_shop_close.pressed.connect(close_shop)
	set_gameplay_visible(true)


func setup(target_player: Node) -> void:
	player = target_player
	GameClock.phase_changed.connect(_on_phase_changed)
	Economy.target_reached.connect(_on_target_reached)


func _input(event: InputEvent) -> void:
	if _shop_open:
		return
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

	if _shop_open:
		_shop_money.text = "BOAT  " + Economy.format_rp(Economy.boat_money)

	if not _started or _ended or player == null:
		return

	_depth.text = "%d m" % int(player.depth)
	_update_oxygen()

	_money.text = "BOAT  " + Economy.format_rp(Economy.boat_money)
	var target_reached := Economy.boat_money >= Economy.TIER_ONE
	_target.text = ("SURGERY PAID" if target_reached else "SURGERY  " + Economy.format_rp(Economy.TIER_ONE))
	_target.add_theme_color_override("font_color", COLOR_ACCENT if target_reached else COLOR_TEXT)

	# Prompt greed tetap muncul; pulang itu pilihan fisik, bukan menu.
	_greed_prompt.visible = target_reached
	if target_reached:
		var pulse := 0.8 + 0.2 * sin(Time.get_ticks_msec() * 0.004)
		_greed_prompt.modulate = Color(1, 1, 1, pulse)

	if _belt_open:
		_refresh_belt()

	# Vignette pelan: nyaman di atas, makin berat di bawah.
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


func _update_oxygen() -> void:
	var maximum: float = maxf(float(player.oxygen_max), 1.0)
	var current: float = clampf(float(player.oxygen), 0.0, maximum)
	var ratio := current / maximum
	_oxygen_fill.size = Vector2(_oxygen_bar.size.x * ratio, _oxygen_bar.size.y)

	var color := Color(0.62, 0.78, 0.84)
	if ratio <= 0.25:
		color = Color(0.94, 0.45, 0.38)
	elif ratio <= 0.5:
		color = COLOR_ACCENT
	_oxygen_fill.color = color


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
	Sfx.play(&"radio", randf_range(0.96, 1.05), -9.0)


func set_prompt(text: String) -> void:
	_prompt.text = text


func set_gameplay_visible(value: bool) -> void:
	_started = value
	for node in _gameplay:
		node.visible = value
	if value:
		_greed_prompt.visible = Economy.boat_money >= Economy.TIER_ONE
	else:
		_prompt.text = ""
		_belt_panel.visible = false
		_belt_open = false
		_hide_shop()


func _toggle_belt() -> void:
	if _ended or not _started or _shop_open:
		return
	_belt_open = not _belt_open
	_belt_panel.visible = _belt_open
	Sfx.play(&"ui_open" if _belt_open else &"ui_close", 1.06, -10.0)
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
		var plate := PanelContainer.new()
		plate.theme_type_variation = &"NameTag"
		plate.custom_minimum_size = Vector2(0, 46)
		plate.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var name_label := _shop_label(String(entry.get("name", "Fish")), 15, COLOR_INK)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

		var weight_label := _shop_label("%.1f kg" % float(entry.get("weight", 1.0)), 14, COLOR_INK_MUTED)
		weight_label.custom_minimum_size.x = 70
		weight_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		weight_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

		var value_label := _shop_label(Economy.format_rp(int(entry.get("value", 0))), 14, COLOR_ACCENT_INK)
		value_label.custom_minimum_size.x = 100
		value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

		row.add_child(name_label)
		row.add_child(weight_label)
		row.add_child(value_label)
		plate.add_child(row)
		_belt_list.add_child(plate)


func open_shop() -> void:
	if _ended:
		return
	_shop_open = true
	_belt_panel.visible = false
	_belt_open = false
	_shop_panel.visible = true
	_shop_status.text = "Gear lasts for this dive. Money comes from the home boat."
	_refresh_shop()


func close_shop() -> void:
	if not _shop_open:
		return
	_hide_shop()
	shop_closed.emit()


func refresh_shop() -> void:
	if _shop_open:
		_refresh_shop()


func set_shop_status(text: String) -> void:
	_shop_status.text = text


func _hide_shop() -> void:
	_shop_open = false
	_shop_panel.visible = false


func _refresh_shop() -> void:
	_shop_money.text = "BOAT  " + Economy.format_rp(Economy.boat_money)
	for child in _shop_list.get_children():
		_shop_list.remove_child(child)
		child.queue_free()

	for item in Upgrades.get_items():
		var id := String(item.get("id", ""))
		var level := int(item.get("level", 0))
		var max_level := int(item.get("max_level", 0))
		var next_price := int(item.get("next_price", -1))

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var text_box := VBoxContainer.new()
		text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text_box.add_theme_constant_override("separation", 2)
		text_box.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var title_plate := PanelContainer.new()
		title_plate.theme_type_variation = &"NameTag"
		title_plate.custom_minimum_size = Vector2(0, 48)
		title_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var title := _shop_label(
			"%s   ·   Lv %d/%d" % [String(item.get("name", "")), level, max_level],
			16,
			COLOR_INK
		)
		title.theme_type_variation = &"Heading"
		title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		title_plate.add_child(title)

		var description := _shop_label(
			String(item.get("description", "")),
			15,
			COLOR_INK_MUTED
		)
		description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		description.custom_minimum_size = Vector2(360, 0)
		description.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		text_box.add_child(title_plate)
		text_box.add_child(description)
		row.add_child(text_box)

		var buy := Button.new()
		buy.custom_minimum_size = Vector2(150, 48)
		buy.add_theme_font_size_override("font_size", 16)
		if next_price < 0:
			buy.text = "MAX"
			buy.disabled = true
		else:
			buy.text = "BUY  " + Economy.format_rp(next_price)
			buy.pressed.connect(_emit_shop_buy.bind(id))
		row.add_child(buy)
		_shop_list.add_child(row)


func _shop_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", font_size)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _emit_shop_buy(id: String) -> void:
	Sfx.play(&"ui_click", randf_range(0.97, 1.03), -11.0)
	shop_buy.emit(id)


func show_ending(title: String, body: String) -> void:
	_ended = true
	_started = false
	set_gameplay_visible(false)
	_radio.text = ""
	var ending_number := _ending_number(title)
	_end_art.texture = ENDING_ART.get(ending_number)
	_layout_ending(ending_number)
	_end_title.text = title
	_end_body.text = body
	_end_hint.text = "PRESS R TO DIVE AGAIN"
	_end_panel.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _ending_number(title: String) -> int:
	if title.begins_with("Ending 1"):
		return 1
	if title.begins_with("Ending 2"):
		return 2
	return 3


## Tiap ilustrasi punya komposisi beda; kartu teks ditaruh di ruang kosongnya.
func _layout_ending(ending_number: int) -> void:
	match ending_number:
		1:
			_place_control(_end_art, 0.0, 0.0, 1.0, 1.0, -150.0, 0.0, -150.0, 0.0)
			_end_right_fade.visible = true
			_end_fade.visible = false
			_place_control(_end_paper, 1.0, 0.5, 1.0, 0.5, -512.0, -310.0, -32.0, 310.0)
			_tune_ending_card(34, 32, 34, 56, 10, 84, 21, 34)
		2:
			_place_control(_end_art, 0.0, 0.0, 1.0, 1.0, 0.0, -115.0, 0.0, -115.0)
			_end_right_fade.visible = false
			_end_fade.visible = true
			_place_control(_end_paper, 0.5, 1.0, 0.5, 1.0, -430.0, -292.0, 430.0, -10.0)
			_tune_ending_card(36, 16, 36, 52, 6, 84, 21, 110)
		_:
			_place_control(_end_art, 0.0, 0.0, 1.0, 1.0, 0.0, -72.0, 0.0, -72.0)
			_end_right_fade.visible = false
			_end_fade.visible = true
			_place_control(_end_paper, 0.0, 1.0, 0.0, 1.0, 42.0, -292.0, 682.0, -10.0)
			_tune_ending_card(34, 16, 34, 52, 6, 84, 21, 64)


func _place_control(
	control: Control,
	anchor_left: float,
	anchor_top: float,
	anchor_right: float,
	anchor_bottom: float,
	left: float,
	top: float,
	right: float,
	bottom: float
) -> void:
	control.anchor_left = anchor_left
	control.anchor_top = anchor_top
	control.anchor_right = anchor_right
	control.anchor_bottom = anchor_bottom
	control.offset_left = left
	control.offset_top = top
	control.offset_right = right
	control.offset_bottom = bottom


func _tune_ending_card(
	margin_left: int,
	margin_top: int,
	margin_right: int,
	margin_bottom: int,
	separation: int,
	title_height: int,
	title_size: int,
	body_margin: int
) -> void:
	_end_margin.add_theme_constant_override("margin_left", margin_left)
	_end_margin.add_theme_constant_override("margin_top", margin_top)
	_end_margin.add_theme_constant_override("margin_right", margin_right)
	_end_margin.add_theme_constant_override("margin_bottom", margin_bottom)
	_end_content.add_theme_constant_override("separation", separation)
	_end_title_plate.custom_minimum_size = Vector2(0.0, float(title_height))
	_end_title.add_theme_font_size_override("font_size", title_size)
	_end_body_margin.add_theme_constant_override("margin_left", body_margin)
	_end_body_margin.add_theme_constant_override("margin_top", 0)
	_end_body_margin.add_theme_constant_override("margin_right", body_margin)
	_end_body_margin.add_theme_constant_override("margin_bottom", 0)


func _update_radio(delta: float) -> void:
	if _radio_timer <= 0.0:
		return
	_radio_timer -= delta
	_radio.modulate.a = clampf(_radio_timer / 1.5, 0.0, 1.0)
	if _radio_timer <= 0.0:
		_radio.visible = false


func _on_phase_changed(phase: int) -> void:
	# Phase.NIGHT == 1 di game_clock.gd.
	if phase == 1 and not _radio_sunset:
		_radio_sunset = true
		Sfx.play(&"night_fall", 1.0, -5.0)
		show_radio("The light is gone. The sea is black now.", 7.0)


func _on_target_reached(tier: int) -> void:
	if tier >= 1 and not _radio_target:
		_radio_target = true
		Sfx.play(&"deposit", 1.05, -6.0)
		show_radio("The surgery is paid. The sea is still paying.", 7.0)
