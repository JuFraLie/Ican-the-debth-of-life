extends CanvasLayer
## Intro visual-novel: dialog ngetik pake klik/Space sebelum menyelam.

signal finished

const TYPE_SPEED := 42.0
const SCENES := {
	"hospital": {"label": "HOSPITAL", "color": Color(0.07, 0.055, 0.09)},
	"trench": {"label": "THE TRENCH", "color": Color(0.025, 0.03, 0.07)},
}
const SPEAKER_COLORS := {
	"Doctor": Color(0.18, 0.20, 0.23),
	"Raka": Color(0.22, 0.16, 0.12),
	"Emma": Color(0.34, 0.22, 0.26),
}
const CAST_TOP := 60.0
const HOSPITAL_DUO := {"emma": 260.0, "raka": 720.0}
const HOSPITAL_TRIO := {"doctor": 20.0, "emma": 470.0, "raka": 860.0}
const TRENCH_SOLO := {"raka": 459.0}
const CAST_ACTIVE := Color(0.98, 0.96, 0.90, 1.0)
const CAST_LISTENING := Color(0.78, 0.77, 0.80, 0.92)

@onready var _root: Control = $Root
@onready var _background: ColorRect = $Root/Background
@onready var _scene_label: Label = $Root/SceneTag/SceneLabel
@onready var _speaker: Label = $Root/DialogueBox/SpeakerPlate/Speaker
@onready var _body: Label = $Root/DialogueBox/Body
@onready var _hint: Label = $Root/DialogueBox/Hint
@onready var _confirm: TextureButton = $Root/DialogueBox/Confirm
@onready var _cast: Control = $Root/Cast
@onready var _raka: TextureRect = $Root/Cast/Raka
@onready var _doctor: TextureRect = $Root/Cast/Doctor
@onready var _emma: TextureRect = $Root/Cast/Emma

var _lines: Array[Dictionary] = []
var _line_index := 0
var _active := false
var _advancing := false
var _typing := false
var _hovering := false
var _type_progress := 0.0
var _current_scene := ""
var _bg_tween: Tween = null
var _cast_tween: Tween = null
var _shake_tween: Tween = null
var _cast_home := Vector2.ZERO
var _cast_home_ready := false
var _portraits: Dictionary = {}
var _portrait_tweens: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root.visible = false
	_portraits = {"raka": _raka, "doctor": _doctor, "emma": _emma}
	_confirm.pressed.connect(_advance)
	_confirm.mouse_entered.connect(_set_confirm_hover.bind(true))
	_confirm.mouse_exited.connect(_set_confirm_hover.bind(false))
	set_process(true)


func begin(target_text: String) -> void:
	_build_lines(target_text)
	_line_index = 0
	_active = true
	_advancing = false
	_current_scene = ""
	if _shake_tween != null and _shake_tween.is_valid():
		_shake_tween.kill()
	if _cast_home_ready:
		_cast.position = _cast_home
	for key in _portraits.keys():
		var portrait := _portrait(String(key))
		if portrait != null:
			portrait.visible = false
	_root.visible = true
	_root.modulate = Color(1, 1, 1, 1)
	_apply_scene(String(_lines[0].get("scene", "hospital")), true)
	_show_line()


func _build_lines(target_text: String) -> void:
	var hospital_duo: Array = ["emma", "raka"]
	var hospital_trio: Array = ["emma", "raka", "doctor"]
	var trench_solo: Array = ["raka"]
	_lines = [
		{
			"scene": "hospital",
			"speaker": "Emma",
			"cast": hospital_duo,
			"text": "Raka... you came. You should be out on the water.",
		},
		{
			"scene": "hospital",
			"speaker": "Raka",
			"cast": hospital_duo,
			"text": "The boat can wait. How are you feeling?",
		},
		{
			"scene": "hospital",
			"speaker": "Emma",
			"cast": hospital_duo,
			"text": "Tired. But I'm glad you're here.",
		},
		{
			"scene": "hospital",
			"speaker": "Emma",
			"cast": hospital_duo,
			"text": "Wait... Raka... I... I can't breathe...",
			"shake": true,
		},
		{
			"scene": "hospital",
			"speaker": "Raka",
			"cast": hospital_duo,
			"text": "Emma? Emma, stay with me!",
			"shake": true,
		},
		{
			"scene": "hospital",
			"speaker": "Doctor",
			"cast": hospital_trio,
			"text": "Her condition just worsened. She needs surgery before morning, or she won't survive.",
		},
		{
			"scene": "hospital",
			"speaker": "Raka",
			"cast": hospital_trio,
			"text": "How much is it?",
		},
		{
			"scene": "hospital",
			"speaker": "Doctor",
			"cast": hospital_trio,
			"text": "%s. It has to be paid before morning, or we have to cancel." % target_text,
		},
		{
			"scene": "hospital",
			"speaker": "Raka",
			"cast": hospital_trio,
			"text": "Two million... I don't have that kind of money. But I'll find it.",
		},
		{
			"scene": "trench",
			"speaker": "Raka",
			"cast": trench_solo,
			"text": "The big fish live deep in the trench. My boat can't reach them, so I'll swim down myself.",
		},
		{
			"scene": "trench",
			"speaker": "Raka",
			"cast": trench_solo,
			"text": "It's dangerous... but this is my only way to get that much money. I have until nightfall.",
		},
	]


func _apply_scene(scene_key: String, instant := false) -> void:
	if scene_key == _current_scene:
		return
	_current_scene = scene_key
	var data: Dictionary = SCENES.get(scene_key, {})
	_scene_label.text = String(data.get("label", ""))
	var target_color: Color = data.get("color", Color(0.07, 0.055, 0.09))

	if _bg_tween != null and _bg_tween.is_valid():
		_bg_tween.kill()
	if instant:
		_background.color = target_color
		return
	_bg_tween = create_tween()
	_bg_tween.tween_property(_background, "color", target_color, 0.35)


