extends CanvasLayer
## Intro visual-novel: dialog ngetik pake klik/Space sebelum menyelam.

signal finished

const TYPE_SPEED := 42.0
const SCENES := {
	"hospital": {"label": "HOSPITAL", "color": Color(0.07, 0.055, 0.09)},
	"boat": {"label": "THE BOAT", "color": Color(0.30, 0.18, 0.24)},
	"deep": {"label": "THE TRENCH", "color": Color(0.025, 0.03, 0.07)},
}
const SPEAKER_COLORS := {
	"Doctor": Color(0.18, 0.20, 0.23),
	"Raka": Color(0.22, 0.16, 0.12),
}

@onready var _root: Control = $Root
@onready var _background: ColorRect = $Root/Background
@onready var _scene_label: Label = $Root/SceneTag/SceneLabel
@onready var _speaker: Label = $Root/DialogueBox/SpeakerPlate/Speaker
@onready var _body: Label = $Root/DialogueBox/Body
@onready var _hint: Label = $Root/DialogueBox/Hint
@onready var _confirm: TextureButton = $Root/DialogueBox/Confirm

var _lines: Array[Dictionary] = []
var _line_index := 0
var _active := false
var _advancing := false
var _typing := false
var _hovering := false
var _type_progress := 0.0
var _current_scene := ""
var _bg_tween: Tween = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root.visible = false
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
	_root.visible = true
	_root.modulate = Color(1, 1, 1, 1)
	_apply_scene(String(_lines[0].get("scene", "hospital")), true)
	_show_line()


func _build_lines(target_text: String) -> void:
	_lines = [
		{
			"scene": "hospital",
			"speaker": "Doctor",
			"text": "Your sister's condition is critical. She needs surgery tomorrow morning. If not, she won't survive.",
		},
		{
			"scene": "hospital",
			"speaker": "Raka",
			"text": "How much is it?",
		},
		{
			"scene": "hospital",
			"speaker": "Doctor",
			"text": "%s. It has to be paid before morning, or we have to cancel." % target_text,
		},
		{
			"scene": "hospital",
			"speaker": "Raka",
			"text": "I don't have that kind of money... If I can't get it tonight, I'll lose my sister.",
		},
		{
			"scene": "boat",
			"speaker": "Raka",
			"text": "I'm a fisherman. Hunting the sea is the only thing I know.",
		},
		{
			"scene": "boat",
			"speaker": "Raka",
			"text": "They say massive, expensive fish live deep in the trench. My boat can't reach them, so I have to swim down myself.",
		},
		{
			"scene": "deep",
			"speaker": "Raka",
			"text": "Local fishermen warned me about Ikan Raja Laut down there. The old fish hunts people, and going too deep wakes it early.",
		},
		{
			"scene": "deep",
			"speaker": "Raka",
			"text": "I only have from noon until nightfall. Get the money... and get back to the boat.",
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
	_apply_scene(String(line.get("scene", "hospital")))
	var speaker := String(line.get("speaker", ""))
	_speaker.text = speaker
	_speaker.add_theme_color_override(
		"font_color",
		SPEAKER_COLORS.get(speaker, Color(0.72, 0.72, 0.75))
	)
	_body.text = String(line.get("text", ""))
	_body.visible_characters = 0
	_type_progress = 0.0
	_typing = true
	_hint.text = "click / SPACE"
	_hint.modulate.a = 0.35
	Sfx.play(&"dialogue", randf_range(0.96, 1.06), -10.0)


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
