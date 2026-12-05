extends Sprite2D
## A guaranteed-visible glow for the flashlight. It lives on its own CanvasLayer,
## so CanvasModulate (night / hunt darkness) cannot dim it. The PointLight2D
## still lights the world; this sprite makes sure the beam itself never
## disappears when the scenery turns black.

@export var player_path: NodePath
@export var beam_alpha := 0.4
@export var beam_color := Color(1.0, 0.94, 0.8)

var _player: Node
var _flashlight: PointLight2D


func _ready() -> void:
	_player = get_node_or_null(player_path)
	if _player != null:
		_flashlight = _player.flashlight
	visible = false


func _process(_delta: float) -> void:
	if _player == null or _flashlight == null:
		return

	visible = _flashlight.visible
	if not visible:
		return

	if texture != _flashlight.texture:
		texture = _flashlight.texture
		if texture != null:
			offset = Vector2(texture.get_width() * 0.5, 0.0)
			centered = true

	var canvas := get_viewport().get_canvas_transform()
	global_position = canvas * _flashlight.global_position
	global_rotation = _flashlight.global_rotation

	var zoom := canvas.get_scale().x
	scale = Vector2.ONE * _flashlight.texture_scale * zoom
	modulate = Color(beam_color.r, beam_color.g, beam_color.b, beam_alpha)