func _show_line() -> void:
	var line: Dictionary = _lines[_line_index]
	var scene_key := String(line.get("scene", "hospital"))
	var scene_changed := scene_key != _current_scene
	_apply_scene(scene_key)
	var speaker := String(line.get("speaker", ""))
	_speaker.text = speaker
	_speaker.add_theme_color_override(
		"font_color",
		SPEAKER_COLORS.get(speaker, Color(0.72, 0.72, 0.75))
	)
	var cast: Array = line.get("cast", [speaker.to_lower()])
	_layout_cast(scene_key, cast, scene_changed)
	_show_cast(cast, speaker)
	if bool(line.get("shake", false)):
		_shake_cast()
	_body.text = String(line.get("text", ""))
	_body.visible_characters = 0
	_type_progress = 0.0
	_typing = true
	_hint.text = "click / SPACE"
	_hint.modulate.a = 0.35
	Sfx.play(&"dialogue", randf_range(0.96, 1.06), -10.0)


func _layout_cast(scene_key: String, cast: Array, instant: bool) -> void:
	var positions: Dictionary
	if scene_key == "trench":
		positions = TRENCH_SOLO
	elif cast.has("doctor"):
		positions = HOSPITAL_TRIO
	else:
		positions = HOSPITAL_DUO
	if _cast_tween != null and _cast_tween.is_valid():
		_cast_tween.kill()
	_cast_tween = null
	for key in positions.keys():
		var key_string := String(key)
		var portrait := _portrait(key_string)
		if portrait == null:
			continue
		var target := Vector2(float(positions[key]), CAST_TOP)
		if instant or not portrait.visible:
			portrait.position = target
		else:
			if _cast_tween == null:
				_cast_tween = create_tween()
				_cast_tween.set_parallel(true)
			_cast_tween.tween_property(portrait, "position", target, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _show_cast(cast: Array, speaker: String) -> void:
	var speaker_key := speaker.to_lower()
	for key in _portraits.keys():
		var key_string := String(key)
		var portrait := _portrait(key_string)
		if portrait == null:
			continue
		_kill_portrait_tween(key_string)
		if not cast.has(key_string):
			portrait.visible = false
			continue
		var target := CAST_ACTIVE if key_string == speaker_key else CAST_LISTENING
		if not portrait.visible:
			portrait.visible = true
			portrait.modulate = Color(target.r, target.g, target.b, 0.0)
			var tween := create_tween()
			tween.tween_property(portrait, "modulate", target, 0.25)
			_portrait_tweens[key_string] = tween
		else:
			portrait.modulate = target


func _portrait(key: String) -> TextureRect:
	var node: Variant = _portraits.get(key)
	if node is TextureRect:
		return node as TextureRect
	return null


func _kill_portrait_tween(key: String) -> void:
	var tween: Tween = _portrait_tweens.get(key)
	if tween != null and tween.is_valid():
		tween.kill()
	_portrait_tweens.erase(key)


func _shake_cast() -> void:
	if _shake_tween != null and _shake_tween.is_valid():
		_shake_tween.kill()
	if not _cast_home_ready:
		_cast_home = _cast.position
		_cast_home_ready = true
	_cast.position = _cast_home
	_shake_tween = create_tween()
	_shake_tween.tween_property(_cast, "position", _cast_home + Vector2(-10.0, 0.0), 0.05)
	_shake_tween.tween_property(_cast, "position", _cast_home + Vector2(9.0, 0.0), 0.05)
	_shake_tween.tween_property(_cast, "position", _cast_home + Vector2(-6.0, 0.0), 0.05)
	_shake_tween.tween_property(_cast, "position", _cast_home + Vector2(4.0, 0.0), 0.05)
	_shake_tween.tween_property(_cast, "position", _cast_home, 0.05)


func _process(delta: float) -> void:
	if not _active or _advancing:
		return

	var pulse := 0.72 + 0.28 * sin(Time.get_ticks_msec() * 0.005)
	_hint.modulate.a = 0.45 if _typing else pulse
	_confirm.modulate.a = 1.0 if _hovering else (0.4 if _typing else pulse)

	if _typing:
		_type_progress += delta * TYPE_SPEED
		var length := _body.text.length()
		_body.visible_characters = int(_type_progress)
		if _type_progress >= float(length):
			_finish_typing()


func _finish_typing() -> void:
	_typing = false
	_body.visible_characters = -1
	_hint.modulate.a = 1.0
	if _line_index == _lines.size() - 1:
		_hint.text = "click / SPACE to begin the dive"


func _unhandled_input(event: InputEvent) -> void:
	if not _active or _advancing:
		return
	if not _is_advance(event):
		return
	get_viewport().set_input_as_handled()
	_advance()


func _advance() -> void:
	if not _active or _advancing:
		return

	if _typing:
		_finish_typing()
		return

	if _line_index < _lines.size() - 1:
		_line_index += 1
		_show_line()
		return

	_advancing = true
	var tween := create_tween()
	tween.tween_property(_root, "modulate:a", 0.0, 0.4)
	tween.tween_callback(_finish_intro)


func _set_confirm_hover(value: bool) -> void:
	_hovering = value


func _is_advance(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		return mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT
	if event is InputEventKey:
		var key := event as InputEventKey
		return (
			key.pressed
			and not key.echo
			and (key.keycode == KEY_SPACE or key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER)
		)
	return false


func _finish_intro() -> void:
	_active = false
	_advancing = false
	_root.visible = false
	finished.emit()
